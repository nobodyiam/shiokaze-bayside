extends SubViewport
## Reflect each ray from the actual glass and driver position. The central
## rear pass carries scene color and range. A close vehicle also renders
## from the relevant convex mirror to resolve its newly exposed flank.
const SIZE := Vector2i(768,336)
const COLOR_ROWS := 256.0/336.0
const RANGE_LAYER := 1024
const RANGE := 318.0
const REAR_LAYERS := 3 | preload("res://port_road_lamps.gd").ROAD_LAYER
const TRAFFIC_LAYER := 512
const CENTRE := Vector3(0.233,1.168,0.147)
const REST_EYE := Vector3(0.353,1.110,0.384)
const WING_RADIUS := 0.053
const CURVATURE := 1.44
const GATES := [&"centre_gate",&"left_gate",&"right_gate"]
const GLASS := [&"rear",&"left_side",&"right_side"]
var eye := Camera3D.new()
var cameras: Array[Camera3D] = []
var targets: Array[SubViewport] = []
var silver := ShaderMaterial.new()
var body: MeshInstance3D
var seated := MeshInstance3D.new()
var slot: int
var shell_layers: int
var driver_camera: Camera3D
var restore_range_layer := true
var centres: Array[Vector3] = []
var normals: Array[Vector3] = []
var rims: Array[PackedVector3Array] = []
var rim_normals: Array[PackedVector3Array] = []
var range_panel := MeshInstance3D.new()
var approach := Vector2.ZERO
var close_weight := Vector2.ZERO
var wing_gates: Array[Vector2] = []
const EXACT_RANGE := 20.0
const NEAR_SCENE_FAR := 46.0
var near_environment: Environment
var optical_origin := Vector3.ZERO

func mount(shell: MeshInstance3D, surface: int, finish: ShaderMaterial) -> void:
	body = shell
	slot = surface
	shell_layers = shell.layers
	seated.mesh = body.get_meta(&"seat_mesh") as ArrayMesh
	seated.layers = shell_layers & ~REAR_LAYERS
	seated.custom_aabb = body.get_aabb()
	seated.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(seated)
	seated.hide()
	driver_camera = body.get_viewport().get_camera_3d()
	silver = finish
	if not silver:
		silver = ShaderMaterial.new()
		silver.shader = preload("res://shaders/s30_rearview.gdshader")
	silver.set_shader_parameter("flanks",preload("res://assets/garage/s30-flanks.png"))
	var environment := body.get_world_3d().environment
	eye.environment = environment.duplicate() if environment else Environment.new()
	# The main camera applies its display transform to the silver. Preserve
	# both scene color and the packed range codes through this pass.
	eye.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	eye.environment.adjustment_enabled = false
	eye.environment.tonemap_exposure = 1.0
	eye.environment.glow_enabled = false
	near_environment = eye.environment.duplicate()
	near_environment.background_mode = Environment.BG_COLOR
	near_environment.background_color = Color.BLACK
	near_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	near_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	silver.set_shader_parameter("color_rows",COLOR_ROWS)
	silver.set_shader_parameter("beads",preload("res://assets/garage/water-beads.png"))
	for i in 3:
		var target := self as SubViewport if i==0 else SubViewport.new()
		var camera := eye if i==0 else Camera3D.new()
		if i!=0: add_child(target)
		target.size = SIZE if i==0 else Vector2i(96,96)
		target.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
		target.world_3d = body.get_world_3d()
		target.render_target_update_mode = UPDATE_DISABLED
		target.positional_shadow_atlas_size = 0
		target.mesh_lod_threshold = 2.2
		camera.cull_mask = (REAR_LAYERS|RANGE_LAYER) if i==0 else TRAFFIC_LAYER
		if i!=0:
			target.transparent_bg = true
			camera.environment = near_environment
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		target.add_child(camera)
		camera.current = true
		cameras.append(camera)
		targets.append(target)
		silver.set_shader_parameter(GLASS[i],target.get_texture())
		_measure_glass(i)

	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	range_panel.mesh = quad
	range_panel.layers = RANGE_LAYER
	range_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	range_panel.custom_aabb = AABB(Vector3(-256,-256,-256),Vector3(512,512,512))
	var code := ShaderMaterial.new()
	code.shader = preload("res://shaders/s30_mirror_range.gdshader")
	code.set_shader_parameter("color_rows",COLOR_ROWS)
	range_panel.material_override = code
	eye.add_child(range_panel)

