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
const StartingLights = preload("res://starting_lights.gd")
const START := Harbor.LAP_LINE
const FINISH := 2284.0
var track: Track
var car: Car
var chase_camera := preload("res://chase_camera.gd").new()
var camera: Camera3D
var menu: PanelContainer
var dash: Label
var speed: Label
var foot: Label
var meta: Label
var dial: Control
var sound: AudioStreamPlayer
var hood := false
var cockpit := false
var garage_rear := false
var garage_orbit := 0.0
var orbit_drag := false
var garage_bay := preload("res://garage_bay.gd").new()
const OPEN_EXPOSURE := 1.10
var garage_hdr := false
var skylight: DirectionalLight3D
var environment: Environment
var open_sky: Sky
var port_sky: Sky
var primed_port_modes := {}
const PortLaunch = preload("res://port_launch.gd")
var launch: PortLaunch
var garage_light: SpotLight3D
var car_light: SpotLight3D
var dipped := preload("res://s30_headlamps.gd").new()
var fill_light: OmniLight3D
var title_grad: ColorRect
var map: Control
var buttons: Array[Button] = []
var status: Label
var picked := 0
var driving := false
var traffic:Traffic
const SONGS := ["redline-tide","darkness-road","race-of-the-wasp","pure-raceway"]
const CLIMAX_TEMPOS := {"darkness-road":165.0/180.0,"pure-raceway":160.0/175.0}
# Match the integrated loudness of the original radio track.
const MUSIC_TRIM_DB := {"darkness-road":-1.0,"darkness-road-climax":-2.2,"pure-raceway":-0.8,"pure-raceway-climax":-0.8,"race-of-the-wasp":3.1}
var final_lap_mix := false
var music_trim := 0.0
var song_index := 0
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
var harbor_track: Track
var harbor_button: Button
var rivals: Array[Rival] = []
var starting_lights: StartingLights
var countdown: Label
var circuit_base := 0.0
var race_laps := 2
var race_station: float:
	get: return circuit_base+route_s
var chase := false
var won := false
var personal_best := false
var run_key := ""
var ghost_owner := -1
var using_pad := false
var unlocked_paint := false
var profile_button: Button
var ghost_button: Button
var laps_button: Button
var level_button: Button
var fullscreen_button: Button
var display_settings_path := "user://display.cfg"
var previous_window_mode := Window.MODE_WINDOWED
var time_button: Button
var setup_buttons: Dictionary = {}
var standings := preload("res://race_standings.gd").new()
var race_info: Label
var corner_film := preload("res://corner_replay.gd").new()
var watch_corner: Button
var end_film: Button
var retry: Button
var passed:=0
var near:=0
var hits:=0
var speed_value:=0.0
var route_s:=START
var free_lap := 1
var free_distance := 0.0
var sector_clock := 0.0
var timing_sector := false
var lateral:=0.0
var lateral_v:=0.0
var heading_offset := 0.0 # Rightward angle relative to the road tangent, in radians.
var tire_load := 0.0
var brakes := preload("res://service_brakes.gd").new()
var brake_pressure := 0.0
var vehicle_wake := preload("res://vehicle_wake.gd").new()
var axle_slip := preload("res://axle_slip.gd").new()
var joint_feedback := Vector2.ZERO
var active_pad := -1
var lateral_acceleration := 0.0
var lean:=0.0
var steer_echo:=0.0
var rail := preload("res://rail_contact.gd").new()
var rail_marks := preload("res://rail_marks.gd").new()
var rail_sound := preload("res://rail_sound.gd").new()
var body_sound := preload("res://vehicle_contact_sound.gd").new()
var flash:=""
var flash_left:=0.0

func _ready() -> void:
	# Godot initializes this from the system language (or --language).
	var language := TranslationServer.get_locale().get_slice("_",0)
	TranslationServer.set_locale("zh" if language=="zh" else "en")
	get_window().title = tr("Shiokaze Bayside")
	if OS.has_feature("macos") and Engine.get_architecture_name()=="arm64" and get_viewport().msaa_3d==Viewport.MSAA_2X:
		get_viewport().msaa_3d = Viewport.MSAA_4X
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_paint := ShaderMaterial.new()
	sky_paint.shader = preload("res://shaders/garage_sky.gdshader")
	sky_paint.set_shader_parameter("hangar",garage_bay.RADIANCE)
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.sky_material = sky_paint
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("#99b9e8")
	env.ambient_light_energy = 0.49
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = OPEN_EXPOSURE
	env.fog_enabled = false
	env.fog_light_color = Color("#45576f")
	env.fog_light_energy = 0.64
	env.fog_density = 0.00188
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.52
	env.glow_bloom = 0.045
	env.glow_hdr_threshold = 1.16
	open_sky = sky
	port_sky = Sky.new()
	var port_dusk := ShaderMaterial.new()
	port_dusk.shader = preload("res://shaders/port_sky.gdshader")
	Harbor.bind_bay(port_dusk)
	port_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	port_sky.sky_material = port_dusk
	RenderingServer.frame_pre_draw.connect(_port_observer)
	environment = env
	world.environment = env
	add_child(world)
	skylight = DirectionalLight3D.new()
	skylight.rotation_degrees = Vector3(-28, -112, 0)
	skylight.light_energy = 0.65
	skylight.light_color = Color("#a1c8ff")
	skylight.shadow_enabled = true
	add_child(skylight)
	track = Track.new()
	track.build_scenery = false
	add_child(track)
	track.hide()
	add_child(garage_bay)
	garage_bay.position = track.point(51.0)
	traffic=Traffic.new()
	traffic.track=track
	add_child(traffic)
	traffic.hide()
	car = Car.new()
	add_child(car)
	car.add_child(rail_sound)
	car.add_child(body_sound)
	add_child(rail_marks)
	camera = Camera3D.new()
	camera.fov = 63
	camera.far = 680.0
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(camera)
	camera.current = true
	sound=preload("res://engine.gd").new()
	sound.ear = camera
	sound.vehicle = car
	add_child(sound)
	music=AudioStreamPlayer.new()
	music.finished.connect(_next_song)
	music.volume_db=-12.0
	add_child(music)
	_play_song()
	garage_light=SpotLight3D.new()
	garage_light.light_energy=0.36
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
	add_child(dipped)
	fill_light=OmniLight3D.new()
	fill_light.light_color=Color("#fff0e2")
	fill_light.light_energy=0.66
	fill_light.light_specular=0.16
	fill_light.omni_range=7.1
	car.add_child(fill_light)
	fill_light.position=Vector3(-1.9,3.8,1.9)
	free_track = track
	add_child(replay)
	profiles.read_save()
	_make_ui()
	_restore_display()
	_select(profiles.current().car)
	harbor_button.grab_focus()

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
	stack.add_child(_label(tr("SHIOKAZE  /  BAYSIDE"),14,Color("#a8d7ce")))
	var heading := HBoxContainer.new()
	stack.add_child(heading)
	var garage_title := _label(tr("Harbor Garage"),39,Color("#f2f7ff"))
	garage_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(garage_title)
	fullscreen_button = _garage_button(heading,_toggle_fullscreen)
	fullscreen_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var drivers := HBoxContainer.new()
	stack.add_child(drivers)
	profile_button = _garage_button(drivers, _open_accounts)
	ghost_button = _garage_button(drivers, _toggle_ghost)
	profile_button.tooltip_text = tr("P   Manage local driver profiles")
	ghost_button.tooltip_text = tr("G   Toggle the fastest local ghost for this course")
	var roster := GridContainer.new()
	roster.columns = 2
	stack.add_child(roster)
	for i in Car.GARAGE.size():
		var b := Button.new()
		b.text = "%d   %s" % [i+1,tr(Car.GARAGE[i]["name"])]
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(145,34)
		b.add_theme_font_size_override("font_size",18)
		b.toggle_mode = true
		_button(b,false)
		b.pressed.connect(_select.bind(i))
		buttons.append(b)
		roster.add_child(b)
	status = _label("",16,Color("#d4e4cb"))
	stack.add_child(status)
	var choices := HBoxContainer.new()
	stack.add_child(choices)
	for key in ["paint","rim","tune"]:
		setup_buttons[key] = _garage_button(choices,_change_setup.bind(key))
	var duel_settings := HBoxContainer.new()
	stack.add_child(duel_settings)
	laps_button = _garage_button(duel_settings,_cycle_laps)
	level_button = _garage_button(duel_settings,_cycle_level)
	time_button = _garage_button(duel_settings,_cycle_port_weather)
	time_button.tooltip_text = tr("Change the harbor weather and time of day")
	laps_button.tooltip_text = tr("O   Change the number of laps")
	level_button.tooltip_text = tr("L   Change rival difficulty")
	var races := HBoxContainer.new()
	stack.add_child(races)
	harbor_button = _garage_button(races,_start_harbor,true)
	harbor_button.text = tr("Harbor Chase   H")
	harbor_button.custom_minimum_size.y = 45
	harbor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go := Button.new()
	go.text = tr("Free Drive   ↵")
	_button(go,false)
	go.custom_minimum_size = Vector2(270,39)
	go.add_theme_font_size_override("font_size",22)
	go.pressed.connect(_start)
	stack.add_child(go)
	stack.add_child(_label(tr("Drag or use the right stick to orbit   ·   V to flip the view"),14,Color("#9cb6ca")))
	root.add_child(standings)
	race_info = _label("",22,Color("#ffd099"))
	root.add_child(race_info)
	race_info.position = Vector2(33,102)
	countdown = _label("",68,Color.WHITE)
	root.add_child(countdown)
	countdown.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	countdown.offset_left = -150
	countdown.offset_right = 150
	countdown.offset_top = 9
	countdown.offset_bottom = 106
	countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	foot = _label(tr("WASD / arrows Drive   Shift Handbrake   C Camera   R Restart   Esc Garage"),14,Color("#dce8df"))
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
	result.grow_horizontal = Control.GROW_DIRECTION_BOTH
	result.grow_vertical = Control.GROW_DIRECTION_BOTH
	result.offset_left=-240
	result.offset_right=240
	result.offset_top=-112
	result.offset_bottom=112
	var paper:=StyleBoxFlat.new()
	paper.bg_color=Color(0.028,0.07,0.11,0.95)
	paper.border_color=Color("#74efe4")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(14)
	paper.content_margin_left=20
	paper.content_margin_right=20
	paper.content_margin_top=20
	paper.content_margin_bottom=20
	result.add_theme_stylebox_override("panel",paper)
	result_labels=_label("",22,Color("#dcefe9"))
	result_labels.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var finish_box := VBoxContainer.new()
	result.add_child(finish_box)
	finish_box.add_child(result_labels)
	retry = _garage_button(finish_box,_replay_run,true)
	retry.text = tr("Race Again    ↵ / R")
	retry.custom_minimum_size.y = 42
	watch_corner = _garage_button(finish_box,_toggle_corner)
	watch_corner.text = tr("Replay My Corner    X")
	end_film = _garage_button(root,_toggle_corner)
	end_film.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	end_film.position = Vector2(26,root.size.y-59)
	end_film.text = tr("Back to Results    X")
	end_film.hide()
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
	garage_bay.show_finish(car.coachwork)
	var setup := profiles.setup(i)
	profile_button.text = tr("Driver · %s") % profiles.driver_name(profiles.driver)
	_refresh_race_options()
	setup_buttons.paint.text = tr("Paint · %s") % tr(Profiles.PAINT[setup.paint])
	setup_buttons.rim.text = tr("Rims · %s") % tr(Profiles.RIMS[setup.rim])
	setup_buttons.tune.text = tr("Tune · %s") % tr(Profiles.TUNES[setup.tune])
	for j in buttons.size():
		buttons[j].set_pressed_no_signal(j==i)
	_refresh_car_status()
	route_s=51.0
	lateral=0.0
	speed_value=0.0
	car.reset_at(track.point(route_s),Vector3.FORWARD)
	car.yaw=track.heading_at(route_s)+PI
	car.rotation.y=car.yaw
	traffic.reset(START)
	car.reset_physics_interpolation()
	_update_camera(1.0,true)
	_update_hud()

