extends RefCounted
## Record presentation poses only around the first port bend. A stopped car
## cannot grow the buffer. No video, save-file write or second world is needed.
const MAX_FRAMES := 600
const FIRST := 1550.0
const LAST := 1890.0
const SECOND_SHOT := 1761.0

class Actor:
	var pose: Transform3D
	var body: Transform3D
	var velocity: Vector3
	var steer: float
	var steering_column: Vector2
	var slip: float
	var lock: float
	var wheelspin: Vector2
	var brake_slip: Vector4
	var wheels := Vector4.ZERO
	var heights := Vector4.ZERO
	var swivels := Vector2.ZERO
	var filament: float
	var head: Transform3D

	func _init(car) -> void:
		pose = car.transform
		body = car.coachwork.transform
		velocity = car.velocity
		steer = car.steer_display
		steering_column = Vector2(car.rack_angle,car.handwheel_stroke)
		slip = car.body_slip
		lock = car.rear_lock
		wheelspin = car.wheelspin
		brake_slip = car.brake_slip
		filament = car.filament
		if car.driver:
			head = car.driver.neck.transform
		for i in 4:
			wheels[i] = car.spin_wheels[i].rotation.x
			heights[i] = car.uprights[i].position.y
		swivels = Vector2(car.wheels[0].rotation.y,car.wheels[1].rotation.y)

	func show_pose(car, brake: bool, accel: float, dt: float) -> void:
		car.body_slip = slip
		car.rear_lock = lock
		car.wheelspin = wheelspin
		car.brake_slip = brake_slip
		car.highway_pose(pose.origin,pose.basis.get_euler().y,velocity.length(),body.basis.get_euler().z,steer,brake,dt,accel,0.0,Vector2.ZERO,pose.basis.y,steering_column)
		car.transform = pose
		car.velocity = velocity
		car.coachwork.transform = body
		if car.driver:
			car.driver.neck.transform = head
		for i in 4:
			car.spin_wheels[i].rotation.x = wheels[i]
			car.uprights[i].position.y = heights[i]
			car.wheel_exposure.ride(i,heights[i])
		car.wheels[0].rotation.y = swivels.x
		car.wheels[1].rotation.y = swivels.y
		car.filament = filament
		if car.cluster:
			car.cluster.set_shader_parameter("filament",filament)

class Frame:
	var clock: float
	var station: float
	var lane: float
	var speed: float
	var accel: float
	var rpm: float
	var auxiliary: Vector4
	var gear: int
	var gas: float
	var shifting: bool
	var blip: float
	var scrub: float
	var shoulder_slip: float
	var longitudinal_shear: Vector4
	var lateral_shear: Vector4
	var wheel_support: Vector4
	var wheel_water: Vector4
	var rail: Vector4 # contact x, forward, impact and sustained friction
	var panel_contact: Vector4
	var panel_slide: float
	var driven_slip: float
	var spray: float
	var puddle_mm: Vector2
	var air_pressure: Vector2
	var wake_shear: Vector2
	var main_beam: float
	var brake: bool
	var wet: Vector2
	var player: Actor
	var opponents: Array[Actor] = []
	var opponent_sound := PackedVector4Array()
	var opponent_stations := PackedFloat64Array()
	var opponent_film := PackedFloat32Array()
	var traffic := PackedVector4Array()
	var traffic_pose := PackedVector4Array()
	var traffic_wheels := PackedVector2Array()
	var traffic_engines := PackedVector4Array()

var frames: Array[Frame] = []
var first := 0
var recorded_circuit := -1.0
var cursor := -1
var finish_pose: Frame
var actors := {}
var saved_hood := false
var saved_seat := false
var shot := -1

func clear() -> void:
	frames.clear()
	actors.clear()
	first = 0
	recorded_circuit = -1.0
	cursor = -1
	finish_pose = null

