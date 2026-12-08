extends "res://windscreen_rain.gd"
## Each chart uses coachwork Z (aft) and Y (up), in metres. The two
## windows occupy separate rows of the same normal map.
const MASK_STEP := 0.008
const BORDER := 0.032
var pane_bounds := Rect2()
var mask := PackedByteArray()
var mask_size := Vector2i.ZERO
var normal := PackedVector3Array([Vector3.LEFT,Vector3.RIGHT])
var pickup := Vector3.ZERO
var half_width := 0.7
var retained := Vector2.ZERO
var arrivals := Vector2.ZERO
var mist_arrivals := Vector2.ZERO
var impact_speed := Vector2.ZERO
var sources := PackedVector3Array()

func fit(mesh: Mesh) -> void:
	var layout: Dictionary = mesh.get_meta(&"door_rain_chart",{})
	if layout.is_empty():
		layout = _layout(mesh.surface_get_arrays(0))
		mesh.set_meta(&"door_rain_chart",layout)
	pane_bounds = layout.bounds
	mask = layout.mask
	mask_size = layout.size
	normal = layout.normals
	pickup = layout.centre
	half_width = layout.width
	sources = layout.sources
	domain = Rect2(pane_bounds.position,pane_bounds.size*Vector2(1,2))
	grid = Vector2i((domain.size/CELL).ceil())+Vector2i.ONE
	heads.resize(grid.x*grid.y)

static func _layout(arrays: Array) -> Dictionary:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sides := PackedInt32Array()
	var bounds := Rect2()
	var area := Vector2.ZERO
	var sums := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
	var centres := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
	for j in range(0,indices.size(),3):
		var a := points[indices[j]]
		var b := points[indices[j+1]]
		var c := points[indices[j+2]]
		var n := (normals[indices[j]]+normals[indices[j+1]]+normals[indices[j+2]]).normalized()
		if absf(n.x)<0.68 or absf(a.x)<0.4: continue
		var k := int(a.x>0)
		var weight := (b-a).cross(c-a).length()
		area[k] += weight
		sums[k] += n*signf(n.x*a.x)*weight
		centres[k] += (a+b+c)*(weight/3)
		if sides.is_empty(): bounds = Rect2(Vector2(a.z,a.y),Vector2.ZERO)
		sides.append(j)
		for p: Vector3 in [a,b,c]: bounds = bounds.expand(Vector2(p.z,p.y))
	bounds = bounds.grow(BORDER)
	var cells := Vector2i((bounds.size/MASK_STEP).ceil())
	var scale_px := Vector2(cells)/bounds.size
	var field := PackedByteArray()
	field.resize(2*cells.x*cells.y)
	# Rasterize only the real glazing. Painted pillars and the gap between
	# door and quarter light stop a moving drop at their rubber channels.
	for j in sides:
		var a3 := points[indices[j]]
		var b3 := points[indices[j+1]]
		var c3 := points[indices[j+2]]
		var a := (Vector2(a3.z,a3.y)-bounds.position)*scale_px
		var b := (Vector2(b3.z,b3.y)-bounds.position)*scale_px
		var c := (Vector2(c3.z,c3.y)-bounds.position)*scale_px
		var ab := b-a
		var ac := c-a
		var twice_area := ab.cross(ac)
		if absf(twice_area)<0.00001: continue
		var low := Vector2i(a.min(b).min(c).floor())
		var high := Vector2i(a.max(b).max(c).floor())
		var row_offset := cells.y if a3.x>0 else 0
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var d := Vector2(x+0.5,y+0.5)-a
				var u := d.cross(ac)/twice_area
				var v := ab.cross(d)/twice_area
				if u>=0 and v>=0 and u+v<=1:
					field[(row_offset+y)*cells.x+x] = 1
	for k in 2:
		centres[k] /= maxf(0.00001,area[k])
		sums[k] = sums[k].normalized()
	# Front and rear halves radiate from the glass, following the actual
	# sloping side wall. Area weighting ignores the mesh tessellation.
	var emitters := PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
	var weights := Vector4.ZERO
	for j in sides:
		var a := points[indices[j]]
		var b := points[indices[j+1]]
		var c := points[indices[j+2]]
		var mid := (a+b+c)/3.0
		var slot := 2*int(mid.x>0)+int(mid.z>bounds.get_center().x)
		var weight := (b-a).cross(c-a).length()
		weights[slot] += weight
		emitters[slot] += mid*weight
	for k in 4: emitters[k] /= maxf(0.00001,weights[k])
	return {"bounds":bounds,"mask":field,"size":cells,"normals":sums,
			"centre":(centres[0]+centres[1])*0.5,"width":0.5*(centres[1].x-centres[0].x),"sources":emitters}

