extends RefCounted
## Planar single-track response about the assisted racing line. Right yaw
## is positive. Forces below are divided by mass, torques by yaw inertia.
var angle := 0.0 # body yaw relative to its direction of travel
var rate := 0.0
var drift := 0.0 # signed breakaway initiated by the driver's handbrake and steering
var cable_slip := 0.0 # remaining rear slip if the lever was pulled before turning
var rear_lock := 0.0
var scrub := 0.0
var breakaway := Vector2.ZERO # front/rear contact slip felt at the column and seat
var drag := 0.0
var water_drag := Vector4.ZERO # rearward force per unit car mass at each wheel
var water_support := Vector4.ZERO # normal force carried by water instead of asphalt, N
var road_contact := Vector2.ONE # front/rear share of normal load still on rubber
var air_moment := 0.0 # differential body drag, yaw moment per unit mass
var brake_moment := 0.0 # unequal left/right service brake force, moment per unit mass
var water_moment := 0.0 # yaw moment per unit mass, positive toward the right
var wheelspin := Vector2.ZERO # front/rear peripheral speed in excess of the road, m/s
var side_fraction := Vector2.ONE
var side_force := Vector2.ZERO # delivered rightward force per unit car mass on each axle
var column_load := 0.0 # signed restoring moment, scaled to the front axle's static load
var shoulder_slip := 0.0 # fraction of the front contact sliding sideways under load
var sliding_fraction := Vector2.ZERO # sliding share of the front and rear footprints
var roadwheel := 0.0 # actual mean front wheel angle, right positive
var front_command := 0.0 # assisted cornering demand at the front contact, m/s²
var rear_command := 0.0 # demand established at the rear contact, m/s²
var primed := false
var forward := 0.0
var slide_steer := 0.0 # additional front road-wheel angle during a slide; right positive
const STEERING_RATIO := 17.8
const RACK_RATE := deg_to_rad(820.0)/STEERING_RATIO

func reset() -> void:
	angle = 0.0
	rate = 0.0
	clear_drift()
	rear_lock = 0.0
	scrub = 0.0
	breakaway = Vector2.ZERO
	drag = 0.0
	water_drag = Vector4.ZERO
	water_support = Vector4.ZERO
	road_contact = Vector2.ONE
	air_moment = 0.0
	brake_moment = 0.0
	water_moment = 0.0
	wheelspin = Vector2.ZERO
	side_fraction = Vector2.ONE
	side_force = Vector2.ZERO
	column_load = 0.0
	shoulder_slip = 0.0
	sliding_fraction = Vector2.ZERO
	roadwheel = 0.0
	front_command = 0.0
	rear_command = 0.0
	primed = false
	forward = 0.0
	slide_steer = 0.0

func displace_water(depth_mm: Vector4, half_width: Vector4, normal_force: Vector4, mass: float,
		speed: float, across: Vector4, radius: float) -> void:
	# Drag from the flooded frontal area, 0.5*rho*v²*area*Cd. Half-width
	# and millimetres cancel the factor of two and the density conversion.
	# The tread drains the shallow film. Limit force as a wheel unloads.
	var depth := (depth_mm-Vector4.ONE*0.7).max(Vector4.ZERO)
	var pressure := 0.64*speed*speed*depth*half_width
	water_drag = pressure*(normal_force/(normal_force+pressure+Vector4.ONE))/mass
	water_moment = water_drag.dot(across)
	# Water deeper than the tread can evacuate builds a wedge at the
	# leading edge. Its projected length follows the curved tyre surface.
	# This partial-planing approximation shares vertical load between
	# rubber and water; it adds no upward impulse to the sprung body.
	var flooded := (depth_mm-Vector4.ONE*1.8).max(Vector4.ZERO)*0.001
	if flooded==Vector4.ZERO:
		water_support = Vector4.ZERO
		road_contact = Vector2.ONE
		return
	for i in 4:
		var h := flooded[i]
		var wedge := sqrt(maxf(0.0,h*(2.0*radius-h)))
		# Dynamic pressure times wetted width and length, with a 0.21
		# lift coefficient and a diminishing escape path through the tread.
		var lift := 210.0*speed*speed*half_width[i]*wedge*h/(h+0.0035)
		water_support[i] = normal_force[i]*lift/maxf(0.001,normal_force[i]+lift)
	var supported := Vector2(normal_force.x+normal_force.y,normal_force.z+normal_force.w)
	var lifted := Vector2(water_support.x+water_support.y,water_support.z+water_support.w)
	road_contact = Vector2.ONE-lifted/supported.max(Vector2.ONE*0.001)

