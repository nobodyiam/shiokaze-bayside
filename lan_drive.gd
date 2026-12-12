extends Node
const Session = preload("res://lan_session.gd")
const Driver = preload("res://lan_driver.gd")
const RemoteCar = preload("res://lan_car.gd")
const Lights = preload("res://starting_lights.gd")
const RATE := 60.0
const STEP := 1.0/RATE
var game
var session: Session
var epoch := -1
var drivers := {}
var contact := preload("res://lan_contact.gd").new()
var remotes := {}
var sequence := 0
var history := {}
var local_driver: Driver
var tick := 0
var frames: Array[Dictionary] = []
var display_tick := 0.0
var known_tick := -100000
var correction_offset := Vector2.ZERO
var fleet_stations := PackedFloat64Array()
var largest_snapshot := 0
var on_course := false
var first_countdown := true

func setup(owner_game, room: Session) -> void:
	game = owner_game
	session = room
	session.controls_received.connect(_input_batch)
	session.world_received.connect(_receive_frame)
	session.driver_loaded.connect(_loaded)

func stage_cars() -> void:
	for id in session.entrants:
		if id!=session.local_id(): _remote(id)

func begin() -> void:
	prune()
	first_countdown = true
	on_course = true
	epoch = session.round_id
	tick = -int(Lights.SECONDS*RATE) if session.racing else 0
	display_tick = tick
	for row in game.traffic.active: fleet_stations.append(row.s)
	if session.racing:
		if not game.starting_lights:
			game.starting_lights = Lights.new()
			game.track.add_child(game.starting_lights)
			game.starting_lights.transform = Transform3D(game.track.road_basis(game.START),game.track.point(game.START))
		game.starting_lights.arm(false)
	if session.hosting():
		for id in session.entrants:
			if session.entrants[id]: _loaded(id)
	session.loaded(epoch)

func clear() -> void:
	on_course = false
	epoch = -1
	for vehicle in remotes.values():
		game.rivals.erase(vehicle)
		game.traffic.racers.erase(vehicle)
		vehicle.hide()
		game.remove_child(vehicle)
		vehicle.queue_free()
	for driver in drivers.values(): driver.queue_free()
	drivers.clear()
	contact.last_touch.clear()
	remotes.clear()
	local_driver = null
	frames.clear()
	history.clear()
	sequence = 0
	known_tick = -100000
	correction_offset = Vector2.ZERO
	fleet_stations.clear()
	game.map.rival_colors.clear()
	game.map.driver_color = Color("#a3f6e5")

func prune() -> void:
	for id in remotes.keys():
		if session.entrants.has(id): continue
		var vehicle: RemoteCar = remotes[id]
		game.rivals.erase(vehicle)
		game.traffic.racers.erase(vehicle)
		remotes.erase(id)
		vehicle.hide()
		game.remove_child(vehicle)
		vehicle.queue_free()
		if drivers.has(id):
			drivers[id].queue_free()
			drivers.erase(id)

func _remote(id: int) -> RemoteCar:
	if remotes.has(id): return remotes[id]
	var member: Dictionary = session.members[id]
	var vehicle := RemoteCar.new()
	game.add_child(vehicle)
	vehicle.start(game.track,game.START,member.car,0,game.car.spec,false,member.slot,member)
	vehicle.tag.text = member.name
	vehicle.tag.modulate = Session.COLORS[member.slot]
	vehicle.tag.visibility_range_end = 160.0
	vehicle.tag.show()
	remotes[id] = vehicle
	game.rivals.append(vehicle)
	game.traffic.racers.append(vehicle)
	return vehicle

func _driver(id: int, station: float, lane: float) -> Driver:
	var actor := Driver.new()
	add_child(actor)
	var car = game.car if id==session.local_id() else _remote(id)
	actor.configure(game.track,car,session.racing,station,lane)
	drivers[id] = actor
	if id==session.local_id(): local_driver = actor
	return actor

func _loaded(id: int) -> void:
	if not on_course or drivers.has(id): return
	var slot: int = session.members[id].slot
	var station: float = game.START-5.0-7.0*floori(slot/2.0)
	var lane: float = game.track.LANE_WIDTH*(1 if slot%2 else -1)
	if not session.racing:
		station = drivers[1].race_station-12.0 if drivers.has(1) else game.START
		# Search backwards along the circuit until both the fleet and family cars clear the spawn.
		for attempt in 64:
			var safe := true
			for row in game.traffic.active:
				if absf(game.track.station_gap(station,row.s))<30.0 and absf(row.x-lane)<2.5: safe = false
			for actor in drivers.values():
				if absf(game.track.station_gap(station,actor.route_s))<12.0 and absf(actor.lateral-lane)<2.5: safe = false
			if safe: break
			station -= 14.0
	var actor := _driver(id,station,lane)
	if id!=session.local_id(): _pose_remote(id,actor.road_pose(),0.0)

