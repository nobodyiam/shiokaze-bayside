extends SceneTree
## Bake the waterline depth slices and the four local car-paint panoramas for both skies.
## Run Godot with --script res://tools/bake_port_reflections.gd -- <output directory>.
const FACE := 512
const Berth = preload("res://berth_reflection.gd")
const Harbor = preload("res://harbor.gd")
const Weather = preload("res://port_weather.gd")
const DIRECTIONS := [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
const PROBES := {"bridge": Harbor.BRIDGE_REFLECTION, "approach": Harbor.APPROACH_REFLECTION,
	"exit": Harbor.EXIT_REFLECTION, "berth": Harbor.BERTH_REFLECTION}

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		push_error("Pass an existing output directory after --")
		quit(1)
		return
	if "--bridge-water" in args and DisplayServer.get_name()=="headless":
		push_error("Bridge radiance and instanced transforms require a rendering device")
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(FACE,FACE)
	var game = preload("res://game.tscn").instantiate()
	# A paint probe is an input to the final display transform.
	game.port_finish.enabled = false
	game.profiles.path = args[0].path_join("bake-%d.save"%OS.get_process_id())
	game.profiles.legacy_path = game.profiles.path+".old"
	game.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(game)
	if "--portal-light" in args or "--ferry" in args or "--bridge-water" in args:
		game.primed_port_modes[Vector3i(game.picked,1,int(game.profiles.current().port_weather))] = true
	game._start_harbor()
	game.set_physics_process(false)
	game.menu.get_parent().hide()
	game.car.hide()
	for other in game.rivals: other.hide()
	game.traffic.hide()
	game.replay.hide()
	game.harbor_track.weather.hide()
	RenderingServer.global_shader_parameter_set("port_front",Vector4(0,0,0,0.55))
	# Keep animated volumes out of the static slices and paint probes.
	call_group("port_vapour","hide")
	game.music.stop()
	game.sound.stop()
	game.sound.set_process(false)
	if "--portal-light" in args:
		var saved := await _portal_light(game,args[0])
		game.queue_free()
		await process_frame
		quit(0 if saved else 1)
		return
	if "--bridge-water" in args:
		var ok := await preload("res://tools/bake_bridge_water.gd").new().bake(self,game,args[0])
		game.free()
		quit(0 if ok else 1)
		return
	if "--ferry" in args:
		var ok := await _ferry_elevations(game,args[0])
		game.free()
		quit(0 if ok else 1)
		return
	var sky_only := "--open-sky" in args
	# These panoramas are imported as sRGB JPEGs. Have the viewport perform
	# its display transfer before readback, including the port's filmic curve.
	root.use_hdr_2d = false
	if not sky_only:
		var shadows := await _air_shadows()
		if shadows.save_png(args[0].path_join("air-shadows.png"))!=OK:
			push_error("Could not save mist shadow field")
			quit(1)
			return
		if "--air-shadows" in args:
			game.queue_free()
			await process_frame
			quit()
			return
	# The S30 intersects the bridge geometry separately in world space.
	call_group("bridge_pylon","hide")
	for night in ([] if sky_only else [false,true]):
		game.harbor_track.set_night(night,game.port_sky.sky_material)
		game.route_s = Harbor.BERTH_REFLECTION
		game._place(0.0)
		game._update_camera(1.0,true)
		var waterline := await _waterline(game)
		var atlas_name := "waterline-%s.png"%["moon" if night else "dusk"]
		if waterline.save_png(args[0].path_join(atlas_name))!=OK:
			push_error("Could not save "+atlas_name)
			quit(1)
			return
		var atlas := waterline.duplicate() as Image
		atlas.generate_mipmaps()
		game.harbor_track.harbor_water.set_shader_parameter("berth_atlas",ImageTexture.create_from_image(atlas))
		print("Baked ",atlas_name)
		for probe: String in PROBES:
			var pano := await _probe(game,PROBES[probe])
			var name := "%s-%s.jpg"%[probe,"moon" if night else "dusk"]
			var err := pano.save_jpg(args[0].path_join(name),0.95)
			if err!=OK:
				push_error("Could not save "+name)
				quit(1)
				return
			print("Baked ",name)
	# Alpha coverage is independent of the weather. The shader samples
	# each probe with the same parallax correction as its matching RGB.
	game.harbor_track.set_night(false,game.port_sky.sky_material)
	root.transparent_bg = true
	game.environment.background_mode = Environment.BG_CLEAR_COLOR
	game.environment.glow_enabled = false
	game.environment.fog_enabled = false
	var openings := PackedByteArray()
	openings.resize(1024*512*4)
	var channel := 0
	for probe: String in PROBES:
		var pano := await _probe(game,PROBES[probe])
		var pixels := pano.get_data()
		for i in range(0,openings.size(),4):
			openings[i+channel] = 255-pixels[i+3]
		channel += 1
	var sky := Image.create_from_data(1024,512,false,Image.FORMAT_RGBA8,openings)
	if sky.save_png(args[0].path_join("open-sky.png"))!=OK:
		push_error("Could not save sky coverage")
		quit(1)
		return
	game.queue_free()
	await process_frame
	quit()

func _probe(game, station: float) -> Image:
	game.route_s = station
	game._place(0.0)
	game._update_camera(1.0,true)
	# A stationary paint probe sees the port without the hidden player's beams.
	game.dipped.use(game.car.coachwork,false)
	game.harbor_track.expose_road(0.0)
	game.harbor_track.pavement.set_shader_parameter("has_mirror",false)
	game.camera.global_position = game.track.point(station,0,Harbor.REFLECTION_HEIGHT)
	game.camera.fov = 90
	game.camera.h_offset = 0.0
	var faces: Array[Image] = []
	var axes: Array[Basis] = []
	for direction: Vector3 in DIRECTIONS:
		var up := Vector3.FORWARD if abs(direction.y)>0.9 else Vector3.UP
		var basis := Basis.looking_at(direction,up)
		axes.append(basis)
		game.camera.global_basis = basis
		for tick in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		faces.append(root.get_texture().get_image())
	return _panorama(faces,axes)

func _air_shadows() -> Image:
	# Capture opaque depths from both light directions. Store depth and
	# coverage separately, so downsampling empty sky preserves thin cranes.
	var size_px := Vector2i(2048,896)
	var viewport := SubViewport.new()
	viewport.size = size_px
	# Depth and coverage are data. Mobile's ordinary color target would
	# apply the sRGB transfer before the bytes reach the shadow atlas.
	viewport.use_hdr_2d = RenderingServer.get_current_rendering_method()!="gl_compatibility"
	viewport.world_3d = root.world_3d
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var eye := Camera3D.new()
	eye.environment = Environment.new()
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.cull_mask = 1|(1<<19)
	eye.set_orthogonal(Weather.AIR_EXTENT.y,0.1,Weather.AIR_EXTENT.z+0.1)
	viewport.add_child(eye)
	eye.current = true
	var overlay := MeshInstance3D.new()
	overlay.mesh = QuadMesh.new()
	overlay.layers = 1<<19
	overlay.extra_cull_margin = 2800.0
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode unshaded,cull_disabled,depth_test_disabled,depth_draw_never,fog_disabled,shadows_disabled;
uniform sampler2D depth_map : hint_depth_texture,repeat_disable,filter_nearest;
void vertex() { POSITION = vec4(2.0*VERTEX.xy,1.0,1.0); }
void fragment() {
	float z = textureLod(depth_map,SCREEN_UV,0.0).r;
	ALBEDO = vec3(z,step(0.00001,z),0.0);
	ALPHA = 1.0;
}
"""
	mat.render_priority = 127
	overlay.material_override = mat
	eye.add_child(overlay)
	overlay.position.z = -1.0
	var packed := PackedByteArray()
	packed.resize(4*size_px.x*size_px.y)
	for i in 2:
		eye.global_transform = Weather.light_space(i==1).translated_local(Vector3.BACK*(Weather.AIR_EXTENT.z/2+0.1))
		eye.force_update_transform()
		for tick in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		var bytes := image.get_data()
		for j in range(0,packed.size(),4):
			packed[j+i*2] = bytes[j]
			packed[j+i*2+1] = bytes[j+1]
	viewport.free()
	return Image.create_from_data(size_px.x,size_px.y,false,Image.FORMAT_RGBA8,packed)

# Capture the actual ferry for rippled reflections, including the end-on views.
# Each elevation has three depth slabs so the upper decks sit behind the hull.
func _ferry_elevations(game, destination: String) -> bool:
	const Ferry = preload("res://channel_ferry.gd")
	var vessel: Node3D = game.harbor_track.ferry
	var capture := SubViewport.new()
	capture.size = Vector2i(512,128)
	capture.world_3d = root.world_3d
	capture.transparent_bg = true
	capture.positional_shadow_atlas_size = 0
	capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(capture)
	var eye := Camera3D.new()
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = Ferry.SPAN*0.25
	eye.cull_mask = 1<<18
	capture.add_child(eye)
	for piece: GeometryInstance3D in vessel.find_children("*","GeometryInstance3D",true,false):
		piece.set_layer_mask_value(19,true)
	var ok := true
	for night: bool in [false,true]:
		game.harbor_track.set_night(night,game.port_sky.sky_material)
		game.route_s = 8380.0
		game._place(0.0)
		game._update_camera(1.0,true)
		game.environment.fog_enabled = false
		var atlas := Image.create_empty(512,1536,false,Image.FORMAT_RGBA8)
		for view in 4:
			var axes := Basis(Vector3.UP,view*PI/2.0)
			var edges: Array = Ferry.BEAM_EDGES if view%2==0 else Ferry.STEM_EDGES
			for i in 3:
				eye.global_transform = vessel.global_transform*Transform3D(axes,axes*Vector3(0,Ferry.EYE_Y,edges[i]+2.0))
				eye.near = 2.0
				eye.far = edges[i]+2.0-edges[i+1]
				eye.force_update_transform()
				capture.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				var img := capture.get_texture().get_image()
				atlas.blit_rect(img,Rect2i(Vector2i.ZERO,img.get_size()),Vector2i(0,128*(3*view+i)))
		var name := "ferry-%s.png"%["moon" if night else "dusk"]
		ok = atlas.save_png(destination.path_join(name))==OK and ok
		print("Baked ",name)
	capture.free()
	return ok

func _waterline(game) -> Image:
	var berth = game.harbor_track.find_child("CommercialBerth",true,false)
	var vessel: Node3D = berth.vessel
	# Temporary bake-only layer. Other tracks, the water and HUD are excluded.
	var mask := 1<<18
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1024,256)
	viewport.world_3d = game.get_viewport().world_3d
	viewport.transparent_bg = true
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	var eye := Camera3D.new()
	# Each tile jumps to a different near plane. This camera lives outside
	# the non-interpolated game subtree and must never blend those poses.
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.cull_mask = mask
	viewport.add_child(eye)
	var sprites := Image.create_empty(1024,2048,false,Image.FORMAT_RGBA8)
	var fog: bool = game.environment.fog_enabled
	game.environment.fog_enabled = false
	for i in Berth.SLABS.size():
		var ship := i<4
		var model: Node3D = vessel if ship else berth
		var extent := Berth.SHIP if ship else Berth.QUAY
		var slab: Vector3 = Berth.SLABS[i]
		var near_edge := slab.y+2.0
		for geo: GeometryInstance3D in berth.find_children("*","GeometryInstance3D",true,false):
			geo.set_layer_mask_value(19,ship==vessel.is_ancestor_of(geo))
		eye.global_transform = model.global_transform*Transform3D(Basis.IDENTITY,Vector3(extent.x,extent.y,near_edge))
		eye.size = extent.z*0.25
		eye.near = 2.0
		eye.far = near_edge-slab.z
		eye.force_update_transform()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var tile := viewport.get_texture().get_image()
		sprites.blit_rect(tile,Rect2i(Vector2i.ZERO,tile.get_size()),Vector2i(0,256*i))
	for geo: GeometryInstance3D in berth.find_children("*","GeometryInstance3D",true,false):
		geo.set_layer_mask_value(19,false)
	game.environment.fog_enabled = fog
	viewport.free()
	return sprites

func _panorama(faces: Array[Image], axes: Array[Basis]) -> Image:
	var result := Image.create_empty(1024,512,false,Image.FORMAT_RGBA8 if root.transparent_bg else Image.FORMAT_RGB8)
	for y in result.get_height():
		var polar := PI*(y+0.5)/result.get_height()
		for x in result.get_width():
			var az := TAU*((x+0.5)/result.get_width()-0.5)
			var ray := Vector3(sin(az)*sin(polar),cos(polar),-cos(az)*sin(polar))
			var major := ray.abs().max_axis_index()
			var face := 2*major+int(ray[major]<0.0)
			var basis := axes[face]
			var point := (Vector2(ray.dot(basis.x),-ray.dot(basis.y))/(2.0*absf(ray[major]))+Vector2(0.5,0.5))*FACE-Vector2(0.5,0.5)
			point = point.clamp(Vector2.ZERO,Vector2.ONE*(FACE-1))
			var x0 := int(point.x)
			var y0 := int(point.y)
			var x1 := mini(x0+1,FACE-1)
			var y1 := mini(y0+1,FACE-1)
			var a := faces[face].get_pixel(x0,y0).lerp(faces[face].get_pixel(x1,y0),point.x-x0)
			var b := faces[face].get_pixel(x0,y1).lerp(faces[face].get_pixel(x1,y1),point.x-x0)
			result.set_pixel(x,y,a.lerp(b,point.y-y0))
	return result

# Sample incident radiance just outside the clear area of each opening.
# Keep the approach walls, terrain, structures and working port lamps in the
# images. The solver interpolates the probes at each ray's exit position.
func _portal_light(game, destination: String) -> bool:
	root.size = Vector2i(128,128)
	var meta := {"section":[],"portals":[],"faces":[],"shadows":[]}
	var reveal: Array = preload("res://dock_cutting.gd").REVEAL
	for i in reveal.size()-1:
		meta.section.append([-reveal[i].x,maxf(0.0,reveal[i].y)])
	for i in range(reveal.size()-2,-1,-1):
		meta.section.append([reveal[i].x,maxf(0.0,reveal[i].y)])
	var exteriors := [game.track.tunnel_start,game.track.tunnel_end]
	var frame := Basis(Vector3.UP,game.track.heading_at(game.track.tunnel_start))
	var bright := game.environment as Environment
	bright.glow_enabled = false
	bright.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	for face: Vector3 in DIRECTIONS:
		var basis := Basis.looking_at(face,Vector3.FORWARD if absf(face.y)>0.9 else Vector3.UP)
		meta.faces.append([_components(basis.x),_components(basis.y),_components(basis.z)])
	for end in 2:
		var inward := frame.z*(-1.0 if end==0 else 1.0)
		var mouth: Vector3 = game.track.point(exteriors[end])
		meta.portals.append([_components(frame.x),_components(inward)])
		var shadows := []
		for night: bool in [false,true]:
			game.harbor_track.set_night(night,game.port_sky.sky_material)
			game.route_s = exteriors[end]+(-20.0 if end==0 else 20.0)
			game._place(0.0)
			game._update_camera(1.0,true)
			game.harbor_track.pavement.set_shader_parameter("has_mirror",false)
			var shadow := await _portal_shadow(game,destination,end,night,mouth,inward)
			if shadow.is_empty(): return false
			shadows.append(shadow)
			for ix in 2:
				for iy in 2:
					game.camera.global_position = mouth+frame.x*(-4.5+9.0*ix)+Vector3.UP*(1.0+3.75*iy)-inward*0.12
					game.camera.fov = 90.0
					game.camera.h_offset = 0.0
					for i in DIRECTIONS.size():
						var dir: Vector3 = DIRECTIONS[i]
						game.camera.global_basis = Basis.looking_at(dir,Vector3.FORWARD if absf(dir.y)>0.9 else Vector3.UP)
						for stop: int in [0,-4]:
							bright.tonemap_exposure = pow(2.0,stop)
							await process_frame
							await RenderingServer.frame_post_draw
							var path := "%d-%d-%d-%d-%d-%d.png"%[int(night),end,ix,iy,i,stop]
							if root.get_texture().get_image().save_png(destination.path_join(path))!=OK:
								push_error("Cannot write "+path)
								return false
		meta.shadows.append(shadows)
	var file := FileAccess.open(destination.path_join("portal.json"),FileAccess.WRITE)
	if file == null:
		push_error("Cannot write portal.json")
		return false
	file.store_string(JSON.stringify(meta))
	var saved := file.get_error()==OK
	file.close()
	return saved

# The low sun can reach a lining only through the cutting. Record first
# opaque depth from the actual light direction including the portal reveal.
func _portal_shadow(game, destination: String, end: int, night: bool, mouth: Vector3, inward: Vector3) -> Dictionary:
	var capture := SubViewport.new()
	capture.world_3d = root.world_3d
	capture.size = Vector2i(1024,1024)
	capture.positional_shadow_atlas_size = 0
	capture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(capture)
	var eye := Camera3D.new()
	capture.add_child(eye)
	eye.current = true
	var light_basis := Weather.light_space(night).basis
	var origin := mouth+inward*24.0+Vector3.UP*2.0+light_basis.z*240.0
	eye.global_transform = Transform3D(light_basis,origin)
	eye.set_orthogonal(160.0,0.1,510.0)
	eye.environment = Environment.new()
	eye.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	eye.cull_mask = 1 | 2 | 4 | 8 | preload("res://port_road_lamps.gd").ROAD_LAYER
	var encoder := ShaderMaterial.new()
	encoder.shader = Shader.new()
	encoder.shader.code = """
shader_type spatial;
render_mode unshaded,fog_disabled,cull_disabled,depth_test_disabled,depth_draw_never,shadows_disabled;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
void vertex() { POSITION=vec4(VERTEX.xy,1.0,1.0); }
void fragment() {
	float depth=textureLod(depth_map,SCREEN_UV,0.0).r;
	float word=round(depth*65535.0);
	vec4 digit=mod(floor(word/vec4(4096,256,16,1)),vec4(16));
	ALBEDO=vec3(0.18)+0.70*digit.rgb/15.0;
	ALPHA=1.0;
}
"""
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	(quad.mesh as QuadMesh).size = Vector2(2,2)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	encoder.render_priority = 127
	quad.material_override = encoder
	quad.layers = 1<<18
	eye.set_cull_mask_value(19,true)
	quad.custom_aabb = AABB(Vector3(-300,-300,-300),Vector3(600,600,600))
	eye.add_child(quad)
	quad.position.z = -1.0
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := destination.path_join("shadow-%d-%d.png"%[int(night),end])
	var error := capture.get_texture().get_image().save_png(path)
	capture.free()
	if error!=OK:
		push_error("Cannot write "+path)
		return {}
	var sun: Color = game.skylight.light_color.srgb_to_linear()
	return {"x":_components(light_basis.x),"y":_components(light_basis.y),"z":_components(light_basis.z),
		"origin":_components(origin-mouth),"energy":_components(Vector3(sun.r,sun.g,sun.b)*game.skylight.light_energy),
		"width":160.0,"near":0.1,"far":510.0}

func _components(v: Vector3) -> Array:
	return [v.x,v.y,v.z]
