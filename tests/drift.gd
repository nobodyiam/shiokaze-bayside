extends SceneTree
## Send real keyboard / controller events to the game, then repeat the same
## corner through the network driver's prediction and reconciliation path.
const DT := 1.0/60
const Driver = preload("res://lan_driver.gd")
const Harbor = preload("res://harbor.gd")
var game
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		push_error(message)
		failed = true

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func press(code: Key) -> void:
	key(code,true)
	key(code,false)

func stick(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func lever(down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func entry(s: float, kmh: float, x: float) -> void:
	game._restart(s)
	game.lateral = x
	game.speed_value = kmh/3.6
	game.transmission.reset(game.speed_value,game.car.spec.top)
	game._place(0.0)

func check_practice() -> void:
	press(KEY_T)
	check(game.driving and game.drift_practice and game.drift_guide.visible and game.traffic.active.is_empty()
		and not game.timing_sector and game.ghost_owner<0,"T starts on a clear road without a ghost or record attempt")
	var peak := Vector2.ZERO
	var release := Vector2.ZERO
	var left := -1
	var right := -1
	var power := false
	var feedback := true
	for tick in 1600:
		var s: float = game.route_s
		if left<0 and s>=Harbor.LEFT_ENTRY:
			left = tick
			key(KEY_LEFT,true)
			key(KEY_SHIFT,true)
		if left>=0:
			if tick==left+7: key(KEY_SHIFT,false)
			if tick==left+28: key(KEY_LEFT,false)
			if tick==left+90: release.x = absf(game.axle_slip.angle)
		if not power and s>=1805.0 and s<1940.0:
			key(KEY_UP,true)
			power = true
		if power and s>=1940.0:
			key(KEY_UP,false)
			power = false
		if right<0 and s>=Harbor.RIGHT_ENTRY:
			right = tick
			stick(JOY_AXIS_LEFT_X,1.0)
			lever(true)
		if right>=0:
			if tick==right+7: lever(false)
			if tick==right+28: stick(JOY_AXIS_LEFT_X,0.0)
			if tick==right+90: release.y = absf(game.axle_slip.angle)
		game._physics_process(DT)
		if left>=0 and tick-left<60: peak.x = maxf(peak.x,-game.axle_slip.angle)
		if right>=0 and tick-right<60: peak.y = maxf(peak.y,game.axle_slip.angle)
		if (left>=0 and tick-left<7) or (right>=0 and tick-right<7):
			var controls: Vector4 = game.drift_guide.controls
			feedback = feedback and controls.w==1 and controls.z==(-1 if right<0 else 1)
			feedback = feedback and game.drift_guide.pad==(right>=0) and game.corner_guide.cue!=game.corner_guide.Cue.RELEASE
		feedback = feedback and game.brake_pressure==0.0
		if s>=Harbor.S_EXIT: break
	print("Practice peaks, degrees ",peak*180/PI," after 1.5 s ",release*180/PI," lane ",game.lateral)
	check(feedback and minf(peak.x,peak.y)>deg_to_rad(13.0) and maxf(peak.x,peak.y)<deg_to_rad(24.0),
		"arrow + Shift and stick + A both break the rear away without a service-brake cue")
	check(game.route_s>=Harbor.S_EXIT and game.hits==0 and maxf(release.x,release.y)<deg_to_rad(2.0),
		"releasing both controls settles each slide without mandatory opposite lock")
	game.route_s = game.START-0.1
	game._run_step(DT,0,0,0)
	check(not game.timing_sector and game.profiles.current().records.is_empty(),"a lap in practice cannot replace a timed ghost")
	press(KEY_R)
	check(game.route_s==game.PRACTICE_START and game.speed_value*3.6==130.0 and game.drift_guide.peak==0
		and game.axle_slip.drift==0.0 and game.hits==0 and game.traffic.active.is_empty(),"R retries the same approach and clears slide feedback")
	press(KEY_ESCAPE)
	press(KEY_ENTER)
	check(not game.drift_practice and not game.drift_guide.visible and game.timing_sector and game.traffic.active.size()==44,
		"Free Drive restores all traffic and timing after practice")

func slide(kmh: float, ticks: int, direction: float, gas: float, held := 18) -> Vector4:
	entry(1684 if direction<0 else 2020,kmh,-direction*2.4)
	var result := Vector4.ZERO
	for tick in 95:
		game._run_step(DT,gas,0.0,direction if tick<held else 0.0,float(tick<ticks),0.0,true)
		var yaw := direction*rad_to_deg(game.axle_slip.angle)
		if tick<55: result.x = maxf(result.x,yaw)
		if tick>=72: result.y = maxf(result.y,absf(yaw))
		if tick==60: result.z = 2.4+direction*game.lateral
		if yaw>8.0: result.w += DT
	return result

func check_variations() -> void:
	var rolling := slide(140,0,-1,0)
	var short := slide(140,3,-1,0)
	var tap := slide(140,6,-1,0)
	var hold := slide(140,24,-1,0,30)
	print("Coast / 50 / 100 / 400 ms ",rolling," ",short," ",tap," ",hold)
	check(rolling.x<3 and short.x>8 and tap.x>short.x+2 and hold.x>tap.x+2 and hold.x<28,
		"an ordinary turn, a short tap and a longer pull produce distinct amounts of rotation")
	check(tap.z>rolling.z+0.35 and tap.w>0.4 and hold.w>tap.w and hold.y<6.0,
		"the slide actually tightens the line, lasts long enough to read and then settles")
	for kmh in [0,20,140]:
		entry(70,kmh,0)
		for tick in 18: game._run_step(DT,0,0,0 if kmh==140 else -1,1,0,true)
		check(game.axle_slip.drift==0 and not game.drift_guide.visible,"no invented slide when parking or pulling straight at %d km/h"%kmh)
	for delay in [3,24]:
		entry(1684,140,2.4)
		for tick in 6: game._run_step(DT,0,0,0,1,0,true)
		for tick in delay: game._run_step(DT,0,0,0,0,0,true)
		var peak := 0.0
		for tick in 48:
			game._run_step(DT,0,0,-1 if tick<24 else 0,0,0,true)
			peak = maxf(peak,-rad_to_deg(game.axle_slip.angle))
		print("Turn ",delay," ticks after lever release, peak ",peak)
		check(peak>8.0 if delay==3 else peak<3.0,"steering can use a straight pull only until the rear grips again")
	for i in game.Car.GARAGE.size():
		if i>0:
			game._back_to_garage()
			game._select(i)
			game._start_harbor(false)
		for side in [-1,1]:
			var result := slide(140,6,side,1)
			print(game.car.spec.name," full power ",side," ",result)
			check(result.x>12.0 and result.x<24.0 and result.y<6 and result.z>0.5 and game.hits==0,
				"full throttle does not defeat the handbrake on either turn in "+game.car.spec.name)

func check_lan() -> void:
	var a := Driver.new()
	var b := Driver.new()
	for driver in [a,b]:
		driver.configure(game.track,game.car,false,1684.0,2.4)
		driver.speed_value = 140.0/3.6
		driver.transmission.reset(driver.speed_value,game.car.spec.top)
	for tick in 90:
		var controls := Vector4(0.35,0,-1 if tick<20 else 0,float(tick<8))
		a.step(DT,controls,true,game.traffic,false)
		if tick==8:
			b.restore(a.pack_state().duplicate(true))
			check(a.axle_slip.drift< -0.5 and b.axle_slip.drift==a.axle_slip.drift,"a LAN correction carries the active slide")
		if tick>8: b.step(DT,controls,true,game.traffic,false)
	check(absf(a.lateral-b.lateral)<0.001 and absf(a.axle_slip.angle-b.axle_slip.angle)<0.001
		and absf(a.route_s-b.route_s)<0.001,"replaying the remaining input from mid-slide reproduces the exit line")
	a.free()
	b.free()

func check_bend() -> void:
	# Keep rivals out of the wake. At this speed a late entry can wash
	# wide, while a brief handbrake pull should clear the whole left.
	var reference := Vector3.ZERO
	for mode in ["Free Drive","Practice","Chase"]:
		if mode!="Free Drive":
			game._back_to_garage()
			game._start_harbor(mode=="Chase",mode=="Practice")
		entry(Harbor.LEFT_ENTRY+4.0,180.0,2.4)
		for rival in game.rivals: rival.s -= 310.0
		key(KEY_W,true)
		key(KEY_LEFT,true)
		key(KEY_SHIFT,true)
		var peak := 0.0
		var pedal := 0.0
		for tick in 420:
			if tick==6: key(KEY_SHIFT,false)
			if tick==60: key(KEY_LEFT,false)
			game._physics_process(DT)
			peak = maxf(peak,-rad_to_deg(game.axle_slip.angle))
			pedal = maxf(pedal,game.brake_pressure)
			if game.route_s>=1952.0: break
		key(KEY_W,false)
		var result := Vector3(peak,game.lateral,game.speed_value*3.6)
		print(mode," peak, lane and exit speed ",result)
		if mode=="Free Drive": reference = result
		check(peak>14.0 and game.hits==0 and pedal==0.0 and game.route_s>=1952.0
			and result.distance_to(reference)<0.2,"the same full-power tap clears the bend in "+mode)

func _test() -> void:
	game = preload("res://game.tscn").instantiate()
	var path := "user://drift-test-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	game.display_settings_path = path+".cfg"
	root.add_child(game)
	game.set_physics_process(false)
	check_practice()
	check_lan()
	check_bend()
	game._back_to_garage()
	game._start_harbor(false)
	check_variations()
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))
