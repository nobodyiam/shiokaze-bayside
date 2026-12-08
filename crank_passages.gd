extends RefCounted
## Reads successive passages of a crank-aligned recording. Both read heads
## always represent the same cylinder at the same point in its firing stroke.
const CYCLE := 630 # 720 degrees at 4200 rpm and 22050 Hz
const JOIN := 3*CYCLE
var position := 0.0
var previous := 0.0
var outgoing := 0.0
var cycles: int
var length: int
var remaining := 0.0
var overlap := 0.0
var rng := RandomNumberGenerator.new()

func _init(frames: int, seed_value: int) -> void:
	assert(frames%CYCLE==0 and frames>=20*CYCLE)
	length = frames
	cycles = frames/CYCLE
	rng.seed = seed_value
	remaining = 12*CYCLE

func advance(step: float) -> void:
	if remaining<=0.0:
		previous = position
		# Move away from the passage that just played, even for short banks.
		var offset := rng.randi_range(ceili(cycles*0.25),floori(cycles*0.75))
		position = fmod(position+offset*CYCLE,length)
		remaining = rng.randi_range(10,18)*CYCLE
		overlap = JOIN
	position += step
	if position>=length: position -= length
	remaining -= step
	if overlap>0.0:
		previous += step
		if previous>=length: previous -= length
		overlap = maxf(0.0,overlap-step)
		outgoing = smoothstep(0.0,float(JOIN),overlap)

func read(pcm: PackedFloat32Array) -> float:
	var i := int(position)
	var value := lerpf(pcm[i],pcm[i+1],position-i)
	if outgoing>0.0:
		var j := int(previous)
		value = lerpf(value,lerpf(pcm[j],pcm[j+1],previous-j),outgoing)
	return value
