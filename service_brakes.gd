extends RefCounted
## Pressure is shared within each axle, but wheel inertia, road reaction
## and (where fitted) the ABS outlet valve are local to each contact.
## Force is in m/s² per unit car mass. Inertia is equivalent rolling mass.
const INERTIA := Vector4(0.013,0.013,0.0115,0.0115)
const PEAK_SLIP := 0.12
const PARKING_TORQUE := 21.0 # rear cable torque / (rolling radius * vehicle mass), per wheel
var deficit := Vector4.ZERO # road speed minus circumferential wheel speed
var wheel_slip := Vector4.ZERO
var slip := Vector2.ZERO # mean slip on each axle
var lateral := Vector2.ONE # remaining fraction of cornering force per axle
var line := Vector4.ZERO
var venting: Array[bool] = [false,false,false,false]
var decel := 0.0
var moment := 0.0 # yaw moment from signed left/right braking imbalance per unit mass
var scrub := 0.0
var pulse := 0.0
var onset := Vector2.ZERO # loaded tread approaching peak brake slip, front/rear
var rear_lock := 0.0 # load-weighted rear sliding fraction beyond peak brake slip
var absorbed_drive := 0.0 # rear drive force spent against the brakes or spinning the hubs up

func reset() -> void:
	deficit = Vector4.ZERO
	wheel_slip = Vector4.ZERO
	slip = Vector2.ZERO
	lateral = Vector2.ONE
	line = Vector4.ZERO
	venting.fill(false)
	decel = 0.0
	moment = 0.0
	scrub = 0.0
	pulse = 0.0
	onset = Vector2.ZERO
	rear_lock = 0.0
	absorbed_drive = 0.0

func advance(dt: float, pedal: float, speed: float, side_force: Vector2, grip: float, film: float,
		support: Vector4, across: Vector4, bias: float, antilock: bool, parking: float, water_support := Vector4.ZERO, rear_drive_force := 0.0) -> void:
	if dt<=0.0: return
	absorbed_drive = 0.0
	var cable := PARKING_TORQUE*parking
	if speed<=0.001 or (pedal==0.0 and cable==0.0 and deficit.is_zero_approx()):
		if decel!=0.0 or line!=Vector4.ZERO or pulse!=0.0 or wheel_slip!=Vector4.ZERO: reset()
		if speed<=0.001: absorbed_drive = minf(rear_drive_force,2.0*cable)
		return
	# Grip already includes the road profile, downforce and wetness. Split
	# that total in proportion to the loads from the four suspension uprights.
	# Keep the original total in the denominator. The water-supported
	# part of one wheel cannot turn into extra braking grip on its mate.
	var normal := (support-water_support).max(Vector4.ZERO)*(grip/maxf(0.001,support.dot(Vector4.ONE)))
	var axle := Vector2(normal.x+normal.y,normal.z+normal.w)
	var side := (side_force.abs()/axle.max(Vector2.ONE*0.001)).min(Vector2.ONE*0.96)
	var corner := Vector2(sqrt(1.0-side.x*side.x),sqrt(1.0-side.y*side.y))
	var capacity := normal*Vector4(corner.x,corner.x,corner.y,corner.y)
	var rear := 1.0-bias
	var pressure := 5.625*Vector4(bias,bias,rear,rear)
	var steps := clampi(ceili(dt*240.0-0.00001),1,16)
	var applied := Vector4.ZERO
	var valve_motion := 0.0
	for step in steps:
		applied += _integrate(dt/steps,pedal,speed,capacity,pressure,lerpf(0.86,0.71,film),antilock,cable,0.5*rear_drive_force)
		valve_motion += pulse
	applied /= steps
	absorbed_drive /= steps
	decel = applied.dot(Vector4.ONE)
	moment = applied.dot(across)
	pulse = valve_motion/steps
	slip = 0.5*Vector2(wheel_slip.x+wheel_slip.y,wheel_slip.z+wheel_slip.w)
	var remaining := Vector4.ZERO
	var warning := Vector4.ZERO
	for wheel in 4:
		var use := clampf(applied[wheel]/maxf(0.001,normal[wheel]),0.0,1.0)
		remaining[wheel] = normal[wheel]*sqrt(maxf(0.025,1.0-use*use))*(1.0-0.94*smoothstep(0.18,0.94,wheel_slip[wheel]))
		warning[wheel] = normal[wheel]*smoothstep(0.085,0.19,wheel_slip[wheel])
	var scale := axle.max(Vector2.ONE*0.001)
	rear_lock = (normal.z*smoothstep(PEAK_SLIP,0.96,wheel_slip.z)+normal.w*smoothstep(PEAK_SLIP,0.96,wheel_slip.w))/scale.y
	lateral = Vector2(remaining.x+remaining.y,remaining.z+remaining.w)/scale
	onset = Vector2(warning.x+warning.y,warning.z+warning.w)/scale
	scrub = smoothstep(0.135,0.68,maxf(slip.x,slip.y))*smoothstep(2.0,12.0,speed)

func _integrate(dt: float, pedal: float, speed: float, capacity: Vector4, pressure: Vector4,
		kinetic: float, antilock: bool, cable: float, drive_per_rear: float) -> Vector4:
	var rolling_speed := maxf(speed,1.25)
	var force := Vector4.ZERO
	pulse = 0.0
	for i in 4:
		if antilock and speed>3.0 and pedal>0.0:
			if wheel_slip[i]>0.155: venting[i] = true
			elif wheel_slip[i]<0.095: venting[i] = false
			var target := 0.0 if venting[i] else pedal
			line[i] = minf(pedal,move_toward(line[i],target,dt*(14.0 if venting[i] else 6.8)))
			if venting[i]: pulse = maxf(pulse,clampf((pedal-line[i])*2.4,0.0,1.0))
		else:
			venting[i] = false
			line[i] = pedal
		var applied := pressure[i]*line[i]
		if i>=2:
			# The cable acts downstream of the ABS valve. On release the road
			# and the driveline both accelerate this wheel back towards rolling.
			applied += cable
			var winding := minf(drive_per_rear,applied+INERTIA[i]*deficit[i]/dt)
			absorbed_drive += winding
			applied -= winding
		var net := applied-INERTIA[i]*decel
		var slope := capacity[i]/(PEAK_SLIP*rolling_speed)
		var relaxed := (deficit[i]+dt*net/INERTIA[i])/(1.0+dt*slope/INERTIA[i])
		if deficit[i]<=rolling_speed*PEAK_SLIP and relaxed<=rolling_speed*PEAK_SLIP:
			deficit[i] = clampf(relaxed,0.0,speed)
			force[i] = slope*deficit[i]
		else:
			force[i] = capacity[i]*lerpf(1.0,kinetic,smoothstep(PEAK_SLIP,0.85,wheel_slip[i]))
			deficit[i] = clampf(deficit[i]+dt*(net-force[i])/INERTIA[i],0.0,speed)
		wheel_slip[i] = clampf(deficit[i]/rolling_speed,0.0,1.0)
	decel = force.dot(Vector4.ONE)
	return force
