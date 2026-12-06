extends SceneTree
## Exercise the garage and the full race using digital steering and pedal events.
const DT := 1.0/60.0
var game
var failed := false
var save_path := "user://duel-test-%s.save" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
	else:
		print("PASS: ",message)

func send(event: InputEvent) -> void:
	Input.parse_input_event(event.duplicate())
	Input.flush_buffered_events()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	send(event)
	event.pressed = false
	send(event)

func axis(index: JoyAxis, strength: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = index
	event.axis_value = strength
	send(event)

func pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	send(event)
	event.pressed = false
	send(event)

func load_game() -> void:
	game = load("res://game.tscn").instantiate()
	game.profiles.path = save_path
	game.profiles.legacy_path = game.profiles.path+".legacy"
	root.add_child(game)
	game.set_physics_process(false)

func drive(tunnel_lane: float, corner_lane: float) -> Dictionary:
	var report := {"entry": 0.0, "closest": INF, "overtake": -1.0}
	for i in 6500:
		var target := 3.68
		if game.route_s > 2620:
			target = tunnel_lane
		if game.route_s > game.track.tunnel_end:
			target = -3.68
		if game.route_s > game.track.corner_start-220:
			target = corner_lane
		var command: float = (target-game.lateral)*2.0-game.lateral_v*0.33
		var steer := signf(command) if absf(command)>0.35 else 0.0
		var lift: bool = corner_lane<0 and game.route_s>game.track.corner_start+20 and game.route_s<game.track.corner_start+75
		var old: float = game.route_s
		game._run_step(DT,0.0 if lift else 1.0,0.0,steer)
		var gap: float = game.rival.s-game.route_s
		if old < game.track.tunnel_start and game.route_s >= game.track.tunnel_start:
			report.entry = gap
		if game.route_s >= game.track.tunnel_start and game.route_s < game.track.tunnel_end:
			report.closest = minf(report.closest,gap)
		if gap <= 0 and report.overtake < 0:
			report.overtake = game.route_s
		if game.finished:
			break
	return report

func _run() -> void:
	load_game()
	await process_frame
	pad(JOY_BUTTON_A)
	check(game.chase and game.driving,"controller A starts the focused duel from the garage")
	pad(JOY_BUTTON_B)
	key(KEY_3)
	key(KEY_L)
	key(KEY_F)
	check(game.chase and game.car.spec.name=="零奈的白色 R32" and game.rival.visible and game.rival.car_index==1,"F starts the duel with the selected R32")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.55)
	axis(JOY_AXIS_LEFT_X,0.6)
	game._physics_process(DT)
	check(game.sound.throttle>0.2 and game.sound.throttle<0.8 and game.steer_echo>0,"analogue partial throttle and steering reach the driving loop")
	axis(JOY_AXIS_TRIGGER_RIGHT,0)
	axis(JOY_AXIS_LEFT_X,0)
	axis(JOY_AXIS_TRIGGER_LEFT,0.5)
	var old_speed: float = game.speed_value
	game._physics_process(DT)
	check(game.speed_value<old_speed,"analogue brake slows car")
	axis(JOY_AXIS_TRIGGER_LEFT,0)
	pad(JOY_BUTTON_START)
	check(game.elapsed==0 and game.rival.s==game.START+36,"controller restarts the same race")
	pad(JOY_BUTTON_B)
	key(KEY_1)
	key(KEY_F)
	var clean := drive(-3.68,-3.68)
	check(game.won and game.elapsed>60 and game.elapsed<90 and game.hits==0,"clean inside line wins the minute-long race")
	check(clean.entry>40 and clean.closest<20 and clean.closest>0,"passing the truck closes the gap in the tunnel")
	check(clean.overtake>=game.track.corner_start and clean.overtake<=game.track.corner_end,"winning pass happens in the final turn")
	check(game.profiles.accounts[0].medal and game.unlocked_paint,"first win unlocks midnight purple")
	var fastest: float = game.elapsed
	print("CLEAN %.2fs | tunnel %.1fm to %.1fm | pass at %.1fm" % [fastest,clean.entry,clean.closest,clean.overtake])
	key(KEY_ENTER)
	check(not game.finished and game.chase and game.elapsed==0 and game.ghost_owner==0,"Enter replays the duel with personal ghost")
	drive(-3.68,3.6)
	check(game.finished and not game.won and game.hits==0 and game.rival.finish_time<game.elapsed,"wide final turn loses despite a clean tunnel")
	check(game.profiles.best(0,game.run_key).time==fastest,"a slower run preserves best replay")
	print("WIDE %.2fs | Blackbird %.2fs" % [game.elapsed,game.rival.finish_time])
	game.retry.pressed.emit()
	drive(3.68,-3.68)
	check(game.finished and not game.won and game.hits>0,"following the blocked lane costs the win")
	pad(JOY_BUTTON_B)
	check(game.picked==0 and not game.chase and not game.rival.visible and game.track==game.free_track,"return restores the selected free-run car and course")
	game.profile_button.pressed.emit()
	game.garage_panel.name_entry.text = "Ethan"
	game.garage_panel.create.pressed.emit()
	game._change_setup("paint")
	game._change_setup("rim")
	game._start_chase()
	check(game.chase and game.ghost_owner==0 and game.replay.visible,"new driver automatically races the course record")
	for i in 90:
		game._run_step(DT,0,0,0)
	check(game.replay.ghost.visible and game.replay.ghost_s>game.route_s+5,"saved ghost drives independently")
	game._back_to_garage()
	game._change_setup("tune")
	game._start_chase()
	check(game.ghost_owner==0 and game.car.spec.top>75,"selected opponent remains available across tuning changes")
	game._back_to_garage()
	game.queue_free()
	await process_frame
	load_game()
	await process_frame
	var values = game.profiles.setup(0)
	check(game.profiles.driver==1 and values.paint==1 and values.rim==1 and values.tune==1 and not game.profiles.accounts[1].medal,"named driver and separate garage survive relaunch")
	game.profile_button.pressed.emit()
	game.garage_panel.entries.select(0)
	game.garage_panel.action.pressed.emit()
	key(KEY_F)
	check(game.ghost_owner==0 and absf(game.replay.opponent[-1].x-fastest)<0.001 and game.profiles.accounts[0].medal,"best trace and trophy survive relaunch")
	game._back_to_garage()
	key(KEY_ENTER)
	check(not game.chase and game.track.finish_line==2284.0 and game.car.spec.name=="恶魔 Z","original free run remains available after relaunch")
	game._back_to_garage()
	await check_grid()
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(save_path)
	quit(1 if failed else 0)

