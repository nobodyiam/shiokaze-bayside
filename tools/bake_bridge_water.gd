extends RefCounted
## Orthographic colour and coverage for rays from either bank, below the
## soffit, and down the length of the channel. Render from the built track.
const Bridge = preload("res://tools/span_geometry.gd")
const LAYER := 1<<18
const PAGE := Vector2i(1024,2048)
const PIXELS_PER_METRE := 2

func bake(tree: SceneTree, game, destination: String) -> bool:
	var road = game.harbor_track
	var capture := SubViewport.new()
	capture.world_3d = tree.root.world_3d
	capture.transparent_bg = true
	capture.positional_shadow_atlas_size = 0
	capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tree.root.add_child(capture)
	var eye := Camera3D.new()
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.cull_mask = LAYER
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	capture.add_child(eye)
	var volumes: Array[AABB] = []
	for section in Bridge.SECTIONS:
		volumes.append(Bridge.frame(road,section)*AABB(-Bridge.HALF,2.0*Bridge.HALF))
	for geo: GeometryInstance3D in road.find_children("*","GeometryInstance3D",true,false):
		if not geo.is_visible_in_tree() or geo.material_override==road.harbor_water:
			continue
		if geo.material_override and geo.material_override==road.weather.mist.material_override:
			continue
		var bounds := geo.global_transform*geo.get_aabb()
		for volume in volumes:
			if volume.intersects(bounds):
				geo.layers |= LAYER
				break
	# Keep the driving viewport and its wet-road camera out of the capture.
	road.mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var exposures: Array[Image] = []
	for night: bool in [false,true]:
		road.set_night(night,game.port_sky.sky_material)
		game.route_s = 600.0
		game._place(0.0)
		game._update_camera(1.0,true)
		game.dipped.use(game.car.coachwork,false)
		road.expose_road(0.0)
		road.mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
		eye.environment = game.environment.duplicate()
		eye.environment.background_mode = Environment.BG_COLOR
		eye.environment.background_color = Color.BLACK
		eye.environment.fog_enabled = false
		eye.environment.glow_enabled = false
		eye.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		eye.environment.tonemap_exposure = 1.0
		var atlas := Image.create_empty(PAGE.x*3,PAGE.y*ceili(Bridge.SECTIONS/3.0),false,Image.FORMAT_RGBA8)
		for section in Bridge.SECTIONS:
			var frame := Bridge.frame(road,section)
			var page := Vector2i(section%3,section/3)*PAGE
			for view in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD,Vector3.DOWN]:
				var axis: int = view.abs().max_axis_index()
				var bins: int = Bridge.BINS[axis]
				var up := Vector3.RIGHT if axis==1 else Vector3.UP
				var axes := Basis.looking_at(-view,up)
				var extent := Vector2(Bridge.HALF.dot(axes.x.abs()),Bridge.HALF.dot(axes.y.abs()))*2.0
				var tile := Vector2i(extent*PIXELS_PER_METRE)
				capture.size = tile*2
				var step_m: float = 2.0*Bridge.HALF[axis]/bins
				for i in bins:
					var edge: float = Bridge.HALF[axis]-step_m*i
					eye.global_transform = frame*Transform3D(axes,view*(edge+1.0))
					eye.set_orthogonal(extent.y,1.0,1.0+step_m)
					eye.force_update_transform()
					capture.render_target_update_mode = SubViewport.UPDATE_ONCE
					await RenderingServer.frame_post_draw
					var image := capture.get_texture().get_image()
					image.resize(tile.x,tile.y,Image.INTERPOLATE_BILINEAR)
					var origin: Vector2i
					match axis:
						0: origin = Vector2i(0 if view.x>0 else tile.x,i*tile.y)
						2: origin = Vector2i(i*tile.x,1344+(0 if view.z>0 else tile.y))
						1: origin = Vector2i((i%2)*tile.x,1680+(i/2)*tile.y)
					atlas.blit_rect(image,Rect2i(Vector2i.ZERO,tile),page+origin)
		exposures.append(atlas)
	capture.free()
	return Bridge.new().bake(road,destination,exposures[0],exposures[1])
