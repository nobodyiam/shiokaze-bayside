extends SceneTree
## Compare the driver's opening map with rays against the actual S30 glazing.
const CabinAir = preload("res://cabin_air_range.gd")
var camera := Camera3D.new()
var body := MeshInstance3D.new()
var openings := CabinAir.new()
var triangles := PackedVector3Array()
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	root.add_child(camera)
	root.add_child(body)
	root.add_child(openings)
	var model = preload("res://assets/garage/devil-z.glb").instantiate()
	var outer: Mesh = model.find_child("Coachwork",true,false).mesh
	var glass := ArrayMesh.new()
	for i in outer.get_surface_count():
		if outer.surface_get_material(i).resource_name=="Smoked laminated glass":
			glass.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,outer.surface_get_arrays(i))
	model.free()
	body.mesh = glass
	body.hide()
	triangles = glass.get_faces()
	await compare(Vector3(0.35,1.10,0.50),0.0,58.0)
	body.transform = Transform3D(Basis.from_euler(Vector3(0.04,0.75,-0.09)),Vector3(26,3,-58))
	await compare(Vector3(0.30,1.07,0.43),-0.69,68.0)
	root.remove_child(openings)
	openings.free()
	quit(1 if failed else 0)

func compare(eye: Vector3, yaw: float, fov: float) -> void:
	camera.fov = fov
	camera.transform = body.transform*Transform3D(Basis(Vector3.UP,yaw),eye)
	camera.force_update_transform()
	body.force_update_transform()
	openings.follow(camera,camera.transform,body)
	for i in 4: await RenderingServer.frame_post_draw
	var field := openings.get_texture().get_image()
	var deltas := PackedFloat32Array()
	var blocked := 0
	var leaks := 0
	for y in range(13,field.get_height(),27):
		for x in range(11,field.get_width(),31):
			var pixel := (Vector2(x,y)+Vector2(0.5,0.5))*Vector2(root.size)/Vector2(field.get_size())
			var ray := body.basis.inverse()*camera.project_ray_normal(pixel)
			var nearest := INF
			for i in range(0,triangles.size(),3):
				var at = Geometry3D.ray_intersects_triangle(eye,ray,triangles[i],triangles[i+1],triangles[i+2])
				if at!=null: nearest = minf(nearest,-(camera.transform.affine_inverse()*(body.transform*at)).z)
			var channel := field.get_pixel(x,y)
			if nearest==INF:
				blocked += 1
				if channel.a>0.1: leaks += 1
			elif channel.a>0.99:
				var digits := ((Vector3(channel.r,channel.g,channel.b)-Vector3.ONE*0.18)*(15.0/0.70)).round()
				deltas.append(absf(nearest-4.0*digits.dot(Vector3(256,16,1))/4095.0))
			else:
				leaks += 1
	deltas.sort()
	var error := deltas[int(0.95*deltas.size())] if not deltas.is_empty() else INF
	var valid := deltas.size()>45 and blocked>8 and leaks<=2 and error<0.008
	print("Opening map: ",deltas.size()," glazed rays, ",blocked," blocked, ",leaks," disagreements, p95 axial error ",error," m")
	if valid:
		print("PASS: native pane rays agree with the moving driver's opening map")
	else:
		failed = true
		push_error("The opening map disagrees with the actual glazing")