func _input_batch(id: int, seq: int, batch: PackedVector4Array, mask: int) -> void:
	if drivers.has(id): drivers[id].receive(seq,batch,mask)

func advance(dt: float, input: Vector4, digital: bool, look: float, turn := false) -> void:
	if not on_course or session.phase!=Session.DRIVING: return
	var action := Driver.STOP if game.lan_panel.visible else (Driver.TURN if turn else 0)
	if session.hosting():
		_host_step(dt,input,digital,action)
	else:
		_client_step(dt,input,digital,action)
	if not local_driver: return
	game.elapsed = maxf(0.0,(tick if session.hosting() else display_tick)*STEP)
	if session.racing: _lights()
	_present(dt,look)
	if session.hosting():
		if tick%3==0: _send_frame()
		session.check_complete()

func _host_step(dt: float, input: Vector4, digital: bool, action: int) -> void:
	tick += 1
	if tick<=0:
		for id in drivers:
			if id!=1: drivers[id].consume()
		return
	var fleet = game.traffic
	fleet.tick(dt,local_driver.route_s,Vector3(local_driver.route_s,local_driver.lateral,local_driver.road_motion.y))
	var finish: float = game.START+session.laps*game.track.length
	for id in drivers:
		var actor: Driver = drivers[id]
		if session.scores[id].time>=0:
			# Let a finisher roll out under braking instead of parking on the timing line.
			actor.last_input = Vector4(0,0.22,0,0)
			actor.command = Driver.STOP
		elif id==1:
			actor.last_input = input
			actor.digital = digital
			actor.command = action
		else: actor.consume()
		actor.step(dt,actor.last_input,actor.digital,fleet,true,actor.command)
	contact.advance(drivers,tick,dt)
	for id in drivers:
		var actor: Driver = drivers[id]
		if session.racing and session.scores[id].time<0 and actor.race_station>=finish:
			var distance := maxf(0.000001,actor.race_station-actor.previous_station)
			var fraction := clampf((finish-actor.previous_station)/distance,0,1)
			session.record_finish(id,(tick-1+fraction)*dt)
		if id!=1: _pose_remote(id,actor.road_pose(),dt)
	fleet.align_fleet(local_driver.route_s)
	for row in fleet.active:
		fleet_stations[row.slot] += game.track.station_gap(fleet_stations[row.slot],row.s)

# Keep the enlarged fleet in a single datagram together with the driver's
# correction. Preserve full road stations. The smaller display quantities
# can use half floats without changing the host's contact simulation.
const FLEET_STRIDE := 18

func _pack_fleet() -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(fleet_stations.size()*FLEET_STRIDE)
	for row in game.traffic.active:
		var offset: int = row.slot*FLEET_STRIDE
		data.encode_float(offset,fleet_stations[row.slot])
		data.encode_half(offset+4,row.x)
		data.encode_half(offset+6,row.speed)
		data.encode_half(offset+8,row.yaw)
		data.encode_half(offset+10,row.braking)
		data.encode_half(offset+12,row.tilt.x)
		data.encode_half(offset+14,row.tilt.y)
		data.encode_half(offset+16,row.wheel_travel)
	return data

static func _unpack_fleet(data: PackedByteArray) -> PackedVector4Array:
	var fleet := PackedVector4Array()
	for i in range(0,data.size(),FLEET_STRIDE):
		fleet.append(Vector4(data.decode_float(i),data.decode_half(i+4),data.decode_half(i+6),data.decode_half(i+8)))
		fleet.append(Vector4(data.decode_half(i+10),data.decode_half(i+12),data.decode_half(i+14),data.decode_half(i+16)))
	return fleet

func _send_frame() -> void:
	var poses := {}
	for id in drivers: poses[id] = PackedFloat32Array(Array(drivers[id].road_pose()))
	var frame := {"sent":Time.get_ticks_msec(),"tick":tick,"poses":poses,"fleet":_pack_fleet(),"wet":game.track.weather.wetness}
	for id in drivers:
		if id!=1:
			var actor: Driver = drivers[id]
			var data := var_to_bytes([frame,[actor.ack,actor.start_station,actor.pack_state()]])
			var packet := data.compress(Session.SNAPSHOT_CODEC)
			largest_snapshot = maxi(largest_snapshot,packet.size())
			session.snapshot.rpc_id(id,epoch,data.size(),packet)

