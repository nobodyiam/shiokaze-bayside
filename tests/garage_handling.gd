extends SceneTree
## Full-lock reversal in a free-run Z, followed by a timed full-throttle run
## in every build. The same normal driving loop supplies the HUD and gearbox.
const DT := 1.0/60
const Pilot = preload("res://tests/pilot.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
	else:
		print("PASS: ",message)

func straight_pull(game, film: float) -> float:
	game._restart(game.START)
	game.speed_value = 40.0
	game.transmission.reset(40.0,game.car.spec.top)
	game._place(0.0)
	for tick in 30:
		game.harbor_track.weather.local_film = film
		game._run_step(DT,1.0,0.0,0.0)
	return (game.speed_value-40.0)/0.5

func _run() -> void:
	var game = load("res://game.tscn").instantiate()
	var path := "user://garage-handling-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game._start()
	var peak_roll := 0.0
	var peak_accel := 0.0
	var travel := 0.0
	for tick in 180:
		var input := 0.0
		if tick>=24 and tick<64:
			input = 1.0
		elif tick>=64 and tick<104:
			input = -1.0
		game.speed_value = 60.0
		game._cornering(DT,1.0,0.0,input,0.0)
		game.route_s += DT*game.speed_value
		game.lateral += DT*game.lateral_v
		game._place(DT)
		game._update_camera(DT)
		if tick>=24:
			travel = maxf(travel,game.lateral)
			peak_roll = maxf(peak_roll,absf(rad_to_deg(game.car.coachwork.rotation.z)))
			peak_accel = maxf(peak_accel,absf(game.lateral_acceleration))
	print("Reversal peak body roll %.2f deg, acceleration %.2f m/s², displacement %.2f m"%[peak_roll,peak_accel,travel])
	check(travel>3.5 and peak_accel<11.0 and peak_roll<5.4 and absf(game.camera.rotation.z)<0.001,"a digital lane change retains a level chase horizon and bounded chassis roll")
	check(absf(game.car.coachwork.rotation.z)<0.006 and absf(game.lateral_v)<0.03,"the shell and tyres settle after centring the wheel")
	# Check the clear-air calibration on the level, dry tunnel straight.
	game._restart(game.track.tunnel_start+80.0)
	var terminal: float = game.car.spec.top
	game.speed_value = terminal
	game.transmission.reset(terminal,terminal)
	for tick in 20:
		game._run_step(DT,1.0,0.0,0.0)
	check(game.transmission.gear==6 and absf(game.speed_value-terminal)<0.15 and game.sound.throttle>0.90,
		"holding rated speed in clear air keeps the sixth-gear exhaust under load")
	var held: float = game.speed_value
	for tick in 12:
		game._run_step(DT,0.55,0.0,0.0)
	check(game.speed_value<held-0.045 and is_equal_approx(game.sound.throttle,0.55),
		"easing the pedal at rated speed reduces both wheel force and audible load")
	game._run_step(DT,0.0,0.0,0.0)
	check(is_zero_approx(game.sound.throttle) and game.transmission.gear==6,
		"a full lift unloads the same gear without restarting the exhaust")
	game._back_to_garage()
	for slot in game.Car.GARAGE.size():
		game.buttons[slot].pressed.emit()
		for click in 3:
			game.setup_buttons.tune.pressed.emit()
		var target := float(game.car.spec.max_kmh)
		check(game.car.spec.top*3.6>target-0.01 and tr("Top Speed") in game.setup_buttons.tune.text,"selecting the top-speed kit changes the car and garage readout")
		game._start()
		var dry := straight_pull(game,0.05)
		var wet := straight_pull(game,0.95)
		check(dry<11.1 and wet>3.0 and wet<dry*0.88,"%s shares the wet road's traction limit under power"%game.car.spec.name)
		game._restart(game.START)
		var pilot := Pilot.new()
		var fastest := 0.0
		# Allow a second pass through the dry tunnel after the initial acceleration run.
		for tick in 12000:
			game._run_step(DT,1.0,0.0,pilot.steer(game,DT))
			fastest = maxf(fastest,game.speed_value*3.6)
			if fastest>=target-0.01 or game.finished:
				break
		print("MEASURED ",game.car.spec.name," ",snappedf(fastest,0.1)," km/h in gear ",game.transmission.gear)
		check(absf(fastest-target)<0.1 and game.transmission.gear==6,"the upgraded car attains its indicated speed in sixth on the playable course")
		game._back_to_garage()
	var store := preload("res://profiles.gd").new()
	store.path = path
	store.read_save()
	check(store.current().car==4 and store.setup(4).tune==3 and store.setup(0).tune==3,"new car and speed kits survive a profile reload")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