func transmit(dt: float, request: float, speed: float, side: float, grip: float,
		wheelbase: float, balance: Vector2, rear_drive: float, absorbed_rear: float) -> float:
	# All forces are per unit vehicle mass. Drive transfers normal load rearward.
	var front := clampf(balance.y-balance.x*forward/(9.81*wheelbase),0.18,0.82)
	var load := grip*Vector2(front,1.0-front)*road_contact
	var torque := Vector2(request*(1.0-rear_drive),maxf(0.0,request*rear_drive-absorbed_rear))
	# A tyre sliding sideways still generates a restoring force. Its slip
	# angle continues to request lateral grip when acceleration has fallen.
	var inv_speed := 1.0/maxf(5.0,speed)
	var front_slip := angle-wheelbase*(1.0-balance.y)*rate*inv_speed
	var rear_slip := angle+wheelbase*balance.y*rate*inv_speed
	var line := clampf(-side,-grip,grip)
	var corner := Vector2(balance.y*absf(line+62.0*front_slip),(1.0-balance.y)*absf(line+92.0*rear_slip))
	# A tyre sliding at an angle spends part of its friction across the
	# tread. A front-drive car can still turn with the throttle held down.
	if drift!=0.0:
		corner = corner.max(torque*1.55*smoothstep(0.0,0.42,absf(drift)))
	var saturated := Vector2.ZERO
	forward = 0.0
	for axle in 2:
		var sliding := smoothstep(0.08,0.36,wheelspin[axle]*inv_speed)
		var capacity := load[axle]*(1.0-0.18*sliding)
		var demand := Vector2(torque[axle],corner[axle]).length()
		var delivered := torque[axle]*capacity/maxf(capacity,demand)
		var use := clampf(delivered/capacity,0.0,1.0)
		side_fraction[axle] = (capacity/load[axle])*sqrt(maxf(0.0,1.0-use*use))
		forward += delivered
		var excess := maxf(0.0,torque[axle]-delivered)/load[axle]
		saturated[axle] = excess*lerpf(0.18,1.0,smoothstep(0.85,1.85,torque[axle]/load[axle]))
	# Rubber winds up over a finite distance. Near straight ahead the tyre
	# works near its peak. Combined slip permits a larger speed difference.
	var relaxation := lerpf(8.0,19.0,smoothstep(0.0,30.0,speed))
	var peak := maxf(speed,5.0)*(0.075+0.36*smoothstep(0.20,0.86,absf(side)/grip))
	var target := peak*saturated.clamp(Vector2.ZERO,Vector2.ONE)
	wheelspin = wheelspin.lerp(target,1.0-exp(-dt*relaxation))
	if wheelspin.length_squared()<0.000001: wheelspin = Vector2.ZERO
	return forward

func clear_drift() -> void:
	drift = 0.0
	cable_slip = 0.0

func _handbrake_turn(dt: float, speed: float, steering: float, lever: float, locked: float) -> void:
	# A quick pull breaks traction. Holding the steering carries the slide,
	# releasing it lets the rear settle and opposite lock loads it sooner.
	if drift==0.0 and lever==0.0 and cable_slip==0.0: return
	var rolling := smoothstep(7.0,19.0,speed)
	var turn := smoothstep(0.12,0.65,absf(steering))
	# The rear wheels need time to spin up after a straight pull. A turn
	# can use that slip once, only while the rear is still skidding.
	if drift==0.0 and turn==0.0:
		cable_slip = minf(locked,maxf(lever*rolling,cable_slip-dt*4.5))
		return
	if cable_slip>0.0:
		drift = signf(steering)*turn*rolling*minf(locked,cable_slip)*0.82
		cable_slip = 0.0
	var pull := lever*rolling*turn
	if pull>0.0 and steering*drift>=0.0:
		drift = lerpf(drift,signf(steering)*pull,1.0-exp(-dt*24.0))
	else:
		var unwind := steering*signf(drift)
		var recovery := 1.02-0.47*maxf(0.0,unwind)+1.55*maxf(0.0,-unwind)
		# As the tread hooks up again, clear the last small angle quickly.
		recovery += 0.65*(1.0-absf(steering))*(1.0-smoothstep(0.25,0.62,absf(drift)))
		drift = move_toward(drift,0.0,dt*recovery)

