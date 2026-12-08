extends SceneTree
## Compare the same S30, setup and tyre speed on the level deck and the crest.
const DT := 1.0/60.0
const SPEED := 55.0
var game
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func enter(station: float) -> void:
	game._restart(station)
	game.speed_value = SPEED
	game.transmission.reset(SPEED,game.car.spec.top)
	game._place(0.0)

func bearing_load(station: float) -> float:
	enter(station)
	# Settle the four struts at the speed and curvature of this road section.
	for i in 180: game._place(DT)
	return game.car.suspension.normal_forces().dot(Vector4.ONE)

func _test() -> void:
	game = preload("res://game.tscn").instantiate()
	var path := "user://quay-crest-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	await game._start_harbor(false)
	game.set_physics_process(false)
	var road = game.track
	var top: float = (road.RISE_START+road.RISE_END)*0.5
	check(is_equal_approx(road.point(top).y,road.CREST_HEIGHT) and road.point(road.RISE_START).y==0.0
		and road.point(road.RISE_END).y==0.0,"level portals and fixed-height crest share the driving mesh")
	var steep := 0.0
	var error := 0.0
	var alignment := 1.0
	for station in range(int(road.RISE_START)-2,int(road.RISE_END)+2,4):
		steep = maxf(steep,absf(road.vertical_profile(station).y))
		for x: float in [-5.0,0.0,5.0]:
			var chord: Vector3 = (road.point(station+0.5,x)-road.point(station-0.5,x))
			var frame: Basis = road.road_basis(station,x)
			error = maxf(error,absf(chord.length()-road.metres_per_station(station,x)))
			alignment = minf(alignment,chord.normalized().dot(-frame.z))
	check(steep>0.042 and steep<0.044 and error<0.001 and alignment>0.99999,
		"inside and outside tyre paths follow the graded and banked pavement")
	var flat := bearing_load(1200.0)
	var crown: float = road.BRIDGE_END*0.5
	var bridge_load := bearing_load(crown)
	var bridge_support: float = 1.0+SPEED*SPEED*road.vertical_profile(crown).z/9.81
	var clearance: float = road.point(crown,0.0,-preload("res://quay_viaduct.gd").SOFFIT).y-preload("res://channel_ferry.gd").SEA
	var slope := 0.0
	for station in range(0,int(road.BRIDGE_END),4):
		slope = maxf(slope,absf(road.vertical_profile(station).y))
	print("MAIN SPAN crown_m %.2f clearance_m %.2f grade_pct %.2f load_ratio %.4f"%
			[road.point(crown).y,clearance,100*slope,bridge_load/flat])
	check(clearance>20.3 and slope>0.054 and slope<0.055 and road.vertical_profile(road.BRIDGE_END)==Vector3.ZERO,
			"the central span clears the water and eases back to a level tunnel entrance")
	check(absf(bridge_load/flat-bridge_support)<0.003 and bridge_load/flat<0.90,
			"the four spring loads ease across the measured main span crown")
	var touring_eye: Camera3D = game.camera
	var saved := touring_eye.global_transform
	touring_eye.global_position = road.point(6800,3.65,1.35)
	var distant:Vector3 = road.point(664)+Vector3.UP*24.0
	touring_eye.look_at(distant)
	check(touring_eye.global_position.distance_to(distant)>1000 and touring_eye.is_position_in_frustum(distant),
			"the bridge tower remains in the driving frustum from the outer breakwater")
	touring_eye.global_transform = saved
	var plumb := true
	for tower: Node3D in get_nodes_in_group("bridge_pylon"):
		plumb = plumb and tower.global_basis.y.dot(Vector3.UP)>0.99999
	var channel_open := true
	for child: Node in road.get_node("BridgeDeck").get_children():
		if str(child.name).begins_with("Pier"):
			var station := str(child.name).trim_prefix("Pier").to_int()
			if station>194 and station<1134: channel_open=false
	check(plumb and channel_open,"upright towers and stay fans carry the deck across an open central channel")
	var crest := bearing_load(top)
	var expected: float = 1.0+SPEED*SPEED*road.vertical_profile(top).z/9.81
	print("CREST grade_peak_pct=%.3f flat_N=%.1f crest_N=%.1f load_pct=%.2f"%[100*steep,flat,crest,100*crest/flat])
	check(absf(crest/flat-expected)<0.003 and crest/flat<0.83,"the S30 unloads through its physical springs and tyre contacts at 198 km/h")
	enter(1856.0)
	game._run_step(DT,0.0,0.0,0.0)
	var uphill: float = game.speed_value
	enter(2*top-1856.0)
	game._run_step(DT,0.0,0.0,0.0)
	check(game.speed_value-uphill>0.012,"the coasting car loses more speed on the climb than on the descent")
	var eye: Vector3 = road.to_global(road.point(1856,0.0,1.42))
	var plane: Plane = road._mirror_plane(eye,1856)
	var foot := plane.project(eye)
	check(absf(plane.distance_to(eye)-1.42)<0.01 and absf(plane.normal.y-1.0)>0.0007
		and absf(foot.y-road.point(1856).y)<0.015,"the reflected port uses the tangent below the driver's eye")
	if DisplayServer.get_name()!="headless":
		game.camera.global_position = eye
		road.reflect_wet_road(game.camera,1856)
		var reflected: Vector3 = road.mirror.eye.global_position
		check(reflected.distance_to(2*foot-eye)<0.002,"Metal reflects the real camera across the elevated approach")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
