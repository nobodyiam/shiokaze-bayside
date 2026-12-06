extends RefCounted
# Automatic six-speed. Shift points are fractions of this car's top speed.
const REDLINES := [0.18, 0.32, 0.48, 0.65, 0.82, 1.0]
var gear := 1
var rpm := 0.18
var shift_left := 0.0

func reset(speed: float, top: float) -> void:
	gear = 1
	while gear < REDLINES.size() and speed > top * REDLINES[gear-1]:
		gear += 1
	shift_left = 0
	rpm = clampf(speed/(top*REDLINES[gear-1]),0.18,1.0)

func torque(dt: float, speed: float, top: float) -> float:
	var fraction := speed/top
	shift_left = maxf(0.0,shift_left-dt)
	if shift_left == 0:
		if gear < REDLINES.size() and fraction >= REDLINES[gear-1]:
			gear += 1
			shift_left = 0.12
		elif gear > 1 and fraction < REDLINES[gear-2]*0.84:
			gear -= 1
			shift_left = 0.09
	rpm = clampf(fraction/REDLINES[gear-1],0.18,1.0)
	return 0.25 if shift_left > 0 else lerpf(0.88,1.05,rpm)
