extends SceneTree
## Compare the same corner entry with and without opposite lock, then stop
## on the same straight with two different water films.
const DT := 1.0/60.0
var game
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		push_error(detail)
		failed = true

func enter_at(station: float, speed: float, lane: float) -> void:
	game._restart(station)
	game.speed_value = speed
	game.lateral = lane
	game.transmission.reset(speed,game.car.spec.top)
	game._place(0.0)

func slide(countersteer: bool) -> Vector3:
	enter_at(1684.0,38.5,3.65)
	var peak := 0.0
	var residual := 0.0
	var last_wheel := 0.0
	var fastest := 0.0
	var max_lock := 0.0
	var handoff := 0.0
	var coupled := true
	for tick in 150:
		var steer := -0.90 if tick<33 else (0.94 if countersteer and tick<77 else 0.0)
		var handbrake := float(tick>7 and tick<33)
		var front: float = game.car.spin_wheels[0].rotation.x
		var rear: float = game.car.spin_wheels[2].rotation.x
		game._run_step(DT,0.42 if tick>=33 else 0.05,0.0,steer,handbrake)
		peak = maxf(peak,absf(rad_to_deg(game.axle_slip.angle)))
		var car = game.car
		var wheel: float = car.rack_angle*car.STEERING_RATIO
		fastest = maxf(fastest,absf(wheel-last_wheel)/DT)
		max_lock = maxf(max_lock,absf(wheel))
		last_wheel = wheel
		var driver = car.driver
		var left: float = driver.hands[0].position.z
		var right: float = driver.hands[1].position.z
		handoff = maxf(handoff,maxf(left,right))
		coupled = coupled and minf(left,right)<0.001 and wrists_meet_gloves(driver)
		if tick==29:
			var front_rotation := absf(angle_difference(front,game.car.spin_wheels[0].rotation.x))
			var rear_rotation := absf(angle_difference(rear,game.car.spin_wheels[2].rotation.x))
			var yaw := rad_to_deg(game.car.velocity.angle_to(-game.car.basis.z))
			check(front_rotation>0.4 and rear_rotation<0.12*front_rotation and yaw>8.0,
				"rear wheels lock while the fronts roll and the chassis yaws across its path")
		if tick==66:
			residual = rad_to_deg(game.axle_slip.angle)
	check(game.hits==0,"the corner test clears both barriers and moving traffic")
	if countersteer:
		check(max_lock>PI and fastest<deg_to_rad(900.0),"the driver feeds more than half a turn of opposite lock at a bounded column speed")
		check(coupled and handoff>0.03,"one glove holds the rim while the other regrips, with both sleeves reaching their own wrists")
	return Vector3(peak,residual,game.lateral)

func wrists_meet_gloves(driver) -> bool:
	for i in 2:
		var side := -1.0 if i==0 else 1.0
		var hand: Node3D = driver.hands[i]
		var own_side: Vector3 = hand.transform*Vector3(0.186*side,-0.059,0.070)
		var cuff: Vector3 = driver.grip.transform*own_side-driver.position
		var arm: MeshInstance3D = driver.arms[i]
		var bend: Vector2 = arm.get_instance_shader_parameter(&"elbow_turn")
		var wrist: Vector3 = arm.transform*(Vector3.BACK*driver.UPPER_ARM+Vector3(0,-bend.y,bend.x)*driver.FOREARM)
		if own_side.x*side<0 or wrist.distance_to(cuff)>0.001:
			return false
	return true

func stopping_distance(film: float) -> float:
	enter_at(60.0,120.0/3.6,0.0)
	var pitch := 0.0
	for tick in 360:
		game.harbor_track.weather.local_film = film
		game._run_step(DT,0.0,1.0,0.0)
		pitch = minf(pitch,game.car.coachwork.rotation.x)
		if game.speed_value<0.01:
			break
	check(game.speed_value<0.01 and game.hits==0 and pitch<deg_to_rad(-0.45),"service braking loads the nose and stops the car without contact")
	var eye: Vector3 = game.car.driver.neck.global_transform*game.car.driver.EYES
	game._update_camera(DT)
	check(eye.distance_to(game.camera.position)<0.00005,"the stationary cockpit has no road vibration")
	return game.route_s-60.0

func lane_change(film: float) -> Vector2:
	enter_at(60.0,40.0,0.0)
	var peak := 0.0
	for tick in 30:
		game.harbor_track.weather.local_film = film
		game._run_step(DT,0.0,0.0,1.0)
		peak = maxf(peak,absf(game.lateral_acceleration))
	return Vector2(peak,game.lateral)

