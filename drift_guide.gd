extends Control
## Compare the shell to its direction of travel. Everything here is read-only
## with respect to the car. A collision or power slide cannot start the meter.
const MINT := Color("#73efda")
const GOLD := Color("#ffca87")
const WHITE := Color("#edf6ff")
const MUTED := Color("#adc1d5")
const Harbor = preload("res://harbor.gd")
var panel := StyleBoxFlat.new()
var keycap := StyleBoxFlat.new()
var peak := 0.0
var angle := 0.0
var last_slide := -INF
var practice := false
var pad := false
var controls := Vector4.ZERO # throttle, brake, steering, lever
var hint := ""
var feed_at := 1816.0
var lift_for_right := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.bg_color = Color(0.026,0.055,0.089,0.88)
	panel.set_corner_radius_all(10)
	keycap.set_corner_radius_all(5)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	position.x = 26
	offset_top = -151
	offset_bottom = -60
	offset_right = 371
	hide()

func reset(rear_drive: float) -> void:
	last_slide = -INF
	peak = 0.0
	angle = 0.0
	hint = ""
	# Front-driven tyres need a little more room for the first acceleration.
	feed_at = lerpf(1860.0,1816.0,rear_drive)
	lift_for_right = false
	controls = Vector4.ZERO
	hide()

func follow(clock: float, slip: float, breakaway: float, in_practice: bool, using_pad: bool, station: float, speed: float) -> void:
	practice = in_practice
	pad = using_pad
	angle = slip
	if breakaway*slip>0.0 and absf(slip)>deg_to_rad(3.0):
		if clock-last_slide>0.35: peak = 0.0
		peak = maxf(peak,absf(slip))
		last_slide = clock
	var since := clock-last_slide
	visible = practice or since<0.7
	if not visible: return
	modulate.a = 1.0 if practice else 1.0-smoothstep(0.25,0.7,since)
	if practice: hint = _instruction(station,speed,since)
	queue_redraw()

func _instruction(station: float, speed: float, since: float) -> String:
	var button := "A" if pad else "Shift"
	if since<0.12 and controls.w>0.2: return tr("Release %s and keep turning")%button
	if since<2.4:
		if absf(angle)<=deg_to_rad(3.0): return tr("Peak %d°   ·   Back in line")%roundi(rad_to_deg(peak))
		if absf(controls.z)>0.12:
			return tr("Centre the stick") if pad else tr("Release to straighten")
		return tr("Tap the other way to straighten")
	if speed<17.0: return tr("Build up speed before drifting")
	if station>=Harbor.LEFT_ENTRY-120.0 and station<Harbor.LEFT_ENTRY+50.0:
		lift_for_right = false
		return tr("Coast to exit, turn left + tap %s")%button
	if station>=Harbor.LEFT_ENTRY+50.0 and station<Harbor.RIGHT_ENTRY-60.0:
		if speed>=125.0/3.6: lift_for_right = true
		if lift_for_right: return tr("Lift for the next right")
		if station<feed_at: return tr("Hold your line through the bend")
		return tr("Feed in power as the road opens")
	if station>=Harbor.RIGHT_ENTRY-60.0 and station<Harbor.RIGHT_ENTRY+50.0:
		return tr("Lift, turn right + tap %s")%button
	if station>=Harbor.RIGHT_ENTRY+50.0 and station<Harbor.S_EXIT:
		if station<2158.0: return tr("Hold your line through the bend")
		return tr("Feed in power as the road opens")
	return tr("Steer and tap %s")%button

func _draw() -> void:
	var font := get_theme_default_font()
	var sliding := absf(angle)>deg_to_rad(3.0)
	var ink := GOLD if sliding else MINT
	draw_style_box(panel,Rect2(Vector2.ZERO,size if practice else Vector2(181,80)))
	# Fixed up is travel. The little car uses the same signed slip angle
	# as the rendered body, so the player can watch the tail come back.
	var pivot := Vector2(41,42)
	draw_arc(pivot,31,-PI*0.78,-PI*0.22,32,Color("#597389"),2,true)
	draw_line(pivot+Vector2(0,-35),pivot+Vector2(0,-25),WHITE,2,true)
	draw_arc(pivot,31,-PI/2,-PI/2+angle,16,ink,4,true)
	draw_set_transform(pivot,angle)
	draw_colored_polygon(PackedVector2Array([Vector2(-7,-22),Vector2(7,-22),Vector2(10,-16),
		Vector2(10,19),Vector2(8,21),Vector2(-8,21),Vector2(-10,19),Vector2(-10,-16)]),ink)
	draw_rect(Rect2(-8,-12,16,8),Color("#143045"))
	draw_rect(Rect2(-8,7,16,6),Color("#204258"))
	draw_rect(Rect2(-9,18,6,3),Color("#ff6654"))
	draw_rect(Rect2(3,18,6,3),Color("#ff6654"))
	draw_set_transform(Vector2.ZERO)
	if practice:
		_key(Vector2(80,13),34,"←",controls.z< -0.12)
		_key(Vector2(119,13),34,"→",controls.z>0.12)
		_key(Vector2(158,13),34,"RT" if pad else "↑",controls.x>0.04)
		_key(Vector2(197,13),34,"LT" if pad else "↓",controls.y>0.04)
		_key(Vector2(236,13),50,"A" if pad else "Shift",controls.w>0.2)
		draw_string(font,Vector2(286,35),"%d°"%roundi(absf(rad_to_deg(angle))),HORIZONTAL_ALIGNMENT_RIGHT,46,21,ink)
		draw_string(font,Vector2(80,68),hint,HORIZONTAL_ALIGNMENT_LEFT,254,15,WHITE)
	else:
		draw_string(font,Vector2(82,30),tr("Drift"),HORIZONTAL_ALIGNMENT_LEFT,90,16,MUTED)
		draw_string(font,Vector2(81,62),"%d°"%roundi(rad_to_deg(peak)),HORIZONTAL_ALIGNMENT_LEFT,90,29,ink)

func _key(at: Vector2, width: float, text: String, down: bool) -> void:
	keycap.bg_color = MINT if down else Color("#263d51")
	draw_style_box(keycap,Rect2(at,Vector2(width,30)))
	draw_string(get_theme_default_font(),at+Vector2(0,21),text,HORIZONTAL_ALIGNMENT_CENTER,width,16,
		Color("#0c2930") if down else WHITE)
