extends Node
## A common projected light field for wet pavement, paint, tiles and traffic.
## Thin depth views contain the cars and opaque architecture in front of the lenses.
const OPTIC := Vector3(0.628,0.648,-1.876)
const DEPTH_SIZE := Vector2i(384,192)
var eyes: Array[Camera3D] = []
var screens: Array[SubViewport] = []
var casters: Node3D
var depth_material := ShaderMaterial.new()
var geometry: Dictionary[Mesh,ArrayMesh] = {}
var copies: Dictionary[MeshInstance3D,MeshInstance3D] = {}
var body: MeshInstance3D
var lit := false
var lens := OPTIC
var main_level := 0.0
var main_wanted := false
var clear_seconds := 0.0
var inset := 0.0
var span := OPTIC.x
var depth_far: float = ProjectSettings.get_setting("shader_globals/s30_depth_far").value

static func finish(source: StandardMaterial3D, bead_return := 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/headlamp_finish.gdshader")
	material.set_shader_parameter("finish_color",source.albedo_color)
	material.set_shader_parameter("metal",source.metallic)
	material.set_shader_parameter("rough",source.roughness)
	material.set_shader_parameter("specular",source.metallic_specular)
	material.set_shader_parameter("beads",bead_return)
	if source.emission_enabled:
		material.set_shader_parameter("lamp_color",source.emission)
		material.set_shader_parameter("lamp_energy",source.emission_energy_multiplier)
	return material

func _ready() -> void:
	set_process(false)

func use(coach: MeshInstance3D, enabled: bool, housing := OPTIC, main_inset := 0.0) -> void:
	body = coach
	if enabled and (not lit or lens!=housing or inset!=main_inset):
		lens = housing
		inset = main_inset
		set_level(main_level,true)
	if not enabled and main_level>0.0:
		reset_main()
	if enabled==lit or DisplayServer.get_name()=="headless":
		return
	lit = enabled
	if lit and screens.is_empty():
		_build_depth_views()
	for view in screens:
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if lit else SubViewport.UPDATE_DISABLED
	RenderingServer.global_shader_parameter_set("s30_dipped_power",700.0 if lit else 0.0)
	set_process(lit)
	if lit:
		sync()

func reset_main() -> void:
	main_wanted = false
	clear_seconds = 0.0
	set_level(0.0)

func set_level(level: float, force := false) -> void:
	if not force and level==main_level: return
	main_level = level
	span = lens.x-inset*level
	RenderingServer.global_shader_parameter_set("s30_main_beam",level)
	RenderingServer.global_shader_parameter_set("s30_lamp_span",span)

func drive(dt: float, open_night: bool, speed: float, clearance: float) -> void:
	# Give the driver time to see clear road after overtaking. A separate
	# switch-off threshold keeps the filament from hunting behind a car.
	if not open_night or clearance<150.0 or speed<13.0:
		clear_seconds = 0.0
		main_wanted = false
	elif clearance>175.0 and speed>18.0:
		clear_seconds += dt
		if clear_seconds>=0.58: main_wanted = true
	else:
		clear_seconds = 0.0
	var target := float(main_wanted)
	var level := lerpf(target,main_level,exp(-dt*(15.0 if main_wanted else 31.0)))
	set_level(target if absf(level-target)<0.002 else level)

func _build_depth_views() -> void:
	depth_material.shader = preload("res://shaders/headlamp_depth.gdshader")
	var space := World3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	space.environment = env
	for side in 2:
		var screen := SubViewport.new()
		screen.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
		screen.world_3d = space
		screen.size = DEPTH_SIZE
		screen.positional_shadow_atlas_size = 0
		add_child(screen)
		var eye := Camera3D.new()
		eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		eye.fov = rad_to_deg(2.0*atan(0.44))
		eye.near = 0.04
		eye.far = depth_far
		screen.add_child(eye)
		eye.current = true
		eyes.append(eye)
		screens.append(screen)
		RenderingServer.global_shader_parameter_set("s30_left_depth" if side==0 else "s30_right_depth",screen.get_texture())
	casters = Node3D.new()
	casters.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	screens[0].add_child(casters)

func _process(_dt: float) -> void:
	sync()

func sync() -> void:
	if not lit or not is_instance_valid(body):
		return
	var pose := body.get_global_transform_interpolated() if body.is_physics_interpolated_and_enabled() else body.global_transform
	pose.origin = pose*Vector3(0,lens.y,lens.z)
	var beam := pose.affine_inverse()
	RenderingServer.global_shader_parameter_set("s30_world_to_beam",beam)
	for i in eyes.size():
		eyes[i].global_transform = pose.translated_local(Vector3((-1 if i==0 else 1)*span,0,0))
		eyes[i].force_update_transform()
	var clear := depth_far
	for source: MeshInstance3D in get_tree().get_nodes_in_group("port_lamp_occluder"):
		var copy: MeshInstance3D = copies.get(source)
		if copy==null:
			copy = _copy_caster(source)
		if not source.is_visible_in_tree():
			copy.hide()
			continue
		var world := source.get_global_transform_interpolated() if source.is_physics_interpolated_and_enabled() else source.global_transform
		var local := beam*world
		var start := _first_hit(local*source.get_aabb())
		if start<depth_far and source.has_meta(&"beam_sections"):
			# A curved rail's overall bounds can enclose the player for
			# hundreds of metres. Test its spans without splitting the draw.
			start = depth_far
			for section: AABB in source.get_meta(&"beam_sections"):
				start = minf(start,_first_hit(local*section))
		copy.visible = start<depth_far
		if copy.visible:
			clear = minf(clear,start)
			copy.transform = world
			copy.force_update_transform()
	# Keep the textures bound. Never sample an old pass when the field
	# is empty, and refresh both views the frame a car enters the beam.
	RenderingServer.global_shader_parameter_set("s30_clear_distance",clear)
	var mode := SubViewport.UPDATE_DISABLED if clear>=depth_far else SubViewport.UPDATE_ALWAYS
	for view in screens:
		if view.render_target_update_mode!=mode:
			view.render_target_update_mode = mode

func _first_hit(bounds: AABB) -> float:
	# Conservative for both lenses and for the four depth taps at an edge.
	var closest := bounds.get_center().abs()-bounds.size*0.5
	var lateral := maxf((closest.x-lens.x)/0.89,closest.y/0.45)
	var start := maxf(maxf(lateral,0.0),-bounds.end.z)-0.02
	return start if start<=-bounds.position.z else depth_far

func _copy_caster(source: MeshInstance3D) -> MeshInstance3D:
	var mesh := source.mesh
	var copy := MeshInstance3D.new()
	if mesh.get_surface_count()==1 or source.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		# Imported coachwork and wheels already carry indexed silhouette LODs.
		copy.mesh = mesh
	else:
		# A traffic shell is split by paint, glass and trim. Its depth view needs
		# one submission. All traffic of this body style reuses the same mesh.
		if not geometry.has(mesh):
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = mesh.get_faces()
			var shell := ArrayMesh.new()
			shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			geometry[mesh] = shell
		copy.mesh = geometry[mesh]
	copy.material_override = depth_material
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	casters.add_child(copy)
	copies[source] = copy
	source.tree_exiting.connect(_remove.bind(source),CONNECT_ONE_SHOT)
	return copy

func _remove(source: MeshInstance3D) -> void:
	if is_instance_valid(copies[source]):
		copies[source].queue_free()
	copies.erase(source)

func _exit_tree() -> void:
	if not screens.is_empty():
		RenderingServer.global_shader_parameter_set("s30_main_beam",0.0)
		RenderingServer.global_shader_parameter_set("s30_dipped_power",0.0)
		RenderingServer.global_shader_parameter_set("s30_left_depth",null)
		RenderingServer.global_shader_parameter_set("s30_right_depth",null)
