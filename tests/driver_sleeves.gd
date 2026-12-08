extends SceneTree
## Compare the drawn sleeve against skinning the original imported bones and weights.
const Car = preload("res://car.gd")
const Driver = preload("res://seated_driver.gd")
const LAYER := 1 << 17
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func frame() -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(440,320)
	var car := Car.new()
	car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(car)
	car.pick(0)
	var driver: Driver = car.driver
	driver.show()
	var kit := Driver.KIT.instantiate()
	var bones := kit.get_node("SleeveRig/Skeleton3D") as Skeleton3D
	var reference := bones.get_node("Sleeve") as MeshInstance3D
	bones.owner = null
	reference.owner = null
	bones.reparent(driver,false)
	kit.free()
	driver._cloth(reference)
	reference.layers = LAYER
	var camera := Camera3D.new()
	camera.cull_mask = LAYER
	camera.near = 0.02
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.MAGENTA
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.74,0.6,0)
	root.add_child(sun)
	var bind := bones.get_bone_global_rest(0).basis
	for side in 2:
		var arm := driver.arms[side]
		var layers := arm.layers
		arm.layers = LAYER
		for wheel: float in [-0.52,0.0,0.49]:
			driver.steer_to(wheel,true)
			var joint := arm.transform*(Vector3.BACK*driver.UPPER_ARM)
			var aim := driver.to_global(joint)
			camera.position = aim+Vector3(-0.34 if side==0 else 0.34,0.18,-0.23)
			camera.look_at(aim)
			bones.set_bone_pose_position(0,arm.position)
			bones.set_bone_pose_rotation(0,(arm.basis*bind).get_rotation_quaternion())
			var turn := Basis(Vector3.RIGHT,driver.elbow_angles[side])
			bones.set_bone_pose_rotation(1,(bind.inverse()*turn*bind).get_rotation_quaternion())
			arm.hide()
			reference.show()
			var earlier := await frame()
			reference.hide()
			arm.show()
			var actual := await frame()
			_compare(earlier,actual,"%s at %.2f rad"%["left" if side==0 else "right",wheel])
		arm.layers = layers
	car.queue_free()
	camera.queue_free()
	sun.queue_free()
	await process_frame
	quit(1 if failed else 0)

func _compare(earlier: Image, actual: Image, pose: String) -> void:
	var area := 0
	var edge := 0
	var difference := 0.0
	for y in earlier.get_height():
		for x in earlier.get_width():
			var a := earlier.get_pixel(x,y)
			var b := actual.get_pixel(x,y)
			var ref_sleeve := a.g>0.08 or a.r<0.7
			var new_sleeve := b.g>0.08 or b.r<0.7
			if ref_sleeve!=new_sleeve: edge += 1
			if ref_sleeve and new_sleeve:
				area += 1
				difference += absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
	var error := difference/maxi(area*3,1)
	print(pose," pixels ",area," silhouette delta ",edge," mean RGB delta ",error)
	if area>4000 and edge<area*0.012 and error<0.016:
		print("PASS: original sleeve silhouette, cloth and seams with ",pose)
	else:
		failed = true
		push_error("Sleeve pose or material mismatch: "+pose)
