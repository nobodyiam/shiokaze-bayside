extends RefCounted
## Sliding tread excites the casing at the four road contacts. Sample all four
## in one audio block so their relative arrival times survive a camera turn.
const RATE := 22050.0
const EAR := 0.088
const MASK := 511
static var surface := PackedVector4Array()
var hubs := PackedVector3Array()
var radius := 0.305
var longitudinal_shear := Vector4.ZERO
var lateral_shear := Vector4.ZERO # sliding speeds in each wheel plane, m/s
var support := Vector4.ZERO # normal force / mean static wheel load
var water := Vector4.ZERO
var speed := 0.0
var cursor := 0
var phase := 0.0
var advance := 1.0
var history := PackedVector4Array()
var pole := Vector4.ZERO
var pole2 := Vector4.ZERO
var injection := Vector4.ZERO
var last := Vector4.ZERO
var older := Vector4.ZERO
var low := Vector4.ZERO
var colour := Vector4.ONE
var ring := Vector4.ZERO
var grain := Vector4.ZERO
var ring_step := Vector4.ZERO
var grain_step := Vector4.ZERO
var arrival := [Vector4.ZERO,Vector4.ZERO]
var tap := [Vector4.ZERO,Vector4.ZERO]
var tap_step := [Vector4.ZERO,Vector4.ZERO]
var levels := [Vector4.ONE,Vector4.ONE]
var ear_gain := [Vector4.ONE,Vector4.ONE]
var ear_step := [Vector4.ZERO,Vector4.ZERO]
var busy := false

func prepare(road: PackedFloat32Array) -> void:
	history.resize(MASK+1)
	if not surface.is_empty(): return
	var n := road.size()-1
	# Pre-emphasize the recorded asphalt to excite the resonators, keeping
	# its irregular amplitude. Different patches encounter different grain.
	var excitation := PackedFloat32Array()
	excitation.resize(n)
	var energy := 0.0
	for i in n:
		var x := road[i]-0.88*road[(i+n-1)%n]
		excitation[i] = x
		energy += x*x
	var scale := sqrt(n/maxf(energy,0.00001))
	surface.resize(n+1)
	for i in n:
		surface[i] = scale*Vector4(excitation[i],excitation[(i+n/3)%n],excitation[(i+5*n/8)%n],excitation[(i+7*n/8)%n])
	surface[n] = surface[0]

func fit(axles: Array[Node3D], rolling_radius: float) -> void:
	hubs.clear()
	for wheel in axles:
		hubs.append(Vector3(wheel.position.x,0.0,wheel.position.z))
	radius = rolling_radius

func listen(head: Transform3D) -> void:
	if hubs.is_empty(): return
	var minimum := INF
	var reference := maxf(1.7,0.70*head.origin.length())
	for i in hubs.size():
		var ray := hubs[i]-head.origin
		var unit := ray.normalized()
		var lateral := unit.dot(head.basis.x)
		# The ear facing the wheel receives more of its airborne sound.
		# A source behind the pinna also loses part of its upper spectrum.
		colour[i] = 1.0-0.37*maxf(0.0,unit.dot(head.basis.z))
		for ear in 2:
			var side := 2.0*ear-1.0
			var distance := (ray-side*EAR*head.basis.x).length()
			arrival[ear][i] = distance*RATE/343.0
			minimum = minf(minimum,arrival[ear][i])
			levels[ear][i] = minf(1.25,reference/maxf(0.7,distance))*(0.78+0.22*side*lateral)
	# The shared output already has device latency. Retain the acoustic
	# path differences within the car and between the two ears.
	for ear in 2:
		arrival[ear] = (arrival[ear]-Vector4.ONE*minimum).clamp(Vector4.ZERO,Vector4.ONE*(MASK-1))

func clear() -> void:
	ring = Vector4.ZERO
	grain = Vector4.ZERO
	last = Vector4.ZERO
	older = Vector4.ZERO
	low = Vector4.ZERO
	history.fill(Vector4.ZERO)
	busy = false

