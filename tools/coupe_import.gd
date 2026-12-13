@tool
extends "res://tools/car_shadow_import.gd"
## A second shell for the harbour race. Pack the opaque *untextured*
## parts together so paint, reflector, plate and cabin need one draw
## in each eye. Keep the stock surfaces for the garage and shadow pass.
const FINISH := {"BrakeLens":2,"Ruby reflector":3,"Enamel number plate":4,
	"Quartz low beam":5,"Amber fluted lens":6,"Polished aluminium":7,"Silver optical reflector":7,
	"Moulded fascia":11,"Woven headlining":12}

func _post_import(scene: Node) -> Object:
	super._post_import(scene)
	var shell := scene.find_child("Coachwork",true,false) as MeshInstance3D
	var wheel := scene.find_child("ClubRim",true,false) as Node3D
	var rim := wheel.position
	var seat_offset := Vector3(0,rim.y-0.858,rim.z-0.025)
	shell.set_meta(&"rim_pivot",rim)
	shell.set_meta(&"neck_pivot",Vector3(rim.x,1.001,0.426)+seat_offset)
	shell.set_meta(&"racing_shell",_with_occlusion(_merge(shell.mesh,rim,seat_offset)))
	var pane := ArrayMesh.new()
	for i in shell.mesh.get_surface_count():
		if shell.mesh.surface_get_material(i).resource_name=="Smoked laminated glass":
			pane.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shell.mesh.surface_get_arrays(i))
			break
	shell.set_meta(&"club_glass",pane)
	return scene

func _merge(mesh: ArrayMesh, rim: Vector3, seat_offset: Vector3) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var pigment := PackedColorArray()
	var finish := PackedVector2Array()
	var indices := PackedInt32Array()
	var separate: Array[int] = []
	for surface in mesh.get_surface_count():
		var mat := mesh.surface_get_material(surface) as StandardMaterial3D
		# The driving shell carries the articulated blade assembly.
		if mat.resource_name=="Parked wiper": continue
		if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_texture:
			separate.append(surface)
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var base := vertices.size()
		var coat := mat.albedo_color
		coat.a = mat.roughness
		var code: int = 1 if mat.resource_name.ends_with(" enamel") else FINISH.get(mat.resource_name,0)
		var surface_key := Vector2(code,mat.metallic)
		for v in points.size():
			pigment.append(coat)
			finish.append(surface_key)
		vertices.append_array(points)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(index+base)
	var packed := []
	packed.resize(Mesh.ARRAY_MAX)
	packed[Mesh.ARRAY_VERTEX] = vertices
	packed[Mesh.ARRAY_NORMAL] = normals
	packed[Mesh.ARRAY_COLOR] = pigment
	packed[Mesh.ARRAY_TEX_UV] = finish
	packed[Mesh.ARRAY_INDEX] = indices
	var driver := _driver(rim,seat_offset)
	for id in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
		packed[id].append_array(driver[id])
	var start: int = packed[Mesh.ARRAY_VERTEX].size()-driver[Mesh.ARRAY_VERTEX].size()
	for id: int in driver[Mesh.ARRAY_INDEX]:
		packed[Mesh.ARRAY_INDEX].append(id+start)
	var bundle := ImporterMesh.new()
	bundle.add_surface(Mesh.PRIMITIVE_TRIANGLES,packed,[],{},null,"Body")
	for id in separate:
		var original := mesh.surface_get_material(id)
		bundle.add_surface(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(id),[],{},original,original.resource_name)
	bundle.generate_lods(25.0,60.0,[])
	return bundle.get_mesh()

## The three-spoke rim is part of the original shell. Fit each glove
## to its actual position and axis. Tags 9 and 10 articulate the
## forearms and neck in the vertex shader without extra draws.
func _driver(rim: Vector3, offset: Vector3) -> Array:
	var seat := rim.x
	var skyline := seat>0.0
	var cloth := Color("#373c48")
	var suede := Color("#202027")
	var piping := Color("#ac3430") if skyline else Color("#a17231")
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	_form(kit,Vector3(seat,0.918,0.390)+offset,Vector3(0.403,0.322,0.241),cloth,8)
	_form(kit,Vector3(seat,1.112,0.426)+offset,Vector3(0.218,0.247,0.253),
		Color("#c7c4ba") if skyline else Color("#574f43"),10)
	for side: float in [-1,1]:
		var shoulder := Vector3(seat+side*0.153,0.987,0.38)+offset
		var elbow := Vector3(seat+side*0.191,0.823,0.16)+offset
		var palm := rim+Vector3(side*0.158,0.008,0.002)
		_arm(kit,shoulder,elbow,0.092,cloth,8)
		_arm(kit,elbow,palm,0.076,cloth,9)
		_form(kit,palm+Vector3(0,0,0.013),Vector3(0.066,0.085,0.077),suede,9)
		_form(kit,palm+Vector3(-side*0.024,0.032,0),Vector3(0.024,0.038,0.046),suede,9)
		for i in 4:
			var knuckle := palm+Vector3(-side*0.004,0.025-i*0.014,-0.044+i*0.011)
			_form(kit,knuckle,Vector3(0.050,0.022,0.030),suede,9)
		_form(kit,palm+Vector3(side*0.031,0.008,0.004),Vector3(0.008,0.044,0.012),piping,9)
	kit.index()
	return kit.commit_to_arrays()

func _arm(kit: SurfaceTool, a: Vector3, b: Vector3, width: float, fabric: Color, tag: int) -> void:
	var axis := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	_form(kit,(a+b)*0.5,Vector3(width,a.distance_to(b)+0.087,width),fabric,tag,axis)

func _form(kit: SurfaceTool, centre: Vector3, size: Vector3, hue: Color, tag: int, axis := Basis.IDENTITY) -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 20 if tag==10 else 10
	ball.rings = 12 if tag==10 else 5
	var mesh := ball.get_mesh_arrays()
	hue.a = 0.81
	kit.set_color(hue)
	kit.set_uv(Vector2(tag,0.075 if tag==10 else 0.0))
	for id: int in mesh[Mesh.ARRAY_INDEX]:
		var p: Vector3 = mesh[Mesh.ARRAY_VERTEX][id]
		kit.set_normal(axis*(p/size).normalized())
		kit.add_vertex(centre+axis*(size*p))