func test_handbrake_binding(event: InputEvent) -> void:
	enter_at(60.0,33.0,0.0)
	event.set("pressed",true)
	Input.parse_input_event(event.duplicate())
	Input.flush_buffered_events()
	for tick in 14:
		game._physics_process(DT)
	var locked: bool = game.car.rear_lock>0.95 and game.brake_pressure==0.0
	event.set("pressed",false)
	Input.parse_input_event(event.duplicate())
	Input.flush_buffered_events()
	for tick in 22:
		game._physics_process(DT)
	check(locked and game.car.rear_lock==0.0,"%s holds and releases only the rear axle"%event.as_text())

func test_drift_sightline() -> void:
	for sideslip: float in [-0.38,0.38]:
		enter_at(1024.0,39.0,0.0)
		var error := 0.0
		for i in 24:
			game.axle_slip.angle = sideslip*(i+1)/24.0
			game._place(DT)
			game._update_camera(DT)
			var future: Vector3 = game.track.point(game.route_s+1.18*game.speed_value)
			var ray: Vector3 = game.camera.to_local(future)
			error = maxf(error,absf(atan2(ray.x,-ray.z)))
		check(error<deg_to_rad(3.0) and absf(game.car.driver.gaze_yaw-sideslip)<0.06,
			"the cockpit sightline stays on the driven lane as the bonnet swings across it")

func test_seat_yaw() -> void:
	var car = game.car
	for direction: float in [-1,1]:
		car.reset_at(Vector3.ZERO,Vector3.FORWARD)
		car.highway_pose(Vector3.ZERO,0.0,30.0,0.0,0.0,false,0.0,0.0)
		for i in 16:
			var time := i*DT
			car.highway_pose(Vector3.ZERO,direction*time*time,30.0,0.0,0.0,false,DT,0.0)
		var travel: Vector3 = car.driver.seat_travel
		check(-travel.x*direction>0.0007 and travel.z*direction>0.00045,
			"yaw acceleration loads opposite bolsters and belts at the offset driver seat")

func test_crossfall() -> void:
	var track = game.track
	var greatest_step := 0.0
	for station in range(1680,2337):
		var roll: float = track.bank_at(station)
		greatest_step = maxf(greatest_step,absf(roll-track.bank_at(station-1)))
	check(track.bank_at(1680)==0.0 and track.bank_at(1968)==0.0 and track.bank_at(2336)==0.0 and greatest_step<0.002,
		"the portal and both bend transitions meet continuously at road level")
	for s: float in [1750,1816,1912,2140]:
		enter_at(s,40.0,3.0)
		var basis_on_bed: Basis = track.road_basis(s,3.0)
		var along: Vector3 = track.point(s+1.0,3.0)-track.point(s-1.0,3.0)
		var across: Vector3 = track.point(s,4.0)-track.point(s,2.0)
		check(absf(basis_on_bed.y.dot(along.normalized()))<0.001 and absf(basis_on_bed.y.dot(across.normalized()))<0.001
			and game.car.basis.y.dot(basis_on_bed.y)>0.99999,"the chassis follows the local wheel contact plane at %.0f m"%s)
		var curvature: float = track.curvature_at(s)
		game._run_step(DT,0.0,0.0,0.0)
		var planar: float = curvature*game.speed_value**2-game.lateral_v/DT
		var bank: float = track.bank_at(s)
		var tyre_force := planar*cos(bank)-9.81*sin(bank)
		check(absf(game.lateral_acceleration-tyre_force)<0.02 and absf(planar)>absf(game.lateral_acceleration),
			"the bank carries part of the lateral acceleration at %.0f m"%s)
		if s==1816:
			print("Left apex at 144 km/h: %.3f m/s² lateral in the road plane, %.3f m/s² relative to horizontal; deck rise %.3f m"%
				[game.lateral_acceleration,planar,track.point(s,5.96).y-track.point(s,-5.96).y])

func coast_at_apex(speed: float, film: float, station := 1770.0) -> Vector3:
	enter_at(station,speed,0.0)
	var peak := 0.0
	var cue := Vector2.ZERO
	for tick in 60:
		game.harbor_track.weather.local_film = film
		game._run_step(DT,0.0,0.0,0.0)
		peak = maxf(peak,absf(game.lateral_acceleration))
		cue = cue.max(game._pad_forces())
	check(game.hits==0 and cue.y<0.03,"coasting wide on both axles does not signal a loose rear or hit the barrier")
	return Vector3(game.lateral,peak,cue.x)

