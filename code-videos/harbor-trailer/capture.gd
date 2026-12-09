extends SceneTree
## Capture the harbor trailer shots with Godot's fixed-frame movie writer.
const Pilot = preload("res://tests/pilot.gd")
const DT := 1.0 / 60.0
const LEAD_LANE := -1.6
var game
var pilot := Pilot.new()
var shot: String
var take_frames: int
const STARTS := {"tunnel":1490.0, "bend":1750.0, "bridge":550.0, "cockpit":730.0, "exit":1530.0, "night":1820.0}
var tick := 0

func _initialize() -> void: call_deferred("_start")

func _start() -> void:
	shot = OS.get_cmdline_user_args()[0]
	take_frames = OS.get_cmdline_user_args()[1].to_int()
	seed(20261209)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	game = preload("res://game.tscn").instantiate()
	game.profiles.path = OS.get_temp_dir()+"/harbor-trailer-"+str(OS.get_process_id())+".save"
	game.profiles.legacy_path = game.profiles.path+".old"
	game.display_settings_path = game.profiles.path+".display"
	root.add_child(game)
	game.music_on = false
	game.music.stop()
	game.profiles.current().garage[0] = {"paint":2,"rim":1,"tune":1}
	var weather: int = game.Profiles.Weather.NIGHT if shot in ["exit","night"] else game.Profiles.Weather.DUSK
	game.profiles.current().port_weather = weather
	game._select(2 if shot == "cockpit" else 0)
	game.primed_port_modes[game._port_mode(true,weather)] = true
	await game._start_harbor(true)
	var start: float = STARTS[shot]
	game._restart(start)
	game.set_physics_process(false)
	game.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	game.speed_value = 40.0 if shot == "tunnel" else 37.5
	game.lateral = LEAD_LANE
	game.transmission.reset(game.speed_value,game.car.spec.top)
	game._place(0)
	if shot == "cockpit":
		game._cycle_camera()
		game._cycle_camera()
	game.starting_lights.hide()
	game.menu.get_parent().hide()
	game.replay.nameplate.hide()
	for i in game.rivals.size():
		var rival = game.rivals[i]
		rival.tag.hide()
		# The white R32 holds the outside lane as the red Z takes the inside.
		var featured: bool = rival.garage_index==(0 if shot == "cockpit" else 2)
		var offset: float = {"tunnel":-5.0,"bend":3.0,"bridge":-13.0,"cockpit":19.0,"exit":8.0,"night":4.0}[shot]
		rival.s = start+offset if featured else start-140.0-12.0*i
		rival.x = 2.45
		rival.target_lane = 1
		rival.pace = game.speed_value-1.6 if featured else 33.0
		rival.gearbox.reset(rival.pace,rival.spec.top)
	for traffic_car in game.traffic.active:
		traffic_car.s = fposmod(start-230.0-15.0*traffic_car.slot,game.track.length)
	game.sound.on = true
	_camera(-0.5)
	print("TAKE PIXELS ",root.size)
	physics_frame.connect(_step)

func _step() -> void:
	game._run_step(DT,0.93,0.0,pilot.hold_lane(game,LEAD_LANE))
	var seconds := (tick-48)*DT
	_camera(seconds)
	if tick==48: print("TAKE FIRST FRAME ",Engine.get_process_frames())
	tick+=1
	if tick>=48+take_frames*2+12:
		physics_frame.disconnect(_step)
		call_deferred("_finish")

func _finish() -> void:
	var save: String = game.profiles.path
	game.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(save): DirAccess.remove_absolute(save)
	quit()

func _camera(t: float) -> void:
	var road = game.track
	var s: float = game.route_s
	var eye: Vector3
	var aim: Vector3
	if shot == "cockpit":
		return # The normal driving update already placed the head, hands and mirrors.
	if shot == "tunnel":
		# A low camera car tracks backwards relative to the pair. Both headlights
		# are in view before the Z fills the frame and passes on the right.
		var gap := 15.0-9.4*t
		eye = road.point(s+gap,-3.95,0.54)
		aim = road.point(s+0.6,lerpf(-0.15,LEAD_LANE,smoothstep(0.0,1.3,t)),0.80)
		game.camera.fov = 40.0+9.0*smoothstep(0.75,1.8,t)
	elif shot == "bend":
		eye = road.point(s-8.8+0.65*t,-3.35+0.85*t,1.15+0.22*t)
		aim = road.point(s+2.7,0.05,0.74)
		game.camera.fov = 43.0
	elif shot == "bridge":
		var lift := smoothstep(0.0,5.0,t)
		eye = road.point(s-7.5-6.0*lift,-4.7+2.2*lift,1.8+3.1*lift)
		aim = road.point(s+3.5+4.0*lift,0.2,0.75)
		game.camera.fov = 46.0
	elif shot == "exit":
		eye = road.point(s-6.8,-2.9+0.25*t,0.78+0.1*t)
		aim = road.point(s+3.0,0.3,0.78)
		game.camera.fov = 44.0
	else:
		var pullback := maxf(t,0.0)
		eye = road.point(s-8.0-11.0*pullback,3.8,1.35)
		aim = road.point(s+1.5,-1.0,1.0)
		game.camera.fov = 40.0
	game.camera.global_position = eye
	game.camera.look_at(aim,Vector3.UP)
	game.harbor_track.reflect_wet_road(game.camera)
