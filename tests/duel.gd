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

func drive(delay_at_start := 0.0, steer_through_traffic := true) -> void:
	var pilot := preload("res://tests/pilot.gd").new()
	var duty := 0.0
	for tick in 19000:
		var steer := 0.0
		if steer_through_traffic:
			# Accumulate the requested direction into digital button pulses.
			duty += pilot.steer(game,DT)
			if absf(duty)>=0.5:
				steer = signf(duty)
				duty -= steer
		var waiting: bool = game.elapsed<delay_at_start
		var pedals: Vector2 = pilot.pedals(game) if steer_through_traffic else Vector2(1.0,0.0)
		game._run_step(DT,0.0 if waiting else pedals.x,1.0 if waiting else pedals.y,steer)
		if game.finished:
			break

func _run() -> void:
	load_game()
	await process_frame
	pad(JOY_BUTTON_A)
	check(game.chase and game.driving,"controller A starts the focused duel from the garage")
	pad(JOY_BUTTON_B)
	key(KEY_3)
	key(KEY_O)
	key(KEY_O)
	check(game.profiles.current().laps==1,"O cycles the default two laps through three to one")
	key(KEY_L)
	key(KEY_F)
	check(game.chase and game.car.spec.name==game.Car.GARAGE[2].name and game.rivals.size()==4 and game.rivals.all(func(other): return other.visible and other.car_index!=2),"F starts the duel with the selected R32")
	# Let the interpolated camera present the grid before projecting the roof markers.
	await process_frame
	game._update_hud()
	check(game.standings.place==5 and game.standings.adjacent.tag.text=="4 ▾" and game.standings.adjacent.tag.visible,"the driver one place ahead has the highlighted fourth-place marker on the grid")
	var eye: Transform3D = game.camera.get_camera_transform()
	for i in game.rivals.size():
		var other = game.rivals[i]
		other.global_position += eye*Vector3(0,0,-14.0-i*4.0)-other.tag.global_position
	game.standings.mark_rivals(game.rivals,game.camera,true)
	check(game.rivals.filter(func(other): return other.tag.visible)==[game.standings.adjacent],
		"overlapping roof markers keep the driver immediately ahead even with another car closer to the camera")
	game.rivals[0].global_position += eye.basis.x*3.0
	game.standings.mark_rivals(game.rivals,game.camera,true)
	check(game.rivals[0].tag.visible and game.rivals[0].tag.text=="1" and game.standings.adjacent.tag.visible,
		"separated cars carry their own compact position numbers")
	game._replay_run()
	axis(JOY_AXIS_TRIGGER_RIGHT,0.55)
	axis(JOY_AXIS_LEFT_X,0.6)
	var grid: Array = game.rivals.map(func(other): return other.s)
	var grid_s: float = game.route_s
	check(grid_s<game.START and game.rivals.all(func(other): return other.s+other.spec.size.z*0.5<game.START),"all five noses sit behind the timing stripe")
	for stage in [3,2,1]:
		check(game.countdown.visible and game.countdown.text==str(stage)
			and game.starting_lights.lamps.filter(func(lamp): return lamp.material_override==game.starting_lights.red).size()==4-stage,
			"count %d appears with the matching red lamps"%stage)
		for i in 60:
			game._physics_process(DT)
		check(game.elapsed==0.0 and game.speed_value==0.0 and game.lateral==0.0 and game.route_s==grid_s
			and game.rivals.map(func(other): return other.s)==grid and game.rivals.all(func(other): return other.pace==0.0)
			and game.replay.trail.size()==1,"held pedals leave the field, clock and ghost on the grid")
	check(game.starting_lights.lamps.all(func(lamp): return lamp.material_override==game.starting_lights.green)
		and game.countdown.text==tr("GO!"),"all lamps turn green together on GO")
	game._physics_process(DT)
	check(game.elapsed>0.0 and game.route_s>grid_s and game.rivals.all(func(other): return other.pace>0.0),"the whole field launches on the first live tick")
	check(game.sound.throttle>0.2 and game.sound.throttle<0.8 and game.steer_echo>0,"analogue partial throttle and steering reach the driving loop")
	axis(JOY_AXIS_TRIGGER_RIGHT,0)
	axis(JOY_AXIS_LEFT_X,0)
	axis(JOY_AXIS_TRIGGER_LEFT,0.5)
	var old_speed: float = game.speed_value
	game._physics_process(DT)
	check(game.speed_value<old_speed,"analogue brake slows car")
	axis(JOY_AXIS_TRIGGER_LEFT,0)
	pad(JOY_BUTTON_START)
	check(game.elapsed==0 and game.route_s==grid_s and game.rivals[0].s==grid[0] and game.countdown.text=="3","controller resets the grid and the full countdown")
	pad(JOY_BUTTON_B)
	key(KEY_1)
	game._set_race_option("level",0)
	key(KEY_F)
	drive()
	check(game.track==game.harbor_track and game.won and game.elapsed>110 and game.elapsed<210,"a digital run wins the beginner circuit")
	check(game.profiles.accounts[0].medal and game.unlocked_paint,"first win unlocks midnight purple")
	var fastest: float = game.elapsed
	key(KEY_ENTER)
	check(not game.finished and game.chase and game.elapsed==0 and game.ghost_owner==0,"Enter replays the duel with personal ghost")
	drive(55.0)
	check(game.finished and not game.won and game.rivals.any(func(other): return other.finish_time>=0 and other.finish_time<game.elapsed),"an independently finishing rival wins after a delayed start")
	check(game.profiles.best(0,game.run_key).time==fastest,"a slower run preserves best replay")
	print("WIDE %.2fs | Blackbird %.2fs" % [game.elapsed,game.rivals[0].finish_time])
	game.retry.pressed.emit()
	drive(0.0,false)
	check(game.finished and not game.won and game.hits>0,"staying in a blocked lane costs the win")
	pad(JOY_BUTTON_B)
	check(game.picked==0 and not game.chase and game.rivals.is_empty() and game.track==game.free_track,"return restores the selected free-run car and course")
	game.profile_button.pressed.emit()
	game.garage_panel.name_entry.text = "Ethan"
	game.garage_panel.create.pressed.emit()
	check(game.profiles.current().laps==2,"each new driver receives the default lap count")
	game._set_race_option("laps",1)
	game._change_setup("paint")
	game._change_setup("rim")
	game._start_harbor()
	check(game.chase and game.ghost_owner==0 and game.replay.visible,"new driver automatically races the course record")
	game._run_step(game.StartingLights.SECONDS,0,0,0)
	for i in 90:
		game._run_step(DT,0,0,0)
	check(game.replay.ghost.visible and game.replay.ghost_s>game.route_s+5,"saved ghost drives independently")
	check(not game.replay.ghost.coachwork.get_node("ShadowGeometry").is_visible_in_tree(),"the translucent ghost has no solid duplicate or shadow")
	game._back_to_garage()
	game._change_setup("tune")
	game._start_harbor()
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
	check(not game.chase and game.track==game.harbor_track and game.rivals.is_empty() and game.car.spec.name==game.Car.GARAGE[0].name,"solo port uses the full track after relaunch")
	game._back_to_garage()
	await check_grid()
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(save_path)
	quit(1 if failed else 0)

func check_grid() -> void:
	var completed := 0
	for player in game.Car.GARAGE.size():
		game._select(player)
		for difficulty in game.Rival.DIFFICULTIES.size():
			game._set_race_option("level",difficulty)
			for laps in [1,2,3]:
				game._set_race_option("laps",laps)
				key(KEY_H)
				key(KEY_R)
				game._run_step(DT,1.0,0.0,0.0)
				var models := [player]
				for other in game.rivals:
					if other.car_index not in models and other.level==difficulty:
						models.append(other.car_index)
				if models.size()==5 and game.race_laps==laps and game.run_key==game.profiles.record_key("harbor_gallery_%dlap"%laps,player):
					completed += 1
				game._back_to_garage()
				await process_frame
	check(completed==45,"all five player cars receive four distinct opponents at all difficulties and distances")
