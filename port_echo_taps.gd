extends RefCounted
## Fractional stereo returns from the concrete lining. Solve geometry once
## per displayed pose and interpolate the transfer function on the audio clock.
const Paths = preload("res://port_sound_paths.gd")
const COUNT := Paths.COUNT
const MASK := 8191
class Tap:
	var delay := Vector2.ZERO
	var low := Vector2.ZERO
	var high := Vector2.ZERO
	var goal_delay := Vector2.ZERO
	var goal_low := Vector2.ZERO
	var goal_high := Vector2.ZERO
	var delay_step := Vector2.ZERO
	var low_step := Vector2.ZERO
	var high_step := Vector2.ZERO
	# Crossfade separated arrival times on a camera cut. A delay sweep
	# over those metres would pitch-bend a perfectly steady engine.
	var old_delay := Vector2.ZERO
	var old_low := Vector2.ZERO
	var old_high := Vector2.ZERO
	var blend := 1.0

var taps: Array[Tap] = []
var audible: Array[Tap] = []
var line := PackedVector2Array()
var cursor := 0
var lowpass := 0.0
var enabled := false
var near_field := false
var last_cut := -1
var retime := false

func _init() -> void:
	line.resize(MASK+1)
	for i in COUNT: taps.append(Tap.new())

func clear() -> void:
	enabled = false
	near_field = false
	retime = false
	last_cut = -1
	audible.clear()
	line.fill(Vector2.ZERO)
	cursor = 0
	lowpass = 0.0
	for tap in taps:
		tap.goal_low = Vector2.ZERO
		tap.goal_high = Vector2.ZERO
		tap.low = Vector2.ZERO
		tap.high = Vector2.ZERO
		tap.blend = 1.0

func set_paths(field: Paths) -> void:
	near_field = field.in_range
	retime = retime or (last_cut>=0 and last_cut!=field.camera_cut)
	last_cut = field.camera_cut
	for i in COUNT:
		var tap := taps[i]
		tap.goal_low = field.lows[i]
		tap.goal_high = field.highs[i]
		if tap.goal_low.length_squared()>0.0000001:
			tap.goal_delay = field.delays[i]

func begin(n: int) -> bool:
	if n<=0: return false
	audible.clear()
	for tap in taps:
		if (tap.goal_low+tap.low).length_squared()<0.0000001: continue
		if tap.low.length_squared()<0.0000001:
			tap.delay = tap.goal_delay
		elif retime or (tap.goal_delay-tap.delay).length_squared()>210.0*210.0:
			tap.old_delay = tap.delay
			tap.old_low = tap.low
			tap.old_high = tap.high
			tap.blend = 0.0
			tap.delay = tap.goal_delay
		tap.delay_step = (tap.goal_delay-tap.delay)/n
		tap.low_step = (tap.goal_low-tap.low)/n
		tap.high_step = (tap.goal_high-tap.high)/n
		audible.append(tap)
	retime = false
	if audible.is_empty() and not near_field:
		if enabled: clear()
		return false
	enabled = true
	return true

func sample(source: float) -> Vector2:
	lowpass += 0.285*(source-lowpass)
	line[cursor] = Vector2(lowpass,source-lowpass)
	var pair := Vector2.ZERO
	for tap in audible:
		tap.delay += tap.delay_step
		tap.low += tap.low_step
		tap.high += tap.high_step
		var echo := _read(tap.delay,tap.low,tap.high)
		if tap.blend<1.0:
			tap.blend = minf(1.0,tap.blend+1.0/320.0)
			echo = _read(tap.old_delay,tap.old_low,tap.old_high).lerp(echo,tap.blend)
		pair += echo
	cursor = (cursor+1)&MASK
	return pair

func _read(delay: Vector2, low: Vector2, high: Vector2) -> Vector2:
	var left := floori(delay.x)
	var right := floori(delay.y)
	var a := line[(cursor-left)&MASK].lerp(line[(cursor-left-1)&MASK],delay.x-left)
	var b := line[(cursor-right)&MASK].lerp(line[(cursor-right-1)&MASK],delay.y-right)
	return Vector2(a.x*low.x+a.y*high.x,b.x*low.y+b.y*high.y)
