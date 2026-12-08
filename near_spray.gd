extends SubViewport
## Deep images for nearby suspended water. Opaque cars, glass, dashboards
## and the road retain the main viewport's full-resolution depth edges.
const TILES := 5
const RANGE_LAYER := 1<<17
var eye := Camera3D.new()
var projected := MeshInstance3D.new()
var copies: Array[MultiMeshInstance3D] = []
var resolve := ShaderMaterial.new()
var spray: ShaderMaterial
var active := false

func setup(weather) -> void:
	use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	world_3d = World3D.new()
	transparent_bg = true
	positional_shadow_atlas_size = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	render_target_update_mode = UPDATE_DISABLED
	eye.cull_mask = RANGE_LAYER
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.BLACK
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	add_child(eye)
	var tiles := SurfaceTool.new()
	tiles.begin(Mesh.PRIMITIVE_TRIANGLES)
	for slice in TILES*TILES:
		for corner: Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
			tiles.set_uv2(Vector2(slice,0))
			tiles.add_vertex(Vector3(corner.x,corner.y,0))
	tiles.index()
	var bounds := tiles.commit()
	spray = weather.airborne.material
	for source: MultiMeshInstance3D in weather.airborne.volumes:
		var cloud := MultiMeshInstance3D.new()
		cloud.multimesh = source.multimesh.duplicate()
		cloud.multimesh.mesh = bounds
		cloud.material_override = spray
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.layers = RANGE_LAYER
		add_child(cloud)
		copies.append(cloud)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*2.0
	projected.mesh = quad
	projected.layers = 16
	projected.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	projected.custom_aabb = AABB(Vector3.ONE*-5000,Vector3.ONE*10000)
	resolve.shader = preload("res://shaders/near_spray_resolve.gdshader")
	resolve.render_priority = -111
	resolve.set_shader_parameter("air_slabs",get_texture())
	projected.material_override = resolve
	projected.hide()
	weather.add_child(projected)

func enable(on: bool) -> void:
	if active==on: return
	active = on
	spray.set_shader_parameter("near_grid",on)
	projected.visible = on
	render_target_update_mode = UPDATE_ALWAYS if on else UPDATE_DISABLED

func follow(source: Camera3D, pose: Transform3D, weather) -> void:
	var extent := Vector2(preload("res://port_render_size.gd").pixels(source.get_viewport()))
	var target := Vector2i((extent*(384.0/extent.x)).round()).max(Vector2i(16,16))*TILES
	if size!=target: size = target
	eye.keep_aspect = source.keep_aspect
	eye.set_perspective(source.fov,source.near,source.far)
	eye.transform = pose
	eye.force_update_transform()
	for i in copies.size():
		var original: MultiMeshInstance3D = weather.airborne.volumes[i]
		var current := copies[i]
		if current.transform!=original.global_transform: current.transform = original.global_transform
		if current.custom_aabb!=original.custom_aabb: current.custom_aabb = original.custom_aabb
		var shown := original.multimesh.visible_instance_count if original.is_visible_in_tree() else 0
		if current.multimesh.visible_instance_count!=shown: current.multimesh.visible_instance_count = shown
	enable(true)
