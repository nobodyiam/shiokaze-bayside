extends RefCounted
## Large drops on the windscreen. Positions and speeds are in glass-tangent
## metres. For a common contact angle, volume is proportional to radius cubed.
const Shape = preload("res://windscreen_shape.gd")
const LOW := Vector2(-0.74,-0.05)
const SPAN := Vector2(1.48,0.68)
const ORIGIN := Vector3(0,0.816,-0.437)
const RISE := Vector3(0,0.611162,0.791505)
const CELL := 0.016
const COLS := 93
const ROWS := 43
const LIMIT := 1100
const TRAIL_LIMIT := 580
const BLADE_BINS := 12
# Integral of the pinned radii cubed, per square metre of wet glass.
const PINNED_VOLUME := 15200.0
const COWL := -0.025
const PARK := 0.014
const SWEEP := 1.750

class Bead:
	var p := Vector2.ZERO
	var previous := Vector2.ZERO
	var velocity := Vector2.ZERO
	var radius := 0.001
	var volume := 1.0
	var pinning := 1.0
	var blade := -1
	var station := 0.0
	var edge := Vector2.ZERO
	var dead := false
	var trail_start := Vector2.ZERO

class Trail:
	var start := Vector2.ZERO
	var end := Vector2.ZERO
	var width := 0.001
	var remaining := 0.0
	var lifetime := 1.0

var domain := Rect2(LOW,SPAN)
var grid := Vector2i(COLS,ROWS)
var aperture := PackedVector2Array()
var impacts := PackedVector4Array()
var beads: Array[Bead] = []
var rng := RandomNumberGenerator.new()
var trails: Array[Trail] = []
var reservoir := PackedFloat64Array()
var shed_volume := 0.0
var influx := 0.0
var spray_influx := Vector2.ZERO
var spray_rng := RandomNumberGenerator.new()
var seed_film := true
var heads := PackedInt32Array()
var links := PackedInt32Array()

func _init() -> void:
	reservoir.resize(2*BLADE_BINS)
	heads.resize(ROWS*COLS)
	links.resize(LIMIT)
	reset()

func reset() -> void:
	impacts.clear()
	beads.clear()
	trails.clear()
	reservoir.fill(0.0)
	rng.seed = 827021
	spray_rng.seed = 77351
	spray_influx = Vector2.ZERO
	influx = 0.0
	shed_volume = 0.0
	seed_film = true

func deposit(at: Vector2, radius: float, pin := -1.0) -> Bead:
	var bead := Bead.new()
	bead.p = at
	bead.previous = at
	bead.trail_start = at
	bead.radius = radius
	bead.volume = pow(radius*1000.0,3.0)
	bead.pinning = pin if pin>0.0 else rng.randf_range(0.78,1.26)
	beads.append(bead)
	return bead

func fit_glass(surface: Array) -> void:
	var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	var points := PackedVector2Array()
	for i in vertices.size():
		var v := vertices[i]
		var n := normals[i]
		if v.z<0.108 and absf(n.x)<0.36 and absf(n.y)>0.53:
			points.append(Vector2(v.x,(v-ORIGIN).dot(RISE)))
	aperture = Geometry2D.convex_hull(points)

func fit_shape(shape: Shape) -> void:
	domain = shape.bounds
	aperture = shape.aperture
	grid = Vector2i((domain.size/CELL).ceil())+Vector2i.ONE
	heads.resize(grid.x*grid.y)

func on_glass(p: Vector2) -> bool:
	return domain.has_point(p) and (aperture.is_empty() or Geometry2D.is_point_in_polygon(p,aperture))

func _rain(count: int, duration := 0.0) -> void:
	for i in mini(count,LIMIT-beads.size()):
		var p := domain.position+Vector2(rng.randf(),rng.randf())*domain.size
		var r := 0.00085+0.00195*pow(rng.randf(),2.6)
		if on_glass(p):
			deposit(p,r)
			if duration>0.0:
				impacts.append(Vector4(p.x,p.y,r*1000.0,duration*(i+rng.randf())/count))