func _snapshot(game, brake: bool, all_traffic: bool) -> Frame:
	var f := Frame.new()
	f.clock = game.elapsed
	f.station = game.route_s
	f.lane = game.lateral
	f.speed = game.speed_value
	f.accel = game.lateral_acceleration
	f.rpm = game.transmission.rpm
	if game.car.r32_instruments:
		f.auxiliary = game.car.r32_instruments.state()
	f.gear = game.transmission.gear
	f.gas = game.sound.throttle
	f.shifting = game.sound.shifting
	f.blip = game.transmission.rev_match
	f.scrub = game.sound.scrub
	f.shoulder_slip = game.sound.shoulder_slip
	f.longitudinal_shear = game.sound.longitudinal_shear
	f.lateral_shear = game.sound.lateral_shear
	f.wheel_support = game.sound.wheel_support
	f.wheel_water = game.sound.wheel_water
	f.rail = Vector4(game.rail.spot.x,game.rail.spot.y,game.rail.attack,game.rail.rub)
	f.panel_contact = Vector4(game.traffic.contact_patch.x,game.traffic.contact_patch.y,game.traffic.contact_hit,game.traffic.contact_rub)
	f.panel_slide = game.traffic.contact_slide
	f.driven_slip = game.sound.driven_slip
	f.spray = game.sound.spray_level
	f.puddle_mm = game.sound.puddle_mm
	f.air_pressure = game.vehicle_wake.pressure
	f.wake_shear = game.vehicle_wake.shear
	f.main_beam = game.dipped.main_level
	f.brake = brake
	f.player = Actor.new(game.car)
	for other in game.rivals:
		f.opponents.append(Actor.new(other))
		f.opponent_stations.append(other.s)
		f.opponent_sound.append(Vector4(other.exhaust.pitch_scale,other.exhaust.volume_db,other.exhaust_blend.x,other.exhaust_blend.y))
	var weather = game.harbor_track.weather
	f.wet = Vector2(weather.wetness,weather.body_film)
	f.opponent_film = weather.rival_film.duplicate()
	for row in game.traffic.active:
		if all_traffic or absf(row.s-f.station)<225.0:
			actors[row.slot] = row
			f.traffic.append(Vector4(row.slot,row.s,row.speed,row.braking))
			f.traffic_pose.append(Vector4(row.x,row.yaw,row.tilt.x,row.tilt.y))
			f.traffic_wheels.append(Vector2(row.wheel_travel,row.rubber_film))
			var motor = row.powertrain
			f.traffic_engines.append(Vector4(motor.gear,motor.rpm,motor.load,motor.phase))
	return f

func capture(game, brake: bool) -> void:
	if game.route_s<FIRST or game.route_s>LAST:
		return
	if game.circuit_base!=recorded_circuit:
		clear()
		recorded_circuit = game.circuit_base
	var f := _snapshot(game,brake,false)
	if frames.size()<MAX_FRAMES:
		frames.append(f)
	else:
		frames[first] = f
		first = (first+1)%MAX_FRAMES

func start(game) -> void:
	if frames.size()<2 or cursor>=0:
		return
	finish_pose = _snapshot(game,false,true)
	saved_hood = game.hood
	saved_seat = game.cockpit
	game.hood = false
	game.cockpit = false
	game.replay.hide()
	for other in game.rivals: other.tag.hide()
	if game.car.driver:
		game.car.driver_view(false)
	game.sound.clear_road_audio()
	game.rail_sound.reset()
	game.body_sound.reset()
	game.harbor_track.weather.reset()
	shot = -1
	cursor = 0
	advance(game,0.0)
	if game.chase and DisplayServer.get_name()!="headless":
		for other in game.rivals: other.exhaust.play()

func stop(game) -> void:
	if cursor<0:
		return
	cursor = -1
	game.hood = saved_hood
	game.cockpit = saved_seat
	game.harbor_track.weather.reset()
	game.sound.clear_road_audio()
	game.rail_sound.reset()
	game.body_sound.reset()
	for other in game.rivals: other.exhaust.stop()
	game.sound.trackside_gain_db = 0.0
	game.sound.pitch_scale = 1.0
	_apply(game,finish_pose,0.0,true)
	game.replay.visible = game.ghost_owner>=0
	game._update_camera(1.0,true)
	game._update_hud()
	game.reset_physics_interpolation()
	finish_pose = null

func advance(game, dt: float) -> void:
	if cursor>=frames.size():
		stop(game)
		return
	var f := frames[(first+cursor)%frames.size()]
	_apply(game,f,dt,cursor==0)
	game.rail_sound.follow(Vector2(f.rail.x,f.rail.y),f.rail.z,f.rail.w,f.speed,dt)
	game.body_sound.follow(Vector2(f.panel_contact.x,f.panel_contact.y),f.panel_contact.z,f.panel_contact.w,f.panel_slide,dt)
	cursor += 1

