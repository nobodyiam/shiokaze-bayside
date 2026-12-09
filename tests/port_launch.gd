extends SceneTree

var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		push_error(detail)
		failed = true

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("The first-race transition requires a window")
		quit(1)
		return
	var game = load("res://game.tscn").instantiate()
	game.profiles.path = "user://launch-test-%d.save"%OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".old"
	root.add_child(game)
	current_scene = game
	if "--sunny" in OS.get_cmdline_user_args():
		game.time_button.pressed.emit()
		game.time_button.pressed.emit()
	elif "--night" in OS.get_cmdline_user_args():
		game.time_button.pressed.emit()
	game.harbor_button.pressed.emit()
	check(game.launch!=null,"a cover appears before building the port")
	game.harbor_button.pressed.emit()
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	var progress := 0.0
	var states := 0
	var correct := true
	var counts := 0
	while game.launch!=null:
		var position: float = game.launch.progress
		correct = correct and position>=progress and position<=1.0 and game.elapsed==0 and not game.sound.on
		for other in game.rivals:
			correct = correct and not other.exhaust.playing
		if position>progress:
			states += 1
		progress = position
		counts += 1
		if counts>900:
			check(false,"the transition did not finish")
			break
		await process_frame
	check(correct and states>=2 and progress==1.0,"preparation advances with the race clock and all engines held")
	check(game.driving and not game.cockpit and game.route_s<game.START+1.5 and game.sound.on
		and game.rivals.size()==4 and game.rivals.all(func(other): return other.exhaust.playing),"the reveal restores the full grid and the player's camera at the starting line")
	Input.action_press("pad_gas",0.76)
	var grid_s: float = game.route_s
	check(game.countdown.visible and game.countdown.text=="3","the countdown starts after the loading cover clears")
	for tick in 45:
		await physics_frame
	check(game.elapsed==0.0 and game.route_s==grid_s,"holding throttle during the red lights keeps the car staged")
	while game.starting_lights.remaining>0.0: await physics_frame
	for tick in 20: await physics_frame
	check(game.elapsed>0.24 and game.route_s>grid_s and is_equal_approx(game.sound.throttle,0.76),
		"the held analog throttle and clock start together on green")
	Input.action_release("pad_gas")
	game._back_to_garage()
	game.harbor_button.pressed.emit()
	check(game.launch==null and game.driving and game.elapsed==0.0 and game.countdown.text=="3","a cached race starts directly at the first red light")
	Input.action_press("pad_gas",0.76)
	while game.starting_lights.remaining>0.0: await physics_frame
	for tick in 12:
		await physics_frame
	Input.action_release("pad_gas")
	check(game.route_s>grid_s and game.sound.on,"the second launch accepts driving input")
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
