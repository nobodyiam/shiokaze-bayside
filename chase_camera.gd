extends RefCounted
## Exterior driving camera. Its arm follows the line of travel independently
## of chassis yaw; spring displacements are in vehicle metres, not screen units.
const Track = preload("res://track.gd")
const Car = preload("res://car.gd")
var eye := Vector3.ZERO
var focus := Vector3.ZERO
var fov := 65.0
var arm := Vector3.ZERO # world heading, lateral offset, longitudinal extension
var arm_rate := Vector3.ZERO
var previous_speed := 0.0
var lift_angle := 0.0
var lift_rate := 0.0

static func high_speed(speed: float) -> float:
	# Keep some change in perspective for the long sixth gear of tuned cars.
	return 0.76*smoothstep(26.0,80.0,speed)+0.24*smoothstep(68.0,116.0,speed)

func follow(dt: float, road: Track, station: float, lane: float, lane_speed: float, car: Car, side_load: float,
		fleet: Array[Dictionary], rivals: Array, snap: bool, direction := 1.0, backing := false, turning := false) -> void:
	var size: Vector3 = car.spec.size
	var velocity: Vector3 = car.velocity
	var speed := velocity.length()
	var rolling := smoothstep(2.0,18.0,speed)
	var fast := smoothstep(6.0,89.0,speed)
	var rush := high_speed(speed)
	var pose: Transform3D = car.global_transform
	var body_yaw := atan2(pose.basis.z.x,pose.basis.z.z)
	if backing: body_yaw += PI
	var travel_yaw := lerp_angle(body_yaw,atan2(-velocity.x,-velocity.z),rolling)
	# Sight a point along the driven lane. A chord sees the exit of a bend
	# without pointing across the infield at the tangent beyond the corner.
	var ahead := clampf(2.1*speed,9.0,142.0)
	var future_lane := clampf(lane+lane_speed*0.50,-5.3,5.3)
	var sight: Vector3 = road.point(station+direction*ahead,future_lane)-pose.origin
	if turning: sight = -pose.basis.z*ahead
	var yaw := lerp_angle(travel_yaw,atan2(-sight.x,-sight.z),0.84*rolling)
	var longitudinal := (speed-previous_speed)/dt if dt>0.0 and not snap else 0.0
	previous_speed = speed
	var target := Vector3(yaw,clampf(side_load*0.046,-0.65,0.65),clampf(longitudinal*0.055,-0.68,0.48))
	if snap:
		arm = target
		arm_rate = Vector3.ZERO
	else:
		# Exact critically damped step for a held target. Brake and countersteer
		# change force immediately; the boom itself retains velocity.
		var error := arm-target
		error.x = angle_difference(target.x,arm.x)
		var omega := Vector3(8.8,8.0,7.3)
		var slope := arm_rate+omega*error
		var decay := Vector3(exp(-omega.x*dt),exp(-omega.y*dt),exp(-omega.z*dt))
		arm = target+(error+slope*dt)*decay
		arm_rate = (arm_rate-omega*slope*dt)*decay

	var back := Vector3(sin(arm.x),0,cos(arm.x))
	var right := Vector3(back.z,0,-back.x)
	# Drop closer to the road as the lens opens. Move forward with it to
	# keep the rear tyres large enough to read a slide against the markings.
	var reach := 0.49*size.z+1.50*size.x+0.38*fast-0.64*rush+arm.z
	var desired := pose.origin+back*reach+right*arm.y
	# Constrain the boom in the local road cross-section. The outside edge
	# of a banked bend and the tunnel wall are at different world heights.
	var road_back: Vector3 = road.road_basis(station,lane).z
	var eye_s := station-(desired-pose.origin).dot(road_back)/road.metres_per_station(station,lane)
	if road.is_circuit: eye_s = fposmod(eye_s,road.length)
	var bed: Vector3 = road.point(eye_s)
	var across: Vector3 = road.road_basis(eye_s).x
	var flat := Vector3(across.x,0,across.z)
	var eye_lane := (desired-bed).dot(flat)/flat.length_squared()
	if absf(eye_lane)>road.WIDTH-0.9:
		var limit: float = road.barrier_face(eye_s,signf(eye_lane))-0.38
		eye_lane = clampf(eye_lane,-limit,limit)
		desired.x = bed.x+across.x*eye_lane
		desired.z = bed.z+across.z*eye_lane
	desired.y = road.point(eye_s,eye_lane).y+size.y+0.56+0.21*fast-0.48*rush-0.20*arm.z
	# Swing up at a fixed radius when a following car fills the normal
	# view. Simply shortening the boom cuts off the boot and rear wheels.
	var pivot := pose.origin+Vector3.UP*(0.62*size.y)
	var boom := desired-pivot
	var side_axis := Vector3(boom.z,0,-boom.x).normalized()
	var bumper := -size.z if backing else size.z
	var visible_tail := pose*Vector3(0,0.31*size.y,bumper*0.42)
	var half_tail := pose.basis.x*(0.40*size.x)
	var required := Vector2.ZERO
	for actor in fleet:
		if absf(float(actor.s)-station)<16.0:
			required = required.max(_lift(actor.node.global_transform,Vector3(actor.w,actor.height,actor.l),pivot,boom,side_axis,visible_tail,half_tail))
	for rival in rivals:
		if absf(road.station_gap(station,rival.s))>=16.0: continue
		var rival_size: Vector3 = rival.spec.size
		required = required.max(_lift(rival.global_transform,rival_size*Vector3(0.5,1.0,0.5),pivot,boom,side_axis,visible_tail,half_tail))
	var target_lift := lerpf(required.x,required.y,0.70)
	if snap:
		lift_angle = target_lift
		lift_rate = 0.0
	else:
		var omega := 14.0 if target_lift>lift_angle else 5.7
		var error := lift_angle-target_lift
		var slope := lift_rate+omega*error
		var decay := exp(-omega*dt)
		var next := target_lift+(error+slope*dt)*decay
		lift_rate = (lift_rate-omega*slope*dt)*decay
		lift_angle = maxf(required.x,next)
		if next<required.x: lift_rate = maxf(0.0,lift_rate)
	eye = pivot+boom.rotated(side_axis,-lift_angle)

	fov = lerpf(59.5,73.0,fast)+8.0*rush+3.0*arm.z
	var subject := pose.origin+Vector3.UP*(size.y*0.49)
	var to_subject := subject-eye
	var aim := lerp_angle(arm.x,atan2(-to_subject.x,-to_subject.z),lerpf(0.45,1.0,smoothstep(0.04,0.55,lift_angle)))
	# Trim the optical axis into the exit while keeping room for the visible
	# rear quarter on the other side. Hold a level horizon across wheel hits.
	var turn := angle_difference(travel_yaw,arm.x)
	aim += clampf(0.085*turn,-0.035,0.035)
	var forward := Vector3(-sin(aim),0,-cos(aim))
	# Keep both the nearest bumper corner and the road two seconds ahead in
	# frame. A high arm can otherwise trade a clear car for a view of tarmac.
	var lower := PI*0.5
	for side: float in [-1,1]:
		var sill := pose*Vector3(side*size.x*0.48,0.10,bumper*0.50)-eye
		lower = minf(lower,atan2(sill.y,sill.dot(forward)))
	var exit_ray := pose.origin+sight-eye
	var upper := atan2(exit_ray.y,exit_ray.dot(forward))
	var lens := tan(deg_to_rad(fov*0.5))
	const TOP := 0.64 # upper marker at 18% of the frame
	const BOTTOM := 0.85 # lower marker at 92.5%
	var span := upper-lower
	if span>atan(TOP*lens)+atan(BOTTOM*lens):
		# Solve atan(TOP*lens)+atan(BOTTOM*lens) = angular span.
		var a := (TOP+BOTTOM)*cos(span)
		var b := sin(span)
		lens = 2.0*b/(a+sqrt(a*a+4.0*TOP*BOTTOM*b*b))
		fov = rad_to_deg(2.0*atan(lens))
	var pitch := atan2(to_subject.y,to_subject.dot(forward))+atan(0.215*lens)
	pitch = clampf(pitch,upper-atan(TOP*lens),lower+atan(BOTTOM*lens))
	focus = eye+(forward*cos(pitch)+Vector3.UP*sin(pitch))*16.0