func _spray(dt: float, flux: Vector2) -> void:
	# Fine droplets accumulate quietly on the exposed half of the glass.
	# Each resolved bead represents many droplets coalescing on the pane.
	spray_influx += dt*flux*116.0
	for half in 2:
		var count := floori(spray_influx[half])
		spray_influx[half] -= count
		for i in mini(count,LIMIT-beads.size()):
			# Linearly interpolate the two capture areas over the curved pane.
			# Their densities add to a uniform distribution in an even cloud.
			var u := spray_rng.randf()
			var x := 0.5*u if u<0.5 else 0.75-0.5*sqrt(2.0*(1.0-u))
			var p := domain.position+Vector2(x if half==0 else 1.0-x,spray_rng.randf())*domain.size
			if on_glass(p):
				var r := spray_rng.randf_range(0.00052,0.00116)
				deposit(p,r,spray_rng.randf_range(0.78,1.26))

static func angle(phase: float) -> float:
	return lerpf(PARK,SWEEP,0.5-0.5*cos(PI*phase))

static func on_blade(shape: Vector4, r: float, theta: float, offset := 0.0) -> Vector2:
	var radial := Vector2(-cos(theta),sin(theta))
	return Vector2(shape.x,COWL)+radial*r+Vector2(radial.y,-radial.x)*(shape.y+offset)

func advance(dt: float, incident: float, speed: float, film: float,
		old_phase: float, phase: float, blades: Array[Vector4],
		previous_rain := 0.0, history := Vector4.ZERO, spray := Vector2.ZERO, pressure := Vector2.ONE) -> void:
	impacts.clear()
	if seed_film:
		_rain(roundi(320.0*film))
		seed_film = false
	if dt<=0.0:
		return
	influx += incident*dt*122.0
	var arriving := floori(influx)
	influx -= arriving
	_rain(arriving,dt)
	if not spray.is_zero_approx():
		_spray(dt,spray)
	if incident<0.001 and spray.is_zero_approx():
		# Diffusion-limited evaporation approximately follows a radius-squared
		# law. It matters for parked glass over minutes, not for a tunnel light.
		for bead in beads:
			var r2 := bead.radius*bead.radius-0.0000000035*dt
			bead.dead = r2<=0.00000006
			bead.radius = sqrt(maxf(0.00000001,r2))
			bead.volume = pow(bead.radius*1000.0,3.0)
	var start := angle(old_phase)
	var end := angle(phase)
	var returning := old_phase<1.0 and phase>=1.0
	if absf(end-start)>0.00001:
		_collect(blades,start,end,old_phase,previous_rain,history,film)
	_weather_trails(dt,blades,start,end)
	# Split at the reversal so water actually travels to the end of the outward stroke.
	if returning and phase>1.0:
		var first := dt*(1.0-old_phase)/(phase-old_phase)
		_step(first,speed,start,SWEEP,true,blades,true,pressure)
		_step(dt-first,speed,SWEEP,end,false,blades,false,pressure)
	else:
		_step(dt,speed,start,end,returning or (phase>=2.0 and old_phase<2.0),blades,true,pressure)
	_merge()
	_strip_large_drops(speed,pressure)

static func _angle_at(p: Vector2, shape: Vector4) -> Vector2:
	var d := p-Vector2(shape.x,COWL)
	var r2 := d.length_squared()-shape.y*shape.y
	if r2<shape.z*shape.z or r2>shape.w*shape.w:
		return Vector2(-1,0)
	var r := sqrt(r2)
	return Vector2(atan2(d.y,-d.x)-atan2(shape.y,r),r)

static func _since_pass(p: Vector2, blades: Array[Vector4], cycle: float, rain: float, history: Vector4) -> float:
	var age := INF
	for shape in blades:
		var theta := _angle_at(p,shape).x
		if theta<PARK or theta>SWEEP: continue
		var phase := acos(clampf(1.0-2.0*(theta-PARK)/(SWEEP-PARK),-1.0,1.0))/PI
		var then := lerpf(history.w,history.z,phase)
		if cycle>0.0 and phase<=cycle:
			if cycle<=1.0:
				then = lerpf(history.x,rain,phase/cycle)
			elif 2.0-phase<=cycle:
				then = lerpf(history.y,rain,(1.0-phase)/(cycle-1.0))
			else:
				then = lerpf(history.x,history.y,phase)
		age = minf(age,maxf(0.0,rain-then))
	return age

