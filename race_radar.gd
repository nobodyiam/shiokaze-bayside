extends Control
## Peripheral mirrors for the two blind spots. Coordinates are relative
## to the player. A marker rises as its car pulls alongside.
const CLOSE := Color("#ffc18a")
const CLEAR := Color("#91f5dd")
const BACK := Color(0.018,0.038,0.068,0.78)
var sides := [Vector2.INF,Vector2.INF]
var rush := Vector2.ZERO
var tow := 0.0
var clock := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func follow(track, rivals, station: float, x: float, speed: float, wake: float, air: Vector2, seconds: float) -> void:
	sides.fill(Vector2.INF)
	for other in rivals:
		if not other.visible or other.finish_time>=0.0: continue
		var gap: float = track.station_gap(station,other.s)
		var across: float = other.x-x
		var closing: float = other.pace-speed
		if gap>6.0 or gap< -clampf(10.0+closing,10.0,28.0) or absf(across)<1.1 or absf(across)>5.8: continue
		var side := int(across>0.0)
		if absf(gap)<absf(sides[side].x):
			sides[side] = Vector2(gap,closing)
	rush = air*smoothstep(30,60,speed)
	tow = wake
	clock = seconds
	visible = speed>10 and (rush.length_squared()>0.006 or tow>0.10 or sides[0].is_finite() or sides[1].is_finite())
	if visible: queue_redraw()

func _draw() -> void:
	for side in 2:
		var inward := 1.0 if side==0 else -1.0
		var edge := Vector2(size.x*side,size.y*0.55)
		# A short streak on the side where the air rush is audible. No
		# full-screen postprocess, camera shake or continuous speed overlay.
		if rush[side]>0.07:
			for j in 11:
				var phase := fposmod(clock*4.6+j*0.61,1.0)
				var y := (j-3.0)*size.y*0.053
				var ray := Vector2(-size.x*0.5*inward,y)
				var a := edge+Vector2(0,y)-ray*(0.26*(1.0-phase))
				var b := a+ray*(0.09+0.12*rush[side])
				var tint := Color(0.77,0.92,1.0,sin(phase*PI)*rush[side]*0.26)
				draw_line(a,b,tint,0.8+1.5*phase,true)
		var marker: Vector2 = sides[side]
		if not marker.is_finite(): continue
		var p := edge+Vector2(27.0*inward,-clampf(marker.x,-18.0,6.0)*3.2)
		var ink := CLOSE if marker.y>=0 or absf(marker.x)<4.5 else CLEAR
		var chevron := PackedVector2Array([p+Vector2(10.0*inward,-12),p,p+Vector2(10.0*inward,12)])
		draw_polyline(chevron,BACK,9.0,true)
		draw_polyline(chevron,ink,4.0,true)
		if marker.y>2.0 and marker.x< -3.0:
			draw_set_transform(Vector2(inward*11,0))
			draw_polyline(chevron,BACK,7.0,true)
			draw_polyline(chevron,ink,3.0,true)
			draw_set_transform(Vector2.ZERO)
	if tow<=0.10: return
	# Read the pressure deficit sampled from the actual rival wake.
	var centre := Vector2(size.x*0.5,size.y-52.0)
	var font := get_theme_default_font()
	var label := tr("Slipstream")
	var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var color := Color(CLEAR,smoothstep(0.10,0.34,tow))
	draw_string_outline(font,centre-Vector2(width/2,0),label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,4,BACK)
	draw_string(font,centre-Vector2(width/2,0),label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,color)
	for side: int in [-1,1]:
		for i in 4:
			var p := centre+Vector2(side*(width*0.5+11.0+6.0*i),-1)
			draw_line(p,p+Vector2(side*3,-9),Color(color,color.a*clampf(4.0*tow-i,0.2,1.0)),3.0,true)
