extends RefCounted
## Late field in the port bore, following the first sidewall reflections.
## At 22050 Hz the four paths represent 11.3 to 25.0 metres between bounces.
const RATE := 22050.0
const SPEED_OF_SOUND := 343.0
const AREA_LAYER := 1 << 8
const SPATIAL_BUS := &"Port tunnel"
const LOSSES := Vector4(0.79,0.72,0.66,0.60)
var lines := PackedVector4Array()
var mouth := PackedVector2Array()
var index := 0
var damped := Vector4.ZERO
# Source excitation, listener gain, travel time outside, stereo width.
var target := Vector4.ZERO
var current := Vector4.ZERO
var step := Vector4.ZERO
var active := false

func _init() -> void:
	lines.resize(2048)
	mouth.resize(8192)

func clear() -> void:
	lines.fill(Vector4.ZERO)
	mouth.fill(Vector2.ZERO)
	index = 0
	damped = Vector4.ZERO
	target = Vector4.ZERO
	current = Vector4.ZERO
	active = false

func locate(source_s: float, ear_s: float, entry: float, exit_s: float) -> void:
	var depth := minf(source_s-entry,exit_s-source_s)
	var ear_depth := minf(ear_s-entry,exit_s-ear_s)
	var outside := maxf(-ear_depth,0.0)
	var send := smoothstep(-1.5,12.0,depth)
	# Beyond the mouth its angular width shrinks, and stored energy arrives
	# later than the new, direct exhaust beside the listener.
	var opening := 7.08/sqrt(7.08*7.08+outside*outside)
	var gain := opening*(1.0-smoothstep(52.0,72.0,outside))
	target = Vector4(send,gain,minf(72.0,outside)*RATE/SPEED_OF_SOUND,opening)

func begin_block(frames: int) -> bool:
	if target.y<=0.0 and current.y<=0.0:
		if active:
			clear()
		return false
	if frames<=0:
		return false
	if not active:
		current = target
	active = true
	step = (target-current)/frames
	return true

func sample(source: float) -> Vector2:
	current += step
	var taps := Vector4(lines[(index-727)&2047].x,lines[(index-1013)&2047].y,
		lines[(index-1291)&2047].z,lines[(index-1607)&2047].w)
	# A lossless four-way junction redistributes each return. Absorption in
	# the lining shortens the upper-frequency decay on every round trip.
	damped += (taps-damped)*0.34
	var returned := taps.lerp(damped,0.77)*LOSSES
	var scatter := 0.5*(returned.x+returned.y+returned.z+returned.w)
	var emission := source*current.x
	lines[index&2047] = returned-Vector4.ONE*scatter+Vector4(emission,-emission,emission,emission)
	var stereo := Vector2(taps.x-taps.y+0.65*taps.z,taps.x+taps.w+0.65*taps.y)*0.32
	mouth[index&8191] = stereo
	var delay := floori(current.z)
	var at_ear := mouth[(index-delay)&8191].lerp(mouth[(index-delay-1)&8191],current.z-delay)
	index = (index+1)&8191
	var mid := 0.5*(at_ear.x+at_ear.y)
	return Vector2(mid,mid).lerp(at_ear,current.w)*current.y
