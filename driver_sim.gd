extends Node3D
## Driving state for one car. The offline game and each LAN driver use the same solver.
const Harbor = preload("res://harbor.gd")
const Track = preload("res://track.gd")
const Car = preload("res://car.gd")
const Drivetrain = preload("res://drivetrain.gd")
const START := Harbor.LAP_LINE
var track: Track
var car: Car
var elapsed:=0.0
var transmission := Drivetrain.new()
var harbor_track: Track
var circuit_base := 0.0
var race_station: float:
	get: return circuit_base+route_s
var chase := false
var speed_value:=0.0
var route_s:=START
var lateral:=0.0
var lateral_v:=0.0
var heading_offset := 0.0 # Rightward angle relative to the road tangent, in radians.
var tire_load := 0.0
var brakes := preload("res://service_brakes.gd").new()
var brake_pressure := 0.0
var vehicle_wake := preload("res://vehicle_wake.gd").new()
var axle_slip := preload("res://axle_slip.gd").new()
var lateral_acceleration := 0.0
var lean:=0.0
var steer_echo:=0.0
var rail := preload("res://rail_contact.gd").new()

var rail_input_speed := 0.0
var throttle := 0.0
var tyre_scrub := 0.0
var driven_slip := 0.0

# Speed is a magnitude. Lateral velocity and yaw are relative to the
# driver's side of the road. Only the road frame feeds contacts and timing.
const TURN_LIMIT := 30.0/3.6
const TURN_TIME := 1.65
var facing := 1.0
var turn_elapsed := 0.0
var turn_radius := 0.0
var turning: bool:
	get: return turn_radius!=0.0
var direction: float:
	get: return -facing if transmission.backing else facing
var signed_speed: float:
	get: return -speed_value if transmission.backing else speed_value
var road_motion: Vector2:
	get: return Vector2(facing*lateral_v,direction*speed_value*cos(heading_offset))
var road_angle: float:
	get: return (PI if facing<0.0 else 0.0)+heading_offset+axle_slip.angle

func can_turn(fleet) -> bool:
	if chase or not track.is_circuit or turning or speed_value>TURN_LIMIT: return false
	# Reserve the width of the road for the arc, including approaching traffic.
	for row in fleet.active:
		var gap := track.station_gap(route_s,row.s)
		if absf(gap)<9.0+row.l or (gap<0.0 and -gap<9.0+row.l+row.speed*TURN_TIME):
			return false
	for racer in fleet.racers:
		if racer!=car and racer.visible and car.global_position.distance_squared_to(racer.global_position)<100.0:
			return false
	return true

func start_turn(steer: float) -> void:
	# Arc toward the wider side. Near the centre the driver can pick a side.
	var side := -signf(lateral)*facing if absf(lateral)>0.4 else (-1.0 if steer<0 else 1.0)
	turn_radius = side*(3.85-lateral*facing*side)*0.5
	turn_elapsed = 0.0
	brake_pressure = 0.0
	brakes.reset()
	axle_slip.reset()
	transmission.reset(0,car.spec.top)
	heading_offset = 0.0
	tire_load = 0.0
	tyre_scrub = 0.0
	driven_slip = 0.0

func _turn_step(dt: float) -> void:
	# Integrate the chord between successive poses. Even at the midpoint,
	# when travel is purely across the road, the full hull meets the rail.
	var before := PI*smoothstep(0.0,TURN_TIME,turn_elapsed)
	turn_elapsed = minf(TURN_TIME,turn_elapsed+dt)
	var after := PI*smoothstep(0.0,TURN_TIME,turn_elapsed)
	var side := signf(turn_radius)
	heading_offset = side*0.5*(before+after)
	speed_value = 2.0*absf(turn_radius)*sin(0.5*(after-before))/dt
	lateral_v = speed_value*sin(heading_offset)
	steer_echo = side*sin(after)
	axle_slip.roadwheel = 0.40*steer_echo
	lateral_acceleration = clampf(-speed_value*speed_value/turn_radius,-10.0,10.0)
	throttle = 0.48*sin(after)
	transmission.torque(dt,speed_value,car.spec.top,throttle)
	rail_input_speed = road_motion.y
	rail.move(dt,track,route_s+dt*rail_input_speed,lateral,road_motion,road_angle,side*(after-before)/dt)
	lateral = rail.lane
	if turn_elapsed>=TURN_TIME:
		facing = -facing
		turn_radius = 0.0
		heading_offset = 0.0
		lateral_v = 0.0
		speed_value = 0.0
		steer_echo = 0.0
		axle_slip.reset()

