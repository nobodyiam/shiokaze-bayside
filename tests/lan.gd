extends SceneTree
## Launch as independent host/clients with tests/run_lan.py. Only the test host moves
## cars to the lap line to exercise finishes without waiting for a whole circuit.
const Room = preload("res://lan_session.gd")
var game
var session: Room
var role: String
var path: String
var failed := false

func _initialize() -> void: call_deferred("_test")

func mark(key: String) -> void:
	var file := FileAccess.open(path+"/"+key,FileAccess.WRITE)
	file.store_string("ok")

func marked(key: String) -> bool: return FileAccess.file_exists(path+"/"+key)

func wait_for(predicate: Callable, label: String) -> void:
	var deadline := Time.get_ticks_msec()+40000
	while not predicate.call() and Time.get_ticks_msec()<deadline: await process_frame
	if not predicate.call():
		push_error(role+" timed out: "+label)
		failed = true
		if game: print("room=",session.phase," tick=",game.lan_drive.tick," known=",game.lan_drive.known_tick,
			" speed=",game.speed_value," panel=",game.lan_panel.visible," remotes=",game.lan_drive.remotes.values().map(func(v): return v.pace))
		quit(1)
		await process_frame
	else: print("PASS ",role," ",label)

func _test() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	path = args[1]
	if role=="extra":
		var scene := Node3D.new()
		scene.name = "PineBay"
		root.add_child(scene)
		session = Room.new()
		session.name = "LanSession"
		scene.add_child(session)
		await wait_for(func(): return marked("full"),"full lobby")
		session.join("127.0.0.1",{})
		await wait_for(func(): return session.peer==null and session.message=="Room is full","fifth driver refused")
		mark("capacity-checked")
		print("LAN PASS ",role)
		quit()
		return
	game = preload("res://game.tscn").instantiate()
	game.profiles.path = path+"/"+role+".save"
	game.profiles.legacy_path = path+"/unused"
	game.display_settings_path = path+"/display"
	root.add_child(game)
	session = game.lan
	game.profiles.name_account(role,true)
	game.lan_panel.open()
	game.lan_panel.chosen = 1
	var identity: Dictionary = game.lan_panel._identity()
	var room_name := "Family test " + path.get_file()
	if role=="late":
		await wait_for(func(): return marked("chase"),"race in progress")
		session.join("127.0.0.1",identity)
		await wait_for(func(): return session.phase==Room.DRIVING and session.members.size()==4,"fourth seat")
		if game.driving or session.entrants.has(session.local_id()):
			push_error("A late race join must wait in the room")
			quit(1)
			return
		mark("full")
		await wait_for(func(): return session.round_id==3 and game.lan_drive.remotes.size()==3,"all four on the next drive")
		mark("four-driving")
		await wait_for(func(): return session.peer==null,"host closed")
		print("LAN PASS ",role)
		quit()
		return
	if role=="host":
		session.host(room_name,identity)
		session.start_round()
		await wait_for(func(): return game.lan_drive.on_course and session.phase==Room.DRIVING,"free drive opens")
		mark("open")
	else:
		await wait_for(func(): return marked("open"),"host is driving")
		# Deliver the discovery broadcast on loopback on CI networks without broadcast routing.
		session.socket.set_dest_address("127.0.0.1",Room.DISCOVERY_PORT)
		session.socket.put_packet(Room.MAGIC.to_ascii_buffer())
		var find_room := func() -> Button:
			for row in game.lan_panel.room_list.get_children():
				if row is Button and row.text.begins_with(room_name+"   ·"): return row
			return null
		await wait_for(func(): return find_room.call()!=null,"discovery reply")
		find_room.call().pressed.emit()
	await wait_for(func(): return game.lan_drive.remotes.size()==2 and game.lan_drive.local_driver!=null,"all three cars visible")
	Input.action_press("pad_gas",1)
	await wait_for(func(): return game.speed_value>3 and game.lan_drive.remotes.values().all(func(car): return car.pace>2),"shared throttle and snapshots")
	mark(role+"-free")
	await wait_for(func(): return marked("host-free") and marked("guest-free") and marked("kid-free"),"all see each other driving")
	Input.action_release("pad_gas")
	await _check_seam_and_fleet()
	await _check_driver_contact()
	await _check_handbrake()
	await _check_return_drive()
	if role=="host":
		await wait_for(func(): return marked("kid-free") and marked("guest-free"),"both clients driving")
		session.end_round()
		session.options(true,2,2)
	await wait_for(func(): return session.phase==Room.LOBBY and session.racing,"same lobby for chase")
	await _customize_in_room()
	if role=="guest": session.changed.connect(_edit_at_grid_lock)
	if role!="host": session.ready_for_race.rpc_id(1,true)
	else:
		await wait_for(session.can_start,"everyone ready")
		session.start_round()
	await wait_for(func(): return session.phase==Room.DRIVING and session.racing and game.lan_drive.local_driver!=null,"loaded race grid")
	for id in session.members:
		var member: Dictionary = session.members[id]
		var vehicle = game.car if id==session.local_id() else game.lan_drive.remotes[id]
		if member.name=="guest":
			if not is_equal_approx(vehicle.spec.top,vehicle.GARAGE[1].top):
				push_error("A late tune change affected the locked grid")
				quit(1)
				return
			continue
		var kid: bool = member.name=="kid"
		var pigment := Color("#bf4045") if kid else Color("#158e92")
		var rim := Color("#ad7142") if kid else Color("#d7dce2")
		var top: float = vehicle.GARAGE[1].max_kmh/3.6 if kid else vehicle.GARAGE[1].top*1.045
		if not (vehicle.port_enamel.get_shader_parameter("enamel").is_equal_approx(pigment) and
				vehicle.wheel_exposure.opaque[0].get_shader_parameter("lip").is_equal_approx(rim) and
				is_equal_approx(vehicle.spec.top,top)):
			push_error(role+" saw the wrong paint, rims or tune for "+member.name)
			quit(1)
			return
	Input.action_press("pad_gas",1)
	if game.speed_value>0.01 or game.lan_drive.remotes.size()!=2:
		push_error("Grid not held or missing a driver: speed=%s other=%s"%[game.speed_value,game.lan_drive.remotes.keys()])
		quit(1)
		return
	await wait_for(func(): return game.speed_value>1.0,"released on green")
	mark(role+"-green")
	if role=="host":
		mark("chase")
		await wait_for(func(): return marked("capacity-checked"),"full room rejected an extra driver")
		await wait_for(func(): return marked("kid-green") and marked("guest-green"),"clients released")
		var finish: float = game.START+session.laps*game.track.length
		var driver = game.lan_drive.local_driver
		driver.set_station(finish-game.track.length-0.1)
		driver.speed_value = 30
		await wait_for(func(): return game.final_lap_mix and session.scores[1].time<0,"the last lap lifts the score before the finish")
		driver.set_station(finish-0.1)
		driver.speed_value = 30
		await wait_for(func(): return session.scores[1].time>=0 and session.phase==Room.DRIVING,"host finishes independently")
		await wait_for(func(): return marked("kid-saw-finish") and marked("guest-saw-finish"),"clients see host finish")
		for id in game.lan_drive.drivers:
			if id!=1:
				game.lan_drive.drivers[id].set_station(finish-0.15)
				game.lan_drive.drivers[id].speed_value = 30
	else:
		await wait_for(func(): return session.scores.get(1,{}).get("time",-1)>=0,"host finished while client still racing")
		mark(role+"-saw-finish")
	await wait_for(func(): return session.phase==Room.RESULTS and game.lan_results().size()==3,"all results")
	var file := FileAccess.open(path+"/"+role+"-scores",FileAccess.WRITE)
	file.store_string("\n".join(game.lan_results()))
	file.close()
	mark(role+"-results")
	if role=="host":
		await wait_for(func(): return marked("kid-results") and marked("guest-results"),"results delivered")
		session.back_to_room()
		await wait_for(func(): return session.members.values().any(func(m): return m.name=="guest" and m.tune==1),
			"late tune change accepted for next run")
		session.options(false,1,0)
		session.start_round()
	await wait_for(func(): return session.phase==Room.DRIVING and not session.racing and session.round_id==3 and game.lan_drive.local_driver!=null,"another round")
	if game.final_lap_mix:
		push_error("Free Drive inherited the last-lap arrangement")
		quit(1)
		return
	await wait_for(func(): return marked("four-driving"),"four-driver free drive")
	if role=="guest":
		session.close()
		mark("guest-left")
	elif role=="host":
		await wait_for(func(): return marked("guest-left") and game.lan_drive.remotes.size()==2,"guest can leave independently")
		session.close()
	else:
		await wait_for(func(): return session.peer==null and not game.driving,"host disconnect returns to garage")
	if not game.profiles.current().records.is_empty() or game.profiles.current().medal:
		push_error("LAN modified the solo records")
		quit(1)
		return
	if role=="host":
		print("Largest vehicle snapshot ",game.lan_drive.largest_snapshot," bytes")
		if game.lan_drive.largest_snapshot<1 or game.lan_drive.largest_snapshot>1320:
			push_error("Leave enough space for the RPC header in a 1392-byte datagram")
			quit(1)
			return
		game.lan_panel.back()
		game._start_harbor()
		if not game.chase or game.rivals.size()!=4 or game.lan_drive.on_course:
			push_error("Returning to solo must restore the four AI opponents")
			quit(1)
			return
		print("PASS host solo chase after leaving LAN")
	if not failed:
		print("LAN PASS ",role)
		quit()


