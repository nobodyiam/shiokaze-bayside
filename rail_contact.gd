extends RefCounted
## Planar contact at the bumper and tyre height of the rendered barrier.
## All impulses are per unit vehicle mass. Positive yaw points right.
const Track = preload("res://track.gd")
const Car = preload("res://car.gd")
static var outlines: Dictionary = {}
var hull := PackedVector2Array() # right, forward in vehicle metres
var gaps := PackedFloat32Array()
var support := 0
var radius := 0.0
var cg := 0.0
var mass := 1.0
var yaw_inertia := 1.0
var side := 0.0
var separated := 0.0
var release_guide := 0.0 # signed proximity to the last barrier touched
var lane := 0.0
var velocity := Vector2.ZERO # right, forward
var yaw_kick := 0.0
var normal_impulse := 0.0
var seat_load := 0.0
var rub := 0.0
var attack := 0.0
var entered := false
var spot := Vector2.ZERO

func fit(car: Car) -> void:
	var model := car.garage_index
	if not outlines.has(model):
		var points := PackedVector2Array()
		var meshes: Array[MeshInstance3D] = [car.coachwork]
		meshes.append_array(car.wheel_surfaces)
		var inverse := car.global_transform.affine_inverse()
		for part in meshes:
			var into_body := inverse*part.global_transform
			append_bumper_points(points,part.mesh,into_body)
		var outline := Geometry2D.convex_hull(points)
		outline.resize(outline.size()-1) # Geometry2D closes the polygon.
		outlines[model] = outline
	hull = outlines[model]
	gaps.resize(hull.size())
	radius = 0.0
	for p in hull: radius = maxf(radius,p.length())
	cg = car.suspension.cg_forward
	mass = car.suspension.sprung_mass+4.0*car.suspension.hub_mass
	yaw_inertia = 0.24*pow(car.front_station-car.rear_station,2)

static func append_bumper_points(points: PackedVector2Array, mesh: Mesh, pose: Transform3D) -> void:
	for i in mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var v := pose*vertex
			if v.y>=0.08 and v.y<=0.53:
				points.append(Vector2(v.x,-v.z))

func reset() -> void:
	side = 0.0
	release_guide = 0.0
	separated = 0.0
	entered = false
	seat_load = 0.0
	normal_impulse = 0.0
	yaw_kick = 0.0
	rub = 0.0
	attack = 0.0
	spot = Vector2.ZERO

func move(dt: float, track: Track, station: float, old_lane: float, motion: Vector2, body_angle: float, body_rate: float) -> void:
	lane = old_lane+motion.x*dt
	velocity = motion
	entered = false
	yaw_kick = 0.0
	normal_impulse = 0.0
	attack = 0.0
	var decay := exp(-dt*21.0)
	seat_load *= decay
	rub *= exp(-dt*25.0)
	var toward := signf(lane)
	var cs := cos(body_angle)
	var sn := sin(body_angle)
	var gap := _clearance(track,station,lane,cs,sn)
	if gap>0.0:
		if release_guide*toward>0.0:
			release_guide = toward*(1.0-smoothstep(0.20,0.95,gap))
		else:
			release_guide = 0.0
		if gap>0.12:
			separated += dt
			if separated>=0.075: side = 0.0
		return
	separated = 0.0
	entered = side!=toward
	side = toward
	release_guide = toward
	lane += toward*gap
	# Within a few millimetres both shoulders can bear against the rail.
	# Share the load across this span without favouring a finely tessellated fender.
	var tip := hull[support]
	var forward_span := 0.0
	var rear_span := 0.0
	for i in gaps.size():
		var reach := (hull[i].y-tip.y)*(1.0-smoothstep(0.0,0.018,gaps[i]-gap))
		forward_span = maxf(forward_span,reach)
		rear_span = minf(rear_span,reach)
	spot = Vector2(tip.x,tip.y+0.5*(forward_span+rear_span))
	var arm := (spot.y-cg)*cs-spot.x*sn
	var across := spot.x*cs+(spot.y-cg)*sn
	var closing := maxf(0.0,toward*(motion.x+body_rate*arm))
	var elasticity := 0.09*smoothstep(1.0,5.0,closing) if entered else 0.0
	normal_impulse = (1.0+elasticity)*closing/(1.0+arm*arm/yaw_inertia)
	var tangential := motion.y-body_rate*across
	var friction := minf(0.40*normal_impulse,absf(tangential)/(1.0+across*across/yaw_inertia))*signf(tangential)
	velocity -= Vector2(toward*normal_impulse,friction)
	yaw_kick = (-toward*arm*normal_impulse+across*friction)/yaw_inertia
	seat_load += toward*normal_impulse*(1.0-decay)/dt
	if entered: attack = smoothstep(0.12,3.8,normal_impulse)
	# Sliding work at the contact, joules per kilogram per second.
	var work := absf(friction*tangential)/dt
	var level := smoothstep(0.7,140.0,work)
	rub += level*(1.0-exp(-dt*25.0))

func limit_lane(track: Track, station: float, x: float, body_angle: float) -> float:
	var gap := _clearance(track,station,x,cos(body_angle),sin(body_angle))
	return x+signf(x)*minf(0.0,gap)

func _clearance(track: Track, station: float, x: float, cs: float, sn: float) -> float:
	if absf(x)+radius<Track.WIDTH-0.42: return INF
	var toward := signf(x)
	var face := track.barrier_face(station,toward)
	var at_portal := track.course_id=="harbor" and minf(absf(station-track.tunnel_start),absf(station-track.tunnel_end))<radius
	var gap := INF
	for i in hull.size():
		var p := hull[i]
		# A bumper can reach the narrower walkway before the centre crosses the portal.
		if at_portal: face = track.barrier_face(station+p.y*cs-p.x*sn,toward)
		gaps[i] = face-toward*(x+p.x*cs+p.y*sn)
		if gaps[i]<gap:
			gap = gaps[i]
			support = i
	return gap
