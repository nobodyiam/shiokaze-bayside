extends SceneTree
## Three repeatable rolling starts, GPU presentation plus two 60 Hz simulation
## ticks per frame. Use --fixed-fps 30 --disable-vsync --audio-driver Dummy.
const DT := 1.0/60.0
const Pilot = preload("res://tests/pilot.gd")
var game

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1600,900)
	var args := OS.get_cmdline_user_args()
	for segment in [[706.0,0,0],[1580.0,0,2],[1695.0,1,0]]:
		seed(82651)
		var mode: int = segment[1]
		var car_id: int = segment[2]
		game = preload("res://game.tscn").instantiate()
		if "port_finish" in game: game.port_finish.enabled = "--off" not in args
		var temporary := OS.get_temp_dir().path_join("harbor-bench-%d.save"%OS.get_process_id())
		game.profiles.path = temporary
		game.profiles.legacy_path = temporary+".old"
		game.display_settings_path = temporary+".display"
		game.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(game)
		game.set_physics_process(false)
		game.profiles.current().port_weather = mode
		game._select(car_id)
		game.primed_port_modes[game._port_mode(true,mode)] = true
		await game._start_harbor(true)
		game._restart(segment[0])
		game.speed_value = 41.0
		game.transmission.reset(game.speed_value,game.car.spec.top)
		game.music.stop()
		game.starting_lights.hide()
		for i in game.rivals.size():
			var rival = game.rivals[i]
			if "--no-rect-halos" in args and rival.head_glow and not rival.head_cover:
				rival.head_glow.hide()
			rival.s = segment[0] + [10.0,22.0,52.0,75.0][i]
			rival.pace = 39.0
			rival.gearbox.reset(rival.pace,rival.spec.top)
		var pilot := Pilot.new()
		var times := PackedFloat64Array()
		for frame in range(-25,150):
			var start := Time.get_ticks_usec()
			for step in 2:
				var controls := pilot.pedals(game)
				game._run_step(DT,controls.x,controls.y,pilot.hold_lane(game,-1.5))
			await process_frame
			await RenderingServer.frame_post_draw
			if frame>=0: times.append((Time.get_ticks_usec()-start)*0.001)
		print("RACE ",JSON.stringify({"s":segment[0],"car":car_id,"mode":mode,
			"finish":game.route_s,"speed":game.speed_value,"rivals":game.rivals.size(),
			"traffic":game.traffic.active.size(),"ms":Array(times)}))
		game._back_to_garage()
		game.process_mode = Node.PROCESS_MODE_DISABLED
		for kind in ["AudioStreamPlayer","AudioStreamPlayer3D","AudioStreamPlayer2D"]:
			for speaker in game.find_children("*",kind,true,false):
				speaker.stop()
		# Allow the audio server to consume the final stop commands before
		# the next run replaces the scene and its per-wheel sound banks.
		var release := Time.get_ticks_msec()+220
		while Time.get_ticks_msec()<release: await process_frame
		game.free()
		for file in [temporary,temporary+".old",temporary+".display"]:
			if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
		await process_frame
	quit()
