extends RefCounted
# Redline road speeds relative to terminal speed. Sixth is an overdrive:
# aerodynamic terminal speed comes before the engine runs out of revs.
const REDLINES := [0.18, 0.32, 0.48, 0.65, 0.82, 1.105]
const REVERSE_LIMIT := 12.5 # m/s
const REVERSE_DELAY := 0.32
var reverse_hold := 0.0
var backing: bool:
	get: return gear<0
var gear := 1
var rpm := 0.0
var shift_left := 0.0
var rev_match := 0.0
var released_rpm := 0.0
var downshifting := false
var coupling := 1.0
var takeup := 0.0

func reset(speed: float, top: float) -> void:
	reverse_hold = 0.0
	gear = 1
	while gear < REDLINES.size() and speed > top * REDLINES[gear-1]:
		gear += 1
	shift_left = 0
	rpm = clampf(speed/(top*REDLINES[gear-1]),0.0,1.0)
	rev_match = 0.0
	downshifting = false
	coupling = 1.0
	takeup = 0.0

# Map player controls to mechanical throttle and service brake. Automated
# stops (room menu, lost input, finishers) never request a gear change.
func pedals(dt: float, speed: float, gas: float, brake: float, parking: float) -> Vector2:
	if speed>0.01 or parking>0.0 or gas>0.04 or brake<0.15 or backing:
		reverse_hold = 0.0
	else:
		reverse_hold += dt
	if reverse_hold>=REVERSE_DELAY:
		reset(0.0,REVERSE_LIMIT)
		gear = -1
	elif backing and speed<=0.01 and gas>0.04 and brake<=0.04:
		reset(0.0,REVERSE_LIMIT)
	if backing:
		return Vector2(brake if parking==0.0 else 0.0,gas)
	return Vector2(gas,brake)

func torque(dt: float, speed: float, top: float, throttle := 0.0, extra_wheel_speed := 0.0) -> float:
	if backing:
		var revs := clampf((speed+extra_wheel_speed)/REVERSE_LIMIT,0.0,1.0)
		rpm = lerpf(rpm,maxf(0.22*throttle,revs),1.0-exp(-dt*12.0))
		return 0.56*lerpf(0.88,1.0,rpm)
	var fraction := speed/top
	shift_left = maxf(0.0,shift_left-dt)
	if shift_left == 0:
		if gear < REDLINES.size() and fraction >= REDLINES[gear-1]:
			released_rpm = clampf(fraction/REDLINES[gear-1],0.18,1.0)
			downshifting = false
			gear += 1
			shift_left = 0.12
		elif gear > 1 and fraction < REDLINES[gear-2]*0.84:
			released_rpm = clampf(fraction/REDLINES[gear-1],0.18,1.0)
			downshifting = true
			gear -= 1
			shift_left = 0.09
	var shaft := clampf((speed+extra_wheel_speed)/(top*REDLINES[gear-1]),0.0,1.0)
	if gear==1 and speed<6.0:
		# The launch clutch can slip near walking speed. Releasing both
		# pedals at a stop lets the engine settle to its real idle.
		var free_rev := 0.24*throttle*(1.0-smoothstep(1.0,6.0,speed))
		rpm = lerpf(rpm,maxf(free_rev,shaft),1.0-exp(-dt*12.0))
	else:
		rpm = shaft
	rev_match = 0.0
	coupling = 1.0
	takeup = 0.0
	if shift_left>0.0:
		var phase := 1.0-shift_left/(0.09 if downshifting else 0.12)
		# Unload the old gear, hold the clutch open, then feed the
		# new ratio back into the driven tyres.
		var bite := clampf((phase-0.38)/0.62,0.0,1.0)
		coupling = 1.0-smoothstep(0.0,0.22,phase)+smoothstep(0.0,1.0,bite)
		takeup = throttle*4.0*bite*(1.0-bite)
		if downshifting:
			# The driver opens the throttle to match the faster input shaft before clutch take-up.
			rev_match = sin(PI*phase)*clampf((rpm-released_rpm)*4.3,0.0,0.78)
		rpm = lerpf(released_rpm,rpm,smoothstep(0.02,0.94,phase))
	return coupling*lerpf(0.88,1.05,rpm)
