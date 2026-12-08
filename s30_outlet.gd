extends RefCounted
## Radiated sound at the Z's twin tips, measured during a loaded roadside pass.
const Sample = preload("res://exhaust_recordings.gd")
const TIP := Vector3(-0.52,0.205,2.02)
const MOTOR := Vector3(0,0.61,-0.89)
const CYCLE := Sample.Passages.CYCLE
const RATE := 22050.0
const BANK := preload("res://assets/audio/z-outlet.wav")
const COAST := preload("res://assets/audio/z-outlet-coast.wav")
var pcm := PackedFloat32Array()
var coast_pcm := PackedFloat32Array()
var power: Sample.Passages
var coast: Sample.Passages
var history := PackedFloat32Array()
var cursor := 0
var dark := 0.0
# Detailed tailpipe fraction, lateral incidence at the ears, off-axis filter.
var target := Vector3(0.80,0.0,0.66)
var path := target
var increment := Vector3.ZERO

func prepare() -> void:
	pcm = Sample._decode(BANK)
	coast_pcm = Sample._decode(COAST)
	power = Sample.Passages.new(pcm.size()-1,1977)
	coast = Sample.Passages.new(coast_pcm.size()-1,1978)
	history.resize(32)
	clear()

func clear() -> void:
	dark = 0.0
	cursor = 0
	history.fill(0.0)
	path = target


static func pickup(ear: Transform3D, body: Transform3D, seated: bool) -> Vector3:
	var tip := body*TIP
	var to_ear := ear.origin-tip
	var axis := to_ear.normalized()
	var rear := smoothstep(-0.55,0.70,axis.dot(body.basis.z))
	var motor_range := ear.origin.distance_to(body*MOTOR)
	var proximity := motor_range/maxf(0.1,motor_range+to_ear.length())
	var openness := 0.21 if seated else rear
	var amount := clampf(0.05+openness*(0.42+0.70*proximity),0.05,0.93)
	var lateral := -axis.dot(ear.basis.x)
	var pole := 1.0-exp(-TAU*lerpf(790,4800,openness)/RATE)
	return Vector3(amount,clampf(lateral,-1,1),pole)

func begin(frames: int) -> void:
	var duration := frames/RATE
	increment = (target-path)*((1.0-exp(-duration*23.0))/maxi(1,frames))

func pressure(step: float, lift: float) -> float:
	# Keep both recordings on the shaft while either microphone take is
	# silent. Opening the throttle never restarts a pulse at the tailpipe.
	power.advance(step)
	coast.advance(step)
	if lift>=1.0: return coast.read(coast_pcm)
	var loaded := power.read(pcm)
	return lerpf(loaded,coast.read(coast_pcm),lift) if lift>0.0 else loaded

func listen(body_sound: float, tail: float) -> Vector2:
	path += increment
	dark += path.z*(tail-dark)
	history[cursor] = dark
	# Up to 0.61 ms across the head. Delay only the far ear. Both ears
	# retain the same firing pitch while the spectator moves past the car.
	var delay := 13.4*absf(path.y)
	var back := cursor-int(delay)
	var far := lerpf(history[back&31],history[(back-1)&31],delay-floorf(delay))
	cursor = (cursor+1)&31
	var ears := Vector2(far,dark) if path.y>0.0 else Vector2(dark,far)
	ears *= Vector2(1.0-0.23*path.y,1.0+0.23*path.y)
	return Vector2.ONE*body_sound*(1.0-path.x)+ears*path.x
