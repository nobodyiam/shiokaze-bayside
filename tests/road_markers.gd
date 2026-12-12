extends SceneTree
## Read the production sign and pavement with a real perspective camera.
const Board = preload("res://bend_chevron.gd")
const Lamps = preload("res://s30_headlamps.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failed = true
		push_error(label)

func photo() -> Image:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func luminance(pic: Image, camera: Camera3D, at: Vector3) -> float:
	var pixel := Vector2i(camera.unproject_position(at).round())
	var rgb := pic.get_pixelv(pixel)
	return rgb.get_luminance() if root.use_hdr_2d else rgb.srgb_to_linear().get_luminance()

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size = Vector2i(1280,720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.use_hdr_2d = RenderingServer.get_current_rendering_method()!="gl_compatibility"
	var bay := Node3D.new()
	bay.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(bay)
	var camera := Camera3D.new()
	bay.add_child(camera)
	camera.fov = 6.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var lamps := Lamps.new()
	var car := MeshInstance3D.new()
	bay.add_child(car)
	bay.add_child(lamps)
	var board := MeshInstance3D.new()
	board.mesh = Board.mesh()
	bay.add_child(board)
	board.position = Vector3(0,0.12,-32.0)
	var white := board.position+Vector3(0.31,0.05,0)
	var arrow := board.position+Vector3(-0.15,0.05,0)
	camera.position = Vector3(Lamps.OPTIC.x,1.05,0.0)
	camera.look_at(board.position)
	lamps.use(car,true)
	# Keep the photometer in range at this deliberately low mounting height.
	RenderingServer.global_shader_parameter_set("s30_dipped_power",3.0)
	var bright := await photo()
	var close := luminance(bright,camera,white)
	var ink := luminance(bright,camera,arrow)
	check(close>0.04 and ink<close*0.52,"the ink and retroreflective sheeting remain distinct under the dipped beams")
	board.mesh = Board.mesh(-1.0)
	# Keep the illuminated point fixed as the print changes from ink to foil.
	# The two sides of the board receive different parts of the dipped beam.
	check(luminance(await photo(),camera,arrow)>maxf(0.04,ink*3.0),"the right-turn installation reverses the printed arrow")
	board.mesh = Board.mesh()
	camera.position.x = 5.0
	camera.look_at(board.position)
	var away := luminance(await photo(),camera,white)
	check(away<close*0.35,"moving the observer away from the headlamps reduces the sheet return")
	camera.position.x = Lamps.OPTIC.x
	camera.look_at(board.position)
	var shield := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.32,2.0,0.16)
	shield.mesh = box
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	bay.add_child(shield)
	shield.add_to_group("port_lamp_occluder")
	# At the midpoint cover one lens's path to the exact sampled point.
	shield.position = (white+Vector3(Lamps.OPTIC.x,Lamps.OPTIC.y,Lamps.OPTIC.z))*0.5
	var far_only := luminance(await photo(),camera,white)
	shield.position.x -= Lamps.OPTIC.x
	var near_only := luminance(await photo(),camera,white)
	print("Sign return, both / near / far / off-axis: ",[close,near_only,far_only,away])
	check(near_only>far_only*1.35 and close>near_only*1.05 and far_only>0.003,
		"each occluded lamp removes its own angular return at the right-hand driving seat")
	board.position = Vector3(0,1.35,-122.0)
	white = board.position+Vector3(0.31,0.05,0)
	camera.look_at(board.position)
	box.size = Vector3(3.0,3.5,1.2)
	shield.position = Vector3(8.0,1.0,-102.0)
	RenderingServer.global_shader_parameter_set("s30_dipped_power",700.0)
	var distant := luminance(await photo(),camera,white)
	shield.position.x = 0.0
	var shadow := luminance(await photo(),camera,white)
	print("Sheet at 120 m, clear / shielded: ",[distant,shadow])
	check(distant>0.02 and shadow<0.03*distant,"beyond the diffuse road wash a 120 m sign still responds to the lamps and intervening traffic")
	shield.position.x = 8.0
	board.position.y = 1.65
	white = board.position+Vector3(0.31,0.05,0)
	camera.look_at(board.position)
	# Keep both measurements below camera saturation, with the sign above
	# the dipped cutoff. Sample the identical printed patch in both shots.
	RenderingServer.global_shader_parameter_set("s30_dipped_power",85.0)
	var low := luminance(await photo(),camera,white)
	lamps.set_level(1.0)
	var main_view := await photo()
	var high := luminance(main_view,camera,white)
	var red := luminance(main_view,camera,board.position+Vector3(-0.15,0.05,0))
	shield.position.x = 0.0
	var blocked := luminance(await photo(),camera,white)
	check(high>0.08 and high>low*3.0 and blocked<high*0.04,
		"at 120 m the main beam returns from a high-mounted sign and respects an intervening vehicle")
	check(red<high*0.18,"the opaque printed arrow stays legible against the beaded backing under main beam")
	print("120 m high-mounted sheet, dipped / main / ink / blocked: %.4f / %.4f / %.4f / %.4f"%[low,high,red,blocked])
	shield.position.x = 8.0
	lamps.use(car,false)
	check(luminance(await photo(),camera,white)<0.002,"a passive board stays dark without illumination")
	bay.free()
	await check_paint()
	# Let the audio thread retire the whole grid before freeing the server.
	await create_timer(0.42,true,false,true).timeout
	quit(1 if failed else 0)

func check_paint() -> void:
	var game = load("res://game.tscn").instantiate()
	game.profiles.path = "user://road-marker-test-%d.save"%OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".old"
	game.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(game)
	while game.profiles.current().port_weather!=game.Profiles.Weather.NIGHT:
		game.time_button.pressed.emit()
	game.primed_port_modes[Vector3i(game.picked,1,1)] = true
	await game._start_harbor()
	game._cycle_camera()
	game._cycle_camera()
	game.set_physics_process(false)
	check_beam_assist(game)
	game.menu.get_parent().hide()
	game.route_s = 1723.0
	game.lateral = -2.0
	game.speed_value = 48.0
	game._place(0.0)
	game._update_camera(0.0,true)
	game._update_hud()
	game.dipped.sync()
	var returns := PackedFloat32Array()
	var lowest := INF
	for water: float in [0.0,1.0]:
		game.track.pavement.set_shader_parameter("retained_water",water)
		RenderingServer.global_shader_parameter_set("s30_dipped_power",0.0)
		var unlit := await photo()
		RenderingServer.global_shader_parameter_set("s30_dipped_power",700.0)
		var lit := await photo()
		var energy := 0.0
		# Compare the same pixels on whole painted dashes ahead of the car.
		for s in range(1737,1764):
			if s%12<1 or s%12>6:
				continue
			for x: float in [-1.85,1.85]:
				var road: Vector3 = game.track.point(s,x)
				var gain := luminance(lit,game.camera,road)-luminance(unlit,game.camera,road)
				energy += gain
				lowest = minf(lowest,gain)
		returns.append(energy)
	print("Road marking return, dry / wet: ",returns," minimum lit-minus-unlit ",lowest)
	check(returns[0]>0.20 and lowest>=-0.005,"extinguishing the beams never brightens the sampled lane markings")
	check(returns[1]>0.01 and returns[1]<returns[0]*0.75,"flooding the same marked pavement attenuates its headlamp return")
	DirAccess.remove_absolute(game.profiles.path)
	game.queue_free()
	await process_frame

func check_beam_assist(game) -> void:
	game._restart(1740.0)
	game.speed_value = 40.0
	for other in game.rivals: other.s = game.route_s-24.0
	# Stations on the far side of the loop can be negative relative to
	# this driver. Place the whole fleet beyond the test stretch.
	for row: Dictionary in game.traffic.active: row.s = game.route_s+3000.0+row.slot*10.0
	for i in 80: game._drive_headlamps(1.0/60.0)
	check(game.dipped.main_level==1.0 and game.car.gauges.get_shader_parameter("main_beam")==1.0,
		"the night driver selects the main beam on open road and lights the instrument telltale")
	game.rivals.back().s = game.route_s+130.0
	for i in 15: game._drive_headlamps(1.0/60.0)
	check(game.dipped.main_level==0.0,"approaching the rival drops the beam")
	game.rivals.back().s = game.route_s-20.0
	for i in 20: game._drive_headlamps(1.0/60.0)
	check(game.dipped.main_level==0.0,"a short gap between vehicles does not flash the lights")
	for i in 60: game._drive_headlamps(1.0/60.0)
	var van: Dictionary = game.traffic.active.front()
	van.s = game.route_s+75.0
	for i in 15: game._drive_headlamps(1.0/60.0)
	check(game.dipped.main_level==0.0,"ordinary traffic receives the same dipped beam as a racing rival")
	for s: float in [game.track.tunnel_start-12.0,game.track.tunnel_end-5.0]:
		game.route_s = s
		for i in 90: game._drive_headlamps(1.0/60.0)
		check(game.dipped.main_level==0.0,"the driver stays on dipped lights inside and on approach to the bore")
	game._restart(1723.0)