func unwind(lock: float) -> Vector4:
	enter_at(1742.0,46.0,3.0)
	game.harbor_track.weather.wetness = 0.87
	var front := 0.0
	for tick in 74:
		game._run_step(DT,0.0,0.0,-1.0 if tick<22 else lock)
		if tick>=24 and tick<49: front -= game.axle_slip.side_force.x/25.0
	check(game.hits==0,"the coasting steering comparison clears the rail and traffic")
	return Vector4(front,game.lateral,game.speed_value,rad_to_deg(game.car.rack_angle*game.car.STEERING_RATIO))

func _test() -> void:
	game = load("res://game.tscn").instantiate()
	var path := "user://driver-feedback-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game._start_harbor(false)
	game._cycle_camera()
	game._cycle_camera()
	var held := unwind(-1.0)
	var eased := unwind(-0.18)
	print("FULL/EASED front m/s², outward lane m, speed m/s, column degrees: ",held," / ",eased)
	check(eased.x>held.x*1.10 and held.y-eased.y>0.12 and eased.z>held.z+0.12 and eased.w+45.0<held.w,
		"unwinding from the same entry tightens the line and loses less speed with both pedals released")
	var axle := preload("res://axle_slip.gd").new()
	var effort := PackedFloat32Array()
	var shoulder := PackedFloat32Array()
	for fraction in [0.30,0.72,0.96,1.30]:
		for i in 28:
			axle.advance(DT,44,0.0,float(fraction)*9.1,0.0,0.0,9.1,2.4,Vector2(0.46,0.52),Vector2.ONE)
		effort.append(axle.column_load)
		shoulder.append(axle.shoulder_slip)
	check(effort[1]>effort[0] and effort[1]>1.20*effort[2] and shoulder[0]<0.001 and shoulder[2]>0.48,
		"the column builds up before peak force and the front shoulder is audible before gross breakaway")
	test_crossfall()
	test_drift_sightline()
	test_seat_yaw()
	var fast := coast_at_apex(50.0,0.85)
	var slow := coast_at_apex(36.0,0.85)
	var dry_apex := coast_at_apex(50.0,0.10)
	var right := coast_at_apex(58.0,0.85,2110.0)
	check(fast.x>1.0 and fast.x>dry_apex.x+0.4 and slow.x<0.2 and right.x < -1.0,
		"excess entry speed opens the radius on either hand and dry tyres carry more speed")
	check(fast.y<dry_apex.y-1.0 and fast.z>0.29 and fast.z>dry_apex.z and slow.z<0.02,
		"on the same bank and grade wet tyres saturate earlier and the front motor signals the loss of grip")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SHIFT
	key.keycode = KEY_SHIFT
	test_handbrake_binding(key)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	test_handbrake_binding(button)
	var caught := slide(true)
	var coasting := slide(false)
	print("Opposite lock vs neutral at 0.55 s: %.2f / %.2f deg, peak %.2f deg"%[caught.y,coasting.y,caught.x])
	check(caught.x>15.0 and absf(caught.y)<3.0 and absf(coasting.y)>10.0 and caught.z-coasting.z>2.0,"opposite lock recovers the slide and changes the exit line")
	var dry := stopping_distance(0.12)
	var wet := stopping_distance(0.90)
	check(game._pad_forces()==Vector2.ZERO,"holding the brake at a stop silences both motors")
	print("120–0 km/h on a straight: %.2f m light film / %.2f m wet"%[dry,wet])
	check(wet>dry*1.10 and dry>38.0 and wet<88.0,"a wetter surface needs more stopping distance")
	var dry_turn := lane_change(0.05)
	var wet_turn := lane_change(0.95)
	print("144 km/h unbraked lane change, 0.5 s: dry %.2f m/s², %.2f m; wet %.2f m/s², %.2f m"%[dry_turn.x,dry_turn.y,wet_turn.x,wet_turn.y])
	check(wet_turn.x<dry_turn.x*0.90 and wet_turn.y<dry_turn.y*0.90 and wet_turn.y>0.85,"wet tyres build less lateral force while the driver can still change lanes")
	print("Physical controllers present: ",Input.get_connected_joypads())
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