func _equip(i: int) -> void:
	car.pick(i)
	car.apply_setup(profiles.setup(i))
	rail.fit(car)
	car.fit_tail()
	sound.engine_mount = car.coachwork
	car_light.position.z = -0.5 * car.spec.size.z
	sound.voice = car.spec.voice
	sound.mixer.mutex.lock()
	sound.mixer.patches.fit(car.uprights,car.spec.radius)
	if sound.playback!=null:
		sound.mixer.deck.fit(car.spec.radius,car.front_station-car.rear_station)
	if car.club_rim:
		sound.mixer.fit_cabin(car.club_rim.position+Vector3(0,0.252,0.359),car.CLUB_ENGINES[i-1],0.43*car.spec.size.x)
	elif car.driver:
		var ear: Vector3 = car.driver.position+car.driver.NECK_REST+car.driver.EYES
		sound.mixer.fit_cabin(ear,preload("res://s30_outlet.gd").MOTOR,0.43*car.spec.size.x)
	sound.mixer.mutex.unlock()

func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func _refresh_fullscreen_button() -> void:
	fullscreen_button.text = tr("Exit Full Screen   F11") if _is_fullscreen() else tr("Full Screen   F11")

func _restore_display() -> void:
	var window := get_window()
	if DisplayServer.get_name()!="headless":
		var settings := ConfigFile.new()
		if settings.load(display_settings_path)==OK and settings.get_value("display","fullscreen",false) and not _is_fullscreen():
			previous_window_mode = window.mode
			window.mode = Window.MODE_FULLSCREEN
	window.size_changed.connect(_refresh_fullscreen_button)
	_refresh_fullscreen_button()

func _toggle_fullscreen() -> void:
	var window := get_window()
	var enable := not _is_fullscreen()
	if enable:
		previous_window_mode = window.mode
		window.mode = Window.MODE_FULLSCREEN
	else:
		window.mode = previous_window_mode
	_refresh_fullscreen_button()
	var settings := ConfigFile.new()
	settings.set_value("display","fullscreen",enable)
	if settings.save(display_settings_path)!=OK:
		var message := tr("Could not save display settings. Please try again.")
		if driving: _event(message,2.0)
		else: status.text = message

func _open_accounts() -> void:
	orbit_drag = false
	menu.hide()
	garage_panel.show_accounts()

func _refresh_car_status() -> void:
	status.text = "%s\n%s   /   %d KM/H" % [
		car.spec["designation"], tr(car.spec["hint"]), roundi(car.spec["top"] * 3.6)
	]
	var record := profiles.best(profiles.driver,profiles.record_key(_chase_course(),picked))
	if not record.is_empty():
		status.text += "   " + tr("Best %.2f s") % record.time
	if not profiles.saved_ok:
		status.text += "   " + tr("Save failed")

func _chase_course() -> String:
	return "harbor_grid_%dlap"%profiles.current().laps

func _refresh_race_options() -> void:
	var account := profiles.current()
	ghost_button.text = tr("Chase Ghost · %s") % (tr("On") if account.ghosts else tr("Off"))
	laps_button.text = tr("Laps · %d  ›") % account.laps
	level_button.text = tr("Level · %s  ›") % tr(Rival.DIFFICULTIES[account.level])
	time_button.text = tr("Weather · %s  ›")%tr(Profiles.WEATHER_NAMES[account.port_weather])

func _set_race_option(key: String, value: Variant) -> void:
	var account := profiles.current()
	var previous = account[key]
	account[key] = value
	if not profiles.save():
		account[key] = previous
		status.text = tr("Could not save settings. Please try again.")
	elif key=="laps":
		_refresh_car_status()
	_refresh_race_options()

func _toggle_ghost() -> void:
	_set_race_option("ghosts",not profiles.current().ghosts)

func _cycle_laps() -> void:
	_set_race_option("laps",int(profiles.current().laps)%3+1)

func _cycle_level() -> void:
	_set_race_option("level",(int(profiles.current().level)+1)%Rival.DIFFICULTIES.size())

func _cycle_port_weather() -> void:
	_set_race_option("port_weather",(int(profiles.current().port_weather)+1)%Profiles.WEATHER_NAMES.size())

func _close_garage_panel() -> void:
	_select(profiles.current().car)
	profile_button.grab_focus()

func _change_setup(key: String) -> void:
	profiles.cycle(picked,key)
	_select(picked)

func _start_harbor(with_rivals := true) -> void:
	if driving or launch:
		return
	# Cover the first visit before constructing the scene. Tools embedding
	# the game own their frame clock and do not display a loading screen.
	if get_tree().current_scene==self and DisplayServer.get_name()!="headless":
		var mode := Vector3i(picked,int(with_rivals),int(profiles.current().port_weather))
		if not primed_port_modes.has(mode):
			launch = PortLaunch.new()
			launch.weather_mode = mode.z
			launch.entrants = tr("%s  ·  5 cars  ·  Laps %d") % [tr(car.spec.name),profiles.current().laps] if with_rivals else tr("%s  ·  Free Drive")%tr(car.spec.name)
			menu.get_parent().add_child(launch)
			await launch.show_stage(tr("Preparing course"),0.0)
	chase = with_rivals
	orbit_drag = false
	garage_bay.hide()
	traffic.show()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.fog_enabled = true
	free_track.hide()
	if harbor_track == null:
		harbor_track = Harbor.new()
		add_child(harbor_track)
	track = harbor_track
	camera.far = harbor_track.BAY_VIEW_DISTANCE
	sound.field = harbor_track.sound_field
	track.free_drive = not with_rivals
	skylight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	skylight.directional_shadow_pancake_size = harbor_track.pylons.SHADOW_REACH
	skylight.directional_shadow_split_1 = 0.15
	skylight.directional_shadow_blend_splits = true
	harbor_track.set_weather(profiles.current().port_weather,port_sky.sky_material)
	environment.sky = port_sky
	garage_hdr = get_viewport().use_hdr_2d
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		# Meter the filmic port camera at 18% gray. Three stops above a
		# unit-white surface remain available for bulbs and specular peaks.
		get_viewport().use_hdr_2d = true
		environment.tonemap_white = 8.0
		environment.tonemap_exposure = 0.908
	if car.sprung_z:
		car.apply_port_coat(harbor_track.coat_material(),
			harbor_track.coat_material(preload("res://shaders/s30_trim.gdshader")),
			harbor_track.coat_material(preload("res://shaders/s30_visor.gdshader")),
			harbor_track.coat_material(preload("res://shaders/s30_rearview.gdshader")),
			harbor_track.coat_material(preload("res://shaders/s30_inner_glass.gdshader")),
			harbor_track.coat_material(preload("res://shaders/s30_lamp_bowl.gdshader")))
	else:
		car.fit_port_coupe(harbor_track,picked==2)
	track.show()
	traffic.track = track
	traffic.racers.assign([car])
	_begin_run()
	await _prime_port_lighting()
	if launch:
		await launch.reveal()
		launch.queue_free()
		launch = null
		for other in rivals:
			other.exhaust.play()
		if chase: starting_lights.play_cue()
		_update_hud()

# Reproject distant scenery at the displayed eye on every presentation.
# Only the filtered ambient cube can lag: refresh it as the weather or
# the angular extent of the skyline changes. The four paint probes and
# the wet-road view keep their own continuously evaluated reflections.
var wet_view_rows := 0
var light_anchor := Vector3.ZERO
var anchor_rain := -1.0
func _port_observer() -> void:
	if not harbor_track or not camera.is_inside_tree():
		return
	if environment.sky!=port_sky:
		if harbor_track.weather.cabin_air or harbor_track.weather.spray_grid:
			harbor_track.weather.weather_view(camera,Transform3D.IDENTITY,null,false)
		return
	var pose := camera.get_global_transform_interpolated() if camera.is_physics_interpolated_and_enabled() else camera.global_transform
	var eye := pose.origin + pose.basis.x*camera.h_offset + pose.basis.y*camera.v_offset
	var driving_view := driving and get_viewport().get_camera_3d()==camera
	var glass: MeshInstance3D
	if driving_view and cockpit:
		glass = car.wipers.pane if car.wipers else car.club_pane
	harbor_track.weather.weather_view(camera,Transform3D(pose.basis,eye),glass,driving_view)
	if driving:
		harbor_track.weather.expose_rain(Transform3D(pose.basis,eye),car,rivals)
	var wet_width: int = harbor_track.mirror.size.x if harbor_track.mirror else 0
	RenderingServer.global_shader_parameter_set("port_observer",Vector4(eye.x,eye.y,eye.z,wet_width))
	var rows: int = harbor_track.mirror.size.y if harbor_track.mirror else 0
	if rows!=wet_view_rows:
		wet_view_rows = rows
		(port_sky.sky_material as ShaderMaterial).set_shader_parameter("wet_rows",float(rows))
	var region: float = harbor_track.weather.front.w
	if eye.distance_squared_to(light_anchor)>120.0*120.0 or absf(region-anchor_rain)>0.095:
		light_anchor = eye
		anchor_rain = region
		(port_sky.sky_material as ShaderMaterial).set_shader_parameter("light_anchor",eye)

