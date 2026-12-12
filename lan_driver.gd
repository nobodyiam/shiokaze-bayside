extends "res://driver_sim.gd"
## Authoritative and predicted drivers keep their mechanical state independent of render poses.
const Drainage = preload("res://road_water.gd")
const BODY := [&"route_s",&"circuit_base",&"speed_value",&"lateral",&"lateral_v",&"heading_offset",&"tire_load",&"brake_pressure",&"lateral_acceleration",&"steer_echo",&"throttle",&"tyre_scrub",&"driven_slip"]
const GEAR := [&"gear",&"rpm",&"shift_left",&"rev_match",&"released_rpm",&"downshifting",&"coupling",&"takeup",&"reverse_hold"]
const TRAVEL := [&"facing",&"turn_elapsed",&"turn_radius",&"distance_driven",&"brake_lights"]
const TURN := 1
const STOP := 2
var command := 0
var distance_driven := 0.0
var brake_lights := false
const AXLE := [&"angle",&"rate",&"drift",&"cable_slip",&"wheelspin",&"side_force",&"front_command",&"rear_command",&"primed",&"forward",&"slide_steer",&"roadwheel",&"side_fraction",&"column_load",&"shoulder_slip",&"sliding_fraction"]
const BRAKE := [&"deficit",&"wheel_slip",&"slip",&"lateral",&"line",&"venting",&"decel",&"moment",&"pulse",&"rear_lock",&"absorbed_drive"]
const RAIL := [&"side",&"separated",&"release_guide",&"seat_load",&"rub"]
const SPRING := [&"body",&"body_speed",&"hubs",&"hub_speed",&"road_height",&"road_rate"]
var chassis := Car.Suspension.new()
var contacts := {}
var last_input := Vector4.ZERO
var digital := false
var ack := 0
var pending := {}
var missed := 0
var start_station := 0.0
var previous_station := 0.0
var previous_lane := 0.0
var pass_count := 0
var near_count := 0
var hit_count := 0
var contact_patch := Vector2.ZERO
var contact_sound := Vector3.ZERO
var contact_load := Vector2.ZERO

func configure(road: Track, vehicle: Car, chase_mode: bool, station: float, lane: float) -> void:
	track = road
	harbor_track = road
	car = vehicle
	chase = chase_mode
	start_station = station
	set_station(station)
	lateral = lane
	rail.fit(car)
	chassis.configure(car.uprights,car.spec.radius,car.spec.balance,car.spec.chassis)
	transmission.reset(0,car.spec.top)

func set_station(station: float) -> void:
	route_s = fposmod(station,track.length)
	circuit_base = station-route_s

func receive(sequence: int, samples: PackedVector4Array, digital_mask: int) -> void:
	for i in samples.size():
		var seq := sequence-samples.size()+i+1
		if seq>ack: pending[seq] = [samples[i],bool(digital_mask & (1<<i)),(digital_mask>>(8+2*i)) & 3]
	# A stalled client resumes at its newest controls.
	for seq in pending.keys():
		if seq<sequence-8: pending.erase(seq)

func consume() -> void:
	command = 0
	if not pending.is_empty():
		ack = pending.keys().min()
		last_input = pending[ack][0]
		digital = pending[ack][1]
		command = pending[ack][2]
		pending.erase(ack)
		missed = 0
	else:
		missed += 1
		if missed>15:
			last_input = Vector4(0,0.3,0,0)
			command = STOP

