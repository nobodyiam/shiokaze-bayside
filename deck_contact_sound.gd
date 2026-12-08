extends RefCounted
## Air pressure at two ears and structure-borne pressure at the driver's seat.
## The two steel shoulders begin at ±0.181 m in deck_joint.gdshaderinc.
const SHOULDER := preload("res://deck_joint_profile.gd").WIDTH.y
const RATE := 22050.0
const TAIL := 2700
var integral: Array[PackedVector2Array] = []
var air_delay: Array[Vector2i] = []
var air_gain: Array[Vector2] = []
var floor_delay := Vector4i.ZERO
var floor_gain := Vector4.ZERO
var air_width := Vector4i.ONE
var floor_width := Vector4i.ONE
var edge_spacing := Vector4i.ONE
var first := Vector2i.ZERO
var last := Vector2i(TAIL,TAIL)
var tyre_radius := 0.0
var wheelbase := 0.0

func fit(radius: float, base: float) -> void:
	if radius==tyre_radius and base==wheelbase: return
	tyre_radius = radius
	wheelbase = base
	integral.clear()
	air_delay.clear()
	air_gain.clear()
	for wheel in 4:
		var noise := RandomNumberGenerator.new()
		noise.seed = 7811+17*wheel
		var sum := PackedVector2Array()
		sum.resize(TAIL+1)
		var rib := 0.0
		var cavity_hz := 343.0/(TAU*radius*0.83)
		var shell_hz := (82.0 if wheel<2 else 65.0)*sqrt(2.305/base)
		for i in TAIL:
			var t := i/RATE
			var grain := noise.randf_range(-1,1)
			rib += 0.38*(grain-rib)
			var tire := 0.22*sin(TAU*cavity_hz*t)*exp(-t*48)
			var steel := (0.25*sin(TAU*614.0*t)+0.15*sin(TAU*972.0*t))*exp(-t*138)
			var air := tire+steel+0.38*(grain-rib)*exp(-t*183)
			var floor_sound := 0.34*sin(TAU*shell_hz*t)*exp(-t*40)+0.11*sin(TAU*shell_hz*2.7*t)*exp(-t*71)
			sum[i+1] = sum[i]+Vector2(air,floor_sound)
		integral.append(sum)
		air_delay.append(Vector2i.ZERO)
		air_gain.append(Vector2.ONE*0.5)
		var patch := Vector3(-0.74 if wheel%2==0 else 0.74,0,base*(-0.5 if wheel<2 else 0.5))
		locate(wheel,patch,Transform3D(Basis.IDENTITY,Vector3(0,1.3,1.0)),55.0,0.0,0.16,1.0)

func locate(wheel: int, patch: Vector3, head: Transform3D, speed: float, skew: float, tread_length: float, load_ratio: float) -> void:
	# Positive skew means this wheel follows the axle midpoint. The pressure
	# starts when the leading half of its loaded footprint reaches the steel.
	var pace := maxf(speed,1.0)
	var contact_s := clampf(tread_length,0.015,0.30)/pace
	var entry := skew-(SHOULDER/pace+0.5*contact_s)
	var support := sqrt(clampf(load_ratio,0.0,2.4))
	var axis := head.basis.x.normalized()
	var from_head := patch-head.origin
	var lateral := axis.dot(from_head.normalized())
	var delay := Vector2i.ZERO
	var gain := Vector2.ZERO
	for side in 2:
		var sign_x := -1.0 if side==0 else 1.0
		var distance := (from_head-sign_x*0.0875*axis).length()
		delay[side] = roundi((entry+distance/343.0)*RATE)
		var shadow := 1.0-0.39*maxf(0.0,-sign_x*lateral)
		gain[side] = support*shadow*1.50/sqrt(1.0+distance*distance)
	air_gain[wheel] = gain
	air_delay[wheel] = delay
	floor_delay[wheel] = roundi((entry+from_head.length()/1600.0)*RATE)
	floor_gain[wheel] = support*0.64/sqrt(0.9+0.48*from_head.length_squared())
	air_width[wheel] = maxi(1,roundi(contact_s*0.24*RATE))
	floor_width[wheel] = maxi(1,roundi(contact_s*RATE))
	edge_spacing[wheel] = maxi(1,roundi(2.0*SHOULDER/pace*RATE))
	if wheel%2==1:
		var axle := wheel/2
		first[axle] = mini(floor_delay[wheel-1],floor_delay[wheel])
		last[axle] = first[axle]
		for i in range(wheel-1,wheel+1):
			first[axle] = mini(first[axle],mini(air_delay[i].x,air_delay[i].y))
			var end := maxi(floor_delay[i],maxi(air_delay[i].x,air_delay[i].y))
			last[axle] = maxi(last[axle],end+edge_spacing[i]+floor_width[i]+TAIL)

func _edge(wave: PackedVector2Array, at: int, width: int, band: int) -> float:
	# Convolve with a finite length of tread entering the plate, conserving
	# impulse as a slow or heavily laden wheel spreads the attack in time.
	var end := clampi(at+1,0,TAIL)
	var start := clampi(at+1-width,0,TAIL)
	return (wave[end][band]-wave[start][band])/width

func sample_axle(axle: int, age: int, seated: bool) -> Vector3:
	var pressure := Vector3.ZERO
	for wheel in range(2*axle,2*axle+2):
		var wave := integral[wheel]
		var trail := edge_spacing[wheel]
		for side in 2:
			var t := age-air_delay[wheel][side]
			var width := air_width[wheel]
			pressure[side] += air_gain[wheel][side]*(_edge(wave,t,width,0)-0.58*_edge(wave,t-trail,width,0))
		if seated:
			var t := age-floor_delay[wheel]
			var width := floor_width[wheel]
			# The whole shell carries the lower mode. Both steel shoulders
			# excite it when rubber strikes and then settles back on asphalt.
			pressure.z += floor_gain[wheel]*(_edge(wave,t,width,1)+0.63*_edge(wave,t-trail,width,1))
	return pressure