func _customize_in_room() -> void:
	var panel = game.lan_panel
	if role=="kid":
		session.ready_for_race.rpc_id(1,true)
		await wait_for(func(): return session.members[session.local_id()].ready,"ready before editing")
		panel.model_button.pressed.emit()
		panel.setup_buttons.paint.pressed.emit()
		for i in 4: panel.model_button.pressed.emit()
	if role in ["host","kid"]:
		var steps := 2 if role=="kid" else 1
		panel.setup_buttons.paint.grab_focus()
		for i in steps:
			panel.setup_buttons.paint.pressed.emit()
			panel.setup_buttons.rim.pressed.emit()
			panel.setup_buttons.tune.pressed.emit()
		if role=="kid": panel.setup_buttons.tune.pressed.emit()
	await wait_for(func():
		for m in session.members.values():
			var finish := 2 if m.name=="kid" else (1 if m.name=="host" else 0)
			if m.car!=1 or m.paint!=finish or m.rim!=finish or m.tune!=(3 if m.name=="kid" else finish):
				return false
		return true,"independent room setups replicated")
	if role=="kid":
		var saved := preload("res://profiles.gd").new()
		saved.path = game.profiles.path
		saved.read_save()
		var saved_models: bool = saved.setup(1)=={"paint":2,"rim":2,"tune":3} and saved.setup(2).paint==1
		if not saved_models or session.members[session.local_id()].ready or not panel.setup_buttons.paint.has_focus():
			push_error("Room editing must retain focus, clear ready and save each model separately")
			quit(1)
			await process_frame

