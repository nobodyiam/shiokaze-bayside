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
	game.lan_panel.open()
	game.lan_panel.chosen = 1
	var identity: Dictionary = game.lan_panel._identity()
	identity.name = role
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
		session.host("Family test",identity)
		session.start_round()
		await wait_for(func(): return game.lan_drive.on_course and session.phase==Room.DRIVING,"free drive opens")
		mark("open")
	else:
		await wait_for(func(): return marked("open"),"host is driving")
		if role=="kid":
			# Send the same discovery query on loopback, including on CI networks without broadcast routing.
			session.socket.set_dest_address("127.0.0.1",Room.DISCOVERY_PORT)
			session.socket.put_packet(Room.MAGIC.to_ascii_buffer())
			await wait_for(func(): return not session.listings.is_empty(),"discovery reply")
			var listing: Dictionary = session.listings.values()[0]
			session.join(listing.address,identity,listing.port)
		else: session.join("127.0.0.1",identity)
	await wait_for(func(): return game.lan_drive.remotes.size()==2 and game.lan_drive.local_driver!=null,"all three cars visible")
	Input.action_press("pad_gas",1)
	await wait_for(func(): return game.speed_value>3 and game.lan_drive.remotes.values().all(func(car): return car.pace>2),"shared throttle and snapshots")
	mark(role+"-free")
	await wait_for(func(): return marked("host-free") and marked("guest-free") and marked("kid-free"),"all see each other driving")
	Input.action_release("pad_gas")
	await _check_seam_and_fleet()
	await _check_driver_contact()
	if role=="host":
		await wait_for(func(): return marked("kid-free") and marked("guest-free"),"both clients driving")
		session.end_round()
		session.options(true,1,2)
	await wait_for(func(): return session.phase==Room.LOBBY and session.racing,"same lobby for chase")
	if role!="host": session.ready_for_race.rpc_id(1,true)
	else:
		await wait_for(session.can_start,"everyone ready")
		session.start_round()
	await wait_for(func(): return session.phase==Room.DRIVING and session.racing and game.lan_drive.local_driver!=null,"loaded race grid")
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
		var finish: float = game.START+game.track.length
		var driver = game.lan_drive.local_driver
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
		session.options(false,1,0)
		session.start_round()
	await wait_for(func(): return session.phase==Room.DRIVING and not session.racing and session.round_id==3 and game.lan_drive.local_driver!=null,"another round")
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