func _prime_port_lighting() -> void:
	var mode := Vector3i(picked,int(chase),harbor_track.weather.mode)
	if DisplayServer.get_name()=="headless" or primed_port_modes.has(mode):
		return
	# The GL driver compiles on first use. Exercise the exact player eye, lights,
	# body materials and mirror before the first physics step, without presenting frames.
	var interpolation := physics_interpolation_mode
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var start_s := route_s
	var start_speed := speed_value
	var start_lane := lateral
	var grid_poses: Array[Transform3D] = []
	for other in rivals:
		grid_poses.append(other.transform)
		if not launch: other.exhaust.stream_paused = true
	speed_value = car.spec.top
	# A forced draw does not flush SceneTree's deferred transform notifications.
	# Submit the newly built shore once, then only the moving rig at each station.
	for visual: VisualInstance3D in find_children("*","VisualInstance3D",true,false):
		visual.force_update_transform()
	var moving := car.find_children("*","VisualInstance3D",true,false)
	for other in rivals:
		moving.append_array(other.find_children("*","VisualInstance3D",true,false))
	moving.append_array(traffic.find_children("*","VisualInstance3D",true,false))
	moving.append_array(harbor_track.street_lights)
	moving.append_array(harbor_track.fixture_lights)
	moving.append_array(harbor_track.weather.wakes)
	moving.append_array(harbor_track.weather.airborne.volumes)
	moving.append_array(harbor_track.ferry.find_children("*","MeshInstance3D",true,false))
	moving.append(harbor_track.weather.rain_mesh)
	moving.append(camera)
	var probe: Camera3D = harbor_track.mirror.eye
	moving.append(probe)
	var saved_interpolation := probe.physics_interpolation_mode
	var local_lights := find_children("*","Light3D",true,false).filter(func(node): return not node is DirectionalLight3D)
	var point_source := OmniLight3D.new()
	point_source.omni_range = 950.0
	point_source.hide()
	add_child(point_source)
	var spot_source := SpotLight3D.new()
	spot_source.spot_range = 1050.0
	spot_source.spot_angle = 86.0
	spot_source.rotation.x = -PI/2
	spot_source.hide()
	add_child(spot_source)
	var main_poses := [666.0,840.0,957.0,1015.0,1022.0,1132.0,1190.0,1225.0,1232.0,1250.0,1330.0,1618.0,1679.0,1700.0,1770.0,1802.0,3148.0,3450.0]
	# On the circuit the western light first enters the forward view across
	# the water, then passes close to the car and reappears in the mirrors.
	var tower: float = preload("res://west_light.gd").STATION
	var landfall_poses := [tower-930.0,tower-425.0,tower-400.0,tower-160.0,tower+55.0]
	main_poses.append_array(landfall_poses)
	# Prime both the normal rig and a snapped reflection eye. The separate
	# viewport has its own interpolation state. On macOS GL a reflected
	# building can otherwise link a new program as a light enters its bounds.
	var bridge_poses := [] if harbor_track.weather.sunny else [840.0,1015.0,1132.0]
	var exterior := main_poses.size()+bridge_poses.size()
	var exterior_end := 0.70
	for index in exterior:
		var reflected := index>=main_poses.size()
		var station: float = bridge_poses[index-main_poses.size()] if reflected else main_poses[index]
		if launch:
			var stage := tr("Preparing road reflections") if reflected else tr("Lighting · %s") % track.section_name(station)
			await launch.show_stage(stage,lerpf(0.04,exterior_end,float(index)/exterior))
		if reflected:
			probe.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		route_s = station
		var traffic_time := maxf(0.0,station-start_s)/62.0
		traffic.preview_traffic(traffic_time)
		# Exercise the distant body LOD on the bridge and the closer car at the tunnel.
		var rival_lead := 94.0 if station<900.0 else 40.0
		if station==1015.0:
			rival_lead = 62.0
		elif station==1679.0:
			rival_lead = 77.0
		elif station==1802.0:
			# The freighter has crossed the driver's eye and the towers enter
			# the reflected view while the rival runs below the second crane.
			rival_lead = 108.0
		_preview_grid(station+rival_lead,track.LANE_WIDTH)
		_place(0.0)
		if station in landfall_poses:
			# By the return leg the ferry is crossing the driver's view of
			# the channel. The opening berth only exercises its distant hull.
			harbor_track.ferry.place(traffic_time)
		_update_camera(1.0,true)
		harbor_track.weather.advance(0.0,traffic_time if station in landfall_poses else 0.0,route_s,track,car,rivals,camera)
		if not harbor_track.weather.sunny:
			harbor_track.weather.airborne.prime(car.global_transform,route_s,lateral)
		dipped.sync()
		for node: Node3D in moving:
			node.force_update_transform()
		if reflected:
			probe.reset_physics_interpolation()
		RenderingServer.force_draw(false)
		# Compatibility links distinct programs when an object gains or loses its
		# first point/spot light. Exercise those states on the bridge, bore and quay.
		if station in [840.0,1015.0,1225.0,1250.0,1330.0,1679.0,1770.0]:
			_prime_local_lights(station+160.0,local_lights,point_source,spot_source)
	# Link the cabin and rear-facing passes while the start screen is
	# still up. The far end of the rear frustum leaves the bridge later
	# than either forward eye and sees the opposite side of each portal.
	cockpit = true
	hood = true
	# Station, traffic time, lead and lane of the other driver.
	# The other car also changes the program used by the road and the
	# nearby walls. It must move with this view through both portals.
	var rigs := [
			Vector4(840,13.6,135,1),Vector4(930,14.9,96,0.7),
			Vector4(1028,16.2,57,0),Vector4(1143,17.74,-11,0),Vector4(1165,17.99,-19,0),Vector4(1246,19.1,39,0),
			Vector4(1520,22.7,45,0),Vector4(1611,24.2,63,0),
			Vector4(1649,24.9,72,0),Vector4(1802,28.3,-13,0),
			Vector4(1962,30.9,88,1),Vector4(1988,31.35,0.67,0),
			Vector4(2003,31.62,3.8,0)]
	if picked!=0:
		# The club cars use three separate planar mirrors behind the glass.
		rigs.push_front(Vector4(380,7.0,80,0))
		rigs.append_array([Vector4(1330,20.0,40,0),Vector4(1700,26.0,55,0)])
	for station in landfall_poses:
		rigs.append(Vector4(station,(station-start_s)/62.0,40.0,0.0))
	for index in rigs.size():
		var rig: Vector4 = rigs[index]
		if launch:
			await launch.show_stage(tr("Preparing cockpit and mirrors"),lerpf(exterior_end,0.99,float(index)/rigs.size()))
		var at := rig.x
		route_s = at
		if at in landfall_poses:
			lateral = 0.0
		else:
			lateral = -2.16 if at>=1988.0 else (-2.88 if rig.z<0.0 else start_lane)
		traffic.preview_traffic(rig.y)
		_preview_grid(at+rig.z,rig.w*track.LANE_WIDTH)
		_place(0.0)
		if at in landfall_poses:
			harbor_track.ferry.place(rig.y)
		_update_camera(1.0,true)
		# The first switch into the seat creates this mesh lazily.
		if car.rearview:
			if not moving.has(car.rearview.seated):
				moving.append(car.rearview.seated)
		elif index==0:
			moving.append_array(car.driver.find_children("*","VisualInstance3D",true,false))
		harbor_track.weather.advance(0.0,rig.y if at in landfall_poses else 0.0,at,track,car,rivals,camera)
		if not harbor_track.weather.sunny:
			harbor_track.weather.airborne.prime(car.global_transform,at,lateral)
		dipped.sync()
		for node: Node3D in moving:
			node.force_update_transform()
		if car.rearview:
			car.rearview.prepare_close_views()
			car.rearview.eye.force_update_transform()
		# The next interpolation tick can be later than force_draw.
		# Submit this pose now, including the cargo mesh parented to
		# the truck. Otherwise its first GL variants link at speed.
		RenderingServer.camera_set_transform(camera.get_camera_rid(),camera.global_transform)
		RenderingServer.camera_set_transform(probe.get_camera_rid(),probe.global_transform)
		for reflection in car.club_mirrors:
			reflection.follow(reflection.glass.global_transform,camera.global_position)
			RenderingServer.camera_set_transform(reflection.eye.get_camera_rid(),reflection.eye.global_transform)
		for visual in moving:
			if visual is VisualInstance3D:
				RenderingServer.instance_set_transform(visual.get_instance(),visual.global_transform)
		RenderingServer.force_draw(false)
		if at in [930.0,1143.0,1165.0,1611.0,1649.0,1802.0,1962.0,1988.0,2003.0]:
			_prime_local_lights(at-30.0,local_lights,point_source,spot_source)
	cockpit = false
	hood = false
	probe.physics_interpolation_mode = saved_interpolation
	point_source.free()
	spot_source.free()
	RenderingServer.force_sync()
	harbor_track.weather.reset()
	route_s = start_s
	lateral = start_lane
	speed_value = start_speed
	for i in rivals.size():
		rivals[i].transform = grid_poses[i]
	traffic.preview_traffic(0.0)
	_place(0.0)
	_update_camera(1.0,true)
	harbor_track.weather.advance(0.0,elapsed,route_s,track,car,rivals,camera)
	physics_interpolation_mode = interpolation
	reset_physics_interpolation()
	for other in rivals:
		if not launch: other.exhaust.stream_paused = false
	primed_port_modes[mode] = true

func _preview_grid(station: float, lane: float) -> void:
	for i in rivals.size():
		var at := station+10.0*(i/2)
		var x := lane if i%2==0 else lane-track.LANE_WIDTH
		rivals[i].transform = Transform3D(track.road_basis(at,x),track.point(at,x))

func _prime_local_lights(station: float, local_lights: Array, point_source: OmniLight3D, spot_source: SpotLight3D) -> void:
	var active := local_lights.filter(func(node): return node.is_visible_in_tree())
	for lamp: Light3D in active:
		lamp.hide()
	point_source.position = track.point(station,0,12.0)
	spot_source.position = track.point(station,0,150.0)
	point_source.force_update_transform()
	spot_source.force_update_transform()
	for mask in 4:
		point_source.visible = bool(mask & 1)
		spot_source.visible = bool(mask & 2)
		if not harbor_track.weather.sunny:
			harbor_track.mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
		RenderingServer.force_draw(false)
	point_source.hide()
	spot_source.hide()
	for lamp: Light3D in active:
		lamp.show()

