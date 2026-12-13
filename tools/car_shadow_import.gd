@tool
extends EditorScenePostImport

## Bake data is bound to the exact source model and imported topology. A
## missing or stale stream must leave a new model usable with neutral UV2.
## Reuse the importer's existing LOD thresholds and index lists at every level.
func _with_occlusion(mesh: ArrayMesh) -> ArrayMesh:
	var source := get_source_file()
	var path := "res://tools/garage/occlusion/"+source.get_file().get_basename()+".ao"
	if not FileAccess.file_exists(path):
		push_warning("Bake missing for "+source)
		return mesh
	var bytes := FileAccess.get_file_as_bytes(path)
	var signature := HashingContext.new()
	signature.start(HashingContext.HASH_SHA256)
	signature.update(FileAccess.get_sha256(source).hex_decode())
	var count := 0
	for i in mesh.get_surface_count():
		count += mesh.surface_get_array_len(i)
		var indices: PackedInt32Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX]
		signature.update(indices.to_byte_array())
	if bytes.size()!=32+count or bytes.slice(0,32)!=signature.finish():
		push_warning("Rebake cabin occlusion for "+source)
		return mesh
	var baked := ArrayMesh.new()
	baked.resource_name = mesh.resource_name
	# Repack just the attribute stream. Round-tripping positions or normals
	# through surface_get_arrays would quantize them a second time. Preserve
	# the serialized vertex, index and LOD buffers exactly as imported.
	var surfaces: Array = mesh.get("_surfaces")
	var start := 32
	for i in mesh.get_surface_count():
		var n := mesh.surface_get_array_len(i)
		var material := mesh.surface_get_material(i)
		# The club cars have one packed body. The Z has separate trim slots.
		if mesh.surface_get_name(i)=="Body" or (material and material.resource_name in [
				"Anthracite cabin","Moulded S30 dash","S30 luggage vinyl","Woven luggage webbing",
				"Polished aluminium","S30 silvered glass"]):
			var shade := PackedVector2Array()
			shade.resize(n)
			for j in n:
				shade[j] = Vector2(1.0-bytes[start+j]/255.0,0.0)
			var arrays := mesh.surface_get_arrays(i)
			arrays[Mesh.ARRAY_TEX_UV2] = shade
			var temp := ArrayMesh.new()
			var flags := mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
			temp.add_surface_from_arrays(mesh.surface_get_primitive_type(i),arrays,[],{},flags)
			var converted := RenderingServer.mesh_get_surface(temp.get_rid(),0)
			for key in ["attribute_data","format","uv_scale"]:
				surfaces[i][key] = converted[key]
		start += n
	baked.set("_surfaces",surfaces)
	baked.shadow_mesh = mesh.shadow_mesh
	return baked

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
