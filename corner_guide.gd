extends Control
## A pace note for the next loaded turn. Distances are to turn-in, while
## the suggested speed is for the tightest part of the bend.
const Harbor = preload("res://harbor.gd")
const ReturnRoad = Harbor.ReturnRoad
# Turn-in and the first station at full curvature on this course.
const BENDS := [
	Vector2(480,780), Vector2(Harbor.LEFT_ENTRY,1816), Vector2(Harbor.RIGHT_ENTRY,2158),
	Vector2(2450,2645), Vector2(3432,3588),
	Vector2(ReturnRoad.EAST_ENTRY,ReturnRoad.EAST_ENTRY+ReturnRoad.EASE*ReturnRoad.EAST_ARC),
	Vector2(ReturnRoad.CREST.x,5016), Vector2(ReturnRoad.SWEEPER.x,5464), Vector2(ReturnRoad.KINK.x,5868),
	Vector2(ReturnRoad.WEST_ENTRY,ReturnRoad.WEST_ENTRY+ReturnRoad.EASE*ReturnRoad.WEST_ARC),
	Vector2(ReturnRoad.LIGHT_ENTRY,ReturnRoad.LIGHT_ENTRY+ReturnRoad.EASE*ReturnRoad.LIGHT_ARC)
]
const RETURN_BENDS := [
	Vector2(ReturnRoad.LAST,ReturnRoad.LAST-ReturnRoad.EASE*ReturnRoad.LIGHT_ARC),
	Vector2(ReturnRoad.WEST_ENTRY+ReturnRoad.WEST_ARC,ReturnRoad.WEST_ENTRY+(1.0-ReturnRoad.EASE)*ReturnRoad.WEST_ARC),
	Vector2(ReturnRoad.KINK.y,5868), Vector2(ReturnRoad.SWEEPER.y,5464), Vector2(ReturnRoad.CREST.y,5016),
	Vector2(ReturnRoad.EAST_ENTRY+ReturnRoad.EAST_ARC,ReturnRoad.EAST_ENTRY+(1.0-ReturnRoad.EASE)*ReturnRoad.EAST_ARC),
	Vector2(3744,3588), Vector2(2840,2645), Vector2(Harbor.S_EXIT,2158),
	Vector2(1952,1816), Vector2(1080,780)
]
enum Cue { READY, BRAKE, LIFT, RELEASE, ON_PACE }
const COLORS := [Color("#ffd095"),Color("#ff8069"),Color("#ffd095"),Color("#7af0d7"),Color("#7af0d7")]
var cue := Cue.READY
var direction := 0.0
var distance_m := 0
var target_kmh := 0
var bend_start := -1.0
var compact := false
var panel := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.bg_color = Color(0.026,0.055,0.089,0.89)
	panel.set_corner_radius_all(8)
	dock(false)
	hide()

func dock(cockpit: bool) -> void:
	# A single row above the mirror leaves the reflected road visible
	# as the driver's view follows the exit of a slide.
	compact = cockpit
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if compact else Control.PRESET_CENTER_TOP)
	offset_left = 26.0 if compact else -108.0
	offset_right = offset_left+(278.0 if compact else 216.0)
	offset_top = 8.0 if compact else 26.0
	offset_bottom = offset_top+(38.0 if compact else 62.0)
	queue_redraw()

