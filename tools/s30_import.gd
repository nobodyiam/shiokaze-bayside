@tool
extends "res://tools/car_shadow_import.gd"

func _post_import(scene: Node) -> Object:
	super._post_import(scene)
	var shell := scene.find_child("Coachwork",true,false) as MeshInstance3D
	shell.mesh = _with_occlusion(shell.mesh)
	shell.set_meta(&"seat_mesh",_seated_shell(shell.mesh))
	return scene

## Both side windows, including their quarter lights, can enter the view
## when the driver turns. Keep the entire upper cabin between the axles.
## Discard a triangle only when all three vertices clear the same boundary.
func _seated_shell(mesh: ArrayMesh) -> ArrayMesh:
	var seat := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		if mat.resource_name in ["Silver optical reflector","S30 silvered lamp bowl","Quartz low beam",
				"Clear prismatic headlamp cover","Amber fluted lens","BrakeLens","Reverse lamp glass"]:
			continue
		var data := mesh.surface_get_arrays(i)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var outside := PackedByteArray()
		for p in points:
			var code := int(p.z>1.82)
			code |= int(p.y<0.44)<<1
			code |= int(p.z< -0.66 and p.y<0.60 and not mat.resource_name.ends_with(" enamel"))<<2
			outside.append(code)
		var source: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for j in range(0,source.size(),3):
			if (outside[source[j]] & outside[source[j+1]] & outside[source[j+2]])==0:
				kept.append(source[j])
				kept.append(source[j+1])
				kept.append(source[j+2])
		if kept.is_empty():
			continue
		data[Mesh.ARRAY_INDEX] = kept
		var patch := SurfaceTool.new()
		patch.create_from_arrays(data)
		patch.deindex()
		patch.index()
		patch.commit(seat)
		seat.surface_set_name(seat.get_surface_count()-1,str(i))
	return seat
