extends SceneTree
const Impact = preload("res://fleet_impact.gd")
const STEP := 1.0/60
var game
var failed := false

func _initialize(): call_deferred("_test")
func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func _test() -> void:
	game = load("res://game.tscn").instantiate()
	var path := "user://fleet-touch-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	await game._start_harbor(false)
	var shapes: Array = game.traffic.bumpers
	for i in shapes.size():
		var extent := Impact._project(shapes[i],Vector2.UP)
		check(shapes[i].size()>=8 and extent.y-extent.x>4.0,"traffic model %d has a bumper-height shell"%i)
	check(Impact._project(shapes[2],Vector2.UP).y>3.75,"the freight cab and rear bumper define the long truck outline")
	var exact := true
	for hull: PackedVector2Array in [game.rail.hull,shapes[0],shapes[1],shapes[2]]:
		var support := hull.size()/2
		for i in 180:
			var axis := Vector2.from_angle(i*2.399963)
			support = Impact._support(hull,axis,support)
			exact = exact and absf(hull[support].dot(axis)-Impact._project(hull,axis).y)<0.00002
	check(exact,"walking support vertices preserves the extrema of each measured shell")
	var front := await run_case("centre",1,STEP)
	var corner := await run_case("corner",1,STEP)
	var side := await run_case("flank",1,STEP)
	var mirror := await run_case("flank",-1,STEP)
	var fine := await run_case("flank",1,STEP/2.0)
	var rear := await run_case("overtaken",1,STEP)
	check(front.loss>14 and front.gain>8 and absf(front.spin)<0.40,"a centred rear-end transfers forward momentum to the wagon")
	check(corner.loss<front.loss-3.0 and absf(corner.spin)>absf(front.spin)+0.4,"a corner strike produces yaw and preserves more speed")
	check(side.loss<1.6 and side.hit<front.hit and side.rub>0.0 and absf(side.patch.x)>0.67,"flank contact excites the side panel without a longitudinal speed penalty")
	check(absf(side.loss-mirror.loss)<0.35 and side.patch.x*mirror.patch.x<0.0 and side.side_kick*mirror.side_kick<0.0,
			"mirrored rubs reach the opposite fender and push the driver away")
	check(absf(side.loss-fine.loss)<0.52,"60 and 120 Hz preserve the glancing result")
	check(rear.loss< -4.0 and rear.gain< -3.0 and rear.dx<0.12 and rear.patch.y< -1.5,"a faster following wagon nudges the player forward through the rear bumper")
	var clear := await run_case("clear",1,STEP)
	check(not clear.touched and clear.near>0 and clear.hit==0,"an actual clear pass keeps its close-pass score and quiet bodywork")
	var away := await steer_after_contact(0.65)
	var inward := await steer_after_contact(-0.65)
	check(away>inward+0.55 and inward>1.55,"turning away after a rub opens space while holding into the wagon keeps the panels in contact")
	_sweep()
	await _replay()
	await process_frame
	game._back_to_garage()
	check(game.traffic.impact_load==Vector2.ZERO and game.traffic.contact_rub==0 and not game.body_sound.panel.playing and not game.body_sound.scrape.playing,"the garage clears the two vehicle-contact voices and loads")
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))

func run_case(mode: String, sign_x: float, dt: float) -> Dictionary:
	game._restart(game.START)
	await process_frame
	var wagon: Dictionary = game.traffic.active[0]
	game.speed_value = 60.0
	game.route_s = wagon.s-14.0
	game.lateral = 0.0 if mode=="centre" else 1.59*sign_x
	if mode=="flank":
		game.route_s = wagon.s-1.0
		game.lateral = 2.05*sign_x
		game.lateral_v = -3.3*sign_x
	if mode=="overtaken":
		game.route_s = wagon.s+5.0
		game.lateral = 0.10
		game.speed_value = 20.0
	if mode=="clear": game.lateral = 2.24
	game.heading_offset = asin(game.lateral_v/game.speed_value)
	game.transmission.reset(game.speed_value,game.car.spec.top)
	game._place(0.0)
	var out := {"touched":false,"loss":0.0,"gain":0.0,"spin":0.0,"dx":0.0,"hit":0.0,"rub":0.0,"patch":Vector2.ZERO,"side_kick":0.0,"near":0}
	var max_tilt := 0.0
	for tick in ceili(1.6/dt):
		var player_speed: float = game.speed_value
		var other_speed: float = wagon.speed
		var lane: float = game.lateral
		var body_angle: float = game.heading_offset+game.axle_slip.angle
		game._run_step(dt,0.65,0,-0.45*sign_x if mode=="flank" and tick*dt<8.0/60 else 0.0)
		if game.hits>0 and not out.touched:
			out.touched = true
			out.loss = player_speed-game.speed_value
			out.gain = wagon.speed-other_speed
			out.dx = absf(game.lateral-lane)
			out.patch = game.traffic.contact_patch
			out.hit = game.traffic.contact_hit
			out.spin = game.axle_slip.rate
			out.side_kick = game.traffic.impact_load.x
			check(absf(angle_difference(body_angle,game.heading_offset+game.axle_slip.angle))<0.035,
				"%s preserves the shell heading through the impulse"%mode)
		max_tilt = maxf(max_tilt,wagon.tilt.length())
		out.rub = maxf(out.rub,game.traffic.contact_rub)
	out.near = game.near
	if mode=="centre": check(max_tilt>0.025 and max_tilt<0.11,"the struck wagon loads its suspension within a bounded pitch travel")
	if mode=="flank": check(game.passed==0 and game.near==0 and game.traffic.contact_rub<0.001,"a scraped wagon gives no clean-pass credit and release stops the friction")
	return out