func _measure_glass(i: int) -> void:
	var side := -1.0 if i==1 else 1.0
	var n := ((REST_EYE-CENTRE).normalized()+Vector3(-0.022,-0.018,1.0).normalized()).normalized() if i==0 else Vector3(-0.076 if side>0.0 else 0.302,0.105,1.0).normalized()
	var c := CENTRE if i==0 else Vector3(side*0.718,0.838,-0.950)+n*0.062
	centres.append(c)
	normals.append(n)
	if i!=0:
		var incident := c-REST_EYE
		var chief := incident.normalized().bounce(n)
		var focus := c-chief/(1.0/incident.length()+2.0*CURVATURE)
		silver.set_shader_parameter("left_bake_eye" if i==1 else "right_bake_eye",focus)
		silver.set_shader_parameter("left_chief" if i==1 else "right_chief",Vector2(-chief.x,chief.y)/chief.z)
		wing_gates.append(Vector2(-chief.x/chief.z,0.22))
	var u := Vector3.UP.cross(n).normalized()
	var v := n.cross(u)
	var points := PackedVector3Array()
	var axes := PackedVector3Array()
	if i==0:
		for x: float in [-0.066,0.066]:
			for y: float in [-0.018,0.018]:
				points.append(c+u*x+v*y)
				axes.append(n)
	else:
		for k in 16:
			var a := TAU*k/16.0
			var span := WING_RADIUS*(cos(a)*u+sin(a)*v)
			points.append(c+span-n*0.5*CURVATURE*WING_RADIUS*WING_RADIUS)
			axes.append((n+CURVATURE*span).normalized())
	rims.append(points)
	rim_normals.append(axes)

func use(enabled: bool) -> void:
	approach = Vector2.ZERO
	close_weight = Vector2.ZERO
	silver.set_shader_parameter("near_views",close_weight)
	body.layers = 0 if enabled else shell_layers
	if enabled and not seated.visible:
		restore_range_layer = driver_camera.get_cull_mask_value(11)
	if enabled or seated.visible:
		driver_camera.set_cull_mask_value(11,false if enabled else restore_range_layer)
	range_panel.visible = enabled
	seated.visible = enabled
	for target in targets:
		target.render_target_update_mode = UPDATE_ALWAYS if enabled and target==self else UPDATE_DISABLED
	set_process(enabled)
	if enabled:
		for i in seated.mesh.get_surface_count():
			var original := int((seated.mesh as ArrayMesh).surface_get_name(i))
			seated.set_surface_override_material(i,silver if original==slot else body.get_active_material(original))
		follow(body.global_transform)

# Only a close vehicle can expose a surface hidden from the central eye.
# Use that wing's own camera as it approaches the rim of the convex glass.
func track_traffic(station: float, rows: Array, opponents: Array) -> void:
	approach = Vector2.ZERO
	var local := body.global_transform.affine_inverse()
	for vehicle: Dictionary in rows:
		if absf(station-float(vehicle.s))<EXACT_RANGE+8.0:
			_test_vehicle(local*vehicle.node.global_position,vehicle.w,vehicle.l)
	for opponent in opponents:
		if body.global_position.distance_squared_to(opponent.global_position)>pow(EXACT_RANGE+6.0,2): continue
		var extent: Vector3 = opponent.get("spec").size
		_test_vehicle(local*opponent.global_position,extent.x*0.5,extent.z*0.5)

func _test_vehicle(point: Vector3, half_width: float, half_length: float) -> void:
	for i in 2:
		var rel := point-centres[i+1]
		var gate := wing_gates[i]
		var margin := half_width+absf(gate.x)*half_length+0.65
		if rel.z+half_length>0.0 and rel.z-half_length<EXACT_RANGE:
			if absf(-rel.x-gate.x*rel.z)<margin+maxf(0,rel.z)*(gate.y+0.04):
				approach[i] = 1.0

func prepare_close_views() -> void:
	# Warm the short-range passes during the existing portal preview.
	approach = Vector2.ONE
	_process(1.0)

