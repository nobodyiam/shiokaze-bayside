extends Node3D
const Harbor = preload("res://harbor.gd")
const Track = preload("res://track.gd")
const Car = preload("res://car.gd")
const Map = preload("res://map.gd")
const Traffic = preload("res://traffic.gd")
const Rival = preload("res://rival.gd")
const Profiles = preload("res://profiles.gd")
const GaragePanel = preload("res://garage_panel.gd")
const Replay = preload("res://replay.gd")
const Drivetrain = preload("res://drivetrain.gd")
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
var profiles := Profiles.new()
var garage_panel: GaragePanel
var transmission := Drivetrain.new()
var replay := Replay.new()
var free_track: Track
var duel_track: Track
var harbor_track: Track
var harbor_button: Button
var rival: Rival
var chase := false
var won := false
var personal_best := false
var run_key := ""
var ghost_owner := -1
var using_pad := false
var unlocked_paint := false
var profile_button: Button
var ghost_button: Button
var rival_button: Button
var level_button: Button
var setup_buttons: Dictionary = {}
var chase_button: Button
var race_info: Label
var retry: Button
var passed:=0
var near:=0
var hits:=0
var speed_value:=0.0
var route_s:=START
var lateral:=0.0
var lateral_v:=0.0
var heading_offset := 0.0 # Rightward angle relative to the road tangent, in radians.
var tire_load := 0.0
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
	free_track = track
	add_child(replay)
	profiles.read_save()
	_make_ui()
	_select(profiles.current().car)
	chase_button.grab_focus()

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
	menu.position = Vector2(42,16)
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
	stack.add_theme_constant_override("separation",7)
	menu.add_child(stack)
	stack.add_child(_label("S H I O K A Z E    /    湾岸夜赛",14,Color("#74f0e2")))
	stack.add_child(_label("BAYSIDE RUN",46,Color("#f2f7ff")))
	stack.add_child(_label("潮风湾岸   /   港湾夜赛",19,Color("#c1d5e4")))
	var drivers := HBoxContainer.new()
	stack.add_child(drivers)
	profile_button = _garage_button(drivers, _open_accounts)
	ghost_button = _garage_button(drivers, _toggle_ghost)
	profile_button.tooltip_text = "P   管理本机车手账号"
	ghost_button.tooltip_text = "G   开关本机当前赛道的最快影子"
	for i in Car.GARAGE.size():
		var b := Button.new()
		b.text = "0%d      %s" % [i+1,Car.GARAGE[i]["name"]]
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(278,34)
		b.add_theme_font_size_override("font_size",18)
		b.toggle_mode = true
		_button(b,false)
		b.pressed.connect(_select.bind(i))
		buttons.append(b)
		stack.add_child(b)
	status = _label("",16,Color("#d4e4cb"))
	stack.add_child(status)
	var choices := HBoxContainer.new()
	stack.add_child(choices)
	for key in ["paint","rim","tune"]:
		setup_buttons[key] = _garage_button(choices,_change_setup.bind(key))
	var duel_settings := HBoxContainer.new()
	stack.add_child(duel_settings)
	rival_button = _garage_button(duel_settings,_cycle_rival)
	level_button = _garage_button(duel_settings,_cycle_level)
	rival_button.tooltip_text = "O   切换追逐赛对手车型"
	level_button.tooltip_text = "L   切换对手难度"
	var races := HBoxContainer.new()
	stack.add_child(races)
	chase_button = _garage_button(races,_start_chase,true)
	chase_button.text = "港湾追逐赛   F"
	chase_button.custom_minimum_size.y = 45
	harbor_button = _garage_button(races,_start_chase.bind(true))
	harbor_button.text = "港区匝道短赛   H"
	for button in [chase_button,harbor_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go := Button.new()
	go.text = "自由试跑   ↵"
	_button(go,false)
	go.custom_minimum_size = Vector2(270,39)
	go.add_theme_font_size_override("font_size",22)
	go.pressed.connect(_start)
	stack.add_child(go)
	stack.add_child(_label("手柄方向键选项  ·  A 确认     /     V 看车",14,Color("#9cb6ca")))
	race_info = _label("",22,Color("#ffd099"))
	root.add_child(race_info)
	race_info.position = Vector2(33,102)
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
	var finish_box := VBoxContainer.new()
	result.add_child(finish_box)
	finish_box.add_child(result_labels)
	retry = _garage_button(finish_box,_replay_run,true)
	retry.text = "再来一局    ↵ / R"
	retry.custom_minimum_size.y = 42
	garage_panel = GaragePanel.new()
	garage_panel.profiles = profiles
	root.add_child(garage_panel)
	garage_panel.dismissed.connect(_close_garage_panel)

func _garage_button(parent: Control, action: Callable, primary := false) -> Button:
	var b := Button.new()
	_button(b,primary)
	b.custom_minimum_size.y = 32
	b.pressed.connect(action)
	parent.add_child(b)
	return b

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
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(7)
	focus.set_border_width_all(2)
	focus.border_color = Color("#fff0b7")
	b.add_theme_stylebox_override("focus",focus)
	if primary:
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(state,Color("#102731"))

func _select(i: int) -> void:
	picked=i
	if profiles.current().car != i:
		profiles.current().car = i
		profiles.save()
	_equip(i)
	var setup := profiles.setup(i)
	profile_button.text = "车手 · " + profiles.current().name
	_refresh_race_options()
	setup_buttons.paint.text = "漆 · " + Profiles.PAINT[setup.paint]
	setup_buttons.rim.text = "轮圈 · " + Profiles.RIMS[setup.rim]
	setup_buttons.tune.text = "调校 · " + Profiles.TUNES[setup.tune]
	for j in buttons.size():
		buttons[j].set_pressed_no_signal(j==i)
	status.text = "%s\n%s   /   %d KM/H" % [
		car.spec["designation"], car.spec["hint"], roundi(car.spec["top"] * 3.6)
	]
	var record := profiles.best(profiles.driver,profiles.record_key("free",i))
	if not record.is_empty():
		status.text += "   最佳 %.2fs" % record.time
	if not profiles.saved_ok:
		status.text += "   存档失败"
	route_s=51.0
	lateral=0.0
	speed_value=0.0
	car.reset_at(track.point(route_s,0,0.024),Vector3.FORWARD)
	car.yaw=track.heading_at(route_s)+PI
	car.rotation.y=car.yaw
	traffic.reset(START)
	_update_camera(1.0,true)
	_update_hud()

func _equip(i: int) -> void:
	car.pick(i)
	car.apply_setup(profiles.setup(i))
	car_light.position.z = -0.5 * car.spec.size.z
	sound.voice = i

func _open_accounts() -> void:
	menu.hide()
	garage_panel.show_accounts()

func _refresh_race_options() -> void:
	var account := profiles.current()
	ghost_button.text = "追逐影子 · " + ("开" if account.ghosts else "关")
	rival_button.text = "对手 · %s  ›" % Car.GARAGE[account.rival].name
	level_button.text = "难度 · %s  ›" % Rival.DIFFICULTIES[account.level]

func _set_race_option(key: String, value: Variant) -> void:
	var account := profiles.current()
	var previous = account[key]
	account[key] = value
	if not profiles.save():
		account[key] = previous
		status.text = "设置保存失败，请重试。"
	_refresh_race_options()

func _toggle_ghost() -> void:
	_set_race_option("ghosts",not profiles.current().ghosts)

func _cycle_rival() -> void:
	_set_race_option("rival",(int(profiles.current().rival)+1)%Car.GARAGE.size())

func _cycle_level() -> void:
	_set_race_option("level",(int(profiles.current().level)+1)%Rival.DIFFICULTIES.size())

func _close_garage_panel() -> void:
	_select(profiles.current().car)
	profile_button.grab_focus()

func _change_setup(key: String) -> void:
	profiles.cycle(picked,key)
	_select(picked)

func _start_chase(harbor := false) -> void:
	if driving:
		return
	chase = true
	free_track.hide()
	if harbor:
		if harbor_track == null:
			harbor_track = Harbor.new()
			add_child(harbor_track)
		track = harbor_track
	else:
		if duel_track == null:
			duel_track = Track.new()
			duel_track.course_id = "duel"
			duel_track.course_scale = 2.1
			add_child(duel_track)
		track = duel_track
	if rival == null:
		rival = Rival.new()
		add_child(rival)
	track.show()
	traffic.track = track
	_start()

func _back_to_garage() -> void:
	var from_harbor := track == harbor_track
	driving = false
	finished = false
	if chase:
		rival.hide()
		track.hide()
		track = free_track
		track.show()
		traffic.track = track
	chase = false
	replay.hide()
	sound.whoosh = 0
	_select(picked)
	if from_harbor:
		harbor_button.grab_focus()
	else:
		chase_button.grab_focus()

func _replay_run() -> void:
	_restart(START)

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
	heading_offset=0.0
	tire_load=0.0
	sound.scrub=0.0
	steer_echo=0.0
	lean=0.0
	elapsed=0.0
	passed=0
	near=0
	hits=0
	wall_touch=false
	flash="保持油门 · 找空位变道"
	flash_left=4.0
	traffic.reset(s,chase)
	if chase:
		rival.start(track,s,profiles.current().rival,profiles.current().level,car.spec)
		flash = "%s · 驾驶%s，追上%s" % [Rival.DIFFICULTIES[rival.level],car.spec.name,rival.spec.name]
	won = false
	personal_best = false
	unlocked_paint = false
	transmission.reset(speed_value,car.spec.top)
	sound.whoosh = 0
	sound.throttle = 0
	run_key = profiles.record_key(track.course_id,picked)
	var target := profiles.opponent(track.course_id)
	ghost_owner = target.get("owner",-1)
	var record := profiles.best(ghost_owner,target.get("key",""))
	var owner_name: String = profiles.accounts[ghost_owner].name if ghost_owner>=0 else ""
	replay.start(target.get("car",picked),s,record,owner_name)
	map.tunnel = Vector2(track.tunnel_start-START, track.tunnel_end-START)/(track.finish_line-START)
	_place(0.0)
	_update_camera(1.0,true)
	_update_hud()

func _input(event:InputEvent)->void:
	if is_instance_valid(garage_panel) and garage_panel.visible:
		garage_panel.handle_input(event)
		return
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		using_pad = true
	if event is InputEventJoypadButton and not driving:
		var focus := get_viewport().gui_get_focus_owner() as Button
		if focus == null:
			focus = chase_button
		if event.pressed:
			var sides := {JOY_BUTTON_DPAD_UP:SIDE_TOP, JOY_BUTTON_DPAD_DOWN:SIDE_BOTTOM,
				JOY_BUTTON_DPAD_LEFT:SIDE_LEFT, JOY_BUTTON_DPAD_RIGHT:SIDE_RIGHT}
			if event.button_index in sides:
				var next := focus.find_valid_focus_neighbor(sides[event.button_index])
				if next != null:
					next.grab_focus()
			elif event.button_index == JOY_BUTTON_A:
				focus.pressed.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and driving:
		match event.button_index:
			JOY_BUTTON_B:
				_back_to_garage()
			JOY_BUTTON_START:
				_replay_run()
			JOY_BUTTON_A:
				if finished:
					_replay_run()
			JOY_BUTTON_Y:
				hood = not hood
				_update_camera(1.0,true)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	using_pad = false
	var code:=int(event.keycode)
	var physical:=int(event.physical_keycode)
	if physical==KEY_M or code==KEY_M:
		music_on=not music_on
		music.volume_db=(-4.0 if driving else -12.0) if music_on else -80.0
		_update_hud()
	elif not driving and (physical==KEY_V or code==KEY_V):
		garage_rear=not garage_rear
		_update_camera(1.0,true)
	elif not driving and (physical==KEY_P or code==KEY_P):
		_open_accounts()
	elif not driving and (physical==KEY_G or code==KEY_G):
		_toggle_ghost()
	elif not driving and (physical==KEY_O or code==KEY_O):
		_cycle_rival()
	elif not driving and (physical==KEY_L or code==KEY_L):
		_cycle_level()
	elif not driving and (physical==KEY_H or code==KEY_H):
		_start_chase(true)
	elif not driving and (physical==KEY_F or code==KEY_F):
		_start_chase()
	elif driving and code==KEY_ESCAPE:
		_back_to_garage()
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
	var gas_amount := float(gas)
	var brake_amount := float(brake)
	if steer == 0.0:
		steer = Input.get_axis("pad_left","pad_right")
	gas_amount = maxf(gas_amount,Input.get_action_strength("pad_gas"))
	brake_amount = maxf(brake_amount,Input.get_action_strength("pad_brake"))
	_run_step(dt,gas_amount,brake_amount,steer)

func _run_step(dt:float,gas:float,brake:float,steer:float)->void:
	if finished:
		return
	var old:=route_s
	var limit:=float(car.spec["top"])
	var aero:=lerpf(1.0,0.56,clampf(speed_value/limit,0.0,1.0))
	var torque := transmission.torque(dt,speed_value,limit)
	sound.throttle = gas
	if brake > 0.04:
		speed_value=move_toward(speed_value,0.0,dt*29.0*brake)
	elif gas > 0.04:
		speed_value=move_toward(speed_value,limit,float(car.spec["accel"])*aero*dt*gas*torque)
	else:
		speed_value=move_toward(speed_value,0.0,dt*4.4)
	var curvature := track.curvature_at(old)
	_cornering(dt,gas,brake,steer,curvature)
	var raw_lateral:=lateral+lateral_v*dt
	if absf(raw_lateral)>5.29:
		if not wall_touch:
			hits+=1
			speed_value*=0.86
			_event("擦到护栏",0.9)
		wall_touch=true
		lateral_v=0.0
		if heading_offset*raw_lateral>0.0:
			heading_offset=0.0
	else:
		wall_touch=false
	lateral=clampf(raw_lateral,-5.29,5.29)
	traffic.tick(dt,minf(old,rival.s) if chase else old)
	if chase:
		rival.step(dt,track,traffic,old,lateral,speed_value)
		if rival.finish_time < 0 and rival.s >= track.finish_line:
			rival.finish_time = elapsed + dt*(track.finish_line-rival.previous_s)/maxf(0.001,rival.s-rival.previous_s)
	# Outside lines travel farther for the same advance along the centreline.
	var proposed_distance := speed_value*cos(heading_offset)*dt/(1.0+curvature*lateral)
	var proposal:=minf(track.finish_line,old+proposed_distance)
	var contact:=traffic.check(proposal,old,lateral,speed_value)
	route_s=contact["s"]
	lateral=contact["x"]
	speed_value=contact["speed"]
	if chase:
		var behind := old < rival.previous_s
		var overlap := absf(lateral-rival.x)<1.74 and absf(route_s-rival.s)<rival.body_gap
		if overlap and behind:
			route_s = maxf(old,rival.s-rival.body_gap)
			speed_value = minf(speed_value,rival.pace)
		if overlap and not rival.touching:
			hits += 1
			_event("与%s擦碰" % rival.spec.name,0.8)
		rival.touching = overlap
	passed+=int(contact["pass"])
	near+=int(contact["near"])
	hits+=int(contact["hits"])
	if int(contact["hits"])>0:
		_event("碰到车流 · 已减速",1.3)
	elif int(contact["near"])>0:
		sound.whoosh = 1.0
		sound.pass_side = contact.pass_side
		_event("贴身超车   +1",1.15)
	flash_left=maxf(0.0,flash_left-dt)
	lean=lerpf(lean,steer_echo*clampf(speed_value/55.0,0,1)*0.055,1.0-exp(-dt*10.0))
	finished = route_s >= track.finish_line-0.001
	elapsed += dt*clampf((route_s-old)/maxf(0.0001,proposed_distance),0,1) if finished else dt
	_place(dt,brake>0.04)
	replay.tick(elapsed,route_s,lateral,track,dt,finished)
	if finished:
		won = chase and (rival.finish_time < 0 or elapsed <= rival.finish_time)
		unlocked_paint = won and not profiles.current().medal
		if unlocked_paint:
			profiles.current().medal = true
		personal_best = profiles.finish(run_key,elapsed,replay.trail)
		if unlocked_paint and not personal_best:
			profiles.save()
	# Carry the camera forward with the car, then damp the lane change.
	# Damping all axes from the previous world position creates a 10 m lag at 300 km/h.
	if not hood:
		camera.position += (track.point(route_s)-track.point(old))*0.93
	_update_camera(dt)
	_update_hud()

func _event(t:String,d:float)->void:
	flash=t
	flash_left=d

func _cornering(dt: float, gas: float, brake: float, steer: float, curvature: float) -> void:
	var grip: float = car.spec.grip
	var assist := 1.0 if chase else 0.32
	var slip := maxf(0.0,tire_load-0.86)
	steer_echo = lerpf(steer_echo,steer,1.0-exp(-dt*11.5))
	var lane_rate := lerpf(2.4,8.35,clampf(speed_value/73.0,0,1))*(0.92+(float(car.spec.turn)-1.0)*0.36)
	var steer_angle := atan2(steer_echo*lane_rate,maxf(speed_value,12.0))*smoothstep(0.0,8.0,speed_value)
	var response := (8.0+grip*0.45)/(1.0+slip)
	# Road-following assistance leaves part of the bend for the driver to steer.
	var road_yaw := curvature*speed_value*assist*(0.68+slip)*lerpf(0.50,1.0,gas)
	heading_offset = lerpf(heading_offset,steer_angle+road_yaw/response,1.0-exp(-dt*response))
	var previous_side_speed := lateral_v
	lateral_v = move_toward(lateral_v,sin(heading_offset)*speed_value,dt*(22.0+grip*1.8))
	# Steering into the bend adds tire load. Unwinding opens the exit radius.
	var steer_accel := (lateral_v-previous_side_speed)/dt
	var demand := absf(curvature*speed_value*speed_value-0.28*steer_accel)
	var outside := signf(curvature)*(lateral+lateral_v*0.24)
	var edge_load := smoothstep(0.5,5.3,outside)*smoothstep(0.0014,0.0024,absf(curvature))
	var capacity := (13.0+grip)*lerpf(1.32,1.0,gas)*(1.0+0.15*brake)
	var load_target := assist*demand*(1.0+1.65*edge_load)/capacity
	var recovery := lerpf(5.0,1.9,gas) if tire_load>1.0 and load_target<tire_load else 4.0
	tire_load = lerpf(tire_load,load_target,1.0-exp(-dt*recovery))
	slip = maxf(0.0,tire_load-0.86)
	speed_value = maxf(0.0,speed_value-slip*dt*32.0)
	sound.scrub = clampf(slip,0.0,1.0)

func _place(dt:float,brake:bool=false)->void:
	var angle:=track.heading_at(route_s)-heading_offset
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
	menu.visible=not driving and not garage_panel.visible
	title_grad.visible=not driving
	result.visible=driving and finished
	meta.visible=driving
	dial.visible=driving
	sound.on=driving and not finished
	var kmh:=speed_value*3.6
	var gear := transmission.gear
	sound.rpm = transmission.rpm
	sound.tunnel = driving and route_s >= track.tunnel_start and route_s < track.tunnel_end
	dial.amount=sound.rpm*0.81+0.12
	dial.queue_redraw()
	meta.text="G%d   /   KM/H" % gear
	music.volume_db=(-4.0 if driving and not finished else -12.0) if music_on else -80.0
	music_label.text="♫ REDLINE TIDE    /    M" if music_on else "音乐已静音    /    M"
	dash.visible=driving
	foot.visible=driving and not finished
	speed.visible=driving
	map.visible=driving
	race_info.visible = driving and not finished and (chase or ghost_owner>=0)
	if driving:
		foot.text = "RT 油门   LT 刹车   左摇杆 转向   Y 镜头   Start 重跑   B 车库" if using_pad else "WASD / 方向键  驾驶     C  镜头     M  音乐     R  重跑     ESC  车库"
		var section := track.section_name(route_s)
		dash.text="%s   /   %.2f km
%.2f s    贴身 %d    碰撞 %d
%s" % [section,maxf(0.0,track.finish_line-route_s)/1000.0,elapsed,near,hits,flash if flash_left>0 else ""]
		speed.text="%03d" % roundi(kmh)
		map.progress=clampf((route_s-START)/(track.finish_line-START),0.0,1.0)
		map.rival_progress = clampf((rival.s-START)/(track.finish_line-START),0,1) if chase else -1.0
		map.queue_redraw()
		var info := ""
		if chase:
			var gap := rival.s-route_s
			var cue := track.race_cue(route_s)
			info = "%s%s   %d m     %s" % ["落后" if gap>0 else "领先",rival.spec.name, roundi(absf(gap)),cue]
			if rival.finish_time >= 0:
				info = "%s已冲线     %s" % [rival.spec.name,cue]
		if ghost_owner >= 0:
			info += ("\n" if chase else "") + "赛道最快 · %s   %.2f s" % [profiles.accounts[ghost_owner].name, replay.opponent[-1].x]
		race_info.position.y = dash.position.y + dash.get_minimum_size().y + 8.0
		race_info.text = info
		if finished:
			var title := (("你赢了%s！" if won else "%s先到 · 再挑战") % rival.spec.name) if chase else "自由试跑完成"
			var best := profiles.best(profiles.driver,run_key)
			var detail := "干净超车 %d   贴身 %d   碰撞 %d" % [passed,near,hits]
			if chase:
				var margin := ("领先 %d 米" % roundi(track.finish_line-rival.s)) if won else ("落后 %.2f 秒" % maxf(0,elapsed-rival.finish_time))
				detail = margin + "    " + detail
			if ghost_owner >= 0:
				var difference := elapsed - replay.opponent[-1].x
				detail += "\n比%s的影子%s %.2f 秒" % [profiles.accounts[ghost_owner].name,"快" if difference<=0 else "慢",absf(difference)]
			if unlocked_paint:
				detail += "\n首胜奖励 · 午夜紫车漆"
			var record_text := "刷新个人纪录" if personal_best else "个人最佳 %.2f 秒" % best.time
			if not profiles.saved_ok:
				record_text = "本局纪录 · 存档失败"
			retry.text = "再来一局    A / Start" if using_pad else "再来一局    ↵ / R"
			result_labels.text = "%s\n%.2f 秒    %s\n%s" % [title,elapsed,record_text,detail]