func accelerate(dt: float, gas: float, brake: float, steer: float, handbrake: float, digital_steer: bool, film: float, wheel_water: Vector4, chassis: Car.Suspension = null) -> void:
	if turning:
		_turn_step(dt)
		return
	var old := route_s
	var old_angle := road_angle
	var limit := Drivetrain.REVERSE_LIMIT if transmission.backing else float(car.spec.top)
	var aero:=lerpf(1.0,0.56,clampf(speed_value/limit,0.0,1.0))
	var curvature := facing*track.curvature_at(old)
	var rear_drive: float = car.spec.rear_drive
	var shaft_slip := axle_slip.wheelspin.dot(Vector2(1.0-rear_drive,rear_drive))
	var torque := transmission.torque(dt,speed_value,limit,gas,shaft_slip)
	throttle = gas*transmission.coupling
	var on_port := track==harbor_track
	var grip_limit := 10.5
	var bank := facing*track.bank_at(old)
	var profile := track.vertical_profile(old)
	var metric := track.metres_per_station(old,lateral)
	var left_on_line := curvature*speed_value*speed_value
	var tyre_demand := left_on_line*cos(bank)-9.81*sin(bank)
	var free_air_drag := 0.00020*speed_value*speed_value
	var rolling_drag := 0.15+free_air_drag
	var net_drive := float(car.spec.accel)*aero*gas*torque
	if on_port:
		car.air_pressure = vehicle_wake.pressure
		var mean_pressure := 0.5*(car.air_pressure.x+car.air_pressure.y)
		rolling_drag = 0.15+free_air_drag*mean_pressure
		axle_slip.air_moment = 0.125*float(car.spec.size.x)*free_air_drag*(car.air_pressure.y-car.air_pressure.x)
		var suspension := chassis if chassis else car.suspension
		var wheel_load := suspension.normal_forces()
		axle_slip.displace_water(wheel_water,car.footprint_width,wheel_load,
			suspension.sprung_mass+4.0*suspension.hub_mass,speed_value,suspension.across,car.spec.radius)
		rolling_drag += axle_slip.water_drag.dot(Vector4.ONE)
		grip_limit = harbor_track.tyre_grip(car.spec,speed_value,curvature,bank,film,profile,mean_pressure)
		var pedal := brake if brake>0.04 else 0.0
		brake_pressure = move_toward(brake_pressure,pedal,dt*(6.5 if pedal>brake_pressure else 12.0))
		var full_drive := float(car.spec.accel)*minf(aero,30.0/maxf(speed_value,1.0))*torque
		var reserve := maxf(0.0,limit-speed_value)/maxf(0.62,dt)
		# The top-gear curve meets level-road resistance at the tuned speed.
		# Scale that available force by the pedal: holding terminal speed in
		# clean air still loads the engine, while a lift unloads the exhaust.
		if transmission.gear==Drivetrain.REDLINES.size():
			full_drive = minf(full_drive,0.15+free_air_drag+reserve)
		var request := gas*full_drive
		# A downhill or a slipstream can still require the governor to trim
		# torque below what the driver requests at this shaft speed.
		var road_up := track.road_basis(old,lateral)
		var grade_drag := direction*9.81*(-road_up.z.y*cos(heading_offset)+road_up.x.y*sin(heading_offset))
		var allowed := maxf(0.0,rolling_drag+grade_drag+reserve)
		if request>allowed:
			throttle *= allowed/request
			request = allowed
		# The line-following assist must spend tyre grip to follow the road.
		# A deliberate steering input lets the driver trade that reserve for drive.
		var manual := maxf(smoothstep(0.06,0.65,absf(steer_echo)),smoothstep(0.04,0.22,absf(axle_slip.angle)))
		var line_load := clampf(absf(tyre_demand)/grip_limit,0.0,1.0)
		request *= lerpf(sqrt(maxf(0.0,1.0-line_load*line_load)),1.0,manual)
		# As the driver releases a rail, give the driven tyres grip to steer
		# away. Keep drive available when pulling away from a standstill.
		if rail.release_guide!=0.0 and facing*rail.release_guide*steer<=0.0:
			var drive_share := 1.0-absf(rail.release_guide)*smoothstep(3.0,12.0,speed_value)
			request *= drive_share
			throttle *= drive_share
		if brake_pressure>0.0 or gas<=0.04: request = 0.0
		brakes.advance(dt,brake_pressure,speed_value,axle_slip.side_force,grip_limit,film,
			wheel_load,suspension.across,car.spec.brake_bias,car.spec.antilock,handbrake,axle_slip.water_support,request*rear_drive)
		axle_slip.brake_moment = brakes.moment
		net_drive = axle_slip.transmit(dt,request,speed_value,lateral_acceleration,grip_limit,
			car.front_station-car.rear_station,car.spec.balance,rear_drive,brakes.absorbed_drive)-rolling_drag-brakes.decel
	if on_port and (brake_pressure>0.0 or gas<=0.04):
		var gear_fraction: float = Drivetrain.REDLINES[0 if transmission.backing else transmission.gear-1]
		var engine_drag := (0.22+0.48*transmission.rpm*transmission.rpm)/gear_fraction
		var drag := rolling_drag+engine_drag*smoothstep(3.0,9.0,speed_value)
		speed_value = move_toward(speed_value,0.0,dt*(brakes.decel+drag))
	elif brake > 0.04:
		speed_value=move_toward(speed_value,0.0,dt*29.0*brake)
	elif gas > 0.04:
		speed_value = move_toward(speed_value,limit,net_drive*dt) if net_drive>=0.0 else maxf(0.0,speed_value+net_drive*dt)
	else:
		speed_value=move_toward(speed_value,0.0,dt*4.4)
	if (bank!=0.0 or profile.y!=0.0) and speed_value>0.0:
		var road := track.road_basis(old,lateral)
		var climb := -road.z.y*cos(heading_offset)+road.x.y*sin(heading_offset)
		speed_value = clampf(speed_value-direction*9.81*climb*dt,0.0,limit)
	# A car riding the outside rail above cornering speed must shed enough
	# speed for its tyres to bring it back in, even with the throttle held.
	if facing*rail.release_guide*curvature>0.0:
		var corner_grip := maxf(1.0,0.70*grip_limit+signf(curvature)*9.81*sin(bank))
		var clear_pace := sqrt(corner_grip/(absf(curvature)*cos(bank)))
		if speed_value>clear_pace:
			speed_value = move_toward(speed_value,clear_pace,dt*15.0*absf(rail.release_guide))
	_cornering(dt,gas,brake,steer,curvature,brakes.rear_lock,grip_limit,bank,digital_steer,handbrake,film)
	var body_angle := road_angle
	var motion := road_motion
	rail_input_speed = motion.y
	rail.move(dt,track,old+motion.y*dt/metric,lateral,motion,body_angle,angle_difference(old_angle,body_angle)/dt)
	lateral = rail.lane
	if rail.normal_impulse>0.0:
		_after_impact(rail.velocity,body_angle)
		axle_slip.rate = clampf(axle_slip.rate+rail.yaw_kick,-1.2,1.2)

