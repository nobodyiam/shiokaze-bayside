extends RefCounted
## Specular paths from the exhaust to a moving listener. The road builder
## supplies the same quadrilaterals it sends to the renderer, in world metres.
const Cutting = preload("res://dock_cutting.gd")
const C := 343.0
const RATE := 22050.0
enum { LEFT_WALL, RIGHT_WALL, CROWN, LEFT_SHOULDER, RIGHT_SHOULDER, COUNT }

class Reflector:
	var group: int
	var centre: Vector3
	var normal: Vector3
	var planes := PackedVector4Array()
	var station: Vector2

var panels: Array[Reflector] = []
var portal := Transform3D.IDENTITY
var length_m := 0.0
var in_range := false
var camera_cut := 0
var ear_offset := Vector3.ZERO
var ear_right := Vector3.RIGHT
var enclosure := Vector2.ZERO # source and listener access to the bore
var range_s := Vector2.ZERO # source and ear, measured from the mouth
var delays := PackedVector2Array()
var lows := PackedVector2Array()
var highs := PackedVector2Array()
var weights := PackedFloat32Array()

func _init() -> void:
	for values in [delays,lows,highs,weights]: values.resize(COUNT)

func set_frame(pose: Transform3D, lengthwise: float) -> void:
	portal = pose.affine_inverse()
	length_m = lengthwise

func add_panel(group: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inward: Vector3) -> void:
	var face := Reflector.new()
	face.group = group
	face.centre = (a+b+c+d)*0.25
	face.normal = (c-a).cross(d-b).normalized()
	if face.normal.length_squared()<0.5: return
	if face.normal.dot(inward)<0.0: face.normal = -face.normal
	face.station = Vector2(INF,-INF)
	var points := [a,b,c,d]
	for i in 4:
		var vertex: Vector3 = points[i]
		var along := -(portal*vertex).z
		face.station.x = minf(face.station.x,along)
		face.station.y = maxf(face.station.y,along)
		var edge := face.normal.cross(points[(i+1)%4]-vertex).normalized()
		if edge.dot(face.centre-vertex)<0: edge = -edge
		face.planes.append(Vector4(edge.x,edge.y,edge.z,-edge.dot(vertex)))
	panels.append(face)

# The source is moving during the passage of a wavefront. Solve
# |S - v*t - E| = c*t for its positive root without subtractive cancellation.
static func travel_time(ray: Vector3, velocity: Vector3) -> float:
	var a := C*C-velocity.length_squared()
	var b := ray.dot(velocity)
	return ray.length_squared()/maxf(0.001,sqrt(b*b+a*ray.length_squared())+b)

