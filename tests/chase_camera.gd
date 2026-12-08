extends SceneTree
## The actual driving rig must show the upcoming line, keep the rear bumper
## visible around nearby traffic, and stay continuous on the harbour circuit.
const DT := 1.0/60
var game
var failed := false

func _initialize(): call_deferred("_test")

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		push_error(label)
		failed = true

func screen(world: Vector3) -> Vector2:
	var eye: Camera3D = game.camera
	var v := eye.global_transform.affine_inverse()*world
	var cot := 1.0/tan(deg_to_rad(eye.fov)*0.5)
	return Vector2(0.5+0.5*cot*v.x/maxf(0.01,-v.z)*9.0/16.0,0.5-0.5*cot*v.y/maxf(0.01,-v.z))

func pose(station: float, x: float, speed: float, snap: bool) -> void:
	game.route_s = station
	game.lateral = x
	game.speed_value = speed
	game._place(0.0)
	game._update_camera(DT,snap)

func rear_corners() -> Vector2:
	var dims: Vector3 = game.car.spec.size
	var y := Vector2.ZERO
	for side in 2:
		y[side] = screen(game.car.global_transform*Vector3((-1+2*side)*dims.x*0.48,0.10,dims.z*0.50)).y
	return y

func _test():
	game = preload("res://game.tscn").instantiate()
	var path := "user://chase-rig-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	var views := true
	var largest_error := 0.0
	for model in game.buttons.size():
		game.buttons[model].pressed.emit()
		await game._start_harbor(false)
		for s: float in [1820.0,2150.0]:
			game.lateral_acceleration = signf(game.track.curvature_at(s))*8.0
			pose(s,0.0,44.0,true)
			var ahead: Vector3 = game.track.point(s+2.15*44.0)
			largest_error = maxf(largest_error,absf(screen(ahead).x-0.5))
			var behind: Vector3 = game.car.global_transform.affine_inverse()*game.camera.position
			var corners := rear_corners()
			views = views and behind.x*signf(game.track.curvature_at(s))>0.70
			views = views and minf(corners.x,corners.y)>0.62 and maxf(corners.x,corners.y)<0.935
		game._back_to_garage()
	print("Five cars, maximum bend exit offset in frame widths ",largest_error)
	check(views and largest_error<0.043,"all five cars show their rear quarter and the next two seconds of road in both bends")
	game.buttons[0].pressed.emit()
	await game._start_harbor(false)
	game._restart(602.45)
	var freight: Dictionary = game.traffic.active[2]
	var road = game.track
	var truck := AABB(Vector3(-freight.w,0,-freight.l),Vector3(2*freight.w,freight.height,2*freight.l))
	var occluded := false
	var cropped := false
	var exit_floor := 1.0
	var peak_step := 0.0
	var last := Vector3.ZERO
	for i in 200:
		var lane := float(road.LANE_WIDTH)*(1.0-smoothstep(0,120,i))
		pose(602.45,lane,31.0,i==0)
		var inverse: Transform3D = freight.node.global_transform.affine_inverse()
		var eye: Vector3 = game.camera.position
		var dims: Vector3 = game.car.spec.size
		var boot: Vector3 = game.car.global_transform*Vector3(0,0.80*dims.y,0.40*dims.z)
		occluded = occluded or truck.intersects_segment(inverse*boot,inverse*eye)!=null
		exit_floor = minf(exit_floor,screen(road.point(602.45+31.0*2.1,lane)).y)
		var y := rear_corners()
		cropped = cropped or maxf(y.x,y.y)>0.945
		if i>0: peak_step = maxf(peak_step,last.distance_to(eye))
		last=eye
	print("Lorry visibility blocked=",occluded," cropped=",cropped," exit y=",exit_floor," peak eye step=",peak_step," settled angle=",game.chase_camera.lift_angle)
	check(not occluded and not cropped and exit_floor>0.17 and peak_step<0.12 and game.chase_camera.lift_angle<0.002,
		"a close following lorry leaves the entire bumper visible and the arm settles after moving out")
	game._restart(road.length-1.0)
	pose(road.length-0.12,-4.9,74,true)
	var before: Vector3 = game.camera.position
	pose(0.12,-4.9,74,false)
	check(before.distance_to(game.camera.position)<0.30,"the chase arm follows the same road tangent across the lap seam")
	game._cycle_camera()
	game._cycle_camera()
	var eyes: Vector3 = game.car.driver.neck.global_transform*game.car.driver.EYES
	check(game.cockpit and game.camera.position.distance_to(eyes)<0.001,"cycling into the cockpit places the eye at the driver")
	game._cycle_camera()
	check(not game.hood and game.camera.position.distance_to(game.chase_camera.eye)<0.001,"returning to chase view starts at the current vehicle")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