func _back_to_garage() -> void:
	if starting_lights:
		starting_lights.speaker.stop()
		starting_lights.hide()
	_set_final_lap_mix(false)
	vehicle_wake.clear()
	car.air_pressure = Vector2.ONE
	rail_marks.reset()
	rail_sound.reset()
	body_sound.reset()
	rail.reset()
	dipped.reset_main()
	car.show_main_beam(0.0)
	corner_film.clear()
	var from_harbor := track == harbor_track
	driving = false
	hood = false
	cockpit = false
	finished = false
	if from_harbor:
		camera.far = 680.0
		for other in rivals: other.hide()
		rivals.clear()
		traffic.racers.clear()
		harbor_track.railway.strike.stop()
		track.hide()
		track = free_track
		environment.sky = open_sky
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.fog_enabled = false
		garage_bay.show()
		traffic.hide()
		traffic.track = track
	chase = false
	replay.hide()
	sound.clear_road_audio()
	_select(picked)
	if from_harbor:
		get_viewport().use_hdr_2d = garage_hdr
		environment.tonemap_white = 1.0
		environment.tonemap_exposure = OPEN_EXPOSURE
		skylight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		skylight.directional_shadow_pancake_size = 20.0
		skylight.directional_shadow_split_1 = 0.10
		skylight.directional_shadow_blend_splits = false
		if harbor_track.mirror!=null:
			harbor_track.mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	harbor_button.grab_focus()

func _toggle_corner() -> void:
	if corner_film.cursor>=0:
		corner_film.stop(self)
	elif finished:
		corner_film.start(self)

func _replay_run() -> void:
	_restart(START)

func _start() -> void:
	if not driving:
		_start_harbor(false)
	elif finished:
		_replay_run()

func _begin_run() -> void:
	driving=true
	hood=false
	cockpit=false
	_restart(START)

func _restart(s:float)->void:
	vehicle_wake.clear()
	car.air_pressure = Vector2.ONE
	if car.r32_instruments:
		car.r32_instruments = Car.R32Instruments.new()
	corner_film.clear()
	dipped.reset_main()
	car.show_main_beam(0.0)
	var on_grid := chase and is_equal_approx(s,START)
	route_s = s-StartingLights.GRID_DEPTH if on_grid else s
	_set_final_lap_mix(false)
	circuit_base = 0.0
	race_laps = int(profiles.current().laps)
	free_lap = 1
	free_distance = 0.0
	sector_clock = 0.0
	timing_sector = track.free_drive and is_equal_approx(s,START)
	finished=false
	speed_value = 0.0 if on_grid else 25.5
	lateral=0.0
	lateral_v=0.0
	heading_offset=0.0
	tire_load=0.0
	brake_pressure = 0.0
	brakes.reset()
	axle_slip.reset()
	joint_feedback = Vector2.ZERO
	lateral_acceleration = 0.0
	sound.scrub=0.0
	sound.clear_road_audio()
	sound.spray_level = 0.0
	if track==harbor_track:
		harbor_track.weather.reset()
		if car.wipers:
			car.wipers.park()
	steer_echo=0.0
	lean=0.0
	elapsed=0.0
	passed=0
	near=0
	hits=0
	rail.reset()
	rail_sound.reset()
	body_sound.reset()
	rail_marks.reset()
	flash=tr("Stay on the throttle · Find a gap")
	flash_left=4.0
	traffic.reset(route_s,chase)
	if chase:
		_start_grid(route_s)
		if on_grid:
			starting_lights.arm(launch==null)
		else:
			starting_lights.remaining = 0.0
			starting_lights.extinguish()
		flash_left = 0.0
		standings.follow(traffic.racers,car,race_station,-1.0,START+race_laps*track.length)
	won = false
	personal_best = false
	unlocked_paint = false
	transmission.reset(speed_value,car.spec.top)
	sound.throttle = 0
	sound.shifting = false
	_start_ghost(route_s)
	map.offset_left = -192.0 if track.is_circuit else -241.0
	map.offset_bottom = 101.0 if track.is_circuit else 60.0
	map.set_course(track,START)
	map.tunnel = Vector2(track.tunnel_start-START, track.tunnel_end-START)/(track.finish_line-START)
	_place(0.0)
	_update_camera(1.0,true)
	reset_physics_interpolation()
	_update_hud()

func _start_grid(station: float) -> void:
	if not starting_lights:
		starting_lights = StartingLights.new()
		track.add_child(starting_lights)
		starting_lights.transform = Transform3D(track.road_basis(START),track.point(START))
	rivals.clear()
	traffic.racers.assign([car])
	for model in Car.GARAGE.size():
		if model==picked: continue
		var node_name := "Opponent%d"%model
		var other := get_node_or_null(node_name) as Rival
		if not other:
			other = Rival.new()
			other.name = node_name
			add_child(other)
		other.start(track,station,model,profiles.current().level,car.spec,launch==null,rivals.size())
		rivals.append(other)
		traffic.racers.append(other)

func _play_song(at := 0.0) -> void:
	var song: String = SONGS[song_index]
	if final_lap_mix and CLIMAX_TEMPOS.has(song):
		song += "-climax"
	music_trim = MUSIC_TRIM_DB.get(song,0.0)
	music.stream = AudioStreamOggVorbis.load_from_file("res://music/%s.ogg"%song)
	if music.stream and DisplayServer.get_name()!="headless":
		music.play(fposmod(at,music.stream.get_length()))

func _set_final_lap_mix(enabled: bool) -> void:
	if enabled==final_lap_mix: return
	final_lap_mix = enabled
	var song: String = SONGS[song_index]
	if CLIMAX_TEMPOS.has(song):
		var ratio: float = CLIMAX_TEMPOS[song]
		_play_song(music.get_playback_position()*(ratio if enabled else 1.0/ratio))

func _next_song() -> void:
	song_index = (song_index+1)%SONGS.size()
	_play_song()
	_update_radio()

func _update_radio() -> void:
	music.volume_db = music_trim+(-14.0 if driving and not finished else -12.0) if music_on else -80.0
	var title: String = SONGS[song_index].replace("-"," ").to_upper()
	music_label.text = tr("♫ %s    M Mute · N Next")%title if music_on else tr("Music muted    M Unmute · N Next")

func _input(event:InputEvent)->void:
	if event is InputEventKey and event.keycode==KEY_F11 and event.pressed and not event.echo:
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if launch:
		get_viewport().set_input_as_handled()
		return
	if finished and (event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_X or event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_X):
		_toggle_corner()
		get_viewport().set_input_as_handled()
		return
	if corner_film.cursor>=0:
		if event.is_action_pressed("ui_cancel") or event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_B:
			corner_film.stop(self)
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(garage_panel) and garage_panel.visible:
		garage_panel.handle_input(event)
		return
	if not driving and _orbit_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		using_pad = true
		active_pad = event.device
	if event is InputEventJoypadButton and not driving:
		var focus := get_viewport().gui_get_focus_owner() as Button
		if focus == null:
			focus = harbor_button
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
				_cycle_camera()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	using_pad = false
	var code:=int(event.keycode)
	var physical:=int(event.physical_keycode)
	if physical==KEY_M or code==KEY_M:
		music_on=not music_on
		_update_hud()
	elif physical==KEY_N or code==KEY_N:
		_next_song()
	elif not driving and (physical==KEY_V or code==KEY_V):
		garage_rear=not garage_rear
		garage_orbit=0.0
		_update_camera(1.0,true)
	elif not driving and (physical==KEY_P or code==KEY_P):
		_open_accounts()
	elif not driving and (physical==KEY_G or code==KEY_G):
		_toggle_ghost()
	elif not driving and (physical==KEY_O or code==KEY_O):
		_cycle_laps()
	elif not driving and (physical==KEY_L or code==KEY_L):
		_cycle_level()
	elif not driving and (physical in [KEY_H,KEY_F] or code in [KEY_H,KEY_F]):
		_start_harbor()
	elif driving and code==KEY_ESCAPE:
		_back_to_garage()
	elif driving and (physical==KEY_C or code==KEY_C):
		_cycle_camera()
	elif driving and (physical==KEY_R or code==KEY_R):
		_restart(START)
	elif (not driving or finished) and (code==KEY_ENTER or code==KEY_KP_ENTER):
		_start()
	elif not driving and code>=KEY_1 and code<KEY_1+Car.GARAGE.size():
		_select(code-KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()

func _orbit_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var was_dragging := orbit_drag
		orbit_drag = event.pressed and not menu.get_global_rect().has_point(event.position)
		return was_dragging or orbit_drag
	if orbit_drag and event is InputEventMouseMotion:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			orbit_drag = false
			return false
		garage_orbit -= event.relative.x * TAU / maxf(1.0,get_viewport().get_visible_rect().size.x)
		_update_camera(1.0,true)
		return true
	return false

func _physics_process(dt:float)->void:
	if not driving and using_pad and not launch and not garage_panel.visible:
		var orbit_axis := Input.get_joy_axis(active_pad,JOY_AXIS_RIGHT_X)
		if absf(orbit_axis)>0.18:
			garage_orbit += signf(orbit_axis)*(absf(orbit_axis)-0.18)*1.95*dt
			_update_camera(1.0,true)
	if corner_film.cursor>=0:
		corner_film.advance(self,dt)
		return
	if not driving or finished or launch:
		return
	var gas:=Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var brake:=Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_SPACE)
	var steer:=float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var gas_amount := float(gas)
	var brake_amount := float(brake)
	var pad_steer := Input.get_axis("pad_left","pad_right")
	var digital_steer := steer!=0.0 or (pad_steer==0.0 and not using_pad)
	if steer == 0.0:
		steer = pad_steer
	gas_amount = maxf(gas_amount,Input.get_action_strength("pad_gas"))
	brake_amount = maxf(brake_amount,Input.get_action_strength("pad_brake"))
	var parking := maxf(float(Input.is_physical_key_pressed(KEY_SHIFT)),Input.get_action_strength("handbrake"))
	var look := Input.get_axis("look_left","look_right") if cockpit else 0.0
	_run_step(dt,gas_amount,brake_amount,steer,parking,look,digital_steer)

func _start_ghost(station: float) -> void:
	var course := "harbor_solo" if track.free_drive else track.course_id
	if chase: course = _chase_course()
	run_key = profiles.record_key(course,picked)
	var target := profiles.opponent(course)
	ghost_owner = target.get("owner",-1)
	var record := profiles.best(ghost_owner,target.get("key",""))
	var owner_name: String = profiles.driver_name(ghost_owner) if ghost_owner>=0 else ""
	replay.start(target.get("car",picked),station,record,owner_name)