func check_grid() -> void:
	var completed := 0
	for player in 3:
		game._select(player)
		for other in 3:
			var finish_times := []
			for difficulty in 3:
				while game.profiles.current().rival != other:
					game.rival_button.pressed.emit()
				while game.profiles.current().level != difficulty:
					game.level_button.pressed.emit()
				key(KEY_F)
				var configured: bool = game.car.spec.name==game.Car.GARAGE[player].name and game.rival.spec.name==game.Car.GARAGE[other].name and game.rival.level==difficulty
				key(KEY_R)
				drive(-3.68,-3.68)
				if configured and game.finished and game.run_key==game.profiles.record_key("duel",player):
					completed += 1
				else:
					print("MISMATCH ",player,"/",other,"/",difficulty," config=",configured," done=",game.finished," s=",game.route_s," key=",game.run_key," player=",game.car.spec.name," rival=",game.rival.spec.name)
				var seconds: float = game.rival.finish_time
				if seconds < 0:
					seconds = game.elapsed
					for _tick in 1800:
						if game.rival.s >= game.track.finish_line:
							break
						game.traffic.tick(DT,game.rival.s)
						game.rival.step(DT,game.track,game.traffic,game.track.length+100,0.0,0.0)
						seconds += DT
				if game.rival.finish_time<0 and game.rival.s < game.track.finish_line:
					check(false,"rival could not finish after the player")
				finish_times.append(seconds)
				game._back_to_garage()
				await process_frame
			print("GRID player %d rival %d | %.2f / %.2f / %.2f s" % [player,other,finish_times[0],finish_times[1],finish_times[2]])
			check(finish_times[0]>finish_times[1] and finish_times[1]>finish_times[2],"rival finishes faster at each higher level for pairing %d/%d" % [player,other])
	check(completed==27,"all 27 chase setups finish with the selected models and correct record key")
