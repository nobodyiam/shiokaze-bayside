extends RefCounted
## Render fixed box fittings per finish and submit their shared depth geometry
## once per spatial cell. All transforms remain in the parent's coordinate space.
static var port_finish: ShaderMaterial
static var port_shutter: ShaderMaterial

static func mount(parent: Node3D, cube: BoxMesh, groups: Dictionary, layers: int, palette: Dictionary = {}, exposed := false) -> void:
	# Only scalar, opaque finishes authored for the port share a draw. Special
	# fittings with textures and additional passes keep their material.
	if not palette.is_empty():
		var plain := {}
		groups = groups.duplicate()
		for material: Material in groups.keys():
			if palette.has(material):
				plain[material] = groups[material]
				groups.erase(material)
		if not plain.is_empty():
			var fittings := _fittings(cube,plain,layers,palette)
			parent.add_child(fittings)
			if exposed:
				# Shutter blur belongs to the viewer. Let the exact static
				# geometry cast the shadow, sharing the same instance buffer.
				fittings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				if port_shutter==null:
					port_shutter = ShaderMaterial.new()
					port_shutter.shader = preload("res://shaders/shutter_box.gdshader")
					port_shutter.render_priority = -60
				var moving := MultiMeshInstance3D.new()
				moving.multimesh = fittings.multimesh
				moving.layers = layers
				moving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				moving.material_override = port_shutter
				moving.extra_cull_margin = 0.5
				parent.add_child(moving)
	var finishes := groups.keys()
	if finishes.is_empty():
		return
	var reference := finishes[0] as StandardMaterial3D
	var share := finishes.size()>1 and reference!=null
	for finish: Material in finishes:
		if not finish is StandardMaterial3D or reference==null or finish.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or finish.cull_mode!=reference.cull_mode or finish.next_pass!=null:
			share = false
			break
	var depth := []
	for finish: Material in finishes:
		var poses: Array = groups[finish]
		var instance := _batch(cube,poses,layers,finish)
		if share:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			depth.append_array(poses)
		parent.add_child(instance)
	if share:
		var shadow := _batch(cube,depth,layers,reference)
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		parent.add_child(shadow)

static func _batch(cube: BoxMesh, poses: Array, layers: int, finish: Material) -> MultiMeshInstance3D:
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.mesh = cube
	pieces.instance_count = poses.size()
	for i in poses.size():
		pieces.set_instance_transform(i,poses[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = pieces
	batch.material_override = finish
	batch.layers = layers
	return batch

static func _fittings(cube: BoxMesh, groups: Dictionary, layers: int, palette: Dictionary) -> MultiMeshInstance3D:
	if port_finish==null:
		port_finish = ShaderMaterial.new()
		port_finish.shader = preload("res://shaders/port_fittings.gdshader")
		port_finish.set_shader_parameter("cement",preload("res://assets/harbor/portal-concrete.jpg"))
	var count := 0
	for transforms: Array in groups.values():
		count += transforms.size()
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_colors = true
	pieces.use_custom_data = true
	pieces.mesh = cube
	pieces.instance_count = count
	var i := 0
	for mat: StandardMaterial3D in groups:
		var glow := mat.emission_energy_multiplier if mat.emission_enabled else 0.0
		var response := Color(mat.metallic,mat.roughness,glow,palette[mat])
		for pose: Transform3D in groups[mat]:
			pieces.set_instance_transform(i,pose)
			pieces.set_instance_color(i,mat.albedo_color)
			pieces.set_instance_custom_data(i,response)
			i += 1
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = pieces
	batch.material_override = port_finish
	batch.layers = layers
	return batch
