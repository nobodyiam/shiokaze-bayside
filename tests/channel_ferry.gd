extends SceneTree
const Ferry = preload("res://channel_ferry.gd")

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var road := preload("res://harbor.gd").new()
	root.add_child(road)
	var ferry = road.ferry
	var turn := PI*Ferry.RADIUS
	var straight := Ferry.EAST-Ferry.WEST
	var cycle := 2.0*(straight+turn)/Ferry.SPEED
	var nearest := INF
	var error := 0.0
	for tick in range(ceili(cycle)):
		var boat := Ferry.course(tick)
		var step := Ferry.course(tick+0.02).origin-boat.origin
		error = maxf(error,(step/0.02+boat.basis.x*Ferry.SPEED).length())
		for station in range(0,int(road.length),32):
			var p: Vector3 = boat.affine_inverse()*road.point(station)
			var delta := Vector2(maxf(0.0,absf(p.x)-47.0),maxf(0.0,absf(p.z)-10.0))
			nearest = minf(nearest,delta.length())
	var cycle_error: float = Ferry.course(132.0).origin.distance_to(Ferry.course(132.0+cycle).origin)
	ferry.place(132.0)
	var recorded: Transform3D = ferry.global_transform
	ferry.place(0.0)
	ferry.place(132.0)
	var trail: PackedVector2Array = road.harbor_water.get_shader_parameter("ferry_trail")
	var aligned: bool = trail.size()==6
	for i in trail.size():
		var stern := Ferry.course(132.0-5.0*i)*Vector3(40,0,0)
		aligned = aligned and trail[i].distance_to(Vector2(stern.x,stern.z))<0.005
	var ok: bool = nearest>65.0 and error<0.025 and cycle_error<0.005 and aligned and recorded.is_equal_approx(ferry.global_transform)
	print("FERRY clearance_to_centreline_m=",nearest," velocity_error_m/s=",error," closure_m=",cycle_error," historic_stern=",aligned)
	if not ok: push_error("Outer shipping lane, replay clock or wake registration failed.")
	road.free()
	quit(0 if ok else 1)
