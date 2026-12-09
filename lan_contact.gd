extends RefCounted
## Resolve each pair once in a common road frame, using the same swept bumper hulls
## and impulse law as traffic. Extra passes separate piles of cars against a rail.
const Driver = preload("res://lan_driver.gd")
const Impact = preload("res://fleet_impact.gd")
var impact := Impact.new()
var last_touch := {}

func advance(drivers: Dictionary, tick: int, dt: float) -> void:
	for key in last_touch.keys():
		if tick-int(last_touch[key])>8: last_touch.erase(key)
	var ids := drivers.keys()
	ids.sort()
	for pass_index in 12:
		var touching := false
		for i in ids.size():
			for j in range(i+1,ids.size()):
				var pair := Vector2i(ids[i],ids[j])
				if _pair(drivers[pair.x],drivers[pair.y],pair,tick,dt,pass_index==0):
					touching = true
		if not touching: break

func _pair(a: Driver, b: Driver, pair: Vector2i, tick: int, dt: float, sweep: bool) -> bool:
	var road := a.track
	var gap := road.station_gap(b.route_s,a.route_s)
	var reach := a.rail.radius+b.rail.radius
	# Include either car's travel so fast motion cannot skip the narrow phase.
	var travel_bound := absf(a.race_station-a.previous_station)+absf(b.race_station-b.previous_station)
	if absf(gap)>reach*2.0+travel_bound: return false
	var basis := road.road_basis(b.route_s,b.lateral)
	var offset := _road_vector(road.point(a.route_s,a.lateral)-road.point(b.route_s,b.lateral),basis)
	var travel := Vector2.ZERO
	if sweep:
		var old_delta := road.point(a.previous_station,a.previous_lane)-road.point(b.previous_station,b.previous_lane)
		travel = offset-_road_vector(old_delta,basis)
	var bearing := angle_difference(road.heading_at(b.route_s),road.heading_at(a.route_s))
	var yaw_a := a.heading_offset+a.axle_slip.angle-bearing
	var yaw_b := b.heading_offset+b.axle_slip.angle
	if not impact.find(a.rail.hull,yaw_a,b.rail.hull,yaw_b,offset,travel,a.rail.cg,dt): return false
	impact.other_arm -= Vector2(0,b.rail.cg).rotated(-yaw_b)
	var va := Vector2(a.lateral_v,a.speed_value*cos(a.heading_offset))
	var vb := Vector2(b.lateral_v,b.speed_value*cos(b.heading_offset))
	impact.solve(va.rotated(bearing),a.axle_slip.rate,vb,b.axle_slip.rate,
		a.rail.mass,a.rail.mass*a.rail.yaw_inertia,b.rail.mass,b.rail.mass*b.rail.yaw_inertia)
	var share := b.rail.mass/(a.rail.mass+b.rail.mass)
	var push := impact.normal*(impact.depth+0.001)
	var first := not last_touch.has(pair)
	last_touch[pair] = tick
	var blocked_a := _apply(a,(push*share).rotated(-bearing),impact.impulse.rotated(-bearing),
		impact.player_arm.rotated(-bearing),va,first,dt)
	var blocked_b := _apply(b,-push*(1.0-share),-impact.impulse,impact.other_arm,vb,first,dt)
	# A rail can absorb the position correction for one shell. Move its partner
	# the remaining distance so a side impact cannot trap two bodies in one lane.
	if not is_zero_approx(blocked_a):
		b.lateral = b.rail.limit_lane(road,b.route_s,b.lateral-blocked_a*cos(bearing),yaw_b)
	if not is_zero_approx(blocked_b):
		a.lateral = a.rail.limit_lane(road,a.route_s,a.lateral-blocked_b*cos(bearing),yaw_a+bearing)
	return true

func _road_vector(delta: Vector3, basis: Basis) -> Vector2:
	return Vector2(delta.dot(basis.x),-delta.dot(basis.z))

func _apply(driver: Driver, shift: Vector2, impulse: Vector2, arm: Vector2, velocity: Vector2,
		first: bool, dt: float) -> float:
	var angle := driver.heading_offset+driver.axle_slip.angle
	var kick := impulse/driver.rail.mass
	driver.set_station(driver.race_station+shift.y/driver.track.metres_per_station(driver.route_s,driver.lateral))
	var after := velocity+kick
	after.y = maxf(0.0,after.y)
	var wanted_lane := driver.lateral+shift.x
	driver.resolve_contact({"x":wanted_lane,"motion":after,
		"yaw_kick":(arm.y*kick.x-arm.x*kick.y)/driver.rail.yaw_inertia},velocity,angle)
	var strength := impact.normal_impulse/driver.rail.mass
	if first:
		driver.hit_count += 1
		driver.contact_sound.x = maxf(driver.contact_sound.x,smoothstep(0.08,9.0,strength))
	if first or impact.rubbing_work>0.0:
		driver.contact_patch = arm.rotated(angle)+Vector2(0,driver.rail.cg)
		driver.contact_sound.z = impact.sliding_speed
	var friction := smoothstep(0.65,110.0,impact.rubbing_work/(driver.rail.mass*dt))
	driver.contact_sound.y = minf(1.0,driver.contact_sound.y+friction*(1.0-exp(-dt*26.0)))
	driver.contact_load += Vector2(-kick.x,kick.y)*(1.0-exp(-dt*20.0))/dt
	return wanted_lane-driver.lateral