func begin(n: int, driving: bool) -> bool:
	if n<=0 or history.is_empty() or surface.is_empty(): return false
	var material := Vector4.ZERO
	var resonance := Vector4.ZERO
	var rolling := smoothstep(0.6,4.0,speed) if driving else 0.0
	if rolling>0.0 and (lateral_shear!=Vector4.ZERO or longitudinal_shear!=Vector4.ZERO):
		for i in 4:
			var across := lateral_shear[i]
			var along := longitudinal_shear[i]
			var slide := Vector2(across,along).length()
			var load := sqrt(clampf(support[i],0.0,2.4))
			var film := water[i]
			var strength := rolling*load*smoothstep(0.13,1.10,slide)
			var lock := along/maxf(0.10,slide)
			# Brush slip first exposes the road grain. Gross slip sustains a
			# casing mode. A wet, locked contact damps and broadens that mode.
			material[i] = 0.026*strength*sqrt(slide/(slide+2.6))*(1.0+0.48*film*lock)
			resonance[i] = 0.046*strength*smoothstep(0.70,5.6,slide)*(1.0-0.57*film)*(1.0-0.30*lock)
			var hz := (565.0+390.0*slide/(slide+7.5))*(0.305/radius)*(0.90+0.10*load)*(1.0-0.25*film*lock)
			var width := 44.0+76.0*film+110.0*lock+35.0/(1.0+slide)
			var decay := exp(-PI*width/RATE)
			pole[i] = 2.0*decay*cos(TAU*hz/RATE)
			pole2[i] = decay*decay
			injection[i] = sqrt(2.0*(1.0-decay*decay))*sin(TAU*hz/RATE)
	var peak := maxf(material[material.max_axis_index()],resonance[resonance.max_axis_index()])
	if peak==0.0 and ring.length_squared()+grain.length_squared()<1e-10:
		if busy: clear()
		return false
	var dt := n/RATE
	var ease := (1.0-exp(-dt*(31.0 if peak>0.0 else 21.0)))/n
	ring_step = (resonance-ring)*ease
	grain_step = (material-grain)*ease
	advance = clampf(0.46+speed/68.0,0.47,1.75)
	for ear in 2:
		if not busy:
			tap[ear] = arrival[ear]
			ear_gain[ear] = levels[ear]
		tap_step[ear] = (arrival[ear]-tap[ear])*minf((1.0-exp(-dt*38.0))/n,0.35/maxf(1.0,(arrival[ear]-tap[ear]).length()))
		ear_step[ear] = (levels[ear]-ear_gain[ear])*(1.0-exp(-dt*40.0))/n
	busy = true
	return true

func _read(delay: Vector4) -> Vector4:
	var t := Vector4i(delay)
	var f := delay-Vector4(t)
	var a := Vector4(history[(cursor-t.x)&MASK].x,history[(cursor-t.y)&MASK].y,history[(cursor-t.z)&MASK].z,history[(cursor-t.w)&MASK].w)
	var b := Vector4(history[(cursor-t.x-1)&MASK].x,history[(cursor-t.y-1)&MASK].y,history[(cursor-t.z-1)&MASK].z,history[(cursor-t.w-1)&MASK].w)
	return a+(b-a)*f

func sample() -> Vector2:
	phase += advance
	if phase>=surface.size()-1: phase -= surface.size()-1
	var offset := int(phase)
	var grit := surface[offset].lerp(surface[offset+1],phase-offset)
	var vibration := pole*last-pole2*older+injection*grit
	older = last
	last = vibration
	ring += ring_step
	grain += grain_step
	var pressure := vibration*ring+grit*grain
	low += 0.21*(pressure-low)
	history[cursor] = low+(pressure-low)*colour
	tap[0] += tap_step[0]
	tap[1] += tap_step[1]
	ear_gain[0] += ear_step[0]
	ear_gain[1] += ear_step[1]
	var stereo := Vector2(_read(tap[0]).dot(ear_gain[0]),_read(tap[1]).dot(ear_gain[1]))
	cursor = (cursor+1)&MASK
	return stereo