func _edit_at_grid_lock() -> void:
	if session.phase!=Room.LOADING: return
	session.changed.disconnect(_edit_at_grid_lock)
	# Deliver an edit after the host starts but before this client equips its car.
	game.profiles.cycle(game.lan_panel.chosen,"tune")
	session.choose(game.lan_panel._identity())

func _check_seam_and_fleet() -> void:
	if role=="host":
		var actor = game.lan_drive.local_driver
		actor.set_station(game.track.length-3)
		actor.lateral = -game.track.LANE_WIDTH
		actor.speed_value = 22
		await wait_for(func(): return actor.race_station>=game.track.length,"host crosses lap seam")
		await wait_for(func(): return marked("kid-seam") and marked("guest-seam"),"replicated continuous station")
		var truck: Dictionary = game.traffic.active[2]
		actor.set_station(500.0)
		actor.lateral = truck.x
		actor.lateral_v = 0.0
		actor.speed_value = 30.0
		truck.s = actor.route_s+9.0
		truck.speed = 3.0
		truck.cruise = 3.0
		var previous_hits: int = actor.hit_count
		await wait_for(func(): return actor.hit_count>previous_hits and actor.contacts[truck.slot][0],"host resolves shared traffic contact")
		await wait_for(func(): return marked("kid-truck") and marked("guest-truck"),"both see the displaced truck")
	else:
		await wait_for(func(): return game.lan_drive.remotes[1].race_station>=game.track.length,"remote crosses lap seam")
		mark(role+"-seam")
		await wait_for(func(): return absf(game.track.station_gap(510.0,game.traffic.active[2].s))<35,"shared truck position")
		mark(role+"-truck")

func _check_driver_contact() -> void:
	var drive = game.lan_drive
	var ids := {}
	for id in session.members: ids[session.members[id].name] = id
	if role=="host":
		await wait_for(func(): return marked("kid-bumper-ready") and marked("guest-bumper-ready"),"both clients ready for bumper test")
		var rear = drive.drivers[ids.kid]
		var front = drive.drivers[ids.guest]
		rear.set_station(game.track.length-8.0)
		front.set_station(0.5)
		for driver in [front,rear]:
			driver.lateral = -1.0
			driver.lateral_v = 0
			driver.heading_offset = 0
			driver.axle_slip.angle = 0
		rear.speed_value = 48
		front.speed_value = 4
		var prev_front: int = front.hit_count
		var prev_rear: int = rear.hit_count
		await wait_for(func(): return front.hit_count>prev_front and rear.hit_count>prev_rear and front.speed_value>14,"host resolves client-to-client rear impact across lap seam")
		await wait_for(func(): return marked("kid-bumper") and marked("guest-bumper"),"both client screens agree on the collision")
	else:
		var before: int = drive.local_driver.hit_count
		var other: int = ids.guest if role=="kid" else ids.kid
		mark(role+"-bumper-ready")
		await wait_for(func(): return drive.local_driver.hit_count>before and game.speed_value>12 and drive.remotes[other].pace>12,"local contact and remote speed replicated")
		await wait_for(func():
			var gap: float = game.track.station_gap(game.race_station,drive.remotes[other].race_station)
			return gap>3 and gap<15 if role=="kid" else gap< -3 and gap> -15,
			"front and rear stay visibly ordered")
		mark(role+"-bumper")