func _run_step(dt:float,gas:float,brake:float,steer:float,handbrake := 0.0,look := 0.0,digital_steer := false)->void:
	if finished:
		return
	if chase and starting_lights.remaining>0.0:
		var held := minf(dt,starting_lights.remaining)
		starting_lights.advance(held)
		_place(held,brake>0.04,look)
		_update_camera(held)
		_update_hud()
		dt -= held
		if dt<0.000001: return
	var old:=route_s
	var old_lane := lateral
	var old_angle := heading_offset+axle_slip.angle
	var limit:=float(car.spec["top"])
	var aero:=lerpf(1.0,0.56,clampf(speed_value/limit,0.0,1.0))
	var curvature := track.curvature_at(old)
	var rear_drive: float = car.spec.rear_drive
	var shaft_slip := axle_slip.wheelspin.dot(Vector2(1.0-rear_drive,rear_drive))
	var torque := transmission.torque(dt,speed_value,limit,gas,shaft_slip)
	sound.throttle = gas*transmission.coupling
	sound.shifting = transmission.shift_left > 0.0
	var port_z := track==harbor_track and picked==0
	var on_port := track==harbor_track
	var grip_limit := 10.5
	var bank := track.bank_at(old)
	var profile := track.vertical_profile(old)
	var metric := track.metres_per_station(old,lateral)
	var left_on_line := curvature*speed_value*speed_value
	var tyre_demand := left_on_line*cos(bank)-9.81*sin(bank)
	var free_air_drag := 0.00020*speed_value*speed_value
	var rolling_drag := 0.15+free_air_drag
	var net_drive := float(car.spec.accel)*aero*gas*torque
	if on_port:
		vehicle_wake.advance(dt,elapsed,car,traffic,rivals,route_s,speed_value)
		car.air_pressure = vehicle_wake.pressure
		var mean_pressure := 0.5*(car.air_pressure.x+car.air_pressure.y)
		rolling_drag = 0.15+free_air_drag*mean_pressure
		axle_slip.air_moment = 0.125*float(car.spec.size.x)*free_air_drag*(car.air_pressure.y-car.air_pressure.x)
		var suspension := car.suspension
		var wheel_load := suspension.normal_forces()
		axle_slip.displace_water(harbor_track.weather.wheel_water_mm,car.footprint_width,wheel_load,
			suspension.sprung_mass+4.0*suspension.hub_mass,speed_value,suspension.across,car.spec.radius)
		rolling_drag += axle_slip.water_drag.dot(Vector4.ONE)
		grip_limit = harbor_track.tyre_grip(car.spec,speed_value,curvature,bank,harbor_track.weather.local_film,profile,mean_pressure)
		var pedal := brake if brake>0.04 else 0.0
		brake_pressure = move_toward(brake_pressure,pedal,dt*(6.5 if pedal>brake_pressure else 12.0))
		var full_drive := float(car.spec.accel)*minf(aero,30.0/maxf(speed_value,1.0))*torque
		var reserve := maxf(0.0,limit-speed_value)/maxf(0.62,dt)
		# The top-gear curve meets level-road resistance at the tuned speed.
		# Scale that available force by the pedal: holding terminal speed in
		# clean air still loads the engine, while a lift unloads the exhaust.
		if transmission.gear==Drivetrain.REDLINES.size():
			full_drive = minf(full_drive,0.15+free_air_drag+reserve)
		var request := gas*full_drive
		# A downhill or a slipstream can still require the governor to trim
		# torque below what the driver requests at this shaft speed.
		var road_up := track.road_basis(old,lateral)
		var grade_drag := 9.81*(-road_up.z.y*cos(heading_offset)+road_up.x.y*sin(heading_offset))
		var allowed := maxf(0.0,rolling_drag+grade_drag+reserve)
		if request>allowed:
			sound.throttle *= allowed/request
			request = allowed
		# The line-following assist must spend tyre grip to follow the road.
		# A deliberate steering input lets the driver trade that reserve for drive.
		var manual := maxf(smoothstep(0.06,0.65,absf(steer_echo)),smoothstep(0.04,0.22,absf(axle_slip.angle)))
		var line_load := clampf(absf(tyre_demand)/grip_limit,0.0,1.0)
		request *= lerpf(sqrt(maxf(0.0,1.0-line_load*line_load)),1.0,manual)
		# As the driver releases a rail, give the driven tyres grip to steer
		# away. Keep drive available when pulling away from a standstill.
		if rail.release_guide!=0.0 and rail.release_guide*steer<=0.0:
			var drive_share := 1.0-absf(rail.release_guide)*smoothstep(3.0,12.0,speed_value)
			request *= drive_share
			sound.throttle *= drive_share
		if brake_pressure>0.0 or gas<=0.04: request = 0.0
		brakes.advance(dt,brake_pressure,speed_value,axle_slip.side_force,grip_limit,harbor_track.weather.local_film,
			wheel_load,suspension.across,car.spec.brake_bias,car.spec.antilock,handbrake,axle_slip.water_support,request*rear_drive)
		axle_slip.brake_moment = brakes.moment
		net_drive = axle_slip.transmit(dt,request,speed_value,lateral_acceleration,grip_limit,
			car.front_station-car.rear_station,car.spec.balance,rear_drive,brakes.absorbed_drive)-rolling_drag-brakes.decel
	if on_port and (brake_pressure>0.0 or gas<=0.04):
		var gear_fraction: float = Drivetrain.REDLINES[transmission.gear-1]
		var engine_drag := (0.22+0.48*transmission.rpm*transmission.rpm)/gear_fraction
		var drag := rolling_drag+engine_drag*smoothstep(3.0,9.0,speed_value)
		speed_value = move_toward(speed_value,0.0,dt*(brakes.decel+drag))
	elif brake > 0.04:
		speed_value=move_toward(speed_value,0.0,dt*29.0*brake)
	elif gas > 0.04:
		speed_value = move_toward(speed_value,limit,net_drive*dt) if net_drive>=0.0 else maxf(0.0,speed_value+net_drive*dt)
	else:
		speed_value=move_toward(speed_value,0.0,dt*4.4)
	if (bank!=0.0 or profile.y!=0.0) and speed_value>0.0:
		var road := track.road_basis(old,lateral)
		var climb := -road.z.y*cos(heading_offset)+road.x.y*sin(heading_offset)
		speed_value = clampf(speed_value-9.81*climb*dt,0.0,limit)
	# A car riding the outside rail above cornering speed must shed enough
	# speed for its tyres to bring it back in, even with the throttle held.
	if rail.release_guide*curvature>0.0:
		var corner_grip := maxf(1.0,0.70*grip_limit+signf(curvature)*9.81*sin(bank))
		var clear_pace := sqrt(corner_grip/(absf(curvature)*cos(bank)))
		if speed_value>clear_pace:
			speed_value = move_toward(speed_value,clear_pace,dt*15.0*absf(rail.release_guide))
	_cornering(dt,gas,brake,steer,curvature,brakes.rear_lock,grip_limit,bank,digital_steer,handbrake)
	var body_angle := heading_offset+axle_slip.angle
	var motion := Vector2(lateral_v,speed_value*cos(heading_offset))
	rail.move(dt,track,old+motion.y*dt/metric,lateral,motion,body_angle,angle_difference(old_angle,body_angle)/dt)
	lateral = rail.lane
	if rail.normal_impulse>0.0:
		speed_value = rail.velocity.length()
		lateral_v = rail.velocity.x
		heading_offset = atan2(lateral_v,maxf(0.001,rail.velocity.y))
		# The velocity can change at impact. The body keeps its orientation
		# and the contact moment changes its subsequent yaw.
		axle_slip.angle = body_angle-heading_offset
		axle_slip.rate = clampf(axle_slip.rate+rail.yaw_kick,-1.2,1.2)
	if rail.entered:
		hits += 1
		_event(tr("Brushed the guardrail"),0.9)
	var player_motion := Vector3(old,old_lane,motion.y)
	traffic.tick(dt,old,player_motion)
	var finish_station := START+race_laps*track.length if chase else track.finish_line
	for other in rivals:
		var before := other.race_station
		other.step(dt,track,traffic,old,lateral,speed_value,rivals)
		if other.finish_time<0 and other.race_station>=finish_station:
			other.finish_time = elapsed+dt*clampf((finish_station-before)/maxf(0.0001,other.race_station-before),0,1)
	# Positions used by the road and traffic stay local to the current circuit.
	var proposed_distance := speed_value*cos(heading_offset)*dt/metric
	var line := finish_station-circuit_base
	var proposal := old+proposed_distance if track.free_drive else minf(line,old+proposed_distance)
	var forward_v := Vector2(lateral_v,speed_value*cos(heading_offset))
	var spin := angle_difference(old_angle,body_angle)/dt+rail.yaw_kick
	var contact := traffic.check(Vector2(lateral,proposal),Vector2(old_lane,old),forward_v,body_angle,spin,rail,dt)
	route_s = maxf(0.0,contact.s) if track.free_drive else clampf(contact.s,0.0,line)
	if contact.x!=lateral:
		lateral = rail.limit_lane(track,route_s,contact.x,body_angle)
	if contact.motion!=forward_v or not is_zero_approx(contact.yaw_kick):
		var velocity_after: Vector2 = contact.motion
		lateral_v = velocity_after.x
		speed_value = velocity_after.length()
		heading_offset = atan2(lateral_v,maxf(0.001,velocity_after.y))
		axle_slip.angle = body_angle-heading_offset
		axle_slip.rate = clampf(axle_slip.rate+contact.yaw_kick,-2.8,2.8)
	for other in rivals:
		var behind := track.station_gap(old,other.previous_s)>0.0
		var gap := track.station_gap(route_s,other.s)
		var overlap := absf(lateral-other.x)<1.74 and absf(gap)<other.body_gap
		if overlap and behind:
			route_s = maxf(old,route_s+gap-other.body_gap)
			speed_value = minf(speed_value,other.pace)
		if overlap and not other.touching:
			hits += 1
			_event(tr("Contact with %s") % tr(other.spec.name),0.8)
		other.touching = overlap
	if route_s>old:
		var before := car.wheel_stations(track,old,old_lane,old_angle)
		var after := car.wheel_stations(track,route_s,lateral,heading_offset+axle_slip.angle)
		car.cross_struts(track,before,after)
		var span := 0.5*(after.x+after.y-after.z-after.w)
		_cross_joint(0.5*(before.x+before.y),0.5*(after.x+after.y),dt,span,true,0.5*(after.y-after.x))
		_cross_joint(0.5*(before.z+before.w),0.5*(after.z+after.w),dt,span,false,0.5*(after.w-after.z))
	elif sound.playback!=null:
		sound.approach_axle(true,-1.0,0.0,0.0)
		sound.approach_axle(false,-1.0,0.0,0.0)
	passed+=int(contact["pass"])
	near+=int(contact["near"])
	hits+=int(contact["hits"])
	if int(contact["hits"])>0:
		_event(tr("Contact with traffic"),1.3)
	elif int(contact["near"])>0:
		_event(tr("Close pass   +1"),1.15)
	flash_left=maxf(0.0,flash_left-dt)
	var target_lean := clampf(-lateral_acceleration*0.0040,-0.056,0.056)
	lean = target_lean if port_z else lerpf(lean,target_lean,1.0-exp(-dt*10.0))
	var advance := route_s-old
	if track.is_circuit:
		free_distance += maxf(0.0,advance)
		if route_s>=track.length:
			var wrapped := fposmod(route_s,track.length)
			# Move the station origin for every actor together; their world poses stay continuous.
			for row in traffic.active:
				row.s -= route_s-wrapped
				row.previous.y -= route_s-wrapped
			circuit_base += route_s-wrapped
			route_s = wrapped
	finished = not track.free_drive and race_station >= finish_station
	if chase and race_laps>1 and not final_lap_mix and race_station>=finish_station-track.length:
		_set_final_lap_mix(true)
	elapsed += dt*clampf(advance/maxf(0.0001,proposed_distance),0,1) if finished else dt
	if chase:
		standings.follow(traffic.racers,car,race_station,elapsed if finished else -1.0,finish_station)
	if chase and starting_lights.stage==0 and elapsed>=3.0:
		starting_lights.extinguish()
	_place(dt,brake>0.04,look)
	if finished:
		rail_sound.reset()
		body_sound.reset()
	else:
		rail_sound.follow(rail.spot,rail.attack,rail.rub,speed_value,dt)
		body_sound.follow(traffic.contact_patch,traffic.contact_hit,traffic.contact_rub,traffic.contact_slide,dt)
	var fore := rail.spot.y*cos(body_angle)-rail.spot.x*sin(body_angle)
	var height := (car.coachwork.transform*Vector3(rail.spot.x,0.37,-rail.spot.y)).y
	rail_marks.touch(track,route_s+fore,rail.side,height,rail.rub if rail.normal_impulse>0.0 else 0.0,elapsed)
	if on_port:
		_drive_headlamps(dt)
	if car.r32_instruments:
		car.r32_instruments.advance(dt,transmission.rpm,maxf(sound.throttle,transmission.rev_match),speed_value,car.main_filament)
	if track.free_drive:
		var start_line := START if old<START else track.length+START
		if old<start_line and old+advance>=start_line:
			if free_distance>START: free_lap += 1
			sector_clock = elapsed-dt*(old+advance-start_line)/maxf(0.0001,advance)
			timing_sector = true
			_start_ghost(START)
		if timing_sector:
			var crossed := old<track.finish_line and route_s>=track.finish_line
			var time_s := elapsed-sector_clock
			if crossed: time_s -= dt*(route_s-track.finish_line)/maxf(0.0001,advance)
			replay.tick(time_s,minf(route_s,track.finish_line),lateral,track,dt,crossed)
			if crossed:
				profiles.finish(run_key,time_s,replay.trail)
				timing_sector = false
				replay.hide()
				ghost_owner = -1
	else:
		replay.tick(elapsed,race_station,lateral,track,dt,finished)
	if finished:
		for other in rivals: other.exhaust.stop()
		won = chase and standings.place==1
		unlocked_paint = won and not profiles.current().medal
		if unlocked_paint:
			profiles.current().medal = true
		personal_best = profiles.finish(run_key,elapsed,replay.trail)
		if unlocked_paint and not personal_best:
			profiles.save()
	if track!=harbor_track and not hood:
		camera.position += (track.point(route_s)-track.point(old))*0.93
	_update_camera(dt)
	if cockpit and car.rearview:
		car.rearview.track_traffic(route_s,traffic.active,rivals)
	if track==harbor_track:
		harbor_track.weather.advance(dt,elapsed,route_s,track,car,rivals,camera,traffic.active)
		sound.spray_level = harbor_track.weather.local_film
		var mm: Vector4 = harbor_track.weather.wheel_water_mm
		sound.puddle_mm = Vector2(mm.x,mm.y)+0.55*Vector2(mm.z,mm.w)
		_update_tyre_sound(mm)
		if not track.free_drive: corner_film.capture(self,brake>0.04)
	_feedback(dt)
	_hear_traffic(dt)
	_update_hud()