func reset() -> void:
	super.reset()
	rng.seed = 187435
	arrivals = Vector2.ZERO
	mist_arrivals = Vector2.ZERO
	retained = Vector2.ZERO

func on_glass(p: Vector2) -> bool:
	if not domain.has_point(p): return false
	var cell := Vector2i((p-domain.position)/pane_bounds.size*Vector2(mask_size))
	return mask[cell.y*mask_size.x+cell.x]!=0

func _land(k: int, count: int, fine: bool, duration := 0.0) -> void:
	for i in mini(count,LIMIT-beads.size()):
		var p := pane_bounds.position+pane_bounds.size*Vector2(rng.randf(),k+rng.randf())
		if on_glass(p):
			var radius := rng.randf_range(0.00065,0.00155) if fine else 0.00090+0.0021*pow(rng.randf(),2.1)
			deposit(p,radius)
			if duration>0.0 and radius>0.00115:
				impacts.append(Vector4(p.x,p.y,radius*1000.0,duration*(i+rng.randf())/count))

func flow(dt: float, rain_rate: float, initial_film: float, air: Vector3, spray: Vector2, pressure: Vector2) -> void:
	impacts.clear()
	if seed_film:
		retained = Vector2.ONE*initial_film
		for k in 2: _land(k,roundi(190.0*initial_film),false)
		seed_film = false
	if dt<=0.0: return
	var drag := Vector2.ZERO
	var rain_velocity := air+Vector3.DOWN*6.2
	for k in 2:
		impact_speed[k] = maxf(0.0,-rain_velocity.dot(normal[k]))
		var direct := rain_rate*impact_speed[k]/6.2
		var cloud := spray[k]*(0.17+0.020*absf(air.z))
		var flux := direct+cloud
		drag[k] = 0.00015*air.z*absf(air.z)*pressure[k]
		var loss := 0.006+0.0007*absf(air.z)
		var rate := flux*0.52+loss
		retained[k] = lerpf(retained[k],flux*0.52/rate,1.0-exp(-dt*rate))
		arrivals[k] += dt*direct*105.0
		mist_arrivals[k] += dt*cloud*105.0
		var count := floori(arrivals[k])
		arrivals[k] -= count
		if count>0: _land(k,count,false,dt)
		count = floori(mist_arrivals[k])
		mist_arrivals[k] -= count
		if count>0: _land(k,count,true)
	var follow := 1.0-exp(-dt*11.0)
	_weather_trails(dt,[],0,0)
	for bead in beads:
		bead.previous = bead.p
		var k := int(bead.p.y>=pane_bounds.end.y)
		var pull := Vector2(drag[k],-0.114)*bead.radius*1000.0
		var free := maxf(0.0,pull.length()-0.15*bead.pinning)
		bead.velocity = bead.velocity.lerp(pull.normalized()*minf(free,0.72),follow)
		bead.p += bead.velocity*dt
		if not on_glass(bead.p):
			bead.dead = true
			continue
		_leave_trail(bead)
		var r2 := bead.radius*bead.radius-0.0000000035*dt
		bead.dead = r2<0.00000006
		bead.radius = sqrt(maxf(r2,0.00000001))
		bead.volume = pow(bead.radius*1000.0,3.0)
	if not beads.is_empty(): _merge()
