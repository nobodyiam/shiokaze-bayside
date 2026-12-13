extends SceneTree
## Capture the real port renderer or drive with a live lighting switch.
var game
var output: String
var car_index := 0
var failed := false
var args := OS.get_cmdline_user_args()
var closing := false

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	seed(4172)
	if args.size()<2 or not DirAccess.dir_exists_absolute(args[0]):
		push_error("Expected an output directory and car index")
		quit(1)
		return
	output = args[0]
	car_index = int(args[1])
	if not args[1].is_valid_int() or car_index<0 or car_index>=5:
		push_error("The car index must be 0 to 4")
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1600,900)
	game = load("res://game.tscn").instantiate()
	game.port_finish.enabled = "--off" not in args
	game.profiles.path = output.path_join("capture-%d.save"%OS.get_process_id())
	game.profiles.legacy_path = game.profiles.path+".old"
	game.display_settings_path = game.profiles.path+".cfg"
	if "--play" not in args: game.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(game)
	game._select(car_index)
	var mode := 1 if "--night" in args else (2 if "--sunny" in args else 0)
	game.profiles.current().port_weather = mode
	game.primed_port_modes[game._port_mode("--race" in args,mode)] = true
	await game._start_harbor("--race" in args)
	if "--play" in args:
		await play_preview()
		await finish_trial()
		return
	game.set_physics_process(false)
	game.menu.get_parent().hide()
	game.traffic.hide()
	game.replay.hide()
	game.music.stop()
	game.sound.stop()
	game.sound.set_process(false)
	var poses := [
		["body",945.,2,8.,Vector3(-3.35,1.17,-4.18),Vector3(0,0.61,-0.25),31.0],
		["rear",1744.,0,29.,Vector3(3.42,1.08,4.27),Vector3(0,0.60,0.1),31.0],
		["sunny",1781.,2,26.,Vector3(-3.24,1.08,4.46),Vector3(0,0.65,0.0),29.0],
		["paint",1184.,0,28.,Vector3(-2.10,1.34,-3.19),Vector3(-0.2,0.7,-0.65),30.0],
		["race",866.,0,6.],
		["tunnel",1656.,0,31.],
		["wall",1668.,0,31.,Vector3(2.4,1.85,4.0),Vector3(6.6,2.1,-3.0),50.0],
		["asphalt",1840.,2,30.,Vector3(-1.32,0.37,2.4),Vector3(-1.30,0.16,0.92),46.0],
		["rain",1688.,0,18.,Vector3(-2.61,0.70,3.56),Vector3(-0.15,0.34,0.23),42.0],
		["sky",820.,0,13.,Vector3(0,4.9,0),Vector3(-16,9.3,-16),40.0],
		["clouds",782.,0,218.,Vector3(0,5.4,0),Vector3(15,14,-20),51.0],
		["quay",1720.,0,22.],
		["concrete",1206.,2,30.,Vector3(3.2,1.43,2.4),Vector3(7.7,1.7,-2.77),47.0],
		["night",1734.,1,41.],
		["moon",1666.,1,40.],
		["cockpit",944.,0,28.],
	]
	if car_index>0: poses = poses.slice(0,3)
	if "--detail" in args:
		poses.append(["dash",944.,2,28.,Vector3(0.10,1.14,0.44),Vector3(0.12,0.89,-0.25),47.0])
	if "--bench" in args and car_index==0: poses = [poses[4],poses[5],poses[8]]
	if "--only" in args:
		var only := args[args.find("--only")+1].split(",")
		poses = poses.filter(func(p): return p[0] in only)
	if "--drive" in args:
		await drive()
	elif poses.is_empty():
		push_error("No matching shots")
		failed = true
	else:
		for pose: Array in poses:
			await shot(pose)
	await finish_trial()

func finish_trial() -> void:
	var profile: String = game.profiles.path
	if "--play" in args:
		game.set_physics_process(false)
		game.music.stop()
		game.sound.stop()
		game.sound.set_process(false)
	# Stop the windscreen and the four door players while the audio server
	# is still advancing. The last pose often ends in the cockpit.
	if game.cockpit:
		game.car.driver_view(false)
	if game.cockpit or "--play" in args:
		var release := Time.get_ticks_msec()+180
		while Time.get_ticks_msec()<release: await process_frame
	game.free()
	for filename in [profile,profile+".old",profile+".cfg"]:
		if FileAccess.file_exists(filename): DirAccess.remove_absolute(filename)
	await process_frame
	quit(1 if failed else 0)

