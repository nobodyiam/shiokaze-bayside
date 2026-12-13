extends SubViewport

var eye := Camera3D.new()
# Reflection rays that reach the horizontal road are above the horizon
# of the reflected eye. Keep room for the ripple and roughness filter taps.
const FILTER_MARGIN := 0.075
const CROPPED_HEIGHT := 0.6875
const DISTANCE_LAYER := 2048
var distance_code := ShaderMaterial.new()
var reductions: Array[ColorRect] = []
var copies: Array[BackBufferCopy] = []
var color_rows := 1.0
var color_height := 0
var cropped := false
var texcoord_scale := 1.0
var harbour_bend := Vector3.ZERO

func attach_to(source: Camera3D, bend: Vector3) -> void:
	# The atlas stores both scene light and packed distance. Preserve linear values
	# when the renderer would otherwise apply a display transfer to the target.
	use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	world_3d = source.get_viewport().world_3d
	harbour_bend = bend
	disable_3d = false
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	eye.cull_mask = 1 | DISTANCE_LAYER
	add_child(eye)
	eye.current = true
	var scene := source.environment if source.environment else world_3d.environment
	if scene:
		eye.environment = scene.duplicate()
		eye.environment.adjustment_enabled = false
		eye.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		eye.environment.tonemap_exposure = 1.0
		eye.environment.glow_enabled = false
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	var panel := MeshInstance3D.new()
	panel.mesh = quad
	panel.layers = DISTANCE_LAYER
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.custom_aabb = AABB(Vector3(-2,-2,-2),Vector3(4,4,4))
	distance_code.shader = preload("res://shaders/wet_range.gdshader")
	distance_code.render_priority = 126
	panel.material_override = distance_code
	eye.add_child(panel)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	for i in 4:
		var region := ColorRect.new()
		region.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shader := ShaderMaterial.new()
		shader.shader = preload("res://shaders/wet_prefilter.gdshader")
		shader.set_shader_parameter("stride_px",4 if i==0 else 2)
		region.material = shader
		canvas.add_child(region)
		reductions.append(region)
		if i<3:
			var copy := BackBufferCopy.new()
			canvas.add_child(copy)
			copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
			copies.append(copy)

func follow(source: Camera3D, wet_in_view: bool, plane := Plane(Vector3.UP,0.0)) -> void:
	var scene := source.environment if source.environment else world_3d.environment
	if wet_in_view and scene and eye.environment:
		var reflected := eye.environment
		if reflected.sky!=scene.sky: reflected.sky = scene.sky
		if reflected.ambient_light_color!=scene.ambient_light_color: reflected.ambient_light_color = scene.ambient_light_color
		if reflected.ambient_light_energy!=scene.ambient_light_energy: reflected.ambient_light_energy = scene.ambient_light_energy
		if reflected.fog_light_color!=scene.fog_light_color: reflected.fog_light_color = scene.fog_light_color
	var extent := preload("res://port_render_size.gd").pixels(source.get_viewport())
	var full_gate := Vector2i((Vector2(extent)*0.39).round()).max(Vector2i(64,36))
	var pose := source.global_transform
	pose.origin += pose.basis.x*source.h_offset+pose.basis.y*source.v_offset
	var position_m := pose.origin
	# A nearby puddle can show towers across the channel. Extend the
	# reflected frustum near the quay, where those sightlines are open.
	var away := smoothstep(150.0,290.0,position_m.distance_to(harbour_bend))
	var far_limit := lerpf(425.0,205.0,away)
	position_m -= 2.0*plane.distance_to(position_m)*plane.normal
	var forward := -pose.basis.z
	forward -= 2.0*plane.normal.dot(forward)*plane.normal
	var up := -pose.basis.y
	up -= 2.0*plane.normal.dot(up)*plane.normal
	eye.global_transform = Transform3D(Basis.looking_at(forward,up),position_m)
	_fit_gate(source,full_gate,far_limit)
	# Keep both camera poses advancing through the dry bore. The first wet
	# frame must interpolate from the previous eye position at this portal.
	var mode := SubViewport.UPDATE_ALWAYS if wet_in_view else SubViewport.UPDATE_DISABLED
	if render_target_update_mode!=mode:
		render_target_update_mode = mode

func _fit_gate(source: Camera3D, full_gate: Vector2i, far_limit: float) -> void:
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	var pose := eye.global_basis
	var slope := tan(deg_to_rad(source.fov)*0.5)
	var aspect := float(full_gate.x)/full_gate.y
	if source.keep_aspect==Camera3D.KEEP_WIDTH:
		slope /= aspect
	# Hold the top edge of the mirrored color image in place. The lower
	# shelf stores optical depth and progressively filtered color.
	if source.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		cropped = false
	else:
		var required := 1.0
		if pose.y.y>0.1 and eye.global_position.y<=0.0:
			required = 0.5+(-pose.z.y+absf(pose.x.y)*slope*aspect)/(2.0*pose.y.y*slope)+FILTER_MARGIN
		cropped = required < CROPPED_HEIGHT-(0.008 if cropped else 0.032)
	var height := ceili(full_gate.y*CROPPED_HEIGHT) if cropped else full_gate.y
	var target := Vector2i(full_gate.x,height+ceili(height/4.0))
	if size!=target or color_height!=height:
		size = target
		_layout_filter(height)
	var used := float(target.y)/full_gate.y
	texcoord_scale = 1.0/used
	var top := source.near*slope
	if source.projection==Camera3D.PROJECTION_FRUSTUM:
		top = source.size*(0.5/aspect if source.keep_aspect==Camera3D.KEEP_WIDTH else 0.5)
		eye.set_frustum(2.0*top*used,source.frustum_offset*Vector2(1,-1)+Vector2(0,top*(1.0-used)),source.near,far_limit)
	elif source.projection==Camera3D.PROJECTION_ORTHOGONAL:
		top = source.size*(0.5/aspect if source.keep_aspect==Camera3D.KEEP_WIDTH else 0.5)
		eye.set_orthogonal(2.0*top*used,source.near,far_limit)
		eye.global_position += eye.global_basis.y*top*(1.0-used)
	else:
		eye.set_frustum(2.0*top*used,Vector2(0,top*(1.0-used)),source.near,far_limit)

func _layout_filter(height: int) -> void:
	color_height = height
	color_rows = float(height)/size.y
	var x := floori(size.x*0.5)
	distance_code.set_shader_parameter("shelf",Vector2(color_rows,float(x)/size.x))
	var from := Rect2i(0,0,size.x,height)
	for i in reductions.size():
		var divisor := 4 if i==0 else 2
		var extent := Vector2i((Vector2(from.size)/divisor).ceil())
		var region := Rect2i(Vector2i(x,height),extent)
		reductions[i].position = region.position
		reductions[i].size = region.size
		var shader := reductions[i].material as ShaderMaterial
		shader.set_shader_parameter("input_rect",Vector4(from.position.x,from.position.y,from.size.x,from.size.y))
		if i<copies.size(): copies[i].rect = region
		x += extent.x
		from = region
