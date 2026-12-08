extends SubViewport
## Render only the actual panes. The weather shaders use their axial depth
## to exclude air between the driver's eye and the first opening.
var eye := Camera3D.new()
var panes := MeshInstance3D.new()

func _init() -> void:
	use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	world_3d = World3D.new()
	transparent_bg = true
	positional_shadow_atlas_size = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	render_target_update_mode = UPDATE_DISABLED
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.BLACK
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	add_child(eye)
	var range_material := ShaderMaterial.new()
	range_material.shader = preload("res://shaders/cabin_air_range.gdshader")
	panes.material_override = range_material
	panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(panes)

func follow(source: Camera3D, pose: Transform3D, glass: MeshInstance3D) -> void:
	var extent := Vector2(preload("res://port_render_size.gd").pixels(source.get_viewport()))
	var gate := Vector2i((extent*minf(1.0,720.0/extent.x)).round()).max(Vector2i(16,16))
	if size!=gate: size = gate
	if panes.mesh!=glass.mesh: panes.mesh = glass.mesh
	var shell := glass.get_global_transform_interpolated() if glass.is_physics_interpolated_and_enabled() else glass.global_transform
	eye.transform = shell.affine_inverse()*pose
	eye.keep_aspect = source.keep_aspect
	eye.set_perspective(source.fov,source.near,5.0)
	eye.force_update_transform()
	render_target_update_mode = UPDATE_ALWAYS