func _collect(blades: Array[Vector4], start: float, end: float, cycle: float,
		rain: float, history: Vector4, film: float) -> void:
	for i in blades.size():
		var shape := blades[i]
		var dr := (shape.w-shape.z)/BLADE_BINS
		for bin in BLADE_BINS:
			var r := shape.z+(bin+0.5)*dr
			var mid := on_blade(shape,r,0.5*(start+end))
			var age := _since_pass(mid,blades,cycle,rain,history)
			# Fraction of the independently seeded pin sites hit since either
			# rubber last passed. Neighbouring blades share the overlap.
			var filled := clampf((age-0.045)/0.84,0.0,1.0)*smoothstep(0.02,0.82,film)
			var k := i*BLADE_BINS+bin
			reservoir[k] += absf(end-start)*r*dr*filled*PINNED_VOLUME
			# Small amounts cling to the rubber and join the next collected cap.
			if reservoir[k]>=13.5 and beads.size()<LIMIT and on_glass(mid):
				var station := r+rng.randf_range(-0.38,0.38)*dr
				var bead := deposit(on_blade(shape,station,start),0.001*pow(reservoir[k],1.0/3.0))
				bead.blade = i
				bead.station = station
				reservoir[k] = 0.0

static func _crossed(before: Vector2, after: Vector2, shape: Vector4, first: Vector2, last: Vector2, direction: float) -> bool:
	var pivot := Vector2(shape.x,COWL)
	var d := after-pivot
	var r2 := d.length_squared()-shape.y*shape.y
	return r2>=shape.z*shape.z and r2<=shape.w*shape.w \
		and ((before-pivot).dot(first)-shape.y)*direction>=0.0 and (d.dot(last)-shape.y)*direction<=0.0 \
		and d.dot(Vector2(-last.y,last.x))>0.0

func _weather_trails(dt: float, blades: Array[Vector4], start: float, end: float) -> void:
	var kept := 0
	var first := Vector2(sin(start),cos(start))
	var last := Vector2(sin(end),cos(end))
	for trace in trails:
		trace.remaining -= dt
		if trace.remaining<=0.0: continue
		if absf(end-start)>0.00001:
			for shape in blades:
				var middle := (trace.start+trace.end)*0.5
				if _crossed(middle,middle,shape,first,last,signf(end-start)):
					trace.remaining = 0.0
					break
		if trace.remaining>0.0:
			trails[kept] = trace
			kept += 1
	trails.resize(kept)

func _leave_trail(bead: Bead) -> void:
	var distance := bead.p.distance_to(bead.trail_start)
	if distance<0.025: return
	if bead.radius>0.00195 and trails.size()<TRAIL_LIMIT:
		var mark := Trail.new()
		mark.start = bead.trail_start
		mark.end = bead.p
		mark.width = bead.radius*0.49
		mark.lifetime = rng.randf_range(0.32,0.64)
		mark.remaining = mark.lifetime
		# A shallow ribbon with mean thickness 16 micrometres. Cap volume
		# and the equivalent volume left behind use the same units.
		bead.volume = maxf(0.00001,bead.volume-distance*mark.width*16000.0)
		bead.radius = 0.001*pow(bead.volume,1.0/3.0)
		trails.append(mark)
	bead.trail_start = bead.p