func advance(dt: float, speed: float, steering: float, demand: float, braking: float,
		locked_rear: float, grip: float, wheelbase: float, balance: Vector2, brake_side: Vector2, film := 0.0, rack_input := 0.0, handbrake := 0.0) -> float:
	_handbrake_turn(dt,speed,steering,handbrake,locked_rear)
	var sliding_rear := smoothstep(0.0,0.32,absf(drift))
	rear_lock = locked_rear
	var rolling := smoothstep(2.0,12.0,speed)
	# At turn-in, braking transfers normal force forward. Drive torque can
	# use up the remaining rear contact patch on the exit of a slower bend.
	var brake_release := rear_lock*rolling
	var rear_spin := wheelspin.y/maxf(5.0,speed)
	var release := maxf(brake_release,0.80*smoothstep(0.04,0.28,rear_spin)*rolling)
	var free_side := side_fraction*brake_side*road_contact
	# Feeding in more lock towards an already sliding rear axle saturates the
	# front contact patch. Countersteer has to cross the rack to catch it.
	var inv_speed := 1.0/maxf(5.0,speed)
	var front_slip := angle-wheelbase*(1.0-balance.y)*rate*inv_speed
	var rear_slip := angle+wheelbase*balance.y*rate*inv_speed
	# A released rear contact starts rotating about the front before the
	# centre of mass reaches a large sideslip. The column can already unwind.
	var sliding := maxf(smoothstep(0.035,0.19,absf(angle)),release*smoothstep(0.008,0.095,absf(rear_slip)))
	var lock_range := minf(0.58,absf(angle)+0.21) if steering*angle<0.0 else 0.07
	var caster := lerpf(0.45,0.80,release)
	# When the driver unwinds, caster helps the rolling fronts point along
	# the exit. Explicit opposite lock still has the full rack available.
	var unwind := (1.0-absf(steering))*0.32*smoothstep(0.095,0.24,absf(angle))
	var counter_lock := (steering*lock_range-(caster*absf(steering)+unwind)*front_slip)*sliding
	var front := balance.y
	var transfer := balance.x/wheelbase*((braking-forward)/9.81)
	var front_limit := grip*clampf(front+transfer,0.20,0.86)*free_side.x
	var rear_limit := grip*clampf(1.0-front-transfer,0.14,0.80)*free_side.y
	var corner := clampf(demand,-grip,grip)
	var a := wheelbase*(1.0-front)
	var b := wheelbase*front
	var share := Vector2(front,1.0-front)
	var limit := Vector2(front_limit,rear_limit)
	var stiffness := share*Vector2(62.0,92.0)
	var sideslip := stiffness*Vector2(front_slip+slide_steer,rear_slip)
	var relaxed_limit := limit.max(Vector2.ONE*(0.05*grip))
	var reference := share*demand+sideslip
	var deflection := Vector2(_brush_angle(reference.x,limit.x,relaxed_limit.x,stiffness.x),
		_brush_angle(reference.y,limit.y,relaxed_limit.y,stiffness.y))
	var kinematic := atan(wheelbase*corner*inv_speed*inv_speed)
	var elastic := clampf(deflection.x-deflection.y,-0.16,0.16)*lerpf(0.30,1.0,absf(rack_input))
	var steer_target := lerpf(0.087*rack_input,kinematic+elastic-0.021*column_load,smoothstep(3.0,13.0,speed))
	var push := rack_input*0.055*breakaway.x*(1.0-sliding)
	var running_lock := clampf(steer_target,-0.24,0.24)*(1.0-sliding)+push
	_steer_contacts(dt,demand,running_lock+counter_lock,speed,wheelbase,rack_input,maxf(sliding,release))
	# A drifting front tyre sees the same countersteer as the visible
	# road wheel. There is only one mechanical rate limit in the catch.
	slide_steer = lerpf(counter_lock,roadwheel-running_lock,sliding)
	sideslip.x = stiffness.x*(front_slip+slide_steer)
	var contact := Vector2(front_command,rear_command)
	sideslip *= 1.0-0.46*sliding_rear
	var requested := share*contact+sideslip
	var neutral := share*contact.clamp(-Vector2.ONE*grip,Vector2.ONE*grip)
	# The same slip angle builds less side force on the shortened patch,
	# including before the driver reaches the reduced peak force.
	var delivered := ((neutral+sideslip)*road_contact).clamp(-limit,limit)
	var use := requested.abs()/relaxed_limit
	var front_slide := _sliding_length(use.x)
	# Extra lock winds up a loaded front shoulder. A locked or spinning
	# tyre already gets its sliding-friction reduction in its own circuit.
	var into_turn := maxf(0.0,rack_input*signf(requested.x))
	var added_lock := into_turn*smoothstep(0.75,0.98,free_side.x)*(1.0-sliding)
	var kinetic_loss := lerpf(0.10,0.21,clampf(film,0.0,1.0))
	var front_force := delivered.x*(1.0-kinetic_loss*added_lock*smoothstep(1.0,1.7,use.x))
	var rear_force := delivered.y
	var wheel_slip := signf(requested.x)*atan(front_limit*(3.0*front_slide+maxf(0.0,use.x-1.0))/stiffness.x)
	sliding_fraction = Vector2(front_slide,_sliding_length(use.y))
	# The pneumatic moment falls before peak force. Mechanical caster trail
	# continues to centre the column even when the footprint is sliding.
	var pneumatic := 3.0*front_slide*pow(1.0-front_slide,3)
	var moment := 0.30*front_force+signf(requested.x)*front_limit*pneumatic
	var relaxation := 1.0-exp(-maxf(speed,3.0)*dt/1.1)
	column_load = lerpf(column_load,rolling*moment/(9.81*front),relaxation)
	var loaded := smoothstep(0.32,0.68,absf(front_force)/(9.81*front))
	shoulder_slip = lerpf(shoulder_slip,rolling*loaded*smoothstep(0.26,0.82,front_slide),relaxation)
	# Work dissipated by sliding tread has a component along the direction
	# of travel. Only the sliding part of the footprint contributes.
	var scrub_drag := absf(front_force*sin(wheel_slip))*front_slide*0.42*added_lock
	side_force = Vector2(front_force,rear_force)
	# The road frame turns even when the car cannot. Only the force the
	# tyres actually deliver can bend the velocity vector. Preserve the
	# unmet part of the unbounded request as outward acceleration.
	var shortage := corner-demand
	var path_force := front_force+rear_force-corner
	var excess := (requested-side_force).abs()/(grip*share)
	var spin := wheelspin*inv_speed
	var nose := maxf(smoothstep(0.055,0.68,excess.x),smoothstep(0.07,0.30,spin.x))
	# A balanced four-wheel push scrubs the fronts without kicking the
	# tail sideways. Tail motion, lock or rear wheelspin loads the seat.
	var tail := maxf(smoothstep(0.04,0.26,absf(rear_slip))*smoothstep(0.015,0.45,excess.y),
		maxf(rear_lock,smoothstep(0.07,0.30,spin.y)))
	var target_slip := Vector2(nose,tail)*rolling
	for axle in 2:
		var response := 24.0 if target_slip[axle]>breakaway[axle] else 11.0
		breakaway[axle] = lerpf(breakaway[axle],target_slip[axle],1.0-exp(-dt*response))
	var driven_corner := absf(demand)>0.10 and minf(free_side.x,free_side.y)<0.92
	var axle_transient := absf(front_command-rear_command)>0.06
	if drift==0.0 and not axle_transient and not driven_corner and release<0.0001 and absf(water_moment+air_moment+brake_moment)<0.0001 and absf(angle)+absf(rate)+absf(slide_steer)<0.0005:
		angle = 0.0
		rate = 0.0
		scrub = 0.0
		drag = scrub_drag
		return (path_force+shortage)*rolling
	var inertia := 0.24*wheelbase*wheelbase
	var stability := 1.0-release
	# Speed-sensitive yaw assistance damps the second swing after a motorway lane change.
	var speed_assist := smoothstep(40.0,76.0,speed)*(1.0-rear_lock)
	var yaw_damping := 1.4+3.1*stability+3.8*speed_assist
	var aligning := 10.0*stability+12.0*speed_assist
	var centred := smoothstep(25.0,39.0,speed)*(1.0-smoothstep(0.0,0.28,absf(rack_input)))*smoothstep(0.02,0.14,maxf(spin.x,spin.y))
	yaw_damping += 6.0*centred
	aligning += 45.0*centred
	# Stronger initial rotation with progressive resistance to a spin. The
	# tyre forces still turn the path; nothing sets a heading or a lane.
	var yaw := (a*front_force-b*rear_force)/inertia
	if sliding_rear>0.0:
		yaw = lerpf(yaw,0.30*yaw+16.8*drift,sliding_rear)
		yaw_damping = lerpf(yaw_damping,9.4,sliding_rear)
		aligning = lerpf(aligning,42.0,sliding_rear)
	rate += dt*(yaw+(water_moment+air_moment+brake_moment)/inertia-yaw_damping*rate-aligning*angle)
	rate = clampf(rate,-1.2,1.2)
	# The yaw reference advances with the turn the rack has actually
	# reached. Only the extra force from slip rotates the path relative to it.
	var slip_force := side_force.x+side_force.y-neutral.x-neutral.y
	angle = clampf(angle+dt*(rate-slip_force*inv_speed),-0.64,0.64)
	if speed<5.0:
		angle = move_toward(angle,0.0,dt*1.6)
		rate = move_toward(rate,0.0,dt*4.0)
	var spin_scrub := smoothstep(0.11,0.38,maxf(wheelspin.x,wheelspin.y)/maxf(5.0,speed))
	scrub = rolling*clampf(maxf(rear_lock*0.82+absf(rear_slip)*1.8,spin_scrub),0.0,1.0)
	drag = absf(sin(angle)*rear_force)*0.65+scrub_drag
	# Both axles scrub across the road in a handbrake slide. A deeper
	# angle at higher speed costs more momentum, even with the gas held.
	drag += 0.48*sliding_rear*speed*absf(sin(angle))
	return (path_force+shortage)*rolling


