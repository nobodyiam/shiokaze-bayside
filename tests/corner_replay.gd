extends SceneTree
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

func _run() -> void:
	var game = load("res://game.tscn").instantiate()
	var path := "user://corner-film-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game.buttons[2].pressed.emit()
	game._set_race_option("laps",1)
	for opponent: bool in [true,false]:
		game._start_harbor(opponent)
		var pilot := Pilot.new()
		var actual := {}
		for tick in 18000:
			game._run_step(DT,1.0,0.0,pilot.steer(game,DT))
			if game.route_s>1550 and game.route_s<1890:
				actual[game.elapsed] = [game.car.transform,game.car.coachwork.transform,game.traffic.active.filter(func(row): return absf(row.s-game.route_s)<225.0).size(),
					Vector2(game.car.rack_angle,game.car.handwheel_stroke),game.car.r32_instruments.state(),
					game.sound.lateral_shear,game.sound.wheel_support,game.sound.wheel_water,game.sound.longitudinal_shear,game.car.brake_slip]
			if game.finished: break
			if not opponent and game.route_s>=game.track.finish_line: break
		if not opponent:
			check(not game.finished and not game.watch_corner.visible and game.corner_film.frames.is_empty(),
				"free driving continues into the breakwater without a result replay")
			game._back_to_garage()
			continue
		check(game.finished and game.corner_film.frames.size()<=600 and game.watch_corner.visible,"the result offers this drive's bounded corner replay")
		var result: String = game.result_labels.text
		var clock: float = game.elapsed
		var end_senders: Vector4 = game.car.r32_instruments.state()
		var end_pose: Transform3D = game.car.transform
		var sha := FileAccess.get_sha256(path)
		var film = game.corner_film
		for repetition in 2:
			game.watch_corner.pressed.emit()
			var accurate := true
			var played := 0
			while film.cursor>=0 and played<610:
				var entry: Array = actual.get(game.elapsed,[])
				var column := Vector2(game.car.rack_angle,game.car.handwheel_stroke)
				if entry.is_empty() or not game.car.transform.is_equal_approx(entry[0]) or not game.car.coachwork.transform.is_equal_approx(entry[1]) or game.traffic.active.size()!=entry[2] or not column.is_equal_approx(entry[3]):
					accurate = false
				elif not game.car.r32_instruments.state().is_equal_approx(entry[4]):
					accurate = false
				elif game.sound.lateral_shear!=entry[5] or game.sound.wheel_support!=entry[6] or game.sound.wheel_water!=entry[7] or game.sound.longitudinal_shear!=entry[8] or game.car.brake_slip!=entry[9]:
					accurate = false
				played += 1
				if repetition==1 and played==24:
					game.end_film.pressed.emit()
				else:
					game._physics_process(DT)
			check(accurate and played==(film.frames.size() if repetition==0 else 24),"roadside cameras reproduce the recorded steering, suspension, traffic and R32 instrument readings")
			check(game.car.r32_instruments.state().is_equal_approx(end_senders),"the three gauges return to the exact finishing readings")
			check(film.cursor==-1 and game.elapsed==clock and game.result_labels.text==result and game.car.transform.is_equal_approx(end_pose) and FileAccess.get_sha256(path)==sha,"finishing or cancelling a replay restores the result without writing another race")
		game._back_to_garage()
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