func _step(dt: float, speed: float, start: float, end: float, release: bool,
		blades: Array[Vector4], save_previous: bool, pressure := Vector2.ONE) -> void:
	var turn := end-start
	var first := Vector2(sin(start),cos(start))
	var last := Vector2(sin(end),cos(end))
	var spin := turn/maxf(dt,0.00001)
	var headwind := 0.00018*speed*speed
	var fraction := 1.0-exp(-dt*12.0)
	for bead in beads:
		if save_previous:
			bead.previous = bead.p
		if bead.blade<0:
			# Contact-line hysteresis pins small beads. Larger drops run down at
			# rest and are stripped toward the roof in a strong headwind.
			var local_pressure := lerpf(pressure.x,pressure.y,clampf((bead.p.x-domain.position.x)/domain.size.x,0,1))
			var pull := (headwind*local_pressure-0.091)*bead.radius*1000.0
			var threshold := 0.115*bead.pinning
			var travel := signf(pull)*maxf(0.0,absf(pull)-threshold)
			var flow := Vector2(0.38*bead.p.x*maxf(0.0,travel),travel)
			bead.velocity = bead.velocity.lerp(flow.limit_length(0.85),fraction)
			var from := bead.p
			bead.p += bead.velocity*dt
			if absf(turn)>0.00001:
				for i in blades.size():
					var shape := blades[i]
					if _crossed(from,bead.p,shape,first,last,signf(turn)):
						var d := bead.p-Vector2(shape.x,COWL)
						bead.station = sqrt(d.length_squared()-shape.y*shape.y)
						bead.blade = i
						break
		if bead.blade>=0:
			var shape := blades[bead.blade]
			var outflow := 0.015+0.024*spin*spin*bead.station
			bead.station = minf(shape.w+bead.radius,bead.station+dt*outflow)
			var radial := Vector2(-cos(end),sin(end))
			var lead := Vector2(radial.y,-radial.x)
			bead.edge = radial
			bead.p = on_blade(shape,bead.station,end,signf(turn)*(0.003+minf(0.0016,bead.radius)))
			bead.velocity = radial*outflow+lead*spin*bead.station
			bead.trail_start = bead.p
			if release or bead.station>=shape.w:
				bead.blade = -1
		if bead.blade<0:
			_leave_trail(bead)
		bead.dead = bead.dead or not on_glass(bead.p)

func _merge() -> void:
	heads.fill(-1)
	var kept := 0
	for i in beads.size():
		var a := beads[i]
		if a.dead:
			continue
		var cell := Vector2i((a.p-domain.position)/CELL)
		var merged := false
		for y in range(maxi(cell.y-1,0),mini(cell.y+2,grid.y)):
			for x in range(maxi(cell.x-1,0),mini(cell.x+2,grid.x)):
				var j := heads[y*grid.x+x]
				while j>=0:
					var b := beads[j]
					var reach := a.radius+b.radius
					if b.p.distance_squared_to(a.p)<reach*reach:
						var weight := a.volume/(a.volume+b.volume)
						b.p = b.p.lerp(a.p,weight)
						b.previous = b.previous.lerp(a.previous,weight)
						b.velocity = b.velocity.lerp(a.velocity,weight)
						b.volume += a.volume
						b.radius = 0.001*pow(b.volume,1.0/3.0)
						if b.blade<0 and a.blade>=0:
							b.blade = a.blade
							b.station = a.station
							b.edge = a.edge
						merged = true
						break
					j = links[j]
				if merged: break
			if merged: break
		if not merged:
			beads[kept] = a
			var slot := cell.y*grid.x+cell.x
			links[kept] = heads[slot]
			heads[slot] = kept
			kept += 1
	beads.resize(kept)


func _strip_large_drops(speed: float, pressure := Vector2.ONE) -> void:
	# Dynamic pressure grows with the square of the boundary-layer air speed.
	# Surface tension holds a larger ridge against the rubber than on open glass.
	var air_sq := maxf(0.0289*speed*speed,0.01)
	var original_count := beads.size()
	for i in original_count:
		var bead := beads[i]
		var local_pressure := lerpf(pressure.x,pressure.y,clampf((bead.p.x-domain.position.x)/domain.size.x,0,1))
		var free_radius := clampf(0.30/maxf(0.01,air_sq*local_pressure),0.00225,0.0045)
		var limit := free_radius*(1.29 if bead.blade>=0 else 1.0)
		if bead.radius<=limit: continue
		var retained := pow(limit*1000.0,3.0)
		var excess := bead.volume-retained
		bead.radius = limit
		bead.volume = retained
		var along := bead.edge if bead.edge!=Vector2.ZERO else bead.velocity.normalized()
		if along==Vector2.ZERO: along = Vector2.RIGHT
		var packets := mini(4,floori(excess/(retained*0.41)))
		var returned := 0.0
		for j in packets:
			var r := limit*0.68
			var d := limit*(2.45+2.25*floori(j/2.0))*(-1.0 if j%2==0 else 1.0)
			var pos := bead.p+along*d+Vector2(-along.y,along.x)*rng.randf_range(-r,r)
			if beads.size()<LIMIT and on_glass(pos):
				var daughter := deposit(pos,r)
				daughter.velocity = bead.velocity*0.53+along*signf(d)*0.065
				returned += daughter.volume
		shed_volume += excess-returned
