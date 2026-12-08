extends RefCounted
## Each bank has an integral number of four-stroke cycles. Its sample
## pitch follows the crank, including the four-cylinder hatch's two firings per revolution.
const Passages = preload("res://crank_passages.gd")
const LOOPS := [preload("res://assets/audio/z-pull.wav"),preload("res://assets/audio/flat-six.wav"),
	preload("res://assets/audio/rb26.wav"),preload("res://assets/audio/mr-v6-pull.wav"),preload("res://assets/audio/club-four-pull.wav")]
const UPPER := [preload("res://assets/audio/z-runout.wav"),null,null,
	preload("res://assets/audio/mr-v6-runout.wav"),preload("res://assets/audio/club-four-runout.wav")]
const COAST := [preload("res://assets/audio/z-overrun.wav"),null,null,
	preload("res://assets/audio/mr-v6-overrun.wav"),preload("res://assets/audio/club-four-overrun.wav")]
const HALF_ORDER_PER_RPM: Array[float] = [0.025,0.025,0.025,0.025,1.0/60.0]
const REFERENCE_HZ: Array[float] = [105.0,94.0,105.0,105.0,70.0]
const REDLINE_RPM: Array[float] = [6650.0,6450.0,7650.0,7300.0,7650.0]
var reference: float
var pull := PackedFloat32Array()
var runout := PackedFloat32Array()
var overrun := PackedFloat32Array()
var cruise := PackedFloat32Array()
var phase := 0.0
var passages: Passages

static func crank_rpm(voice: int, shaft_ratio: float) -> float:
	return maxf(850.0,REDLINE_RPM[voice]*shaft_ratio)

func _init(car_index: int) -> void:
	reference = REFERENCE_HZ[car_index]
	pull = _decode(LOOPS[car_index])
	if UPPER[car_index]:
		runout = _decode(UPPER[car_index])
		overrun = _decode(COAST[car_index])
	if car_index==0:
		cruise = _decode(preload("res://assets/audio/z-cruise.wav"))
		passages = Passages.new(pull.size()-1,280)

static func high_mix(voice: int, revs: float) -> float:
	if voice==3:
		return smoothstep(4300.0,5600.0,revs)
	if voice==4:
		return smoothstep(3700.0,5100.0,revs)
	return smoothstep(3340.0,4680.0,revs)

static func coast_mix(load_amount: float, revs: float) -> float:
	return (1.0-smoothstep(0.025,0.18,load_amount))*smoothstep(1800.0,3250.0,revs)

static func spatial_stream(voice: int) -> AudioStream:
	if not UPPER[voice]:
		return LOOPS[voice]
	var layers := AudioStreamSynchronized.new()
	layers.stream_count = 3
	layers.set_sync_stream(0,LOOPS[voice])
	layers.set_sync_stream(1,preload("res://assets/audio/z-outlet.wav") if voice==0 else UPPER[voice])
	layers.set_sync_stream(2,preload("res://assets/audio/z-outlet-coast.wav") if voice==0 else COAST[voice])
	return layers

static func _decode(source: AudioStreamWAV) -> PackedFloat32Array:
	# These banks are read by crank angle or wheel travel, outside Godot's
	# stream decoder. Compressed packet bytes are not signed PCM samples.
	assert(source.format==AudioStreamWAV.FORMAT_16_BITS and not source.stereo)
	var pcm := source.data
	var samples := PackedFloat32Array()
	samples.resize(pcm.size()/2)
	for i in samples.size():
		samples[i] = pcm.decode_s16(i*2)/32768.0
	samples.append(samples[0])
	return samples

func sample(half_order: float, blend: float, closed_throttle := 0.0, steady_load := 0.0) -> float:
	if passages:
		passages.advance(half_order/reference)
		if closed_throttle>=1.0: return passages.read(overrun)
		var loaded: float
		if steady_load>=1.0:
			loaded = passages.read(cruise)
		else:
			loaded = passages.read(runout) if blend>=1.0 else passages.read(pull)
			if blend>0.0 and blend<1.0: loaded = lerpf(loaded,passages.read(runout),blend)
			if steady_load>0.0: loaded = lerpf(loaded,passages.read(cruise),steady_load)
		return lerpf(loaded,passages.read(overrun),closed_throttle) if closed_throttle>0.0 else loaded
	phase += half_order/reference
	if phase>=pull.size()-1:
		phase = fmod(phase,pull.size()-1)
	var i := int(phase)
	var f := phase-i
	# The layers share a length, crank reference and firing phase. Moving the throttle never restarts the crank.
	if closed_throttle>=1.0 and not overrun.is_empty():
		return lerpf(overrun[i],overrun[i+1],f)
	var value := lerpf(pull[i],pull[i+1],f)
	if runout.is_empty():
		return value
	if blend>0.0:
		value = lerpf(value,lerpf(runout[i],runout[i+1],f),blend)
	if closed_throttle>0.0:
		value = lerpf(value,lerpf(overrun[i],overrun[i+1],f),closed_throttle)
	return value