func _lane_rate() -> float:
	return lerpf(2.4,8.35,clampf(speed_value/73.0,0,1))*(0.92+(float(car.spec.turn)-1.0)*0.36)

func _road_yaw(curvature: float, gas: float, slip: float) -> float:
	return curvature*speed_value*(1.0 if chase else 0.32)*(0.68+slip)*lerpf(0.50,1.0,gas)

func _steer_response(slip: float) -> float:
	return (8.0+float(car.spec.grip)*0.45)/(1.0+slip)

func _side_grip(grip_limit: float) -> float:
	return minf(8.8+0.33*float(car.spec.grip),grip_limit)

func guided_steer(steer: float, gas: float, parking: float) -> float:
	# Shape the local control before recording/sending it. Leave an unwind,
	# a drift catch and the driver's choice of line entirely in their hands.
	if steer==0.0 or parking>0.0 or speed_value<15.0 or rail.release_guide!=0.0 or turning:
		return steer
	var curve := facing*track.curvature_at(route_s)
	if curve*steer>=0.0: return steer
	var bank := facing*track.bank_at(route_s)
	var pressure := 0.5*(vehicle_wake.pressure.x+vehicle_wake.pressure.y)
	var grip: float = harbor_track.tyre_grip(car.spec,speed_value,curve,bank,harbor_track.weather.local_film,
		track.vertical_profile(route_s),pressure)
	var road := curve*speed_value*speed_value
	var load := absf(road*cos(bank)-9.81*sin(bank))/grip
	var weight := smoothstep(0.18,0.55,load)*(1.0-smoothstep(0.035,0.10,absf(axle_slip.angle)))
	if weight<=0.0: return steer
	# Invert the lane controller at peak tyre force. The road itself may
	# already require more grip than is available. Preserve that shortage.
	var slip := maxf(0.0,tire_load-0.86)
	var response := _steer_response(slip)
	var budget := _side_grip(grip)
	var force := road+(signf(steer)*grip-9.81*sin(bank))/cos(bank)
	var target := lateral_v+budget*atanh(clampf(force/budget,-0.995,0.995))/response
	var angle := asin(clampf(target/speed_value,-0.7,0.7))-_road_yaw(curve,gas,slip)/response
	var limit := clampf(signf(steer)*tan(angle)*speed_value/_lane_rate(),0.05,1.0)
	return lerpf(steer,clampf(steer,-limit,limit),weight)

