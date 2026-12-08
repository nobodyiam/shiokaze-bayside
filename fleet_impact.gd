extends RefCounted
## Convex bumper contact in the traffic vehicle's road frame (right, forward).
## Sweep translation during the tick. The two shells keep their impact heading.
var normal := Vector2.ZERO # outward, from the traffic car to the player
var depth := 0.0
var point := Vector2.ZERO
var player_arm := Vector2.ZERO
var other_arm := Vector2.ZERO
var impulse := Vector2.ZERO # N s, on the player
var normal_impulse := 0.0
var rubbing_work := 0.0
var sliding_speed := 0.0

static func _project(poly: PackedVector2Array, axis: Vector2) -> Vector2:
	var span := Vector2(INF,-INF)
	for p in poly:
		var d := axis.dot(p)
		span.x = minf(span.x,d)
		span.y = maxf(span.y,d)
	return span

# Adjacent edge normals advance monotonically around a convex outline.
# Walk from the last supporting vertex instead of projecting every tyre
# and bumper vertex again at each new axis.
static func _support(poly: PackedVector2Array, axis: Vector2, start: int) -> int:
	var i := start
	var next := (i+1)%poly.size()
	var dir := 1
	if poly[next].dot(axis)<=poly[i].dot(axis):
		dir = poly.size()-1
		next = (i+dir)%poly.size()
	while poly[next].dot(axis)>poly[i].dot(axis):
		i = next
		next = (i+dir)%poly.size()
	return i

static func _pose(hull: PackedVector2Array, angle: float, offset: Vector2) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	polygon.resize(hull.size())
	var basis := Transform2D(-angle,offset)
	for i in hull.size(): polygon[i] = basis*hull[i]
	return polygon

# Clip to the loaded strip of panel to find the shared bumper span.
static func _face(poly: PackedVector2Array, axis: Vector2, tangent: Vector2, plane: float) -> Vector2:
	var span := Vector2(INF,-INF)
	var previous := poly[-1]
	var prev_d := axis.dot(previous)-plane
	for p in poly:
		var d := axis.dot(p)-plane
		if d>=0.0:
			var u := tangent.dot(p)
			span = Vector2(minf(span.x,u),maxf(span.y,u))
		if (d>0.0)!=(prev_d>0.0):
			var u := tangent.dot(previous.lerp(p,prev_d/(prev_d-d)))
			span = Vector2(minf(span.x,u),maxf(span.y,u))
		previous = p
		prev_d = d
	return span

func find(player: PackedVector2Array, player_yaw: float, other: PackedVector2Array, other_yaw: float,
		offset: Vector2, travel: Vector2, cg: float, dt: float) -> bool:
	var a := _pose(player,player_yaw,offset)
	var b := _pose(other,other_yaw,Vector2.ZERO)
	var enter := -INF
	var leave := 1.0
	var entry_normal := Vector2.ZERO
	depth = INF
	for polygon: PackedVector2Array in [a,b]:
		var last := polygon[-1]
		var a_min := 0
		var a_max := 0
		var b_min := 0
		var b_max := 0
		for vertex in polygon:
			var edge := vertex-last
			last = vertex
			if edge.length_squared()<0.00000001: continue
			var axis := edge.orthogonal().normalized()
			a_min = _support(a,-axis,a_min)
			a_max = _support(a,axis,a_max)
			b_min = _support(b,-axis,b_min)
			b_max = _support(b,axis,b_max)
			var gap_low := axis.dot(b[b_min]-a[a_max])
			var gap_high := axis.dot(b[b_max]-a[a_min])
			var step := axis.dot(travel)
			if absf(step)>0.000001:
				var first := 1.0+minf(gap_low/step,gap_high/step)
				leave = minf(leave,1.0+maxf(gap_low/step,gap_high/step))
				if first>enter:
					enter = first
					entry_normal = -signf(step)*axis
				if enter>leave or leave<0.0: return false
			elif gap_low>0.0 or gap_high<0.0:
				return false
			var overlap := minf(-gap_low,gap_high)
			if overlap<depth:
				depth = overlap
				normal = axis if gap_high< -gap_low else -axis
	if enter>=0.0:
		normal = entry_normal
	elif depth<0.0:
		return false
	var player_plane := _project(a,normal).x
	var other_plane := _project(b,normal).y
	depth = maxf(0.0,other_plane-player_plane)
	var to_hit := travel*(clampf(enter,0.0,1.0)-1.0) if enter>=0.0 else Vector2.ZERO
	var tangent := normal.orthogonal()
	# A fast closing bumper loads its backing beam across a wider section
	# than the leading millimetres of a single trim facet.
	var band := clampf(0.018-0.009*travel.dot(normal)/dt,0.018,0.30)
	var aa := _face(a,-normal,tangent,-player_plane-band)+Vector2.ONE*tangent.dot(to_hit)
	var bb := _face(b,normal,tangent,other_plane-band)
	point = normal*other_plane+tangent*0.5*(maxf(aa.x,bb.x)+minf(aa.y,bb.y))
	player_arm = point-(offset+to_hit+Vector2(0,cg).rotated(-player_yaw))
	other_arm = point
	return true

# Clockwise yaw in right/forward coordinates gives (r.y, -r.x) at each arm.
func solve(player_v: Vector2, player_spin: float, other_v: Vector2, other_spin: float,
		player_mass: float, player_inertia: float, other_mass: float, other_inertia: float) -> void:
	var a := Vector2(player_arm.y,-player_arm.x)
	var b := Vector2(other_arm.y,-other_arm.x)
	var relative := player_v+player_spin*a-other_v-other_spin*b
	var inv_mass := 1.0/player_mass+1.0/other_mass
	var an := a.dot(normal)
	var bn := b.dot(normal)
	var closing := maxf(0.0,-relative.dot(normal))
	normal_impulse = closing*(1.0+0.07*smoothstep(0.5,6.0,closing))/(inv_mass+an*an/player_inertia+bn*bn/other_inertia)
	var tangent := normal.orthogonal()
	var at := a.dot(tangent)
	var bt := b.dot(tangent)
	var sliding := tangent.dot(relative)+normal_impulse*(at*an/player_inertia+bt*bn/other_inertia)
	var drag := clampf(-sliding/(inv_mass+at*at/player_inertia+bt*bt/other_inertia),-0.23*normal_impulse,0.23*normal_impulse)
	impulse = normal*normal_impulse+tangent*drag
	rubbing_work = absf(sliding*drag)
	sliding_speed = absf(sliding)