func follow(road: Harbor, spec: Dictionary, station: float, speed: float, lane: float, braking_decel: float, facing := 1.0) -> void:
	for bend: Vector2 in (BENDS if facing>0 else RETURN_BENDS):
		if (station-bend.y)*facing>0.0: continue
		var distance := (bend.x-station)*facing
		if distance>maxf(100.0,speed*speed/10.0+2.5*speed): break
		var profile := road.vertical_profile(bend.y)
		var squared := road.corner_speed_squared(bend.y,spec,0.86,lane,profile)
		if squared>=float(spec.top)*float(spec.top): continue
		# Sample the braking zone separately from the apex. A wet bridge can
		# lead to a dry braking zone in the tunnel and a wet exit beyond it.
		var film := road.weather.road_film(station+facing*maxf(0.0,distance-80.0),road,lane)
		var decel := lerpf(7.5,5.3,film)
		var rise := profile.x-road.vertical_profile(station).x
		var braking := maxf(0.0,(speed*speed-squared-19.62*rise)/(2.0*decel))
		# Allow 0.65 s to react and leave the latter half of the entry
		# for releasing the pedal and building lateral force.
		var margin := distance+0.48*absf(bend.y-bend.x)-braking-0.65*speed
		var same_bend := visible and bend_start==bend.x
		if not same_bend and distance>maxf(100.0,3.8*speed) and margin>1.8*speed: continue
		bend_start = bend.x
		direction = -facing*signf(road.curvature_at(bend.y))
		distance_m = maxi(0,ceili(distance/10.0)*10)
		target_kmh = 5*roundi(sqrt(squared)*3.6/5.0)
		var excess := speed-target_kmh/3.6
		# One sustained braking cue. As the driver slows the calculated
		# brake point moves ahead again. Don't pump the pedal chasing it.
		var holding := same_bend and cue==Cue.BRAKE
		if (holding or margin<=0.0) and excess>(5.0 if holding else 6.0):
			cue = Cue.BRAKE
		elif braking_decel>1.0 and excess<=5.0:
			cue = Cue.RELEASE
		elif excess<=1.0:
			cue = Cue.ON_PACE
		elif excess<=6.0 and (margin<speed or (same_bend and cue!=Cue.READY)):
			cue = Cue.LIFT
		else:
			cue = Cue.READY
		show()
		queue_redraw()
		return
	hide()

func _draw() -> void:
	var ink: Color = COLORS[cue]
	draw_style_box(panel,Rect2(Vector2.ZERO,size))
	# A mirrored turn arrow stays readable independently of the UI font.
	var tip := Vector2(31+direction*15,20)
	var stem := Vector2(31-direction*11,46)
	var elbow := Vector2(stem.x,tip.y)
	var path := PackedVector2Array([stem,elbow+Vector2(0,9),elbow+Vector2(direction*3,3),
		elbow+Vector2(direction*9,0),tip])
	if compact: draw_set_transform(Vector2(3,0),0,Vector2(0.63,0.63))
	draw_polyline(path,ink,4.5,true)
	draw_polyline(PackedVector2Array([tip+Vector2(-direction*9,-9),tip,tip+Vector2(-direction*9,9)]),ink,4.5,true)
	var font := get_theme_default_font()
	var action: String = [tr("Prepare"),tr("Brake"),tr("Lift"),tr("Ease off"),tr("On pace")][cue]
	var range_text := "%d m"%distance_m if distance_m>0 else tr("In bend")
	if compact:
		draw_set_transform(Vector2.ZERO)
		draw_string(font,Vector2(44,25),action,HORIZONTAL_ALIGNMENT_LEFT,79,16,ink)
		draw_string(font,Vector2(124,24),range_text,HORIZONTAL_ALIGNMENT_CENTER,58,14,Color("#deebf7"))
		draw_line(Vector2(188,7),Vector2(188,31),Color("#49606d"))
		draw_string(font,Vector2(194,26),str(target_kmh),HORIZONTAL_ALIGNMENT_CENTER,42,19,Color.WHITE)
		draw_string(font,Vector2(236,24),"KM/H",HORIZONTAL_ALIGNMENT_LEFT,39,11,Color("#b9d1e4"))
		return
	draw_string(font,Vector2(59,25),action,HORIZONTAL_ALIGNMENT_LEFT,-1,18,ink)
	draw_string(font,Vector2(59,48),range_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#deebf7"))
	draw_line(Vector2(138,12),Vector2(138,50),Color("#49606d"))
	draw_string(font,Vector2(140,32),str(target_kmh),HORIZONTAL_ALIGNMENT_CENTER,74,26,Color.WHITE)
	draw_string(font,Vector2(140,49),"KM/H",HORIZONTAL_ALIGNMENT_CENTER,74,12,Color("#b9d1e4"))
