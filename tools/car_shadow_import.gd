@tool
extends EditorScenePostImport
## A shadow map needs positions, not the trim, paint and tyre shading surfaces.
## Keep each caster attached to its original moving part.
func _post_import(scene: Node) -> Object:
	var gloves := scene.find_child("*GripAssembly",true,false) as MeshInstance3D
	if gloves:
		_split_gloves(scene,gloves)
	for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		var caster := _opaque_caster(part.mesh)
		if caster==null:
			continue
		var shadow := MeshInstance3D.new()
		shadow.name = "ShadowGeometry"
		shadow.mesh = caster
		shadow.layers = part.layers
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(shadow)
		shadow.owner = scene
	return scene

## Each authored glove lies entirely on one side of the wheel axis. Give
## it its own pivot before baking LODs and shadows so the driver can regrip.
func _split_gloves(scene: Node, pair: MeshInstance3D) -> void:
	for side: int in [-1,1]:
		var glove := ImporterMesh.new()
		for slot in pair.mesh.get_surface_count():
			var data := pair.mesh.surface_get_arrays(slot)
			var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var selected := PackedInt32Array()
			for index: int in data[Mesh.ARRAY_INDEX]:
				if points[index].x*side>0.0:
					selected.append(index)
			data[Mesh.ARRAY_INDEX] = selected
			var surface := SurfaceTool.new()
			surface.create_from_arrays(data)
			surface.deindex()
			surface.index()
			glove.add_surface(Mesh.PRIMITIVE_TRIANGLES,surface.commit_to_arrays(),[],{},pair.mesh.surface_get_material(slot))
		glove.generate_lods(25.0,60.0,[])
		var hand := MeshInstance3D.new()
		hand.name = "LeftGlove" if side<0 else "RightGlove"
		hand.mesh = glove.get_mesh()
		pair.get_parent().add_child(hand)
		hand.owner = scene
	pair.free()

func _opaque_caster(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.get_blend_shape_count()>0:
		return null
	var vertices := PackedVector3Array()
	var triangles := PackedInt32Array()
	var welded := {}
	var translucent: Array[int] = []
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as StandardMaterial3D
		if not material or mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:
			return null
		if material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
			translucent.append(surface)
			continue
		var arrays := mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES]!=null or arrays[Mesh.ARRAY_INDEX]==null:
			return null
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var remap := PackedInt32Array()
		for position in positions:
			if not welded.has(position):
				welded[position] = vertices.size()
				vertices.append(position)
			remap.append(welded[position])
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in indices:
			triangles.append(remap[index])
	if triangles.is_empty():
		return null
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_INDEX] = triangles
	var reduction := ImporterMesh.new()
	reduction.add_surface(Mesh.PRIMITIVE_TRIANGLES,data)
	reduction.generate_lods(25.0,60.0,[])
	# Drop the rivets and individual tread cuts below the resolution of the
	# cascades. The threshold refers to the importer's LOD error estimate.
	# Keep the original transparent apertures and visible surfaces.
	var start := -1
	for level in reduction.get_surface_lod_count(0):
		if reduction.get_surface_lod_size(0,level)<=0.12:
			start = level
	if start>=0:
		data[Mesh.ARRAY_INDEX] = reduction.get_surface_lod_indices(0,start)
	var lods := {}
	for level in range(start+1,reduction.get_surface_lod_count(0)):
		lods[reduction.get_surface_lod_size(0,level)] = reduction.get_surface_lod_indices(0,level)
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],lods)
	var depth := StandardMaterial3D.new()
	depth.cull_mode = BaseMaterial3D.CULL_DISABLED
	result.surface_set_material(0,depth)
	# Glass and cutouts retain the actual material and its shadow pass.
	for source in translucent:
		var slot := result.get_surface_count()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(source))
		result.surface_set_material(slot,mesh.surface_get_material(source))
		result.surface_set_name(slot,str(source))
	return result
