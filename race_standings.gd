extends Control
## The timing board and roof markers read the same finish and lap order.
const Car = preload("res://car.gd")
const Rival = preload("res://rival.gd")
const PLAYER := Color("#91f5dd")
const TARGET := Color("#ffc18a")
const INK := Color("#eff4fa")
const MUTED := Color("#b5c5ce")
const WIDTH := 200.0
const HEADER := 58.0
const ROW := 20.0

var order: Array[Car] = []
var place := 0
var adjacent: Rival
var gap_metres := 0
var gap_caption := ""
var panel := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.bg_color = Color(0.035,0.065,0.092,0.84)
	panel.border_color = Color(0.39,0.53,0.58,0.55)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	hide()

func dock(cockpit: bool, top: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT if cockpit else Control.PRESET_TOP_LEFT)
	offset_left = -35.0-WIDTH if cockpit else 33.0
	offset_top = top
	size = Vector2(WIDTH,HEADER+ROW*Car.GARAGE.size()+6.0)

func follow(entrants: Array[Car], player: Car, station: float, finish_time: float, finish_line: float) -> void:
	order.assign(entrants)
	order.sort_custom(func(a: Car,b: Car) -> bool:
		var a_time: float = finish_time if a==player else (a as Rival).finish_time
		var b_time: float = finish_time if b==player else (b as Rival).finish_time
		if a_time!=b_time and (a_time>=0.0 or b_time>=0.0):
			return a_time>=0.0 and (b_time<0.0 or a_time<b_time)
		if a_time<0.0:
			var a_station: float = station if a==player else (a as Rival).race_station
			var b_station: float = station if b==player else (b as Rival).race_station
			if a_station!=b_station: return a_station>b_station
		# A dead heat retains the player's place. Grid order breaks ties between AIs.
		if a==player or b==player: return a==player and b!=player
		return a.garage_index<b.garage_index)
	place = order.find(player)+1
	adjacent = order[1 if place==1 else place-2] as Rival
	var target_station := finish_line if adjacent.finish_time>=0.0 else adjacent.race_station
	gap_metres = roundi(absf(target_station-station))
	gap_caption = tr("Gap ahead")
	if place==1: gap_caption = tr("Lead over 2nd")
	elif adjacent.finish_time>=0.0: gap_caption = tr("To finish line")
	queue_redraw()

func mark_rivals(rivals: Array[Rival], eye: Camera3D, enabled: bool) -> void:
	var visible_cars: Array[Rival] = []
	for other in rivals:
		var roof := other.tag.global_position
		if enabled and other.finish_time<0.0 and eye.global_position.distance_squared_to(roof)<160.0*160.0 and eye.is_position_in_frustum(roof):
			visible_cars.append(other)
		else:
			other.tag.hide()
	# Award contested screen space to the adjacent driver, then to the closer car.
	visible_cars.sort_custom(func(a: Rival,b: Rival) -> bool:
		if a==adjacent or b==adjacent: return a==adjacent and b!=adjacent
		return eye.global_position.distance_squared_to(a.global_position)<eye.global_position.distance_squared_to(b.global_position))
	var occupied: Array[Rect2] = []
	var footprint := Vector2(38,26)*eye.get_viewport().get_visible_rect().size.y/640.0
	for other in visible_cars:
		var center := eye.unproject_position(other.tag.global_position)
		var bounds := Rect2(center-footprint*0.5,footprint)
		if occupied.any(func(area: Rect2): return area.intersects(bounds)):
			other.tag.hide()
			continue
		var highlighted := other==adjacent
		var rank := order.find(other)+1
		other.tag.text = ("%d ▾" if highlighted else "%d")%rank
		other.tag.modulate = TARGET if highlighted else INK
		other.tag.show()
		occupied.append(bounds)

func _draw() -> void:
	if order.is_empty(): return
	draw_style_box(panel,Rect2(Vector2.ZERO,size))
	var font := ThemeDB.fallback_font
	draw_string(font,Vector2(12,17),tr("Position"),HORIZONTAL_ALIGNMENT_LEFT,-1,12,MUTED)
	draw_string(font,Vector2(80,17),gap_caption,HORIZONTAL_ALIGNMENT_RIGHT,WIDTH-92,12,MUTED)
	var numeral := str(place)
	draw_string(font,Vector2(11,49),numeral,HORIZONTAL_ALIGNMENT_LEFT,-1,33,PLAYER)
	var suffix_x := 14+font.get_string_size(numeral,HORIZONTAL_ALIGNMENT_LEFT,-1,33).x
	draw_string(font,Vector2(suffix_x,48),"/ %d"%order.size(),HORIZONTAL_ALIGNMENT_LEFT,-1,16,MUTED)
	draw_string(font,Vector2(67,47),tr("%d m")%gap_metres,HORIZONTAL_ALIGNMENT_RIGHT,WIDTH-79,23,TARGET)
	draw_line(Vector2(10,55),Vector2(WIDTH-10,55),Color("#51616b"))
	for i in order.size():
		var top := HEADER+i*ROW
		var racer := order[i]
		var is_player := i==place-1
		var color := PLAYER if is_player else (TARGET if racer==adjacent else INK)
		if is_player:
			draw_rect(Rect2(1,top,WIDTH-2,ROW),Color(0.32,0.88,0.74,0.16))
			draw_rect(Rect2(1,top,3,ROW),PLAYER)
		draw_string(font,Vector2(12,top+15),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,14,color)
		draw_string(font,Vector2(38,top+15),tr(racer.spec.name),HORIZONTAL_ALIGNMENT_LEFT,-1,15,color)
		var status := ""
		if is_player: status = tr("You")
		elif (racer as Rival).finish_time>=0.0: status = tr("Finished")
		elif racer==adjacent: status = tr("Behind") if place==1 else tr("Ahead")
		draw_string(font,Vector2(139,top+15),status,HORIZONTAL_ALIGNMENT_RIGHT,WIDTH-151,12,color)