func _receive_frame(frame: Dictionary, correction: Array) -> void:
	if not on_course or epoch!=session.round_id or frame.tick<=known_tick: return
	var id := session.local_id()
	if not frame.poses.has(id) or frame.fleet.size()!=game.traffic.active.size()*FLEET_STRIDE: return
	frame.fleet = _unpack_fleet(frame.fleet)
	for other in frame.poses: frame.poses[other] = PackedFloat64Array(Array(frame.poses[other]))
	var first := local_driver==null
	if first:
		_driver(id,correction[1],frame.poses[id][1])
		if not game.lan_menu_open: game.lan_panel.hide()
		display_tick = frame.tick+minf(3.0,session.snapshot_age_ms(frame.sent)*RATE/1000.0)
		for other in frame.poses:
			if other!=id and session.members.has(other):
				_remote(other)
				_pose_remote(other,frame.poses[other],0.0)
	var before := Vector2(local_driver.race_station,local_driver.lateral)
	game.track.weather.wetness = frame.wet
	local_driver.restore(correction[2])
	var ack: int = correction[0]
	for seq in history.keys():
		if seq<=ack: history.erase(seq)
		elif history[seq][2] and frame.tick>=0 and session.scores.get(id,{}).get("time",-1)<0:
			local_driver.step(STEP,history[seq][0],history[seq][1],game.traffic,false,history[seq][3])
	if not first:
		var delta := before-Vector2(local_driver.race_station,local_driver.lateral)
		correction_offset = (correction_offset+delta).limit_length(2.0) if delta.length()<6.0 else Vector2.ZERO
	known_tick = frame.tick
	frames.append(frame)
	while frames.size()>6: frames.pop_front()

func _client_step(dt: float, input: Vector4, digital: bool, action: int) -> void:
	if frames.is_empty(): return
	# Keep a short interpolation buffer while allowing at most one snapshot of extrapolation.
	var age := minf(6.0,session.snapshot_age_ms(frames[-1].sent)*RATE/1000.0)
	var estimate := float(known_tick)+age
	display_tick = clampf(move_toward(display_tick+dt*RATE,estimate,0.16),estimate-3.0,estimate+3.0)
	var sample_tick := display_tick-5.0
	var older := frames[0]
	var newer := frames[-1]
	for frame in frames:
		if frame.tick<=sample_tick: older = frame
		if frame.tick>=sample_tick:
			newer = frame
			break
	var fraction := clampf((sample_tick-older.tick)/maxf(1.0,newer.tick-older.tick),0,1)
	_show_fleet(older.fleet,newer.fleet,fraction,dt)
	if session.scores.get(session.local_id(),{}).get("time",-1)<0:
		_predict_input(dt,input,digital,action)
	correction_offset *= exp(-dt*15.0)
	# Compare nearby bumpers on the same host tick. A five-tick visual delay on
	# just the leading car would place it inside its pursuer at highway speed.
	var local_id := session.local_id()
	var latest: PackedFloat64Array = newer.poses[local_id]
	var prior_local: PackedFloat64Array = older.poses.get(local_id,latest)
	var reference := Vector2(lerpf(prior_local[0],latest[0],fraction),lerpf(prior_local[1],latest[1],fraction))
	var alignment := Vector2(local_driver.race_station,local_driver.lateral)+correction_offset-reference
	for id in newer.poses:
		if id==session.local_id() or not session.members.has(id): continue
		_remote(id)
		var pose: PackedFloat64Array = newer.poses[id].duplicate()
		var prior: PackedFloat64Array = older.poses.get(id,pose)
		for i in pose.size(): pose[i] = lerpf(prior[i],pose[i],fraction)
		pose[3] = lerp_angle(prior[3],newer.poses[id][3],fraction)
		var distance := Vector2(game.track.station_gap(reference.x,pose[0]),pose[1]-reference.y).length()
		var weight := 1.0-smoothstep(10.0,28.0,distance)
		pose[0] += alignment.x*weight
		pose[1] += alignment.y*weight
		_pose_remote(id,pose,dt)

func _predict_input(dt: float, input: Vector4, digital: bool, action: int) -> void:
	sequence += 1
	var live := display_tick>0.0
	history[sequence] = [input,digital,live,action]
	history.erase(sequence-120)
	if live: local_driver.step(dt,input,digital,game.traffic,false,action)
	if sequence%2==0:
		var batch := PackedVector4Array()
		var mask := 0
		for seq in range(maxi(1,sequence-5),sequence+1):
			if not history.has(seq): continue
			if history[seq][1]: mask |= 1<<batch.size()
			# Low byte contains keyboard flags. Each sample has two extra
			# bits for a one-shot turn or a brake-only room/timeout stop.
			mask |= int(history[seq][3])<<(8+2*batch.size())
			batch.append(history[seq][0])
		session.controls.rpc_id(1,epoch,sequence,batch,mask)