func _cornering(dt: float, gas: float, brake: float, steer: float, curvature: float, locked_rear := 0.0, grip_limit := 10.5, bank := 0.0, digital_steer := false, handbrake := 0.0, film := NAN) -> void:
	var grip: float = car.spec.grip
	var assist := 1.0 if chase else 0.32
	var slip := maxf(0.0,tire_load-0.86)
	if digital_steer and handbrake==0.0 and absf(axle_slip.angle)<0.10:
		# A brief key press asks for a small correction. Holding it still
		# reaches full steering, and releasing it unloads the old side quickly.
		var build := lerpf(3.2,1.65,smoothstep(18.0,62.0,speed_value))
		build = lerpf(build,3.8,smoothstep(0.16,0.42,absf(steer_echo)))
		var reversing := steer_echo*steer<0.0
		var rate := 6.5 if absf(steer)<absf(steer_echo) else build
		steer_echo = move_toward(steer_echo,0.0 if reversing else steer,dt*(9.0 if reversing else rate))
	else:
		var turn_in := lerpf(8.0,15.0,handbrake)
		steer_echo = lerpf(steer_echo,steer,1.0-exp(-dt*turn_in))
	if transmission.backing:
		_back_out(dt,curvature,bank)
		return
	var steer_angle := atan2(steer_echo*_lane_rate(),maxf(speed_value,12.0))*smoothstep(0.0,8.0,speed_value)
	var response := _steer_response(slip)
	# Road-following assistance leaves part of the bend for the driver to steer.
	var road_yaw := _road_yaw(curvature,gas,slip)
	var desired_v := sin(steer_angle+road_yaw/response)*speed_value
	if rail.release_guide!=0.0:
		# On release, aim just inside the barrier. A deliberate steer away
		# retains the driver's full request, even during the first unwind tick.
		var wall := facing*signf(rail.release_guide)
		if steer*wall<=0.0:
			var clear_speed := 2.4*absf(rail.release_guide)*smoothstep(0.0,8.0,speed_value)
			desired_v = wall*minf(-clear_speed,desired_v*wall)
	var previous_side_speed := lateral_v
	# Limit the tyre force during a reversal. Yaw follows the resulting
	# path, so the shell and camera cannot rotate ahead of the wheels.
	var side_grip := _side_grip(grip_limit)
	var force := side_grip*tanh((desired_v-lateral_v)*response/side_grip)
	var gravity_left := 9.81*sin(bank)
	force += axle_slip.advance(dt,speed_value,steer,(force-curvature*speed_value*speed_value)*cos(bank)+gravity_left,
		brakes.decel,locked_rear,grip_limit,car.front_station-car.rear_station,car.spec.balance,brakes.lateral,
		film if is_finite(film) else (harbor_track.weather.local_film if track==harbor_track and harbor_track!=null else 0.0),steer_echo)/cos(bank)
	speed_value = maxf(0.0,speed_value-axle_slip.drag*dt)
	lateral_v = clampf(lateral_v+dt*force,-speed_value,speed_value)
	heading_offset = asin(clampf(lateral_v/maxf(speed_value,1.0),-0.7,0.7))
	# Steering into the bend adds tire load. Unwinding opens the exit radius.
	var steer_accel := (lateral_v-previous_side_speed)/dt
	lateral_acceleration = (curvature*speed_value*speed_value-steer_accel)*cos(bank)-gravity_left
	var demand := absf((curvature*speed_value*speed_value-0.28*steer_accel)*cos(bank)-gravity_left)
	var outside := signf(curvature)*(facing*lateral+lateral_v*0.24)
	var edge_load := smoothstep(0.5,5.3,outside)*smoothstep(0.0014,0.0024,absf(curvature))
	var capacity := (13.0+grip)*lerpf(1.32,1.0,gas)*(1.0+0.15*brake)
	var load_target := assist*demand*(1.0+1.65*edge_load)/capacity
	var recovery := lerpf(5.0,1.9,gas) if tire_load>1.0 and load_target<tire_load else 4.0
	tire_load = lerpf(tire_load,load_target,1.0-exp(-dt*recovery))
	slip = maxf(0.0,tire_load-0.86)
	speed_value = maxf(0.0,speed_value-slip*dt*32.0)
	tyre_scrub = clampf(maxf(maxf(slip,0.48*axle_slip.breakaway.x),maxf(axle_slip.scrub,brakes.scrub)),0.0,1.0)
	var spin_ratio := maxf(axle_slip.wheelspin.x,axle_slip.wheelspin.y)/maxf(5.0,speed_value)
	driven_slip = smoothstep(0.07,0.24,spin_ratio)*(1.0-smoothstep(0.05,0.24,absf(axle_slip.angle)))

