extends "res://driver_sim.gd"
## Authoritative and predicted drivers keep their mechanical state independent of render poses.
const Drainage = preload("res://road_water.gd")
const BODY := [&"route_s",&"circuit_base",&"speed_value",&"lateral",&"lateral_v",&"heading_offset",&"tire_load",&"brake_pressure",&"lateral_acceleration",&"steer_echo",&"throttle",&"tyre_scrub",&"driven_slip"]
const GEAR := [&"gear",&"rpm",&"shift_left",&"rev_match",&"released_rpm",&"downshifting",&"coupling",&"takeup"]
const AXLE := [&"angle",&"rate",&"wheelspin",&"side_force",&"front_command",&"rear_command",&"primed",&"forward",&"slide_steer",&"roadwheel",&"side_fraction",&"column_load",&"shoulder_slip",&"sliding_fraction"]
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
		if seq>ack: pending[seq] = [samples[i],bool(digital_mask & (1<<i))]
	# A stalled client resumes at its newest controls.
	for seq in pending.keys():
		if seq<sequence-8: pending.erase(seq)

func consume() -> void:
	if not pending.is_empty():
		ack = pending.keys().min()
		last_input = pending[ack][0]
		digital = pending[ack][1]
		pending.erase(ack)
		missed = 0
	else:
		missed += 1
		if missed>15: last_input = Vector4(0,0.3,0,0)

func step(dt: float, input: Vector4, keys: bool, fleet, authoritative: bool) -> void:
	var old := route_s
	previous_station = race_station
	previous_lane = lateral
	var angle := heading_offset+axle_slip.angle
	var film: float = track.weather.road_film(old,track,lateral)
	var water := Vector4.ZERO
	var wheels := car.wheel_stations(track,old,lateral,angle)
	for i in 4:
		var x := lateral+chassis.across[i]*cos(angle)+chassis.fore[i]*sin(angle)
		water[i] = Drainage.depth_mm(x,wheels[i],track.weather.road_film(wheels[i],track,x))
	var prior_speed := speed_value
	var metric := track.metres_per_station(old,lateral)
	accelerate(dt,input.x,input.y,input.z,input.w,keys,film,water,chassis)
	var body_angle := heading_offset+axle_slip.angle
	var motion := Vector2(lateral_v,speed_value*cos(heading_offset))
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
		pass_count += int(contact["pass"])
		near_count += int(contact.near)
		hit_count += int(contact.hits)+int(rail.entered)
	else:
		route_s = next
	var after := car.wheel_stations(track,route_s,lateral,heading_offset+axle_slip.angle)
	chassis.joint_wheels = 0
	for i in 4:
		var reach := chassis.Joint.SEARCH
		var joint := track.crossed_joint(minf(wheels[i],after[i])-reach,maxf(wheels[i],after[i])+reach)
		if joint>=0: chassis.span_joint(i,wheels[i]-joint,after[i]-joint)
	var grade := track.vertical_profile(old)
	chassis.advance(dt,(speed_value-prior_speed)/dt+9.81*grade.y,lateral_acceleration+rail.seat_load,grade.z*speed_value*speed_value)
	set_station(circuit_base+route_s)
	last_input = input

func pack_state() -> Array:
	var result := []
	for pair in [[self,BODY],[transmission,GEAR],[axle_slip,AXLE],[brakes,BRAKE],[rail,RAIL],[chassis,SPRING]]:
		for field in pair[1]: result.append(pair[0].get(field))
	result.append(Vector3i(pass_count,near_count,hit_count))
	result.append(contact_patch)
	result.append(contact_sound)
	result.append(contact_load)
	return result

func restore(state: Array) -> void:
	var index := 0
	for pair in [[self,BODY],[transmission,GEAR],[axle_slip,AXLE],[brakes,BRAKE],[rail,RAIL],[chassis,SPRING]]:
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
	return PackedFloat64Array([race_station,lateral,speed_value,heading_offset+axle_slip.angle,steer_echo,
		float(last_input.y>0.04 or last_input.w>0.2),lateral_acceleration,transmission.rpm,throttle])