func _lift(pose: Transform3D, size: Vector3, pivot: Vector3, boom: Vector3, axis: Vector3,
		tail: Vector3, half_tail: Vector3) -> Vector2:
	# Solve in the obstacle's own frame, including road grade and yaw.
	var inverse := pose.affine_inverse()
	var base := inverse*pivot
	var arm_local := inverse.basis*boom
	var pivot_axis := inverse.basis*axis
	var left := inverse*(tail-half_tail)
	var right := inverse*(tail+half_tail)
	var hull := AABB(Vector3(-size.x,0,-size.z),size*Vector3(2,1,2))
	if size.y>2.5:
		# The freight cab sits below the cargo box. Include its sloped air
		# deflector behind the windscreen, clear of the lower front face.
		var cab := hull
		cab.size.z = 1.05
		cab.size.y = 2.57
		hull.position.z += cab.size.z
		hull.size.z -= cab.size.z
		return _over_box(cab,base,arm_local,pivot_axis,left,right).max(_over_box(hull,base,arm_local,pivot_axis,left,right))
	return _over_box(hull,base,arm_local,pivot_axis,left,right)

func _over_box(box: AABB, pivot: Vector3, boom: Vector3, axis: Vector3, left: Vector3, right: Vector3) -> Vector2:
	var soft := box.grow(0.56)
	if not _occluded(soft,left,right,pivot+boom): return Vector2.ZERO
	var hard := box.grow(0.18)
	var result := Vector2.ZERO
	for edge in 2:
		var envelope := hard if edge==0 else soft
		var lo := result.x
		if not _occluded(envelope,left,right,pivot+boom.rotated(axis,-lo)):
			result[edge] = lo
			continue
		var hi := 1.06 # leaves headroom below the portal soffit
		for i in 8:
			var mid := 0.5*(lo+hi)
			if _occluded(envelope,left,right,pivot+boom.rotated(axis,-mid)): lo = mid
			else: hi = mid
		result[edge] = hi
	return result

func _occluded(box: AABB, left: Vector3, right: Vector3, eye_at: Vector3) -> bool:
	return box.intersects_segment(left,eye_at)!=null or box.intersects_segment(right,eye_at)!=null