func _back_out(dt: float, curvature: float, bank: float) -> void:
	# In R the rear leads toward the steered side and the nose swings away.
	# Keep parking-speed control even below the forward lane-change threshold.
	var wheel := steer_echo*lerpf(0.39,0.18,smoothstep(2.0,12.5,speed_value))
	axle_slip.roadwheel = move_toward(axle_slip.roadwheel,wheel,dt*1.6)
	var old_side := lateral_v
	var target := -axle_slip.roadwheel
	if rail.release_guide!=0.0 and rail.release_guide*facing*steer_echo<=0:
		target = signf(rail.release_guide)*facing*maxf(0.12*absf(rail.release_guide),absf(target))
	heading_offset = move_toward(heading_offset,target,dt*minf(0.85,speed_value*0.22))
	lateral_v = -speed_value*sin(heading_offset)
	lateral_acceleration = (curvature*speed_value*speed_value-(lateral_v-old_side)/dt)*cos(bank)-9.81*sin(bank)
	axle_slip.angle = move_toward(axle_slip.angle,0.0,dt*1.6)
	axle_slip.rate = move_toward(axle_slip.rate,0.0,dt*4.0)
	tyre_scrub = brakes.scrub
	driven_slip = 0.0

func _after_impact(velocity_after: Vector2, body_angle: float) -> void:
	# The gearbox cannot flip direction on impact. Keep the yaw impulse,
	# but do not convert an oncoming car's push into renewed reverse thrust.
	var along := maxf(0.0,direction*velocity_after.y)
	lateral_v = facing*velocity_after.x
	# A stopped bumper has no well-defined velocity bearing. Tiny sideways
	# corrections from the contact solver must not steer a parked car.
	if (transmission.backing or facing<0.0) and along<0.35:
		speed_value = along
		lateral_v = 0.0
		return
	speed_value = Vector2(lateral_v,along).length()
	heading_offset = atan2(direction*velocity_after.x,maxf(0.001,along))
	axle_slip.angle = angle_difference(road_angle-axle_slip.angle,body_angle)

func resolve_contact(contact: Dictionary, forward_v: Vector2, body_angle: float) -> void:
	if contact.x!=lateral:
		lateral = rail.limit_lane(track,route_s,contact.x,body_angle)
	if not turning and (contact.motion!=forward_v or not is_zero_approx(contact.yaw_kick)):
		_after_impact(contact.motion,body_angle)
		axle_slip.rate = clampf(axle_slip.rate+contact.yaw_kick,-2.8,2.8)