func _hear_traffic(dt: float) -> void:
	if DisplayServer.get_name()!="headless":
		var velocity := Vector3.ZERO if corner_film.cursor>=0 else car.velocity
		traffic.listen(camera.global_position,velocity,cockpit,elapsed,dt,driving and (not finished or corner_film.cursor>=0))

func _feedback(dt: float) -> void:
	var impact := car.suspension.joint_response
	joint_feedback = joint_feedback.max(0.70*impact/(Vector2.ONE+impact))
	if using_pad and active_pad>=0 and Input.get_connected_joypads().has(active_pad):
		var motors := _pad_forces()
		if maxf(motors.x,motors.y)>0.015:
			Input.start_joy_vibration(active_pad,motors.x,motors.y,0.046)
	joint_feedback *= exp(-dt*30.0)

func _pad_forces() -> Vector2:
	var rolling := smoothstep(0.8,7.0,speed_value)
	var front := maxf(axle_slip.breakaway.x,smoothstep(0.14,0.78,brakes.slip.x))
	var rear := maxf(axle_slip.breakaway.y,smoothstep(0.14,0.78,brakes.slip.y))
	# Front scrub speaks through the small, fast motor. The slower seat
	# cue follows the tail. Hydraulic pulses and each axle strike stay distinct.
	var column := joint_feedback.x+rolling*(maxf(0.39*front,0.21*brakes.onset.x)+0.32*brakes.pulse)
	column = maxf(column,0.22*axle_slip.shoulder_slip)
	var seat := joint_feedback.y+rolling*(0.43*rear+0.09*smoothstep(4.0,9.0,brakes.decel)+0.16*transmission.takeup)
	seat += 0.45*smoothstep(1.0,39.0,absf(rail.seat_load))
	column += 0.22*rail.rub+0.16*traffic.contact_rub
	seat += 0.48*smoothstep(1.0,62.0,traffic.impact_load.length())
	var water := axle_slip.water_drag
	column += 0.20*smoothstep(0.06,1.30,maxf(water.x,water.y))
	seat += 0.12*smoothstep(0.06,1.30,maxf(water.z,water.w))
	return Vector2(minf(0.86,column),minf(0.78,seat))

func _drive_headlamps(dt: float) -> void:
	var open_night: bool = harbor_track.weather.after_dark and harbor_track.weather.rainfall<0.7
	var tunnel_approach := maxf(16.0,speed_value*0.68)
	open_night = open_night and (route_s<track.tunnel_start-tunnel_approach or route_s>track.tunnel_end)
	var clearance := INF
	if open_night:
		# Allow for the leading vehicle's length and the distance we close
		# while the filament fades. Stay dipped until fully past its cabin.
		for row: Dictionary in traffic.active:
			var gap: float = row.s-route_s
			if gap>=-float(row.l):
				clearance = minf(clearance,gap-float(row.l)-0.35*maxf(0.0,speed_value-float(row.speed)))
		for other in rivals:
			var gap := track.station_gap(route_s,other.s)
			if gap>=-other.spec.size.z*0.5:
				clearance = minf(clearance,gap-other.spec.size.z*0.5-0.35*maxf(0.0,speed_value-other.pace))
	dipped.drive(dt,open_night,speed_value,clearance)
	car.show_main_beam(dipped.main_level)

func _cross_joint(before: float, after: float, dt: float, span: float, front: bool, offset: float) -> void:
	if after<=before:
		sound.approach_axle(front,-1.0,0.0,0.0)
		return
	var travel_rate := (after-before)/dt
	var skew := offset/travel_rate
	var joint := track.crossed_joint(before,after)
	if joint < 0:
		if sound.playback!=null:
			var horizon: float = 0.25+sound.output_lead_seconds
			var next := track.crossed_joint(after,after+travel_rate*horizon)
			var axle_interval: float = span/travel_rate
			# The presented axle travels between the previous and current physics poses.
			var presentation_delay := dt if car.is_physics_interpolated_and_enabled() else 0.0
			sound.approach_axle(front,next,(next-after)/travel_rate+presentation_delay,speed_value,axle_interval,skew)
		return
	var fraction := (joint-before)/(after-before)
	sound.strike_axle(front,elapsed+fraction*dt,speed_value,joint,skew)

func _event(t:String,d:float)->void:
	flash=t
	flash_left=d

func _cornering(dt: float, gas: float, brake: float, steer: float, curvature: float, locked_rear := 0.0, grip_limit := 10.5, bank := 0.0, digital_steer := false, handbrake := 0.0) -> void:
	var grip: float = car.spec.grip
	var assist := 1.0 if chase else 0.32
	var slip := maxf(0.0,tire_load-0.86)
	if digital_steer and handbrake==0.0 and absf(axle_slip.angle)<0.10:
		# A brief key press asks for a small correction. Holding it still
		# reaches full steering, and releasing it unloads the old side quickly.
		var build := lerpf(3.2,1.65,smoothstep(18.0,62.0,speed_value))
		if steer_echo*steer<0.0:
			steer_echo = move_toward(steer_echo,0.0,dt*6.5)
		else:
			steer_echo = move_toward(steer_echo,steer,dt*(6.5 if steer==0.0 else build))
	else:
		var turn_in := lerpf(8.0,15.0,handbrake)
		steer_echo = lerpf(steer_echo,steer,1.0-exp(-dt*turn_in))
	var lane_rate := lerpf(2.4,8.35,clampf(speed_value/73.0,0,1))*(0.92+(float(car.spec.turn)-1.0)*0.36)
	var steer_angle := atan2(steer_echo*lane_rate,maxf(speed_value,12.0))*smoothstep(0.0,8.0,speed_value)
	var response := (8.0+grip*0.45)/(1.0+slip)
	# Road-following assistance leaves part of the bend for the driver to steer.
	var road_yaw := curvature*speed_value*assist*(0.68+slip)*lerpf(0.50,1.0,gas)
	var desired_v := sin(steer_angle+road_yaw/response)*speed_value
	if rail.release_guide!=0.0:
		# On release, aim just inside the barrier. A deliberate steer away
		# retains the driver's full request, even during the first unwind tick.
		var wall := signf(rail.release_guide)
		if steer*wall<=0.0:
			var clear_speed := 2.4*absf(rail.release_guide)*smoothstep(0.0,8.0,speed_value)
			desired_v = wall*minf(-clear_speed,desired_v*wall)
	var previous_side_speed := lateral_v
	# Limit the tyre force during a reversal. Yaw follows the resulting
	# path, so the shell and camera cannot rotate ahead of the wheels.
	var side_grip := minf(8.8+0.33*grip,grip_limit)
	var force := side_grip*tanh((desired_v-lateral_v)*response/side_grip)
	var gravity_left := 9.81*sin(bank)
	force += axle_slip.advance(dt,speed_value,steer,(force-curvature*speed_value*speed_value)*cos(bank)+gravity_left,
		brakes.decel,locked_rear,grip_limit,car.front_station-car.rear_station,car.spec.balance,brakes.lateral,
		harbor_track.weather.local_film if track==harbor_track and harbor_track!=null else 0.0,steer_echo)/cos(bank)
	speed_value = maxf(0.0,speed_value-axle_slip.drag*dt)
	lateral_v = clampf(lateral_v+dt*force,-speed_value,speed_value)
	heading_offset = asin(clampf(lateral_v/maxf(speed_value,1.0),-0.7,0.7))
	# Steering into the bend adds tire load. Unwinding opens the exit radius.
	var steer_accel := (lateral_v-previous_side_speed)/dt
	lateral_acceleration = (curvature*speed_value*speed_value-steer_accel)*cos(bank)-gravity_left
	var demand := absf((curvature*speed_value*speed_value-0.28*steer_accel)*cos(bank)-gravity_left)
	var outside := signf(curvature)*(lateral+lateral_v*0.24)
	var edge_load := smoothstep(0.5,5.3,outside)*smoothstep(0.0014,0.0024,absf(curvature))
	var capacity := (13.0+grip)*lerpf(1.32,1.0,gas)*(1.0+0.15*brake)
	var load_target := assist*demand*(1.0+1.65*edge_load)/capacity
	var recovery := lerpf(5.0,1.9,gas) if tire_load>1.0 and load_target<tire_load else 4.0
	tire_load = lerpf(tire_load,load_target,1.0-exp(-dt*recovery))
	slip = maxf(0.0,tire_load-0.86)
	speed_value = maxf(0.0,speed_value-slip*dt*32.0)
	sound.scrub = clampf(maxf(maxf(slip,0.48*axle_slip.breakaway.x),maxf(axle_slip.scrub,brakes.scrub)),0.0,1.0)
	var spin_ratio := maxf(axle_slip.wheelspin.x,axle_slip.wheelspin.y)/maxf(5.0,speed_value)
	sound.driven_slip = smoothstep(0.07,0.24,spin_ratio)*(1.0-smoothstep(0.05,0.24,absf(axle_slip.angle)))
	sound.load_transfer = lateral_acceleration
	sound.shoulder_slip = axle_slip.shoulder_slip if track==harbor_track else 0.0