func locate(source: Vector3, velocity: Vector3, outlet_axis: Vector3, ear: Transform3D) -> void:
	var src := portal*source
	var listener := portal*ear.origin
	range_s = Vector2(-src.z,-listener.z)
	lows.fill(Vector2.ZERO)
	highs.fill(Vector2.ZERO)
	delays.fill(Vector2.ZERO)
	weights.fill(0.0)
	var was_near := in_range
	in_range = false
	enclosure = Vector2.ZERO
	if range_s.x < -115.0 or range_s.x>length_m+82.0 or absf(src.x)>105.0 or absf(src.y)>45.0: return
	var direct := travel_time(source-ear.origin,velocity)
	if direct*C>105.0: return
	in_range = true
	var offset := ear.origin-source
	if was_near and (offset.distance_squared_to(ear_offset)>6.25 or ear_right.dot(ear.basis.x)<0.70):
		camera_cut += 1
	ear_offset = offset
	ear_right = ear.basis.x
	enclosure = Vector2(_access(src),_access(listener))
	var left := ear.origin-ear.basis.x*0.088
	var right := ear.origin+ear.basis.x*0.088
	for face in panels:
		# A specular hit lies between the emitting and receiving stations.
		# Allow for the moving source and the horizontal flare of both wings.
		if face.station.y<minf(range_s.x,range_s.y)-16.0 or face.station.x>maxf(range_s.x,range_s.y)+16.0: continue
		var distance_m := face.normal.dot(source-face.centre)
		var ear_distance := face.normal.dot(ear.origin-face.centre)
		if distance_m<=0 or ear_distance<=0: continue
		var image := source-2.0*distance_m*face.normal
		var reflected_speed := velocity.bounce(face.normal)
		var transit := travel_time(image-ear.origin,reflected_speed)
		var ray := image-reflected_speed*transit-ear.origin
		var fraction := -ear_distance/minf(-0.001,ray.dot(face.normal))
		if fraction<0 or fraction>1: continue
		var hit := ear.origin+ray*fraction
		var margin := INF
		var point := Vector4(hit.x,hit.y,hit.z,1)
		for edge in face.planes: margin = minf(margin,edge.dot(point))
		if margin<=-0.32: continue
		var coverage := smoothstep(-0.32,0.32,margin)
		var local_hit := portal*hit
		var emitted := source-velocity*transit
		coverage *= _aperture(portal*emitted,local_hit)*_aperture(listener,local_hit)
		if coverage<=0.0001: continue
		var span := transit*C
		var incidence := clampf(ray.normalized().dot(ear.basis.x),-1.0,1.0)
		var rearward := outlet_axis.dot((hit-emitted).normalized())
		var level := coverage*3.1/(3.1+span*0.62)*(1.0-smoothstep(78.0,110.0,span))
		var low := Vector2(1.0-0.055*incidence,1.0+0.055*incidence)*level*0.82
		# Head shadow mainly removes upper harmonics at the far ear. Bass
		# still arrives on both channels and around the curved shoulders.
		var bright := level*lerpf(0.54,0.98,0.5+0.5*rearward)
		var high := Vector2(1.0-0.66*maxf(incidence,0.0),1.0-0.66*maxf(-incidence,0.0))*bright
		var times := Vector2(travel_time(image-left,reflected_speed),travel_time(image-right,reflected_speed))
		var delay := ((times-Vector2.ONE*direct)*RATE).clamp(Vector2.ONE,Vector2.ONE*8189)
		var group := face.group
		# Adjacent pieces of the same wing partition the wavefront at the
		# mesh seam. Blend their arrivals there instead of doubling a tap.
		delays[group] += delay*level
		weights[group] += level
		lows[group] += low
		highs[group] += high
	for i in COUNT:
		if weights[i]>0.000001: delays[i] /= weights[i]

func _aperture(endpoint: Vector3, hit: Vector3) -> float:
	var near_face := endpoint.z>0.0 and hit.z<0.0
	var far_face := endpoint.z < -length_m and hit.z > -length_m
	if not near_face and not far_face: return 1.0
	var plane_z := 0.0 if near_face else -length_m
	var mouth := endpoint.lerp(hit,(plane_z-endpoint.z)/(hit.z-endpoint.z))
	return _opening(mouth)

func _access(point: Vector3) -> float:
	if point.z>=-length_m and point.z<=0.0: return _opening(point)
	var outside := maxf(point.z,-length_m-point.z)
	# Outside a mouth, an off-axis microphone hears a smaller part of the opening.
	var side := maxf(0.0,absf(point.x)-Cutting.REVEAL[0].x)
	var elevation := maxf(0.0,point.y-Cutting.REVEAL[-1].y)
	var bearing := Vector2(side,elevation).length()/maxf(outside,1.0)
	return 1.0/(1.0+2.0*bearing*bearing)

func _opening(mouth: Vector3) -> float:
	var x := absf(mouth.x)
	var clearance := Cutting.REVEAL[0].x-x
	for i in range(1,Cutting.REVEAL.size()-1):
		var a: Vector2 = Cutting.REVEAL[i]
		var b: Vector2 = Cutting.REVEAL[i+1]
		if x>=b.x:
			var ceiling := lerpf(a.y,b.y,clampf((a.x-x)/(a.x-b.x),0.0,1.0))
			clearance = minf(clearance,ceiling-mouth.y)
			break
	return smoothstep(-0.20,0.20,clearance)