func step(dt: float, input: Vector4, keys: bool, fleet, authoritative: bool, action := 0) -> void:
	var old := route_s
	previous_station = race_station
	previous_lane = lateral
	var angle := road_angle
	var film: float = track.weather.road_film(old,track,lateral)
	var water := Vector4.ZERO
	var wheels := car.wheel_stations(track,old,lateral,angle)
	for i in 4:
		var x := lateral+chassis.across[i]*cos(angle)+chassis.fore[i]*sin(angle)
		water[i] = Drainage.depth_mm(x,wheels[i],track.weather.road_film(wheels[i],track,x))
	var prior_speed := signed_speed
	var metric := track.metres_per_station(old,lateral)
	if action==TURN and can_turn(fleet): start_turn(input.z)
	var pedals := Vector2(input.x,input.y)
	if action==STOP:
		transmission.reverse_hold = 0.0
		pedals = Vector2(0,input.y)
	elif not turning:
		pedals = transmission.pedals(dt,speed_value,input.x,input.y,input.w)
	brake_lights = not turning and (pedals.y>0.04 or input.w>0.2)
	accelerate(dt,pedals.x,pedals.y,input.z,input.w,keys,film,water,chassis)
	var body_angle := road_angle
	var motion := road_motion
	var next := old+motion.y*dt/metric
	if authoritative:
		fleet.align_fleet(old)
		var spin := angle_difference(angle,body_angle)/dt+rail.yaw_kick
		fleet.contact_patch = contact_patch
		fleet.contact_rub = contact_sound.y
		fleet.contact_slide = contact_sound.z
		fleet.impact_load = contact_load
		var contact: Dictionary = fleet.check_driver(contacts,Vector2(lateral,next),Vector2(previous_lane,old),motion,body_angle,spin,rail,dt)
		contact_patch = fleet.contact_patch
		contact_sound = Vector3(maxf(fleet.contact_hit,contact_sound.x*exp(-dt*12.0)),fleet.contact_rub,fleet.contact_slide)
		contact_load = fleet.impact_load
		route_s = contact.s
		resolve_contact(contact,motion,body_angle)
		if facing>0.0 and not transmission.backing and not turning:
			pass_count += int(contact["pass"])
			near_count += int(contact.near)
		hit_count += int(contact.hits)+int(rail.entered)
	else:
		route_s = next
	var after := car.wheel_stations(track,route_s,lateral,road_angle)
	chassis.joint_wheels = 0
	for i in 4:
		var reach := chassis.Joint.SEARCH
		var joint := track.crossed_joint(minf(wheels[i],after[i])-reach,maxf(wheels[i],after[i])+reach)
		if joint>=0: chassis.span_joint(i,wheels[i]-joint,after[i]-joint)
	var grade := track.vertical_profile(old)
	chassis.advance(dt,(signed_speed-prior_speed)/dt+facing*9.81*grade.y,lateral_acceleration+facing*rail.seat_load,grade.z*speed_value*speed_value)
	distance_driven += absf(route_s-old)
	set_station(circuit_base+route_s)
	last_input = input

func pack_state() -> Array:
	var result := []
	for pair in [[self,BODY],[transmission,GEAR],[axle_slip,AXLE],[brakes,BRAKE],[rail,RAIL],[chassis,SPRING],[self,TRAVEL]]:
		for field in pair[1]: result.append(pair[0].get(field))
	result.append(Vector3i(pass_count,near_count,hit_count))
	result.append(contact_patch)
	result.append(contact_sound)
	result.append(contact_load)
	return result

func restore(state: Array) -> void:
	var index := 0
	for pair in [[self,BODY],[transmission,GEAR],[axle_slip,AXLE],[brakes,BRAKE],[rail,RAIL],[chassis,SPRING],[self,TRAVEL]]:
		for field in pair[1]:
			pair[0].set(field,state[index])
			index += 1
	var counts: Vector3i = state[index]
	pass_count = counts.x
	near_count = counts.y
	hit_count = counts.z
	contact_patch = state[index+1]
	contact_sound = state[index+2]
	contact_load = state[index+3]

func road_pose() -> PackedFloat64Array:
	return PackedFloat64Array([race_station,lateral,signed_speed,road_angle,steer_echo,
		float(brake_lights),lateral_acceleration,transmission.rpm,throttle,road_motion.y])