# Invert the parabolic tyre brush F/Fmax = 1 - (1-q)^3. Past the
# adhesion limit the footprint keeps deflecting as lock is added.
static func _sliding_length(use: float) -> float:
	return 1.0-pow(1.0-minf(1.0,use),1.0/3.0)

static func _brush_angle(request: float, limit: float, relaxed_limit: float, stiffness: float) -> float:
	var use := absf(request)/relaxed_limit
	return signf(request)*atan(limit*(3.0*_sliding_length(use)+maxf(0.0,use-1.0))/stiffness)

func _steer_contacts(dt: float, demand: float, target: float, speed: float, wheelbase: float, input: float, sliding: float) -> void:
	var previous := roadwheel
	var travel := target-previous
	var taken := clampf(travel*(1.0-exp(-32.0*dt)),-RACK_RATE*dt,RACK_RATE*dt)
	roadwheel += taken
	if not primed:
		# Entering an existing bend starts on its assisted line.
		front_command = demand if is_zero_approx(input) else 0.0
		rear_command = front_command
		primed = true
	var fraction := clampf(taken/travel,0.0,1.0) if absf(travel)>0.0001 else 1.0
	var command := lerpf(front_command,demand,fraction)
	if front_command*previous>0.0 and demand*target>0.0 and previous*target<0.0:
		# Unload the old side of the footprint as the rack unwinds. The
		# opposite shoulder can start to load after the rack crosses centre.
		command = front_command*(roadwheel/previous) if roadwheel*previous>0.0 else demand*(roadwheel/target)
	# A broken-away rear is already solved from the body slip and the
	# rate-limited countersteer above. It cannot follow a rolling footprint.
	front_command = lerpf(command,demand,sliding)
	var follow := 1.0-exp(-maxf(speed,8.0)*dt/wheelbase)
	rear_command = lerpf(rear_command,front_command,lerpf(follow,1.0,sliding))