func _update_tyre_sound(depth_mm: Vector4) -> void:
	var along := axle_slip.wheelspin
	for axle in 2:
		along[axle] *= smoothstep(0.08,0.19,along[axle]/maxf(4.0,speed_value))
	for i in 4:
		var axle := i/2
		var locked := brakes.deficit[i]*smoothstep(0.08,0.19,brakes.wheel_slip[i])
		sound.longitudinal_shear[i] = maxf(along[axle],locked)
		sound.lateral_shear[i] = absf(car.tread_side_speed[i])*axle_slip.sliding_fraction[axle]
	sound.wheel_support = (car.suspension.normal_forces()-axle_slip.water_support).max(Vector4.ZERO)*(4.0/car.suspension.static_load.dot(Vector4.ONE))
	sound.wheel_water = (Vector4.ONE*harbor_track.weather.local_film+0.12*depth_mm).clamp(Vector4.ZERO,Vector4.ONE)

func _place(dt:float,brake:bool=false,look := 0.0)->void:
	if track==harbor_track:
		harbor_track.quay_transfer.place(elapsed)
		harbor_track.ferry.place(elapsed)
		harbor_track.railway.place(elapsed,route_s,dt,cockpit)
		traffic.driver_x = lateral
	car.body_slip = axle_slip.angle
	var live_rack := -axle_slip.roadwheel if track==harbor_track else NAN
	car.rear_lock = axle_slip.rear_lock
	car.wheelspin = axle_slip.wheelspin
	car.brake_slip = brakes.wheel_slip
	var angle := track.heading_at(route_s)-heading_offset-axle_slip.angle
	var at := track.point(route_s,lateral)
	var bed_frame := track.road_basis(route_s,lateral)
	var profile := track.vertical_profile(route_s)
	var crest_load := profile.z*speed_value*speed_value*cos(track.bank_at(route_s))
	if track==harbor_track and (car.sprung_z or cockpit):
		# Sight the driver's line about a second ahead, including an ongoing lane change.
		# Use the chord rather than rotating the eye to the future tangent.
		var station := route_s+clampf(speed_value*1.18,7.0,86.0)
		var lane := clampf(lateral+0.65*lateral_v,-5.1,5.1)
		var sight := (track.point(station,lane)-at).rotated(Vector3.UP,-angle)
		# Lead the bend relative to the direction of travel. When the rear
		# steps out the bonnet moves across the sightline to the exit.
		var line_heading := angle_difference(car.body_slip,atan2(-sight.x,-sight.z))
		var rolling := smoothstep(3.0,14.0,speed_value)
		var ahead := (car.body_slip+clampf(line_heading,-0.160,0.160))*rolling
		var follow_line := rolling*(1.0-absf(look)) if cockpit else rolling
		if cockpit:
			# The stick asks for a bearing in the cabin. At rest the driver's
			# natural sightline still leads the approaching bend.
			ahead = ahead*(1.0-absf(look))-deg_to_rad(68.0)*look
		# Fine pavement vibration is sampled along the driven line, in metres.
		var bed := sin(route_s*TAU/5.1)+0.48*sin((route_s+0.35*lateral)*TAU/7.8)
		var contact := maxf(axle_slip.scrub,brakes.scrub)
		var vibration := Vector2(sin(route_s*TAU/6.4)*contact*0.0025,bed*(0.0009+0.0014*contact)+brakes.pulse*0.00085)
		vibration *= smoothstep(5.0,43.0,speed_value)
		car.highway_pose(at,angle,speed_value,lean,steer_echo,brake,dt,lateral_acceleration+rail.seat_load+traffic.impact_load.x,ahead,vibration,bed_frame.y,Vector2(live_rack,NAN),traffic.impact_load.y,crest_load,follow_line)
	else:
		car.highway_pose(at,angle,speed_value,lean,steer_echo,brake,dt,lateral_acceleration+rail.seat_load+traffic.impact_load.x,0.0,Vector2.ZERO,bed_frame.y,Vector2(live_rack,NAN),traffic.impact_load.y,crest_load)
	# Translation follows the tyre path while the chassis can face across it.
	car.velocity = (bed_frame*Vector3.FORWARD.rotated(Vector3.UP,-heading_offset))*speed_value

func _cycle_camera() -> void:
	cockpit = hood and not cockpit and track==harbor_track
	hood = not hood or cockpit
	_update_camera(1.0,true)
	_update_hud()

func _update_camera(dt: float, snap: bool = false) -> void:
	var desired: Vector3
	var focus: Vector3
	var dock_run := driving and track==harbor_track
	var velocity_ratio := clampf(car.velocity.length()/82.0,0.0,1.0)
	var base := car.transform.basis
	if driving and not dock_run and not hood:
		base = Basis(Vector3.UP,track.heading_at(route_s)-heading_offset*0.32)
	if snap and (car.driver or car.club_rim):
		car.driver_view(cockpit)
	if snap:
		sound.cabin = cockpit
		_place_race_readouts()
	if corner_film.cursor>=0:
		desired = corner_film.camera_position(self)
		focus = car.coachwork.global_position + Vector3.UP*0.68
	elif cockpit:
		var head: Transform3D = car.driver.neck.global_transform
		desired = head*car.driver.EYES
		focus = desired-head.basis.z*16.0-head.basis.y*1.50
	elif driving and hood:
		desired = car.position - base.z*1.23 + Vector3.UP*1.20
		focus = car.position - base.z*14.0 + Vector3.UP*1.06
	elif dock_run:
		chase_camera.follow(dt,track,route_s,lateral,lateral_v,car,lateral_acceleration,traffic.active,rivals,snap)
		desired = chase_camera.eye
		focus = chase_camera.focus
	elif driving:
		desired = car.position + base.z*(5.0+velocity_ratio*1.25) + Vector3.UP*(2.08+velocity_ratio*.31)
		focus = car.position + Vector3.UP*0.78 - base.z*2.75
	else:
		var offset := Vector3(4.55,1.48,3.99) if garage_rear else Vector3(3.87,1.46,-4.53)
		desired = car.position + base*offset.rotated(Vector3.UP,garage_orbit)
		focus = car.position + Vector3.UP*0.70
	camera.position = desired if snap or hood or dock_run or corner_film.cursor>=0 else camera.position.lerp(desired,1.0-exp(-8.1*dt))
	var fov := (65.0+velocity_ratio*12.0) if driving else 46.0
	if corner_film.cursor>=0:
		fov = clampf(rad_to_deg(2.0*atan(4.0/maxf(1.0,desired.distance_to(focus)))),11.0,56.0)
	elif cockpit:
		fov = 58.0
	elif dock_run and not hood:
		fov = chase_camera.fov
	var chase_view := dock_run and not hood and corner_film.cursor<0
	camera.fov = fov if snap or chase_view else lerpf(camera.fov,fov,1.0-exp(-7.0*dt))
	camera.h_offset = 0.0 if driving else -1.32
	camera.look_at(focus,car.driver.neck.global_basis.y if cockpit else Vector3.UP)
	if snap:
		camera.reset_physics_interpolation()
		if cockpit:
			for reflection in car.club_mirrors:
				reflection.follow(reflection.glass.global_transform,camera.global_position)
		if dock_run:
			harbor_track.weather.last_view_time = -1.0
	if garage_light != null:
		garage_light.visible=not driving
		garage_light.position=car.position+base.x*2.6-base.z*3.5+Vector3.UP*4.8
		garage_light.look_at(car.position+Vector3.UP*0.28)
		var enclosure := 0.0
		if dock_run:
			harbor_track.light_tunnel(route_s)
			var shutter := 0.0 if finished else speed_value*Car.WheelExposure.EXPOSURE
			harbor_track.expose_road(shutter)
			harbor_track.reflect_wet_road(camera,route_s)
			if harbor_track.mirror!=null:
				if snap:
					harbor_track.mirror.eye.reset_physics_interpolation()
				if finished and not harbor_track.weather.sunny:
					harbor_track.mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
			enclosure = smoothstep(track.tunnel_start-4,track.tunnel_start+12,route_s) * (1.0-smoothstep(track.tunnel_end-12,track.tunnel_end+6,route_s))
		var moonlit: bool = dock_run and harbor_track.weather.after_dark
		# The radiance peaks in the port panoramas are 23–25 degrees west of
		# north. Match the direct highlight to the visible break in the cloud.
		if dock_run:
			var rain: float = harbor_track.weather.rainfall
			skylight.rotation_degrees = harbor_track.weather.light_rotation()
			skylight.light_color = harbor_track.weather.key_color(rain)
			skylight.light_specular = 0.32 if moonlit else lerpf(0.26,0.08,rain)
		else:
			skylight.rotation_degrees = Vector3(-42,-103,0)
			skylight.light_color = Color("#fff1d2")
			skylight.light_specular = 0.22
		fill_light.light_energy = lerpf(0.18 if moonlit else 0.54,0.10,enclosure) if driving else 0.22
		# Match the diffuse cabin and chassis fill to the two rows on
		# the tunnel shoulders. The sky takes over again at the mouth.
		var ambient := Color("#99b9e8")
		if dock_run and enclosure>0.0:
			var along: float = route_s-track.tunnel_start
			var amber := smoothstep(258.0,286.0,along)*(1.0-smoothstep(376.0,408.0,along))
			ambient = ambient.lerp(Color("#c9c5b9").lerp(Color("#f9b579"),amber),enclosure)
		environment.ambient_light_color = ambient
		if dock_run:
			var sunny: bool = harbor_track.weather.sunny
			var open_ambient := 0.82 if sunny else (0.16 if moonlit else 0.49)
			environment.ambient_light_energy = lerpf(open_ambient,0.27,enclosure)
			environment.fog_light_color = Color("#bacfdc") if sunny else (Color("#28334b") if moonlit else Color("#45576f"))
			environment.fog_density = 0.00068 if sunny else 0.00188
			var clear_key: float = harbor_track.weather.direct_light(camera.global_position,elapsed)
			skylight.light_energy = harbor_track.weather.key_energy()*clear_key
			RenderingServer.global_shader_parameter_set("port_key_fraction",Vector2(clear_key,float(moonlit)))
		else:
			environment.ambient_light_energy = 0.85
			skylight.light_energy = 0.65
		dipped.use(car.coachwork,dock_run,car.spec.head,0.156 if picked==2 else 0.0)
		car_light.visible = driving and not dock_run
		skylight.shadow_opacity = 1.0

