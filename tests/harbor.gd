extends SceneTree

const DT := 1.0/60.0
const Pilot = preload("res://tests/pilot.gd")
var game
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func _run() -> void:
	game = load("res://game.tscn").instantiate()
	game.profiles.path = "user://harbor-test-%d.save" % OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game.profiles.name_account("Jason",true)
	game.harbor_button.pressed.emit()
	check(game.chase and game.track.course_id=="harbor" and game.run_key=="harbor/0/0","garage opens the port race with a separate course record")
	check(game.track.curvature_at(1816)>0.004 and game.track.curvature_at(2130)<-0.004 and absf(game.track.curvature_at(3550))>2*absf(game.track.curvature_at(3260)),"the tunnel leads to left-right bends and a tightening right ramp")

	var full := drive_corner(0.0)
	var early := drive_corner(3540.0)
	var late := drive_corner(3630.0)
	print("RAMP exit km/h | full %.1f | early lift %.1f | late lift %.1f" % [full,early,late])
	check(early>full+2.0 and early>late+10.0,"changing lift timing on the same line changes exit speed")

	var last_delay := INF
	for level in 3:
		var attack := pass_slow_player(level)
		check(attack.clear and attack.lead>12 and attack.delay<last_delay,"difficulty %d safely changes lane and retakes the lead" % level)
		last_delay = attack.delay
	var blocked := pass_slow_player(2,true)
	check(blocked.clear and blocked.delay==INF and blocked.lead<0,"rival follows when traffic occupies the passing lane")

	game._replay_run()
	var pilot := Pilot.new()
	for tick in 6500:
		var s: float = game.route_s
		var lift := (s>1760 and s<1850) or (s>3500 and s<3560)
		game._run_step(DT,0.3 if lift else 1.0,0.0,pilot.steer(game,DT))
		if game.finished:
			break
	print("HARBOR %.2fs | hits %d | passes %d" % [game.elapsed,game.hits,game.passed])
	check(game.finished and game.won and game.hits==0 and game.passed>3 and game.elapsed>50 and game.elapsed<75,"minute-long beginner race can be won cleanly through traffic")
	game.retry.pressed.emit()
	check(game.track==game.harbor_track and game.elapsed==0 and game.rival.level==0 and game.ghost_owner==0,"retry keeps the harbor course and loads its best run")
	game._back_to_garage()
	check(game.harbor_button.has_focus() and game.track==game.free_track,"return from the harbor restores the garage and controller focus")
	game.profiles.name_account("Ethan",false)
	game._select(2)
	game._start_chase()
	check(game.track==game.duel_track and game.ghost_owner==-1,"original chase ignores harbor records")
	game._back_to_garage()
	game._start()
	check(game.track==game.free_track and game.ghost_owner==-1,"free run ignores harbor records")
	game._back_to_garage()
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	for tick in 120:
		game._run_step(DT,0,0,0)
	check(game.picked==2 and game.rival.car_index==1 and game.replay.ghost_index==0 and game.replay.nameplate.is_visible_in_tree() and game.replay.nameplate.text=="影子 · Jason","H starts Ethan's R32 against the named course-record Z")
	game._back_to_garage()
	game.ghost_button.pressed.emit()
	game.harbor_button.pressed.emit()
	check(not game.replay.nameplate.is_visible_in_tree(),"turning off the ghost hides its nameplate")
	DirAccess.remove_absolute(game.profiles.path)
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)

# Keep car, entry speed, lane, and lift length identical. Isolate the ramp
# from the separate variable of whether a traffic car occupies that lane.
func drive_corner(lift_at: float) -> float:
	game._replay_run()
	game.route_s = 3290.0
	game.lateral = 3.6
	game.speed_value = 75.0
	game.traffic.reset(game.track.finish_line,true)
	for tick in 1200:
		var steer := clampf((3.6-game.lateral)*1.65-game.lateral_v*0.26,-1,1)
		var lift: bool = game.route_s>=lift_at and game.route_s<lift_at+40.0
		game._run_step(DT,0.0 if lift else 1.0,0.0,steer)
		if game.route_s>=3670.0:
			return game.speed_value*3.6
	return 0.0

func pass_slow_player(level: int, blocked := false) -> Dictionary:
	var rival = game.rival
	var width: float = game.track.LANE_WIDTH
	rival.start(game.track,game.START,1,level,game.car.spec)
	rival.s = 300.0
	rival.pace = 67.0
	var leader := 316.0
	var delay := INF
	var clear := true
	for tick in 360:
		leader += 48.0*DT
		var traffic := {"active":[]}
		if blocked:
			traffic.active.append({"s":leader-5.0,"x":0.0,"l":2.3,"speed":48.0})
		rival.step(DT,game.track,traffic,leader,width,48.0)
		if delay==INF and rival.target_lane!=1:
			delay = tick*DT
		if absf(width-rival.x)<1.76 and absf(leader-rival.s)<rival.body_gap-0.01:
			clear = false
	return {"delay":delay,"lead":rival.s-leader,"clear":clear}
