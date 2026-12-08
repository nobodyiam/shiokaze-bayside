extends RefCounted
## Analogue senders for the R32 centre stack. Runs on the vehicle clock so
## a replayed input, a dropped render frame and a headless lap agree.
var compressor := 0.0
var manifold_bar := -0.64
var oil_c := 82.0
var bus_volts := 13.8

func state() -> Vector4:
	return Vector4(compressor,manifold_bar,oil_c,bus_volts)

func restore(recorded: Vector4) -> void:
	compressor = recorded.x
	manifold_bar = recorded.y
	oil_c = recorded.z
	bus_volts = recorded.w

func advance(dt: float, rpm: float, plate: float, speed: float, high_beam: float) -> void:
	# The compressor is upstream of the throttle. A closed butterfly
	# produces vacuum in the manifold even while the turbine spins down.
	var demand := plate*smoothstep(0.20,0.82,rpm)
	compressor = lerpf(compressor,demand,1.0-exp(-dt*(2.9 if demand>compressor else 4.1)))
	var manifold := 0.8*compressor*plate-(1.0-plate)*(0.55+0.17*rpm)
	manifold_bar = lerpf(manifold_bar,manifold,1.0-exp(-dt*12.0))
	# Oil has thermal inertia. Start with a warmed engine. Air through the
	# cooler removes more heat at road speed for the same shaft load.
	var heating := 0.075+0.38*rpm*plate+0.065*rpm*rpm
	var cooling := (oil_c-75.0)*(0.0040+0.0030*smoothstep(3.0,53.0,speed))
	oil_c += dt*(heating-cooling)
	var regulated := 13.2+0.95*smoothstep(0.0,0.27,rpm)-0.25*high_beam
	bus_volts = lerpf(bus_volts,regulated,1.0-exp(-dt*3.5))

func needles() -> Vector3:
	return Vector3(inverse_lerp(-0.8,0.8,manifold_bar),inverse_lerp(50.0,150.0,oil_c),
			inverse_lerp(8.0,16.0,bus_volts)).clamp(Vector3.ZERO,Vector3.ONE)