func _show_fleet(a: PackedVector4Array, b: PackedVector4Array, t: float, dt: float) -> void:
	var fleet = game.traffic
	for row in fleet.active:
		var i: int = row.slot*2
		var pose := a[i].lerp(b[i],t)
		var lights := a[i+1].lerp(b[i+1],t)
		row.previous = Vector2(row.x,row.s)
		row.s = local_driver.route_s+game.track.station_gap(local_driver.route_s,pose.x)
		row.x = pose.y
		var accel: float = (pose.z-row.speed)/dt
		row.speed = pose.z
		row.yaw = pose.w
		row.braking = lights.x
		row.tilt = Vector2(lights.y,lights.z)
		row.wheel_travel = lights.w
		row.powertrain.advance(dt,row.speed,clampf(accel,-12,6))
		fleet.show_suspension(row)
		fleet._position(row)

func _pose_remote(id: int, pose: PackedFloat64Array, dt: float) -> void:
	var vehicle: RemoteCar = remotes[id]
	vehicle.present(game.track,pose,dt)

func _lights() -> void:
	var lights = game.starting_lights
	var now: float = tick if session.hosting() else display_tick
	var remaining := maxf(0,-now*STEP)
	if first_countdown:
		first_countdown = false
		if remaining>2.0: lights.play_cue()
	if remaining<lights.remaining: lights.advance(lights.remaining-remaining)
	if now>=3*RATE and lights.stage>=0: lights.extinguish()

func _present(dt: float, look: float) -> void:
	var actor := local_driver
	var station := actor.race_station+correction_offset.x
	game.route_s = fposmod(station,game.track.length)
	game.circuit_base = station-game.route_s
	game.lateral = actor.lateral+correction_offset.y
	game.lateral_v = actor.lateral_v
	game.speed_value = actor.speed_value
	game.facing = actor.facing
	game.turn_radius = actor.turn_radius
	game.turn_elapsed = actor.turn_elapsed
	game.heading_offset = actor.heading_offset
	game.lateral_acceleration = actor.lateral_acceleration
	game.steer_echo = actor.steer_echo
	game.axle_slip = actor.axle_slip
	game.brakes = actor.brakes
	game.brake_pressure = actor.brake_pressure
	game.rail = actor.rail
	game.transmission = actor.transmission
	game.throttle = actor.throttle
	game.tyre_scrub = actor.tyre_scrub
	game.driven_slip = actor.driven_slip
	game.lean = clampf(-actor.lateral_acceleration*0.004,-0.056,0.056)
	game.free_distance = actor.distance_driven
	game.free_lap = maxi(game.free_lap,1+floori((actor.race_station-actor.start_station)/game.track.length))
	if session.racing and session.laps>1 and not game.final_lap_mix and station>=game.START+(session.laps-1)*game.track.length:
		game._set_final_lap_mix(true)
	game._drive_audio()
	var new_contact: bool = actor.hit_count>game.hits
	if new_contact: game._event(tr("Contact"),0.9)
	elif actor.near_count>game.near: game._event(tr("Close pass   +1"),0.9)
	game.hits = actor.hit_count
	game.near = actor.near_count
	game.passed = actor.pass_count
	game.flash_left = maxf(0.0,game.flash_left-dt)
	game.traffic.impact_load = actor.contact_load
	game.traffic.contact_rub = actor.contact_sound.y
	game.body_sound.follow(actor.contact_patch,actor.contact_sound.x if new_contact else 0.0,
		actor.contact_sound.y,actor.contact_sound.z,dt)
	game.rail_sound.follow(actor.rail.spot,actor.rail.attack if new_contact else 0.0,actor.rail.rub,actor.speed_value,dt)
	game._place(dt,actor.brake_lights,look)
	game._drive_headlamps(dt)
	if game.car.r32_instruments:
		game.car.r32_instruments.advance(dt,actor.transmission.rpm,maxf(actor.throttle,actor.transmission.rev_match),
			actor.speed_value,game.car.main_filament)
	game._update_camera(dt)
	if game.cockpit and game.car.rearview: game.car.rearview.track_traffic(game.route_s,game.traffic.active,game.rivals)
	game.track.weather.advance(dt,game.elapsed,game.route_s,game.track,game.car,game.rivals,game.camera,game.traffic.active)
	game.sound.spray_level = game.track.weather.local_film
	game._update_tyre_sound(game.track.weather.wheel_water_mm)
	game._feedback(dt)
	game._hear_traffic(dt)
	game._update_hud()
