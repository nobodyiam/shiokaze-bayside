extends SceneTree
## A visually obstructed lane can still pass a driving test: the scenery has no collision.
## Cast against the actual imported cliff triangles and compare to the optical water field.
var failures := 0

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if ok: print("PASS: ",detail)
	else:
		failures += 1
		push_error(detail)

func _test() -> void:
	var road := preload("res://harbor.gd").new()
	root.add_child(road)
	var cape: Node3D = road.get_node("OuterHeadland")
	var bodies := 0
	for part: MeshInstance3D in cape.find_children("*","MeshInstance3D",true,false):
		var body := StaticBody3D.new()
		body.collision_layer = 1 if part.material_override else 2
		part.add_child(body)
		var hull := CollisionShape3D.new()
		hull.shape = part.mesh.create_trimesh_shape()
		body.add_child(hull)
		if part.material_override: bodies += 1
	check(bodies==2 and cape.find_children("*","MeshInstance3D",true,false).size()==4,
		"both scanned ridges and their two coastal pine stands are present")
	await physics_frame
	await physics_frame
	var space := road.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.hit_back_faces = true
	ray.collision_mask = 3
	var obstruction := 0
	for station in range(6880,7470,2):
		for lane in [-9.0,-6.5,-3.3,0.0,3.3,6.5,9.0]:
			var p := road.point(station,lane)
			ray.from = p+Vector3.UP*54
			ray.to = p-Vector3.UP*0.4
			if not space.intersect_ray(ray).is_empty(): obstruction += 1
	check(obstruction==0,"the continuous driving corridor and both guardrails clear the rocks and trees")
	var field: Image = road.harbor_water.get_shader_parameter("cape_shoal").get_image()
	ray.collision_mask = 1
	var worst := 0.0
	var tested := 0
	var bounds := Rect2(-120,-250,260,430)
	for row in range(3,field.get_height(),11):
		for col in range(3,field.get_width(),11):
			var pixel := field.get_pixel(col,row)
			var elevation := pixel.r*64.0-9.0
			if elevation< -4.05: continue
			var xz := bounds.position+(Vector2(col,row)+Vector2(0.5,0.5))/Vector2(field.get_size())*bounds.size
			var p := cape.to_global(Vector3(xz.x,0,xz.y))
			ray.from = p+Vector3.UP*54
			ray.to = p-Vector3.UP*9.5
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				worst = INF
			else:
				worst = maxf(worst,absf(hit.position.y-elevation))
			tested += 1
	print("Water/cliff height checks ",tested,", greatest difference ",worst," m")
	check(tested>100 and worst<0.7,"the water samples the heights of the actual rendered land")
	road.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)
