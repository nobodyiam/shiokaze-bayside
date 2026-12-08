extends SceneTree
## Orthographic colour and coverage of the real bridge and the complete
## consist, for parallax on port paint and glass. Pass an output directory.
var gate := SubViewport.new()
var camera := Camera3D.new()
var rail
var game
const WIDTH := 1024

func _initialize() -> void:
	call_deferred("_bake")

func _view(height: int, centre: Vector3, from: Vector3, up: Vector3, width_m: float) -> Image:
	gate.size = Vector2i(WIDTH,height)
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.set_orthogonal(width_m,0.2,420.0)
	var world: Transform3D = rail.global_transform
	camera.look_at_from_position(world*(centre+from),world*centre,world.basis*up)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var take := gate.get_texture().get_image()
	take.convert(Image.FORMAT_RGBA8)
	return take

func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass the output directory after --")
		quit(2)
		return
	game = load("res://game.tscn").instantiate()
	var path := "user://rail-profiles-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game.primed_port_modes[Vector3i(game.picked,-1,0)] = true
	await game._start_harbor(false)
	rail = game.track.railway
	root.add_child(gate)
	gate.world_3d = root.world_3d
	gate.transparent_bg = true
	gate.msaa_3d = Viewport.MSAA_4X
	gate.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	gate.add_child(camera)
	camera.current = true
	camera.cull_mask = rail.Bridge.LIGHT_LAYER
	for light: Light3D in game.find_children("*","Light3D",true,false):
		light.layers |= rail.Bridge.LIGHT_LAYER
	camera.environment = game.environment.duplicate()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.fog_enabled = false
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	camera.environment.tonemap_exposure = 1.0
	camera.environment.glow_enabled = false
	for night in [false,true]:
		game.track.set_night(night,game.port_sky.sky_material)
		game.route_s = rail.STATION
		game._update_camera(1.0,true)
		var env: Environment = game.environment
		camera.environment.ambient_light_color = env.ambient_light_color
		camera.environment.ambient_light_energy = env.ambient_light_energy
		var atlas := Image.create_empty(WIDTH,512,false,Image.FORMAT_RGBA8)
		rail.train.hide()
		for side: int in [0,1]:
			var facing := Vector3.RIGHT if side==0 else Vector3.LEFT
			var elevation := await _view(224,Vector3(0,17.2,0),facing*100.0,Vector3.UP,96.0)
			elevation.resize(512,112,Image.INTERPOLATE_LANCZOS)
			atlas.blit_rect(elevation,Rect2i(Vector2i.ZERO,elevation.get_size()),Vector2i(side*512,0))
		var soffit := await _view(128,Vector3(0,10,0),Vector3.DOWN*10,Vector3.RIGHT,96.0)
		atlas.blit_rect(soffit,Rect2i(Vector2i.ZERO,soffit.get_size()),Vector2i(0,128))
		var hidden: Array[VisualInstance3D] = []
		for draw: VisualInstance3D in rail.find_children("*","VisualInstance3D",true,false):
			if draw.visible and not rail.train.is_ancestor_of(draw):
				hidden.append(draw)
				draw.hide()
		rail.train.show()
		rail.train.position = Vector3(0,rail.Bridge.RAIL,0)
		rail.train.reset_physics_interpolation()
		for side: int in [0,1]:
			var facing := Vector3.RIGHT if side==0 else Vector3.LEFT
			var wagons := await _view(48,Vector3(0,rail.Bridge.RAIL+1.875,78),facing*120.0,Vector3.UP,176.0)
			atlas.blit_rect(wagons,Rect2i(Vector2i.ZERO,wagons.get_size()),Vector2i(0,272+64*side))
		for draw in hidden: draw.show()
		var name := "rail-moon.png" if night else "rail-dusk.png"
		if atlas.save_png(args[0].path_join(name))!=OK:
			quit(1)
			return
	await process_frame
	game.free()
	DirAccess.remove_absolute(path)
	quit()
