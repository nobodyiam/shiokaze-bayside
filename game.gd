extends Node3D
const Track = preload("res://track.gd")
const Car = preload("res://car.gd")
const Map = preload("res://map.gd")
const Traffic = preload("res://traffic.gd")
const START := 24.0
const FINISH := 2284.0
var track: Track
var car: Car
var camera: Camera3D
var menu: PanelContainer
var dash: Label
var speed: Label
var foot: Label
var meta: Label
var dial: Control
var sound: AudioStreamPlayer
var hood := false
var garage_rear := false
var garage_light: SpotLight3D
var car_light: SpotLight3D
var fill_light: OmniLight3D
var title_grad: ColorRect
var map: Control
var buttons: Array[Button] = []
var status: Label
var picked := 0
var driving := false
var traffic:Traffic
var music:AudioStreamPlayer
var music_on:=true
var music_label:Label
var result:PanelContainer
var result_labels:Label
var finished:=false
var elapsed:=0.0
var best_times:Array[float]=[INF,INF,INF]
var passed:=0
var near:=0
var hits:=0
var speed_value:=0.0
var route_s:=START
var lateral:=0.0
var lateral_v:=0.0
var lean:=0.0
var steer_echo:=0.0
var wall_touch:=false
var flash:=""
var flash_left:=0.0

func _ready() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_paint := ShaderMaterial.new()
	sky_paint.shader = preload("res://shaders/sky.gdshader")
	sky.sky_material = sky_paint
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#99b9e8")
	env.ambient_light_energy = 0.49
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.10
	env.fog_enabled = true
	env.fog_light_color = Color("#45576f")
	env.fog_light_energy = 0.64
	env.fog_density = 0.00188
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.52
	env.glow_bloom = 0.045
	env.glow_hdr_threshold = 1.16
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, -112, 0)
	sun.light_energy = 0.65
	sun.light_color = Color("#a1c8ff")
	sun.shadow_enabled = true
	add_child(sun)
	track = Track.new()
	add_child(track)
	traffic=Traffic.new()
	traffic.track=track
	add_child(traffic)
	car = Car.new()
	add_child(car)
	camera = Camera3D.new()
	camera.fov = 63
	camera.far = 680
	add_child(camera)
	camera.current = true
	sound=preload("res://engine.gd").new()
	add_child(sound)
	music=AudioStreamPlayer.new()
	music.stream=AudioStreamOggVorbis.load_from_file("res://music/redline-tide.ogg")
	if music.stream is AudioStreamOggVorbis:
		music.stream.loop=true
	music.volume_db=-12.0
	add_child(music)
	if music.stream!=null and DisplayServer.get_name()!="headless":
		music.play()
	garage_light=SpotLight3D.new()
	garage_light.light_energy=1.85
	garage_light.light_color=Color("#fff0db")
	garage_light.spot_range=21.0
	garage_light.spot_angle=40.0
	add_child(garage_light)
	car_light=SpotLight3D.new()
	car_light.light_energy=1.5
	car_light.spot_range=37.0
	car_light.spot_angle=38.0
	car_light.spot_attenuation=1.32
	car_light.light_color=Color("#a4cafa")
	car.add_child(car_light)
	car_light.position=Vector3(0,0.67,-2.14)
	car_light.rotation.x=-0.08
	fill_light=OmniLight3D.new()
	fill_light.light_color=Color("#fff0e2")
	fill_light.light_energy=0.66
	fill_light.omni_range=7.1
	car.add_child(fill_light)
	fill_light.position=Vector3(-1.9,3.8,1.9)
	_make_ui()
	_select(0)

