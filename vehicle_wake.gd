extends RefCounted
## Air carried downstream by moving vehicles. A short world-space trail follows
## the actual path through bends, lane changes and the circuit's lap seam.
const STEP := 0.08
const COUNT := 33
const LIFE := 2.4
const WIND := preload("res://port_sunlight.gd").WIND
const ROOFS := [1.50, 1.83, 3.005]

class Trail:
	var origins := PackedVector3Array()
	var speeds := PackedFloat32Array()
	var winds := PackedVector3Array()
	var times := PackedFloat64Array()
	var directions := PackedVector3Array()
	var newest := -1
	var count := 0

	func _init():
		origins.resize(COUNT)
		speeds.resize(COUNT)
		winds.resize(COUNT)
		times.resize(COUNT)
		directions.resize(COUNT)

	func section(i: int, age: float) -> Vector3:
		# Entrained air initially follows the body, then relaxes toward the
		# ambient crosswind. Shelter is local to the parcel at release.
		var carry := 0.44*(1.0-exp(-age/0.44))
		return origins[i]+directions[i]*(0.32*speeds[i]*carry)+winds[i]*(age-carry)

	func measure(clock: float, rear: Vector3, direction: Vector3, right: Vector3,
			speed: float, wind: Vector3, radius: Vector2, probe: Vector3, half_span: Vector3) -> Vector4:
		if count>0:
			var dt := clock-times[newest]
			if dt<0.0 or dt>2.0*STEP or origins[newest].distance_to(rear)>maxf(2.5,speed*dt*1.6+0.5):
				count = 0
		if count==0 or clock-times[newest]>=STEP:
			newest = (newest+1)%COUNT
			origins[newest] = rear
			speeds[newest] = speed
			winds[newest] = wind
			times[newest] = clock
			directions[newest] = direction
			count = mini(count+1,COUNT)
		var behind := (rear-probe).dot(direction)
		if behind<0.0 or behind>150.0 or rear.distance_squared_to(probe)>22500.0:
			return Vector4.ZERO
		var head := rear
		var recent := 0.0
		var head_speed := speed
		var head_forward := direction
		for k in count:
			var i := posmod(newest-k,COUNT)
			var age := clock-times[i]
			if age>LIFE: break
			var tail := section(i,age)
			var axis := tail-head
			var length_sq := axis.length_squared()
			if length_sq>0.0001:
				var station := (probe-head).dot(axis)/length_sq
				if station>=0.0 and station<=1.0:
					var t := lerpf(recent,age,station)
					var v := lerpf(head_speed,speeds[i],station)
					var center := head+axis*station
					var along := head_forward.lerp(directions[i],station).normalized()
					var up := right.cross(along).normalized()
					var across := along.cross(up)
					var gap := maxf(0.0,behind)
					var spread := sqrt(gap+1.0)-1.0
					var width := radius.x+0.12*spread
					var height := radius.y+0.06*spread
					var y := (probe-center).dot(up)/height
					var recovery := (1.0-smoothstep(1.65,LIFE,t))/(1.0+gap/(12.0*radius.y))
					var deficit := 0.54*v*recovery*exp(-0.74*y*y)*smoothstep(2.0,9.0,v)
					var x := (probe-center).dot(across)
					var dx := half_span.dot(across)
					var left := (x-dx)/width
					var right_x := (x+dx)/width
					var core_l := exp(-0.86*left*left*left*left)
					var core_r := exp(-0.86*right_x*right_x*right_x*right_x)
					# The pressure fluctuation peaks where fast air shears past the core.
					return deficit*Vector4(core_l,core_r,4.0*core_l*(1.0-core_l),4.0*core_r*(1.0-core_r))
			head = tail
			recent = age
			head_speed = speeds[i]
			head_forward = directions[i]
		return Vector4.ZERO

var trails: Dictionary = {}
var pressure := Vector2.ONE # dynamic pressure relative to the same car in clear air
var shear := Vector2.ZERO
var tow := 0.0

func clear() -> void:
	trails.clear()
	pressure = Vector2.ONE
	shear = Vector2.ZERO
	tow = 0.0

func advance(dt: float, clock: float, car, traffic, rivals: Array, station: float, speed: float) -> void:
	var road = traffic.track
	var pose: Transform3D = car.global_transform
	var probe := pose*Vector3(0,0.70*float(car.spec.size.y),-0.18*float(car.spec.size.z))
	var span := pose.basis.x*(0.39*float(car.spec.size.x))
	var flow := Vector4.ZERO
	var draft := 0.0
	for row in traffic.active:
		if absf(float(row.s)-station)>165.0: continue
		var sample := _sample(row.slot,clock,row.node.global_transform,row.s,row.speed,row.l,Vector2(row.w,0.5*float(row.height)),road,probe,span)
		flow = flow.max(sample)
	for rival in rivals:
		if absf(road.station_gap(station,rival.s))>=165.0: continue
		var size: Vector3 = rival.spec.size
		var sample := _sample(-1-rival.car_index,clock,rival.global_transform,rival.s,rival.pace,0.5*size.z,Vector2(size.x,size.y)*0.5,road,probe,span)
		flow = flow.max(sample)
		draft = maxf(draft,0.5*(sample.x+sample.y))
	var fraction := Vector2(flow.x,flow.y)/maxf(1.0,speed)
	var air := Vector2.ONE-fraction.clamp(Vector2.ZERO,Vector2(0.82,0.82))
	var relax := 1.0-exp(-dt/0.085)
	pressure = pressure.lerp(air*air,relax)
	var pull := smoothstep(0.035,0.21,draft/maxf(speed,1.0))*smoothstep(27.0,48.0,speed)
	tow = lerpf(tow,pull,1.0-exp(-dt*5.0))
	shear = shear.lerp((Vector2(flow.z,flow.w)/maxf(speed,1.0)).clamp(Vector2.ZERO,Vector2.ONE),relax)

func _sample(slot: int, clock: float, pose: Transform3D, s: float, speed: float, length: float,
		radius: Vector2, road, probe: Vector3, span: Vector3) -> Vector4:
	if not trails.has(slot): trails[slot] = Trail.new()
	if road.is_circuit: s = fposmod(s,road.length)
	var exposure := 1.0-smoothstep(road.tunnel_start,road.tunnel_start+5.0,s)*(1.0-smoothstep(road.tunnel_end-5.0,road.tunnel_end,s))
	var wind := Vector3(WIND.x,0,WIND.y)*exposure
	return trails[slot].measure(clock,pose*Vector3(0,radius.y,length),-pose.basis.z,pose.basis.x,
		speed,wind,radius,probe,span)
