extends SubViewport
## A planar mirror's virtual eye sits as far behind the silvering as the
## driver's eye is in front. The glass edges define an off-axis frustum.
var eye := Camera3D.new()
var glass: MeshInstance3D
var driver_eye: Camera3D
var silver := ShaderMaterial.new()
var half_size := Vector2.ZERO
var aperture_visible := false

func mount(surface: MeshInstance3D, source: Camera3D, centre: bool) -> void:
	glass = surface
	driver_eye = source
	var bounds := glass.get_aabb()
	half_size = Vector2(bounds.size.x,bounds.size.y)*0.5
	var width := 448 if centre else 224
	size = Vector2i(width,roundi(width*half_size.y/half_size.x))
	use_hdr_2d = RenderingServer.get_current_rendering_method()!="gl_compatibility"
	positional_shadow_atlas_size = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.environment = glass.get_world_3d().environment.duplicate()
	eye.environment.adjustment_enabled = false
	eye.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	eye.environment.tonemap_exposure = 1.0
	eye.environment.glow_enabled = false
	eye.cull_mask = source.cull_mask & ~preload("res://seated_driver.gd").DRIVER_LAYER
	# All three mirrors share the main world. Their reflective surfaces alone
	# are on this exclusive layer, so they cannot sample one another recursively.
	glass.layers = preload("res://seated_driver.gd").DRIVER_LAYER
	add_child(eye)
	silver.shader = preload("res://shaders/club_mirror.gdshader")
	silver.set_shader_parameter("rear_scene",get_texture())
	use(false)

func use(enabled: bool) -> void:
	glass.set_surface_override_material(0,silver if enabled else null)
	set_process(enabled)
	if not enabled:
		aperture_visible = false
		render_target_update_mode = UPDATE_DISABLED

func _process(_dt: float) -> void:
	var frame := glass.get_global_transform_interpolated()
	var seat := driver_eye.get_global_transform_interpolated().origin
	# After a restart the camera can still interpolate from the garage for
	# one frame. A mirror and its eye must belong to the same car pose.
	if frame.origin.distance_squared_to(seat)>4.0*4.0:
		follow(glass.global_transform,driver_eye.global_position)
	else:
		follow(frame,seat)

func follow(frame: Transform3D, seat: Vector3) -> void:
	var local := frame.affine_inverse()*seat
	aperture_visible = local.z>0.035 and driver_eye.is_position_in_frustum(frame.origin)
	if not aperture_visible:
		# Keep a partial mirror alive at the sides of an ultrawide or a narrow view.
		if local.z>0.035:
			for corner in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
				if driver_eye.is_position_in_frustum(frame*Vector3(corner.x*half_size.x,corner.y*half_size.y,0)):
					aperture_visible = true
					break
	if not aperture_visible:
		render_target_update_mode = UPDATE_DISABLED
		return
	var plane := frame.basis.orthonormalized()
	var virtual_eye := frame*Vector3(local.x,local.y,-local.z)
	eye.global_transform = Transform3D(Basis(-plane.x,plane.y,-plane.z),virtual_eye)
	var near_m := local.z+0.006
	var ratio := near_m/local.z
	eye.set_frustum(2.0*half_size.y*ratio,Vector2(local.x,-local.y)*ratio,near_m,420.0)
	var sky := glass.get_world_3d().environment
	eye.environment.ambient_light_color = sky.ambient_light_color
	eye.environment.ambient_light_energy = sky.ambient_light_energy
	eye.environment.fog_light_color = sky.fog_light_color
	render_target_update_mode = UPDATE_ALWAYS