func _label(words: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	l.add_theme_color_override("font_outline_color",Color("#15252f"))
	l.add_theme_constant_override("outline_size",4)
	return l

func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu = PanelContainer.new()
	root.add_child(menu)
	title_grad = ColorRect.new()
	root.add_child(title_grad)
	root.move_child(title_grad,0)
	title_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var faded := ShaderMaterial.new()
	faded.shader = preload("res://shaders/menu.gdshader")
	title_grad.material = faded
	menu.position = Vector2(45,34)
	menu.custom_minimum_size = Vector2(357,0)
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color(0.025,0.045,0.072,0.12)
	glass.border_color = Color("#39d6b3")
	glass.set_border_width_all(0)
	glass.set_corner_radius_all(18)
	glass.content_margin_left = 0
	glass.content_margin_top = 18
	glass.content_margin_right = 22
	glass.content_margin_bottom = 18
	menu.add_theme_stylebox_override("panel",glass)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",11)
	menu.add_child(stack)
	stack.add_child(_label("S H I O K A Z E    /    0 5",14,Color("#74f0e2")))
	stack.add_child(_label("BAYSIDE RUN",46,Color("#f2f7ff")))
	stack.add_child(_label("潮风湾岸   /   夜间高速试跑",19,Color("#c1d5e4")))
	var spacer := Control.new()
	spacer.custom_minimum_size.y=12
	stack.add_child(spacer)
	for i in Car.GARAGE.size():
		var b := Button.new()
		b.text = "0%d      %s" % [i+1,Car.GARAGE[i]["name"]]
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(278,42)
		b.add_theme_font_size_override("font_size",18)
		b.toggle_mode = true
		_button(b,false)
		b.pressed.connect(_select.bind(i))
		buttons.append(b)
		stack.add_child(b)
	status = _label("",16,Color("#d4e4cb"))
	stack.add_child(status)
	var go := Button.new()
	go.text = "进入高速   ↵"
	_button(go,true)
	go.custom_minimum_size = Vector2(270,48)
	go.add_theme_font_size_override("font_size",22)
	go.pressed.connect(_start)
	stack.add_child(go)
	stack.add_child(_label("V  /  切换车头和车尾",14,Color("#9cb6ca")))
	dash = _label("",20,Color("#eaf5e5"))
	root.add_child(dash)
	dash.position = Vector2(33,22)
	speed = _label("",57,Color("#f2fafb"))
	root.add_child(speed)
	speed.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	speed.offset_left = -174
	speed.offset_top = -131
	speed.offset_right = -37
	speed.offset_bottom = -37
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot = _label("WASD / 方向键  驾驶     C  镜头     M  音乐     R  重跑     ESC  车库",14,Color("#dce8df"))
	root.add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 26
	foot.offset_top = -42
	meta = _label("K M / H",13,Color("#b9d1e4"))
	root.add_child(meta)
	meta.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	meta.offset_left=-119
	meta.offset_right=-37
	meta.offset_top=-56
	meta.offset_bottom=-27
	meta.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	dial = preload("res://dial.gd").new()
	root.add_child(dial)
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	dial.offset_left=-203
	dial.offset_right=-37
	dial.offset_top=-33
	dial.offset_bottom=-18
	map = Map.new()
	root.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map.offset_left = -241
	map.offset_top = 30
	map.offset_right = -35
	map.offset_bottom = 60
	music_label=_label("",14,Color("#bdd9ed"))
	root.add_child(music_label)
	music_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	music_label.offset_left=-290
	music_label.offset_top=70
	music_label.offset_right=-35
	music_label.offset_bottom=92
	music_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	result=PanelContainer.new()
	root.add_child(result)
	result.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result.offset_left=-240
	result.offset_right=240
	result.offset_top=-112
	result.offset_bottom=112
	var paper:=StyleBoxFlat.new()
	paper.bg_color=Color(0.028,0.07,0.11,0.95)
	paper.border_color=Color("#74efe4")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(14)
	paper.content_margin_top=20
	paper.content_margin_bottom=20
	result.add_theme_stylebox_override("panel",paper)
	result_labels=_label("",22,Color("#dcefe9"))
	result_labels.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result.add_child(result_labels)

func _button(b: Button, primary: bool) -> void:
	var base := StyleBoxFlat.new()
	base.bg_color=Color("#73e9dd") if primary else Color(0.09,0.15,0.23,0.9)
	base.set_corner_radius_all(7)
	base.border_color=Color("#3a6575")
	base.set_border_width_all(1)
	base.content_margin_left=15
	base.content_margin_right=15
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color=Color("#a1f3eb") if primary else Color("#263d52")
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.border_color=Color("#7feee0")
	pressed.set_border_width_all(2)
	b.add_theme_stylebox_override("normal",base)
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("pressed",pressed)
	b.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	if primary:
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(state,Color("#102731"))

func _select(i: int) -> void:
	picked=i
	car.pick(i)
	for j in buttons.size():
		buttons[j].set_pressed_no_signal(j==i)
	status.text = "%s\n%s   /   %d KM/H" % [
		car.spec["designation"], car.spec["hint"], roundi(car.spec["top"] * 3.6)
	]
	car_light.position.z = -0.5 * car.spec["size"].z
	route_s=51.0
	lateral=0.0
	speed_value=0.0
	car.reset_at(track.point(route_s,0,0.024),Vector3.FORWARD)
	car.yaw=track.heading_at(route_s)+PI
	car.rotation.y=car.yaw
	traffic.reset(START)
	_update_camera(1.0,true)
	_update_hud()

func _start()->void:
	if driving and not finished:
		return
	driving=true
	hood=false
	_restart(START)

func _restart(s:float)->void:
	route_s=s
	finished=false
	speed_value=25.5
	lateral=0.0
	lateral_v=0.0
	steer_echo=0.0
	lean=0.0
	elapsed=0.0
	passed=0
	near=0
	hits=0
	wall_touch=false
	flash="保持油门 · 找空位变道"
	flash_left=4.0
	traffic.reset(s)
	_place(0.0)
	_update_camera(1.0,true)
	_update_hud()

func _input(event:InputEvent)->void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var code:=int(event.keycode)
	var physical:=int(event.physical_keycode)
	if physical==KEY_M or code==KEY_M:
		music_on=not music_on
		music.volume_db=(-4.0 if driving else -12.0) if music_on else -80.0
		_update_hud()
	elif not driving and (physical==KEY_V or code==KEY_V):
		garage_rear=not garage_rear
		_update_camera(1.0,true)
	elif driving and code==KEY_ESCAPE:
		driving=false
		finished=false
		_select(picked)
	elif driving and (physical==KEY_C or code==KEY_C):
		hood=not hood
		_update_camera(1.0,true)
	elif driving and (physical==KEY_R or code==KEY_R):
		_restart(START)
	elif (not driving or finished) and (code==KEY_ENTER or code==KEY_KP_ENTER):
		_start()
	elif not driving and code>=KEY_1 and code<=KEY_3:
		_select(code-KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()

func _physics_process(dt:float)->void:
	if not driving or finished:
		return
	var gas:=Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var brake:=Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_SPACE)
	var steer:=float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	_run_step(dt,gas,brake,steer)

func _run_step(dt:float,gas:bool,brake:bool,steer:float)->void:
	if finished:
		return
	var old:=route_s
	var limit:=float(car.spec["top"])
	var aero:=lerpf(1.0,0.56,clampf(speed_value/limit,0.0,1.0))
	if brake:
		speed_value=move_toward(speed_value,0.0,dt*29.0)
	elif gas:
		speed_value=move_toward(speed_value,limit,float(car.spec["accel"])*aero*dt)
	else:
		speed_value=move_toward(speed_value,0.0,dt*4.4)
	var responsiveness:=0.92+float(car.spec["turn"]-1.0)*0.36
	var lane_rate:=lerpf(2.4,8.35,clampf(speed_value/73.0,0.0,1.0))*responsiveness
	steer_echo=lerpf(steer_echo,steer,1.0-exp(-dt*11.5))
	lateral_v=move_toward(lateral_v,steer_echo*lane_rate,dt*(22.0+float(car.spec["grip"])*1.8))
	var raw_lateral:=lateral+lateral_v*dt
	if absf(raw_lateral)>5.29:
		if not wall_touch:
			hits+=1
			speed_value*=0.86
			_event("擦到护栏",0.9)
		wall_touch=true
		lateral_v=0.0
	else:
		wall_touch=false
	lateral=clampf(raw_lateral,-5.29,5.29)
	traffic.tick(dt,old)
	var proposal:=minf(FINISH,old+speed_value*dt)
	var contact:=traffic.check(proposal,old,lateral,speed_value)
	route_s=contact["s"]
	lateral=contact["x"]
	speed_value=contact["speed"]
	passed+=int(contact["pass"])
	near+=int(contact["near"])
	hits+=int(contact["hits"])
	if int(contact["hits"])>0:
		_event("碰到车流 · 已减速",1.3)
	elif int(contact["near"])>0:
		_event("贴身超车   +1",1.15)
	flash_left=maxf(0.0,flash_left-dt)
	lean=lerpf(lean,steer_echo*clampf(speed_value/55.0,0,1)*0.055,1.0-exp(-dt*10.0))
	elapsed+=dt
	_place(dt,brake)
	if route_s>=FINISH-0.01:
		finished=true
		best_times[picked]=minf(best_times[picked],elapsed)
	# Carry the camera forward with the car, then damp the lane change.
	# Damping all axes from the previous world position creates a 10 m lag at 300 km/h.
	if not hood:
		camera.position += (track.point(route_s)-track.point(old))*0.93
	_update_camera(dt)
	_update_hud()

func _event(t:String,d:float)->void:
	flash=t
	flash_left=d

func _place(dt:float,brake:bool=false)->void:
	var angle:=track.heading_at(route_s)+clampf(atan2(-lateral_v,maxf(speed_value,18.0)),-0.13,0.13)
	car.highway_pose(track.point(route_s,lateral,0.023),angle,speed_value,lean,steer_echo,brake,dt)

func _update_camera(dt: float, snap: bool = false) -> void:
	var desired: Vector3
	var focus: Vector3
	var velocity_ratio := clampf(car.velocity.length()/82.0,0.0,1.0)
	var base := car.transform.basis
	if driving and hood:
		desired = car.position - base.z*1.23 + Vector3.UP*1.20
		focus = car.position - base.z*14.0 + Vector3.UP*1.06
	elif driving:
		desired = car.position + base.z*(5.0+velocity_ratio*1.25) + Vector3.UP*(2.08+velocity_ratio*.31)
		focus = car.position + Vector3.UP*0.78 - base.z*2.75
	else:
		desired = car.position + base.z*3.99 + base.x*4.55 + Vector3.UP*1.88 if garage_rear else car.position - base.z*4.53 + base.x*3.87 + Vector3.UP*1.84
		focus = car.position + Vector3.UP*0.70
	camera.position = desired if snap or hood else camera.position.lerp(desired,1.0-exp(-8.1*dt))
	var fov := (65.0+velocity_ratio*12.0) if driving else 46.0
	camera.fov = fov if snap else lerpf(camera.fov,fov,1.0-exp(-7.0*dt))
	camera.h_offset = 0.0 if driving else -1.32
	camera.look_at(focus)
	if driving and not hood:
		camera.rotate_object_local(Vector3(0,0,1),car.steer_display*velocity_ratio*0.036)
	if garage_light != null:
		garage_light.visible=not driving
		garage_light.position=car.position+base.x*2.6-base.z*3.5+Vector3.UP*4.8
		garage_light.look_at(car.position+Vector3.UP*0.28)
		fill_light.light_energy=0.54 if driving else 1.05

func _update_hud() -> void:
	menu.visible=not driving
	title_grad.visible=not driving
	result.visible=driving and finished
	meta.visible=driving
	dial.visible=driving
	sound.on=driving and not finished
	var kmh:=speed_value*3.6
	var gear:=clampi(floori(kmh/49.0)+1,1,7)
	sound.rpm=fposmod(kmh,49.0)/49.0
	dial.amount=sound.rpm*0.81+0.12
	dial.queue_redraw()
	meta.text="G%d   /   KM/H" % gear
	music.volume_db=(-4.0 if driving and not finished else -12.0) if music_on else -80.0
	music_label.text="♫ REDLINE TIDE    /    M" if music_on else "音乐已静音    /    M"
	dash.visible=driving
	foot.visible=driving
	speed.visible=driving
	map.visible=driving
	if driving:
		var section:="临海高架"
		if route_s>=track.TUNNEL_START and route_s<track.TUNNEL_END:
			section="港湾隧道"
		elif route_s>=track.TUNNEL_END:
			section="东湾出口"
		elif route_s>=510.0:
			section="跨海桥"
		dash.text="%s   /   %.2f km
%.2f s    贴身 %d    碰撞 %d
%s" % [section,maxf(0.0,FINISH-route_s)/1000.0,elapsed,near,hits,flash if flash_left>0 else ""]
		speed.text="%03d" % roundi(kmh)
		map.progress=clampf((route_s-START)/(FINISH-START),0.0,1.0)
		map.queue_redraw()
		if finished:
			result_labels.text="S E C T O R   C L E A R
%.2f 秒    最快 %.2f 秒
干净超车 %d   贴身 %d   碰撞 %d

Enter / R  再跑一趟    ESC  车库" % [elapsed,best_times[picked],passed,near,hits]