func _check_handbrake() -> void:
	var drive = game.lan_drive
	var kid := 0
	for id in session.members:
		if session.members[id].name=="kid": kid = id
	if role=="host":
		var driver = drive.drivers[kid]
		# Start in a clear stretch of the long straight. The client, not the
		# host, owns both inputs that start the slide.
		for s in range(6100,6800,40):
			if game.traffic.active.any(func(row): return absf(game.track.station_gap(s,row.s))<55.0): continue
			driver.set_station(s)
			break
		driver.lateral = 2.4
		driver.lateral_v = 0.0
		driver.heading_offset = 0.0
		driver.axle_slip.reset()
		driver.speed_value = 140.0/3.6
		driver.transmission.reset(driver.speed_value,driver.car.spec.top)
		await wait_for(func(): return driver.axle_slip.angle< -0.18 and driver.brake_pressure==0.0,"client handbrake rotates the car without a brake pedal")
		await wait_for(func(): return marked("guest-slide") and marked("kid-settled"),"slide and recovery replicated")
	elif role=="kid":
		await wait_for(func(): return game.route_s>6000 and game.route_s<7000,"clear drift entry")
		Input.action_press("pad_left")
		Input.action_press("handbrake")
		for tick in 8: await physics_frame
		Input.action_release("handbrake")
		await wait_for(func(): return game.drift_guide.visible and game.axle_slip.angle< -0.18,"local drift across host corrections")
		Input.action_release("pad_left")
		await wait_for(func(): return game.axle_slip.drift==0.0 and absf(game.axle_slip.angle)<0.035,"release recovers the slide")
		mark("kid-settled")
	else:
		var remote = drive.remotes[kid]
		await wait_for(func(): return remote.s>6000 and remote.s<7000 and angle_difference(game.track.heading_at(remote.s),remote.rotation.y)>0.18,
			"another driver sees the car rotate left")
		mark("guest-slide")

func _check_return_drive() -> void:
	var drive = game.lan_drive
	var kid := 0
	for id in session.members:
		if session.members[id].name=="kid": kid = id
	if role=="host":
		var driver = drive.drivers[kid]
		driver.set_station(7990.0)
		driver.lateral = -2.0
		driver.lateral_v = 0.0
		driver.speed_value = 0.0
		driver.heading_offset = 0.0
		driver.axle_slip.reset()
		driver.transmission.reset(0,driver.car.spec.top)
	if role=="kid":
		await wait_for(func(): return absf(game.route_s-7990.0)<1,"client in position for reverse")
		Input.action_press("pad_brake",1)
		await wait_for(func(): return game.rear_camera and game.road_motion.y< -1.0,"client reverses")
		await wait_for(func(): return marked("guest-reverse") and marked("host-reverse"),"both see reverse")
		Input.action_release("pad_brake")
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_X
		button.pressed = true
		Input.parse_input_event(button.duplicate())
		Input.flush_buffered_events()
		button.pressed = false
		Input.parse_input_event(button)
		Input.flush_buffered_events()
		await wait_for(func(): return game.facing<0 and not game.turning,"client completes U-turn")
		mark("kid-turned")
		Input.action_press("pad_gas",1)
		await wait_for(func(): return marked("guest-return") and marked("host-return"),"both see return drive")
		Input.action_release("pad_gas")
		mark("kid-return")
	else:
		var remote = drive.remotes[kid]
		await wait_for(func(): return remote.pace< -1.0 and remote.velocity.dot(remote.basis.z)>0.8,"remote backs up in R")
		mark(role+"-reverse")
		await wait_for(func(): return marked("kid-turned") and remote.pace< -3 and remote.velocity.dot(remote.basis.z)<-2.0,"remote drives forward against traffic")
		mark(role+"-return")
		await wait_for(func(): return marked("kid-return"),"returning client releases throttle")
