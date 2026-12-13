extends SceneTree
## Export only the indexed coachwork Godot actually draws on the harbor course.
func _initialize() -> void:
	var cars = preload("res://car.gd").GARAGE
	for index in cars.size():
		var model = cars[index].model.instantiate()
		var shell = model.find_child("Coachwork",true,false)
		var mesh: ArrayMesh = shell.mesh if index==0 else shell.get_meta(&"racing_shell")
		var file := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("body-%d.bin"%index),FileAccess.WRITE)
		file.store_32(mesh.get_surface_count())
		var total := 0
		for i in mesh.get_surface_count():
			var data := mesh.surface_get_arrays(i)
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			var opaque := mat==null or mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED
			var pts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var faces: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			file.store_32(pts.size())
			file.store_32(faces.size())
			file.store_32(int(opaque))
			file.store_buffer(pts.to_byte_array())
			file.store_buffer(normals.to_byte_array())
			file.store_buffer(faces.to_byte_array())
			total += pts.size()
		file.close()
		print("Coachwork ",index,": ",total," vertices")
		model.free()
	quit()