func _apply(game, f: Frame, dt: float, cut: bool) -> void:
	game.elapsed = f.clock
	game.rail_marks.expose(f.clock)
	game.route_s = f.station
	game.lateral = f.lane
	game.speed_value = f.speed
	game.lateral_acceleration = f.accel
	game.dipped.set_level(f.main_beam)
	game.car.show_main_beam(f.main_beam)
	game.transmission.rpm = f.rpm
	if game.car.r32_instruments:
		game.car.r32_instruments.restore(f.auxiliary)
	game.transmission.gear = f.gear
	game.sound.throttle = f.gas
	game.sound.shifting = f.shifting
	game.transmission.rev_match = f.blip
	game.sound.scrub = f.scrub
	game.sound.shoulder_slip = f.shoulder_slip
	game.sound.longitudinal_shear = f.longitudinal_shear
	game.sound.lateral_shear = f.lateral_shear
	game.sound.wheel_support = f.wheel_support
	game.sound.wheel_water = f.wheel_water
	game.sound.driven_slip = f.driven_slip
	game.sound.load_transfer = f.accel
	game.sound.spray_level = f.spray
	game.sound.puddle_mm = f.puddle_mm
	game.vehicle_wake.pressure = f.air_pressure
	game.vehicle_wake.shear = f.wake_shear
	game.car.air_pressure = f.air_pressure
	f.player.show_pose(game.car,f.brake,f.accel,dt)
	for i in f.opponents.size():
		var other = game.rivals[i]
		var audio := f.opponent_sound[i]
		other.s = f.opponent_stations[i]
		other.exhaust.pitch_scale = audio.x
		other.exhaust.volume_db = audio.y
		other.blend_exhaust(Vector2(audio.z,audio.w))
		f.opponents[i].show_pose(other,f.opponents[i].filament>0.6,0.0,dt)
	var visible_slots := {}
	for state in f.traffic:
		visible_slots[int(state.x)] = true
	for old in game.traffic.active:
		if not visible_slots.has(old.slot):
			old.node.hide()
	game.traffic.active.clear()
	for i in f.traffic.size():
		var state := f.traffic[i]
		var row: Dictionary = actors[int(state.x)]
		row.x = f.traffic_pose[i].x
		row.yaw = f.traffic_pose[i].y
		row.tilt = Vector2(f.traffic_pose[i].z,f.traffic_pose[i].w)
		game.traffic.show_suspension(row)
		row.s = state.y
		row.speed = state.z
		row.braking = state.w
		row.wheel_travel = f.traffic_wheels[i].x
		row.rubber_film = f.traffic_wheels[i].y
		var engine := f.traffic_engines[i]
		row.powertrain.gear = int(engine.x)
		row.powertrain.rpm = engine.y
		row.powertrain.load = engine.z
		row.powertrain.phase = engine.w
		row.body.set_instance_shader_parameter("rubber_film",row.rubber_film)
		row.body.set_instance_shader_parameter("braking",row.braking)
		if row.body.get_child_count()>0:
			row.body.get_child(0).set_instance_shader_parameter("braking",row.braking)
		row.node.show()
		game.traffic._position(row)
		game.traffic.active.append(row)
	game.traffic.driver_x = f.lane
	game.harbor_track.quay_transfer.place(f.clock)
	game.harbor_track.ferry.place(f.clock)
	game.harbor_track.railway.place(f.clock,f.station,0.0,false)
	var next_shot := 0 if f.station<SECOND_SHOT else 1
	var camera_cut := cut or next_shot!=shot
	game._update_camera(dt,camera_cut)
	shot = next_shot
	var weather = game.harbor_track.weather
	weather.wetness = f.wet.x
	weather.body_film = f.wet.y
	weather.rival_film = f.opponent_film.duplicate()
	weather.advance(0.0,f.clock,f.station,game.track,game.car,game.rivals,game.camera,game.traffic.active)
	game._hear_traffic(0.0 if camera_cut else dt)
	game._update_hud()
	if cursor>=0:
		var to_mic: Vector3 = game.camera.position-f.player.pose.origin
		var approach := f.player.velocity.dot(to_mic.normalized())
		game.sound.trackside_gain_db = linear_to_db(clampf(12.0/maxf(9.0,to_mic.length()),0.11,1.0))
		game.sound.pitch_scale = clampf(343.0/(343.0-approach),0.72,1.42)
		game.sound.on = true
	if cut:
		game.reset_physics_interpolation()

func camera_position(game) -> Vector3:
	if game.route_s<SECOND_SHOT:
		return game.track.point(1721.0,-5.75,1.74)
	return game.track.point(1808.0,6.65,2.52)