func play_preview() -> void:
	auto_accept_quit = false
	root.close_requested.connect(func(): closing = true)
	var held := false
	var first := true
	while game.driving and not closing:
		var down := Input.is_key_pressed(KEY_F8)
		var toggled := down and not held
		if toggled: game.port_finish.enabled = not game.port_finish.enabled
		if first or toggled:
			var version := "Cinema" if game.port_finish.enabled else "Lighting off"
			root.title = "Shiokaze Bayside   /   %s   ·   F8  A/B   ·   Esc  Quit"%version
			print(root.title)
			first = false
		held = down
		await process_frame

func shot(pose: Array) -> void:
	var road = game.harbor_track
	game.elapsed = pose[3]
	game.route_s = pose[1]
	game.lateral = 0.0
	game.cockpit = pose[0] in ["cockpit","dash"]
	game.hood = game.cockpit
	game.speed_value = 40.0 if pose.size()==4 else 0.0
	road.set_weather(pose[2],game.port_sky.sky_material)
	road.weather.reset()
	game._place(0.0)
	game._update_camera(1.0,true)
	road.weather.advance(0.0,game.elapsed,game.route_s,road,game.car,[],game.camera)
	game._update_camera(1.0,true)
	# Isolate one contribution on identical fixed-camera takes. These flags
	# only affect stills, not the normal game or live F8 preview.
	if "--without-grade" in args:
		game.environment.adjustment_enabled = false
	if "--without-fill" in args:
		var dark := PackedVector3Array()
		dark.resize(6)
		for vehicle in [game.car]+game.rivals:
			if vehicle.port_paint: vehicle.port_paint.set_shader_parameter("port_bounce",dark)
	if "--without-ao" in args:
		RenderingServer.global_shader_parameter_set(&"port_detail",0.0)
	var cam: Camera3D = game.camera
	if pose.size()>4:
		cam.global_position = game.car.global_transform*pose[4]
		cam.look_at(game.car.global_transform*pose[5])
		cam.fov = pose[6]
	if pose[0]=="quay":
		var hull: Node3D = road.find_child("CommercialBerth",true,false).vessel
		cam.global_position = hull.global_transform*Vector3(25.0,5.8,94.0)
		cam.look_at(hull.global_transform*Vector3(0.0,0.6,0.0))
		cam.fov = 34.0
	road.reflect_wet_road(cam,game.route_s)
	for tick in 12:
		await process_frame
		await RenderingServer.frame_post_draw
	var filename := "%s-%d"%[pose[0],car_index]
	if "--bench" in args:
		var times: Array[float] = []
		for tick in 100:
			var start := Time.get_ticks_usec()
			await process_frame
			await RenderingServer.frame_post_draw
			times.append((Time.get_ticks_usec()-start)*0.001)
		print("TIMES ",filename," ",JSON.stringify(times))
		return
	save_frame(filename)
	print(filename," ",root.size)

func save_frame(filename: String) -> void:
	var screen := root.get_texture().get_image()
	var path := output.path_join(filename)
	if screen.get_size()!=Vector2i(1600,900):
		push_error("Invalid capture "+filename+" "+str(screen.get_size()))
		failed = true
		return
	if root.use_hdr_2d:
		# This is the linear viewport before the final display transfer. Keep all
		# half-float values until display.py converts them to 8-bit sRGB.
		screen.convert(Image.FORMAT_RGBAH)
		var file := FileAccess.open(path+".rgba16f",FileAccess.WRITE)
		if file and file.store_buffer(screen.get_data()): return
	elif screen.save_png(path+".png")==OK:
		return
	push_error("Could not save frame "+filename)
	failed = true

func drive() -> void:
	# The same centreline, shutter speed, day phase and clock for every pass.
	# Step the game camera and the weather simulation. Do not record user input.
	var road = game.harbor_track
	var frame := 0
	var dt := 1.0/30.0
	for section in [[778.0,0,4.0,45.0,false],[1575.0,0,28.0,42.0,false],
			[1660.0,1,39.0,39.0,false],[821.0,0,23.0,44.0,true]]:
		game.cockpit = section[4]
		game.hood = game.cockpit
		game.speed_value = section[3]
		game.lateral = 0.0
		road.set_weather(section[1],game.port_sky.sky_material)
		road.weather.reset()
		for tick in range(-12,120):
			game.elapsed = section[2]+dt*tick
			game.route_s = section[0]+dt*tick*game.speed_value
			game._place(dt)
			game._drive_headlamps(dt)
			game._update_camera(dt,tick==-12)
			road.weather.advance(dt,game.elapsed,game.route_s,road,game.car,[],game.camera)
			await process_frame
			await RenderingServer.frame_post_draw
			if tick<0: continue
			save_frame("%04d"%frame)
			if failed: return
			frame += 1
		print("Drive frames ",frame)