func _process(dt: float) -> void:
	for i in 2:
		close_weight[i] = move_toward(close_weight[i],approach[i],dt*12.0)
		var mode := UPDATE_ALWAYS if close_weight[i]>0.0 else UPDATE_DISABLED
		if targets[i+1].render_target_update_mode!=mode:
			targets[i+1].render_target_update_mode = mode
	silver.set_shader_parameter("near_views",close_weight)
	follow(body.get_global_transform_interpolated() if body.is_physics_interpolated_and_enabled() else body.global_transform)

func follow(pose: Transform3D) -> void:
	var illumination := body.get_world_3d().environment
	if illumination:
		var rear := eye.environment
		if rear.ambient_light_color!=illumination.ambient_light_color:
			rear.ambient_light_color = illumination.ambient_light_color
			near_environment.ambient_light_color = illumination.ambient_light_color
		if rear.ambient_light_energy!=illumination.ambient_light_energy:
			rear.ambient_light_energy = illumination.ambient_light_energy
			near_environment.ambient_light_energy = illumination.ambient_light_energy
		if rear.fog_light_color!=illumination.fog_light_color:
			rear.fog_light_color = illumination.fog_light_color
			near_environment.fog_light_color = illumination.fog_light_color
		if rear.fog_density!=illumination.fog_density:
			rear.fog_density = illumination.fog_density
			near_environment.fog_density = illumination.fog_density
	var seat := pose.affine_inverse()*driver_camera.get_camera_transform().origin
	if seat.distance_squared_to(REST_EYE)>0.09:
		seat = REST_EYE
	var rear_basis := Basis(-pose.basis.x,pose.basis.y,-pose.basis.z)
	var full_low := Vector2(INF,INF)
	var full_high := Vector2(-INF,-INF)
	for i in 3:
		var c := centres[i]
		var normal := normals[i]
		var incident := c-seat
		var distance_m := incident.length()
		var reflected := incident.normalized().bounce(normal)
		# A plane has a true virtual eye behind the silvering. The convex discs
		# have negative focal length; the small aperture shares a paraxial origin.
		var image_distance := distance_m if i==0 else 1.0/(1.0/distance_m+2.0*CURVATURE)
		var origin := c-reflected*image_distance
		var near_m := 2.24 if i==0 else (c.z-origin.z)+0.040
		if i==0: optical_origin = origin
		var lower := Vector2(INF,INF)
		var upper := Vector2(-INF,-INF)
		for j in rims[i].size():
			var ray := (rims[i][j]-seat).bounce(rim_normals[i][j])
			var slope := Vector2(-ray.x,ray.y)/maxf(0.05,ray.z)
			lower = lower.min(slope)
			upper = upper.max(slope)
		var span := 0.5*(upper-lower)*1.12
		var centre := 0.5*(lower+upper)
		var shift := Vector2(-c.x+optical_origin.x,c.y-optical_origin.y)
		# Include the projected rays at infinity and at the far eye's near limit.
		var reach := 6.0
		full_low = full_low.min(centre-span).min((centre-span)*(1.0-(c.z-optical_origin.z)/reach)+shift/reach)
		full_high = full_high.max(centre+span).max((centre+span)*(1.0-(c.z-optical_origin.z)/reach)+shift/reach)
		if i!=0:
			var height := 2.0*maxf(span.x,span.y)
			cameras[i].global_transform = Transform3D(rear_basis,pose*origin)
			if targets[i].render_target_update_mode!=UPDATE_DISABLED:
				cameras[i].set_frustum(height*near_m,centre*near_m,near_m,NEAR_SCENE_FAR)
			wing_gates[i-1] = Vector2(centre.x,span.x)
			silver.set_shader_parameter(GATES[i],Vector4(centre.x,centre.y,1.0/height,1.0/height))
	var middle := 0.5*(full_high+full_low)
	var aspect := float(SIZE.x)/(SIZE.y*COLOR_ROWS)
	var height := maxf(full_high.y-full_low.y,(full_high.x-full_low.x)/aspect)
	var expanded := height/COLOR_ROWS
	var offset := middle-Vector2(0,0.5*(expanded-height))
	eye.global_transform = Transform3D(rear_basis,pose*optical_origin)
	eye.set_frustum(expanded*2.24,offset*2.24,2.24,RANGE)
	silver.set_shader_parameter("centre_gate",Vector4(middle.x,middle.y,1.0/(height*aspect),1.0/height))
	silver.set_shader_parameter("rear_eye",optical_origin)