func _place_race_readouts() -> void:
	# Leave the interior mirror unobstructed. Fits below the route bar,
	# with the music control alongside it above the A-pillar.
	for label: Label in [dash,race_info]:
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT if cockpit else Control.PRESET_TOP_LEFT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if cockpit else HORIZONTAL_ALIGNMENT_LEFT
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN if cockpit else Control.GROW_DIRECTION_END
		label.add_theme_font_size_override("font_size",18 if cockpit else (20 if label==dash else 22))
		label.offset_left = -435.0 if cockpit else 33.0
		label.offset_right = -35.0 if cockpit else 433.0
	dash.position.y = map.offset_bottom+8.0 if cockpit else 22.0
	standings.dock(cockpit,dash.position.y+(29.0 if cockpit else 33.0))
	music_label.offset_left = -514.0 if cockpit else -290.0
	music_label.offset_right = -259.0 if cockpit else -35.0
	music_label.position.y = 34.0 if cockpit else map.offset_bottom+10.0

func _update_hud() -> void:
	countdown.visible = chase and driving and not launch and not finished and starting_lights!=null and starting_lights.stage>=0 and elapsed<1.0 and corner_film.cursor<0
	if countdown.visible:
		var stage := starting_lights.stage
		countdown.text = str(stage) if stage>0 else tr("GO!")
		countdown.modulate = Color.WHITE if stage>0 else Color("#73ffac")
	menu.visible=not driving and not garage_panel.visible
	title_grad.visible=not driving
	result.visible=driving and finished and corner_film.cursor<0
	watch_corner.visible = finished and corner_film.frames.size()>=2
	end_film.visible = corner_film.cursor>=0
	meta.visible=driving and not cockpit
	dial.visible=driving and not cockpit
	sound.on=driving and not finished and launch==null
	var kmh:=speed_value*3.6
	var gear := transmission.gear
	sound.rpm = transmission.rpm
	sound.terminal_load = smoothstep(0.935,0.996,speed_value/car.spec.top) if gear==6 else 0.0
	if car.gauges:
		var plate := maxf(sound.throttle,transmission.rev_match)
		var revs := preload("res://exhaust_recordings.gd").crank_rpm(car.spec.voice,transmission.rpm)
		var speed_scale: float = 300.0 if car.sprung_z else car.CLUB_SPEED_SCALES[picked-1]
		var tach_scale := 8000.0 if picked<2 else 9000.0
		var lateral_g := (absf(lateral_acceleration) if car.sprung_z else lateral_acceleration)/14.71
		car.gauges.set_shader_parameter("main_dials",Vector3(kmh/speed_scale,revs/tach_scale,gear))
		car.gauges.set_shader_parameter("center_dials",Vector3(fmod(elapsed,60.0)/60.0,plate,lateral_g))
		if car.r32_instruments:
			car.gauges.set_shader_parameter("auxiliary",car.r32_instruments.needles())
	sound.rev_match = transmission.rev_match
	sound.road_speed = speed_value/80.0
	sound.air_pressure = vehicle_wake.pressure
	sound.wake_shear = vehicle_wake.shear
	sound.listener_x = lateral
	# The open mouth occupies more of the acoustic field well before the rear axle clears it.
	sound.enclosed = smoothstep(track.tunnel_start-9,track.tunnel_start+20,route_s)*(1.0-smoothstep(track.tunnel_end-28,track.tunnel_end+7,route_s)) if driving else 0.0
	sound.in_port = driving and track==harbor_track
	if sound.in_port:
		var forward := -car.global_basis.z
		var ear_s := route_s+(camera.global_position-car.global_position).dot(forward)
		sound.tunnel_path = Vector4(route_s-car.spec.size.z*0.5,ear_s,track.tunnel_start,track.tunnel_end)
		sound.wall_profile = harbor_track.acoustic_walls(route_s)
		# The spray blows inland. A wing wall shelters the matching window first.
		var upwind := car.global_basis.x.dot(Vector3(-1.1,0,-0.9).normalized())
		var exposure: Vector2 = Vector2(1.0-sound.wall_profile.z,1.0-sound.wall_profile.w)*(1.0-sound.enclosed)
		sound.port_air = exposure*Vector2(1.0-0.31*upwind,1.0+0.31*upwind)
	else:
		sound.wall_profile = Vector4(7.08,7.08,sound.enclosed,sound.enclosed)
		sound.port_air = Vector2.ZERO
	sound.tunnel = driving and route_s >= track.tunnel_start and route_s < track.tunnel_end
	dial.amount=sound.rpm*0.81+0.12
	dial.queue_redraw()
	meta.text="G%d   /   KM/H" % gear
	_update_radio()
	dash.visible=driving
	foot.visible=driving and not finished and elapsed<6.0
	speed.visible=driving and not cockpit
	map.visible=driving
	standings.visible = driving and chase and not finished and not launch and corner_film.cursor<0
	if driving:
		foot.text = tr("RT Throttle   LT Brake   A Handbrake   Left stick Steer   Y Camera") if using_pad else tr("WASD / arrows Drive   Shift Handbrake   C Camera   R Restart   Esc Garage")
		if cockpit:
			foot.text = tr("RT Throttle   LT Brake   Left stick Steer   Right stick Look   Y Camera") if using_pad else tr("WASD Drive   Q / E Look   Shift Handbrake   C Camera")
		var section := track.section_name(route_s)
		dash.text=tr("%s   /   %.2f km\n%.2f s    Close passes %d    Hits %d\n%s") % [section,maxf(0.0,track.finish_line-route_s)/1000.0,elapsed,near,hits,flash if flash_left>0 else ""]
		if track==harbor_track:
			dash.text = "%s    %.2f km    /    %.2f s" % [section,maxf(0.0,track.finish_line-route_s)/1000.0,elapsed]
			if chase:
				var lap := clampi(1+floori((race_station-START)/track.length),1,race_laps)
				dash.text = tr("%s    Lap %d/%d    %.2f s") % [section,lap,race_laps,elapsed]
			elif track.free_drive:
				dash.text = tr("%s    Lap %d   ·   %.2f km driven") % [section,free_lap,free_distance/1000.0]
			if not chase and flash_left>0.0:
				dash.text += "\n"+flash
		speed.text="%03d" % roundi(kmh)
		map.progress=route_s/track.length if track.is_circuit else clampf((route_s-START)/(track.finish_line-START),0.0,1.0)
		map.rival_progress.resize(rivals.size())
		for i in rivals.size(): map.rival_progress[i] = rivals[i].s/track.length
		map.queue_redraw()
		var notes := PackedStringArray()
		if chase:
			standings.mark_rivals(rivals,camera,standings.is_visible_in_tree())
			if flash_left>0.0: notes.append(flash)
			var cue := track.race_cue(route_s)
			if not cue.is_empty(): notes.append(cue)
		if ghost_owner>=0:
			notes.append(tr("Course best · %s   %.2f s") % [profiles.driver_name(ghost_owner),replay.opponent[-1].x])
		race_info.position.y = standings.offset_bottom+6.0 if chase else dash.position.y+dash.get_minimum_size().y+8.0
		race_info.text = "\n".join(notes)
		if finished:
			var title := tr("Run complete")
			if chase:
				title = tr("You win!") if won else tr("Finished %d/%d") % [standings.place,standings.order.size()]
			var best := profiles.best(profiles.driver,run_key)
			var detail := tr("Clean passes %d   Close passes %d   Hits %d") % [passed,near,hits]
			if chase:
				var leader := standings.order[1 if won else 0] as Rival
				var margin := tr("Won by %d m") % roundi(maxf(0.0,race_station-leader.race_station)) if won else tr("%s wins by %.2f s") % [tr(leader.spec.name),elapsed-leader.finish_time]
				detail = margin+"    "+detail
			if ghost_owner >= 0:
				var difference := elapsed - replay.opponent[-1].x
				var comparison := tr("Beat %s’s ghost by %.2f s") if difference<=0 else tr("Behind %s’s ghost by %.2f s")
				detail += "\n" + comparison % [profiles.driver_name(ghost_owner),absf(difference)]
			if unlocked_paint:
				detail += "\n" + tr("First win · Midnight Purple unlocked")
			var record_text := tr("New personal best") if personal_best else tr("Personal best %.2f s") % best.time
			if not profiles.saved_ok:
				record_text = tr("Run recorded · Save failed")
			retry.text = tr("Race Again    A / Start") if using_pad else tr("Race Again    ↵ / R")
			result_labels.text = tr("%s\n%.2f s    %s\n%s") % [title,elapsed,record_text,detail]

	race_info.visible = driving and not finished and not race_info.text.is_empty()
	if corner_film.cursor>=0:
		for item in [speed,dash,meta,dial,foot,map,race_info,music_label]:
			item.hide()
	else:
		music_label.show()
