extends RefCounted
## Contact-patch slip drives two damped resonances. Excite them with
## irregular grip/release instead of a tone locked to the crankshaft.
var noise := RandomNumberGenerator.new()
var gain := Vector2.ZERO
var ramp := Vector2.ZERO
var u := Vector2.ZERO
var v := Vector2.ZERO
var coefficient := Vector2.ZERO
var damping := Vector2.ZERO
var excitation := Vector2.ZERO
var road := PackedFloat32Array()
var water := PackedFloat32Array()
var roll_phase := 0.0
var tread_low := Vector2.ZERO
var tread_band := Vector2.ZERO

func load_surface() -> void:
	road = preload("res://exhaust_recordings.gd")._decode(preload("res://assets/audio/road-contact.wav"))
	water = preload("res://exhaust_recordings.gd")._decode(preload("res://assets/audio/road-water.wav"))

func rolling(step: float, body_gain: float, water_gain: Vector2, balance: Vector2, shoulder_gain: Vector2) -> Vector2:
	# Two contact paths sample different parts of the same road. Keep them
	# moving with wheel travel as the road dries inside the bore.
	var count := road.size()-1
	roll_phase += step
	if roll_phase>=count: roll_phase -= count
	var i := int(roll_phase)
	var j := (i+count/3)%count
	var f := roll_phase-i
	var body := Vector2(lerpf(road[i],road[i+1],f),lerpf(road[j],road[j+1],f))
	var spray := Vector2(lerpf(water[i],water[i+1],f),lerpf(water[j],water[j+1],f))
	# The progressively slipping shoulder excites the recorded pavement grain.
	# Its mid band remains identifiable below gross tyre squeal in the cabin.
	tread_low += 0.080*(body-tread_low)
	tread_band += 0.50*(body-tread_low-tread_band)
	return (body*body_gain+spray*water_gain)*balance+tread_band*shoulder_gain

func clear() -> void:
	gain = Vector2.ZERO
	ramp = Vector2.ZERO
	u = Vector2.ZERO
	v = Vector2.ZERO

func begin(n: int, rate: float, load: float, speed: float, film: float, lateral: float, driven := 0.0) -> bool:
	if n<1:
		return false
	var slip := smoothstep(0.01,0.13,load)*sqrt(maxf(0.0,load))*smoothstep(0.03,0.20,speed)
	if slip==0.0 and gain.length_squared()<0.0000000001:
		clear()
		return false
	var wet := clampf(film,0.0,1.0)
	var weight := clampf(lateral/12.0,-1.0,1.0)
	# Longitudinal wheelspin through standing water gives a broad tread rush.
	# Sideways breakaway and a locked wheel keep their own sharper cue.
	var wet_spin := wet*clampf(driven,0.0,1.0)
	var target := Vector2(1.0-0.36*weight,1.0+0.36*weight)*slip*(0.057-0.017*wet)*(1.0-0.47*wet_spin)
	var blend := 1.0-exp(-float(n)/rate*(33.0 if target.length_squared()>gain.length_squared() else 18.0))
	ramp = (target-gain)*(blend/n)
	# A loaded tyre rings more narrowly on a dry road. The wet tread
	# damps the tone and broadens the quieter, higher resonance.
	var base := (410.0+237.0*speed+129.0*load)*(1.0-0.39*wet_spin)
	for mode in 2:
		var pitch := base*(1.0 if mode==0 else 1.88)
		var width := 19.0+47.0*wet+76.0*(1.0-slip) if mode==0 else 197.0+95.0*wet
		width += wet_spin*(190.0 if mode==0 else 230.0)
		var omega := TAU*pitch/rate
		var pole := exp(-PI*width/rate)
		coefficient[mode] = 2.0*pole*cos(omega)
		damping[mode] = pole*pole
		# Normalize the variance of each resonator for unit white noise.
		excitation[mode] = sqrt(6.0*(1.0-pole*pole))*sin(omega)
	return true

func sample() -> Vector2:
	var current := coefficient*u - damping*v + excitation*noise.randf_range(-1.0,1.0)
	v = u
	u = current
	gain += ramp
	return gain*(current.x+0.34*current.y)
