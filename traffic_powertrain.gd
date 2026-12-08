extends RefCounted
## Crank speed and load of a road vehicle following the fleet driver's pedals.
## Run even out of earshot so entering a camera or a replay does not start
## an engine at idle halfway down the road.
const RATIOS := [[3.82,2.14,1.42,1.04,0.84,0.69],
		[4.10,2.38,1.50,1.08,0.82,0.67],[6.80,4.0,2.53,1.64,1.20,0.96,0.78,0.64]]
const FINAL := [3.34,3.95,4.12]
const IDLE := [800.0,790.0,680.0]
const POWER_PER_KG := [72.0,54.0,25.0] # wheel watts/kg
const DRAG_PER_KG := [0.00026,0.00037,0.00049] # 0.5 rho CdA / mass
const REFERENCE_RPM := [2016.0,2016.0,852.0] # measured 67.2 and 42.6 Hz firing orders
var kind: int
var gear := 1
var rpm := 0.0
var load := 0.0
var phase := 0.0
var wheel_to_shaft: float
var loop_seconds: float
var shift_left := 0.0
var shift_from := 0.0
var hold := 0.0

func _init(type: int, radius: float, speed: float, period: float, slot: int):
	kind = type
	wheel_to_shaft = FINAL[kind]*60.0/(TAU*radius)
	loop_seconds = period
	load = _demand(speed,0.0)
	while gear<RATIOS[kind].size() and _coupled(speed)>_upshift(load):
		gear += 1
	rpm = maxf(IDLE[kind],_coupled(speed))
	phase = fposmod(slot*0.79,loop_seconds)

func _coupled(speed: float) -> float:
	return speed*wheel_to_shaft*RATIOS[kind][gear-1]

func _demand(speed: float, thrust: float) -> float:
	var tractive := maxf(0.0,thrust+0.15+DRAG_PER_KG[kind]*speed*speed)
	return clampf(tractive*maxf(8.0,speed)/POWER_PER_KG[kind],0.0,1.0)

func _upshift(demand: float) -> float:
	return lerpf(1540,2240,demand) if kind==2 else lerpf(2180,3750,demand)

func advance(dt: float, speed: float, thrust: float) -> void:
	var demand := _demand(speed,thrust)
	var shaft := _coupled(speed)
	hold = maxf(0.0,hold-dt)
	var next := gear
	if hold<=0.0:
		if gear<RATIOS[kind].size() and shaft>_upshift(demand):
			next += 1
		elif gear>1:
			var lower:float = shaft*RATIOS[kind][gear-2]/RATIOS[kind][gear-1]
			var down := lerpf(920,1560,demand) if kind==2 else lerpf(1200,2390,demand)
			if shaft<down and lower<0.92*_upshift(demand): next -= 1
	var shift_time := 0.36 if kind==2 else 0.24
	if next!=gear:
		gear = next
		shift_from = rpm
		shift_left = shift_time
		hold = shift_time+0.62
		shaft = _coupled(speed)
	var target := maxf(IDLE[kind]+190.0*demand*(1.0-smoothstep(1.0,6.0,speed)),shaft)
	if shift_left>0.0:
		shift_left = maxf(0.0,shift_left-dt)
		var travel := 1.0-shift_left/shift_time
		target = lerpf(shift_from,target,smoothstep(0.08,0.91,travel))
		demand *= 1.0-0.95*sin(PI*travel)
	var old_rpm := rpm
	rpm = lerpf(rpm,target,1.0-exp(-dt*28.0))
	load = lerpf(load,demand,1.0-exp(-dt*(13.0 if demand>load else 22.0)))
	phase = fposmod(phase+dt*0.5*(rpm+old_rpm)/REFERENCE_RPM[kind],loop_seconds)