func steer_after_contact(steer: float) -> float:
	game._restart(game.START)
	await process_frame
	var row: Dictionary = game.traffic.active[0]
	row.speed = 48.0
	row.cruise = 48.0
	game.speed_value = 50.0
	game.route_s = row.s-0.8
	game.lateral = 2.0
	game.lateral_v = -2.6
	game.heading_offset = asin(game.lateral_v/game.speed_value)
	game.transmission.reset(50,game.car.spec.top)
	game._place(0.0)
	for tick in 60:
		game._run_step(STEP,0.65,0,-0.35)
		if game.hits>0: break
	check(game.hits==1,"the paired steering test reaches the wagon's side")
	for tick in 32: game._run_step(STEP,0.65,0,steer)
	return absf(game.lateral-row.x)

func _sweep() -> void:
	var shape := PackedVector2Array([Vector2(-1,-2),Vector2(1,-2),Vector2(1,2),Vector2(-1,2)])
	var bumper := Impact.new()
	check(bumper.find(shape,0,shape,0,Vector2(0,5),Vector2(0,11),0,1.0/30) and bumper.normal.y< -0.99,"a swept contact catches a bumper even when the final shells are clear")
	check(not bumper.find(shape,0,shape,0,Vector2(0,-5),Vector2(0,-0.9),0,STEP),"a separated vehicle moving away applies no impulse")
	var a := Vector2(1,54)
	var b := Vector2(0,32)
	bumper.find(shape,0,shape,0,Vector2(1.35,-3.9),Vector2(0.02,0.40),0,STEP)
	bumper.solve(a,0,b,0,1100,1470,1830,3900)
	var p := a+bumper.impulse/1100.0
	var q := b-bumper.impulse/1830.0
	var wa := -bumper.player_arm.cross(bumper.impulse)/1470.0
	var wb := bumper.other_arm.cross(bumper.impulse)/3900.0
	var before := 1100*a.length_squared()+1830*b.length_squared()
	var after := 1100*p.length_squared()+1830*q.length_squared()+1470*wa*wa+3900*wb*wb
	check((1100*p+1830*q-1100*a-1830*b).length()<0.03 and after<before,"the off-centre pair conserves planar momentum and dissipates impact energy")

func _replay() -> void:
	game._restart(game.START)
	await process_frame
	var row: Dictionary = game.traffic.active[0]
	row.x = 1.17
	row.yaw = 0.09
	row.wheel_travel = 0.62
	row.rubber_film = 0.31
	row.powertrain.gear = 4
	row.powertrain.rpm = 2310.0
	row.powertrain.load = 0.56
	row.powertrain.phase = 0.72
	row.tilt = Vector2(0.035,-0.018)
	game.traffic.show_suspension(row)
	game.traffic.contact_patch = Vector2(-0.88,1.6)
	game.traffic.contact_hit = 0.65
	game.traffic.contact_slide = 8.0
	var frame = game.corner_film._snapshot(game,false,true)
	row.x = 0
	row.yaw = 0
	row.tilt = Vector2.ZERO
	row.wheel_travel = 0.0
	row.rubber_film = 0.0
	row.powertrain.gear = 1
	row.powertrain.rpm = 810.0
	row.powertrain.load = 0.0
	row.powertrain.phase = 0.0
	game.corner_film._apply(game,frame,0.0,true)
	check(Vector4(row.powertrain.gear,row.powertrain.rpm,row.powertrain.load,row.powertrain.phase).is_equal_approx(Vector4(4,2310,0.56,0.72)),"the replay restores traffic gear, crank speed, tractive load and recording phase")
	var drawn: Vector4 = row.body.get_instance_shader_parameter("odometer")
	check(is_equal_approx(drawn.x,0.62) and is_equal_approx(row.body.get_instance_shader_parameter("rubber_film"),0.31),"the replay restores the recorded wheel angle and casing water")
	check(is_equal_approx(float(row.x),1.17) and is_equal_approx(float(row.yaw),0.09) and row.tilt.is_equal_approx(Vector2(0.035,-0.018)) and frame.panel_contact.z>0.64 and frame.panel_slide==8.0,"corner replay restores the struck shell, its line, and the original contact cue")
