extends "res://vessel_mesh.gd"
## Inner bank of the tidal channel, surveyed in a level frame at 7.54 km.
## Buildings face the curved quay. Their lower bays extend over the water.
const STATION := 7540.0
enum Finish { CEDAR, TIN, TILE, BOARDS, ROCK, SOLID, GLASS }
const TIMBER := Color("#695748")
const FRAME := Color("#473d34")
const CONCRETE := Color("#96928a")
const IRON := Color("#57615d")
const SLATE := Color("#687078")
const WARM := Color("#ffcd92")
const PAPER := Color("#f0dbc1")
const UNLIT := Color("#656f6c")
const LIGHT_STATIONS := [147.0,66.0,13.0,-96.0,-170.0,-231.0]
var pose := Transform3D.IDENTITY
var finish_material := ShaderMaterial.new()
var apertures := Glow.new()
var window_power := 0.0

# Indent the central quay into the bank and round off both landfalls.
static func waterfront(z: float) -> float:
	return 44.0+25.0*exp(-pow((z+35.0)/63.0,2))+10.5*sin(0.022*z+0.38)+5.0*sin(0.042*z)

static func _ends(z: float) -> float:
	return smoothstep(-301.0,-236.0,z)*(1.0-smoothstep(164.0,225.0,z))

static func _height(z: float, y: float) -> float:
	return lerpf(-6.8,y,_ends(z))

static func _ridge(z: float) -> float:
	return 29.0+8.8*sin(0.025*z-0.8)+6.0*cos(0.036*z)+2.4*sin(0.10*z)

static func _section_at(z: float) -> PackedVector3Array:
	var shore := waterfront(z)
	var crest := _ridge(z)
	var contour := PackedVector3Array()
	for xy: Vector2 in [Vector2(shore-1.6,-6.8),Vector2(shore+2,-1.7),Vector2(shore+2.25,1.05),
			Vector2(shore+19.5,1.05),Vector2(shore+22,5.8),Vector2(shore+40,5.8),
			Vector2(shore+46,10.15),Vector2(shore+67,10.15),Vector2(shore+85,crest*0.68),
			Vector2(shore+109+4*sin(0.07*z),crest),Vector2(shore+133,crest*0.91),
			Vector2(shore+164,crest*0.49),Vector2(shore+198,-6.8)]:
		contour.append(Vector3(xy.x,_height(z,xy.y),z))
	return contour

func build(road) -> void:
	name = "FishingInlet"
	road.add_child(self)
	position = road.point(STATION)
	rotation.y = road.heading_at(STATION)
	_begin_surfaces(1)
	var previous := _section_at(-302)
	for z in range(-298,227,4):
		var next := _section_at(z)
		for band in range(previous.size()-1):
			var a := previous[band]
			var b := previous[band+1]
			var c := next[band+1]
			var d := next[band]
			var tint := Color("#b5b4a0")
			if band>=7: tint = Color("#797d5c").lerp(Color("#b1aa81"),0.5+0.42*sin(z*0.04+band))
			_panel(a,b,c,d,Vector3.UP+Vector3.LEFT*0.20,tint,Finish.ROCK)
		previous=next
	# Staggered roof lines: boat bays on piles, owners' rooms up the steps,
	# and a repair loft with an elevated clerestory down at the inner jetty.
	var front := [156,142,107,94,77,51,17,5,-12,-53,-69,-109,-122,-183,-204,-228]
	for i in front.size():
		var z := float(front[i])
		var wide := 7.8+1.6*sin(i*1.83)
		var repair := i==5 or i==15
		_house_frame(z,2.4,1.05)
		_house(wide*(1.55 if repair else 1.0),11.2+1.2*cos(i*2.7),6.2+0.55*sin(i*1.35),
			i,true,repair)
	_house_frame(-144.0,12.0,1.05)
	_ice_works()
	_house_frame(-156.0,-11.2,-4.05)
	# The wheelhouse boat lies broadside to the quay, below the ice delivery chute.
	pose.basis = pose.basis.rotated(Vector3.UP,PI*0.50)
	_fishing_boat()
	for terrace in 2:
		var sites := [152,129,90,64,35,-5,-35,-82,-107,-158,-187,-221] if terrace==0 else [117,80,40,-18,-92,-133,-178]
		for i in sites.size():
			var z := float(sites[i])
			_house_frame(z,30.5 if terrace==0 else 56.0,5.8 if terrace==0 else 10.15)
			_house(8.7+1.9*sin(i*2.33+terrace),7.3+1.1*cos(i*1.8),4.8+1.0*cos(i*1.2+terrace),i+terrace*7,false,false)
	for z: float in [122,33,-92,-166]:
		_house_frame(z,1.9,1.05)
		_slip()
	for z: float in [139,76,15,-52,-119,-182]:
		_house_frame(z,-5.7,-4.05)
		_skiff(6.4+0.48*sin(z),Color("#49746d") if z>0.0 else Color("#4c6e86"))
	var lamps := PackedVector3Array()
	for z: float in LIGHT_STATIONS:
		_house_frame(z,2.1,1.05)
		var mast := Vector3(0,0,-0.65)
		_post(mast,4.78,0.12,0.082,IRON)
		_bar(mast+Vector3.UP*4.74,Vector3(0,4.93,0.97),0.09,0.09,IRON)
		_box(Vector3(0,4.83,0.93),Vector3(0.63,0.21,0.77),IRON)
		var lamp := pose*Vector3(0,4.71,0.95)
		lamps.append(lamp)
		apertures.add(lamp,Glow.WARM,0.20)
	pose = Transform3D.IDENTITY
	finish_material.shader = preload("res://shaders/inlet.gdshader")
	finish_material.set_shader_parameter("cladding",preload("res://assets/harbor/inlet-cladding.jpg"))
	finish_material.set_shader_parameter("revetment",preload("res://assets/harbor/bank-rock.jpg"))
	finish_material.set_shader_parameter("wharf_lamps",lamps)
	surfaces[0].index()
	var mesh := Form.put(self,surfaces[0].commit(),Vector3.ZERO,finish_material)
	mesh.name = "BankAndBoatHouses"
	mesh.layers = 5
	surfaces.clear()
	apertures.mount(self)
	_plant_ridge()
	road.harbor_water.set_shader_parameter("world_to_inlet",global_transform.affine_inverse())

func _plant_ridge() -> void:
	var planting := Node3D.new()
	planting.name = "PineRidge"
	add_child(planting)
	var rng := RandomNumberGenerator.new()
	rng.seed = 75401
	for z in range(-248,187,6):
		if cos(z*0.047)+sin(z*0.098)>0.97: continue
		var point := _section_at(z)[9]
		var marker := Marker3D.new()
		marker.name = "WindPine"+str(z)
		planting.add_child(marker)
		marker.position = point-Vector3.UP*0.65
		marker.scale = Vector3.ONE*rng.randf_range(4.0,8.6)
	preload("res://shore_plants.gd").new().grow_windbreak(planting,75407)

func _house_frame(z: float, setback: float, level: float) -> void:
	var across := waterfront(z)
	var tangent := Vector3(waterfront(z+0.5)-waterfront(z-0.5),0,1).normalized()
	var axes := Basis(tangent,Vector3.UP,tangent.cross(Vector3.UP))
	pose = Transform3D(axes,Vector3(across+setback,level,z))

func _house(w: float, depth: float, eave: float, index: int, boat: bool, loft: bool) -> void:
	# Local +Z points out to the water. Lower beam and upper posts are
	# continuous through the balcony in front of the recessed panelled wall.
	var half := w*0.5
	var front := 4.0 if boat else depth*0.5
	var back := front-depth
	var floor_y := 2.26 if boat else 0.22
	var peak := eave+w*(0.23 if loft else 0.37)
	var siding := [Finish.CEDAR,Finish.BOARDS,Finish.CEDAR,Finish.TIN][index%4] as int
	var boards := Color("#fff9eb").darkened((index%3)*0.043)
	for side: float in [-1,1]:
		var x := side*half
		if boat:
			for z: float in [front-0.22,front-3.5,back+0.24]:
				_box(Vector3(x-side*0.16,(floor_y-6.2)*0.5,z),Vector3(0.25,floor_y+6.2,0.28),TIMBER)
			_box(Vector3(x,0.6,0.5*(back+front)-1.5),Vector3(0.18,3.3,depth-3.0),TIMBER)
		_panel(Vector3(x,floor_y,back),Vector3(x,floor_y,front),Vector3(x,eave,front),Vector3(x,eave,back),
			Vector3.RIGHT*side,boards,siding)
		for along: float in [0.29,0.69]:
			_side_window(x,side,lerpf(back,front,along),floor_y+0.60,minf(1.48,eave-floor_y-0.85),index+int(5*along))
	var sill := front-0.33
	for z: float in [sill,back]:
		var out := Vector3.BACK if z==sill else Vector3.FORWARD
		_panel(Vector3(-half,floor_y,z),Vector3(half,floor_y,z),Vector3(half,eave,z),Vector3(-half,eave,z),out,boards,siding)
		_panel(Vector3(-half,eave,z),Vector3(half,eave,z),Vector3(0,peak,z),Vector3(0,peak,z),out,boards,siding)
	if index%3==1:
		# A shallow lean-to above the seaward windows throws a narrow band of shade.
		var left := Vector3(-half-0.18,eave-0.55,sill)
		var right := left+Vector3.RIGHT*(w+0.36)
		var lip := Vector3(0,-0.41,1.26)
		_panel(left,right,right+lip,left+lip,Vector3.UP,Color("#b1b8ae"),Finish.TIN)
	if boat:
		_box(Vector3(0,floor_y-0.16,(front+back)*0.5),Vector3(w+0.18,0.32,depth+0.3),TIMBER)
		_box(Vector3(0,0.45,back),Vector3(w,3.8,0.23),FRAME)
		var rail := Vector3(0,floor_y+0.51,front+0.05)
		_box(rail,Vector3(w,0.09,0.10),TIMBER)
		for j in range(7):
			_box(Vector3(lerpf(-half+0.20,half-0.20,j/6.0),floor_y+0.26,front+0.05),Vector3(0.074,0.53,0.084),TIMBER)
	else:
		_box(Vector3(0,-0.8,(front+back)*0.5),Vector3(w+0.18,2.1,depth+0.10),CONCRETE)
	_window(Vector3(0,floor_y+0.48,sill+0.026),w*0.77,minf(eave-floor_y-1.0,1.86),index)
	for side: float in [-1,1]:
		var edge := side*(half+0.63)
		var low := eave-0.16
		var z0 := front+0.61
		var z1 := back-0.62
		_panel(Vector3(edge,low,z0),Vector3(edge,low,z1),Vector3(0,peak+0.12,z1),Vector3(0,peak+0.12,z0),
			Vector3.UP,Color("#dce1df"),Finish.TIN if loft else Finish.TILE)
		_box(Vector3(edge,low-0.078,(z0+z1)*0.5),Vector3(0.14,0.18,z0-z1),SLATE)
		_bar(Vector3(edge,low-0.09,z0),Vector3(0,peak+0.04,z0),0.19,0.17,FRAME)
	_box(Vector3(0,peak+0.13,(front+back)*0.5),Vector3(0.24,0.21,depth+1.36),SLATE)
	if loft:
		var centre := 0.5*(front+back)
		_box(Vector3(0,peak+0.26,centre),Vector3(1.54,0.82,depth*0.56),UNLIT)
		_box(Vector3(0,peak+0.76,centre),Vector3(2.07,0.19,depth*0.61),IRON)
		for side: float in [-1,1]:
			_side_window(side*0.78,side,centre,peak+0.11,0.43,index+1)

func _window(base: Vector3, width: float, height_m: float, index: int) -> void:
	var columns := maxi(2,roundi(width/1.26))
	var pitch := width/columns
	_box(base+Vector3.UP*height_m*0.5,Vector3(width+0.18,height_m+0.15,0.085),FRAME)
	for i in columns:
		var x := base.x-0.5*width+i*pitch+0.055
		var z := base.z+0.048
		var low := Vector3(x,base.y+0.06,z)
		var pane := Vector3.RIGHT*(pitch-0.11)
		var rise := Vector3.UP*(height_m-0.12)
		var occupied := (index*3+i/2)%7 in [1,2,4,5]
		window_power = 0.48+0.18*sin(index*3.1+i/2) if occupied else 0.0
		_panel(low,low+pane,low+pane+rise,low+rise,Vector3.BACK,
			(WARM if index%3 else PAPER) if occupied else UNLIT,Finish.GLASS)
		window_power=0.0
	_box(base+Vector3(0,height_m*0.74,0.054),Vector3(width,0.067,0.06),TIMBER)

func _side_window(x: float, side: float, z: float, y: float, h: float, index: int) -> void:
	var frame := pose
	pose = frame*Transform3D(Basis(Vector3.UP,side*PI*0.5),Vector3(x+0.03*side,y,z))
	_window(Vector3.ZERO,1.85,h,index)
	pose = frame

func _ice_works() -> void:
	# Two-storey ice store and an enclosed gravity chute over the loading apron.
	var plaster := Color("#d0cfc0")
	_box(Vector3(0,5.75,-1.7),Vector3(10.4,11.5,9.3),plaster)
	for y: float in [3.7,7.56,11.5]:
		_box(Vector3(0,y,-1.7),Vector3(10.57,0.22,9.48),CONCRETE)
	_box(Vector3(-2.20,13.7,-2.1),Vector3(5.5,4.4,6.1),Color("#b6bdb0"))
	_box(Vector3(-2.20,15.95,-2.1),Vector3(5.95,0.28,6.5),IRON)
	_window(Vector3(0,8.65,2.99),8.72,1.19,3)
	_side_window(-5.21,-1,-1.64,8.72,1.18,7)
	for z: float in [-3.6,-1.7,0.2]:
		_box(Vector3(2.92,12.02,z),Vector3(2.20,0.94,1.42),IRON)
		for slat in 6:
			_box(Vector3(2.06+0.34*slat,12.53,z),Vector3(0.13,0.11,1.32),FRAME)
	_box(Vector3(0,2.25,2.97),Vector3(5.7,4.45,0.20),IRON)
	for i in 12:
		_box(Vector3(0,0.28+i*0.36,3.10),Vector3(5.32,0.066,0.07),CONCRETE)
	var high := Vector3(-2.5,7.00,2.98)
	var low := Vector3(-2.5,4.85,13.0)
	_bar(high,low,1.04,0.96,IRON)
	for side: float in [-1,1]:
		var delta := Vector3.RIGHT*side*0.69
		_bar(high+delta,low+delta,0.16,0.19,TIMBER)
		_bar(high+delta-Vector3.UP*1.6,low+delta,0.14,0.16,TIMBER)
		_bar(low+delta,low+delta-Vector3.UP*7.0,0.22,0.22,TIMBER)
		for i in 5:
			var p := high.lerp(low,i/5.0)+delta
			_bar(p,p-Vector3.UP*(1.6*(1.0-i/5.0)),0.09,0.10,IRON)
	_box(low-Vector3.UP*0.62,Vector3(1.0,1.25,0.90),IRON)

func _fishing_boat() -> void:
	var rings := []
	for frac: float in [-0.5,-0.33,-0.05,0.23,0.39,0.50]:
		var width := 2.04-1.93*smoothstep(0.16,0.5,frac)-0.43*smoothstep(0.28,0.5,-frac)
		var sheer := 1.17+0.57*smoothstep(0.14,0.50,frac)+0.26*smoothstep(0.33,0.50,-frac)
		var z := frac*16.8
		rings.append(PackedVector3Array([Vector3(-width,sheer,z),Vector3(-width*0.96,0.24,z),
			Vector3(-width*0.64,-0.84,z),Vector3(width*0.64,-0.84,z),
			Vector3(width*0.96,0.24,z),Vector3(width,sheer,z)]))
	for j in range(1,rings.size()):
		var a: PackedVector3Array = rings[j-1]
		var b: PackedVector3Array = rings[j]
		for k in 5:
			_panel(a[k],a[k+1],b[k+1],b[k],Vector3(signf(a[k].x+a[k+1].x),-0.1,0),
				Color("#c7cbbd") if k in [0,4] else Color("#37585b"))
		_panel(a[0],a[5],b[5],b[0],Vector3.UP,Color("#756c55"))
		for k: int in [0,5]: _bar(a[k],b[k],0.11,0.14,IRON)
	for j: int in [0,5]:
		var r: PackedVector3Array = rings[j]
		_panel(r[0],r[2],r[3],r[5],Vector3.FORWARD if j==0 else Vector3.BACK,CONCRETE)
	_box(Vector3(0,2.08,0.90),Vector3(2.88,1.81,3.62),Color("#dce0cf"))
	_box(Vector3(0,3.10,0.90),Vector3(3.21,0.22,4.01),IRON)
	_window(Vector3(0,2.00,2.725),2.52,0.78,0)
	for side: float in [-1,1]:
		_side_window(1.455*side,side,0.9,2.03,0.72,0)
		_bar(Vector3(1.50*side,1.36,-4.86),Vector3(0,5.73,-3.36),0.11,0.12,IRON)
	_bar(Vector3(0,3.20,1),Vector3(0,6.49,1.19),0.11,0.12,IRON)
	_box(Vector3(0,5.86,1.19),Vector3(1.66,0.13,0.28),CONCRETE)
	for x: float in [-0.78,0.0,0.78]:
		_box(Vector3(x,1.44,-1.97),Vector3(0.71,0.52,1.0),Color("#8b8e73"))

func _slip() -> void:
	var land := Vector3(0,0.02,-1)
	var toe := Vector3(0,-6.55,14.4)
	var half := Vector3.RIGHT*2.9
	_panel(land-half,land+half,toe+half,toe-half,Vector3.UP,CONCRETE,Finish.ROCK)
	for side: float in [-1,1]:
		var edge := half*side
		_panel(land+edge,toe+edge,toe+edge-Vector3.UP,land+edge-Vector3.UP,Vector3.RIGHT*side,CONCRETE)
		_bar(land+edge*0.54,toe+edge*0.54,0.08,0.095,IRON)

func _skiff(length_m: float, paint: Color) -> void:
	var sections := []
	for frac: float in [-0.5,-0.29,0.05,0.31,0.50]:
		var w := lerpf(0.91,0.20,smoothstep(0.05,0.50,frac))-0.11*smoothstep(0.29,0.50,-frac)
		var sheer := 0.39+0.34*smoothstep(0.20,0.50,absf(frac))
		var z := frac*length_m
		sections.append(PackedVector3Array([Vector3(-w,sheer,z),Vector3(-w*0.73,-0.13,z),
			Vector3(0,-0.37,z),Vector3(w*0.73,-0.13,z),Vector3(w,sheer,z)]))
	for j in range(1,sections.size()):
		var prev: PackedVector3Array = sections[j-1]
		var next: PackedVector3Array = sections[j]
		for i in 4:
			_panel(prev[i],prev[i+1],next[i+1],next[i],Vector3(signf(prev[i].x+prev[i+1].x),-0.1,0),paint)
		for edge: int in [0,4]: _bar(prev[edge],next[edge],0.07,0.074,Color("#e4d8c0"))
		if j<4: _box(Vector3(0,0.14,next[0].z),Vector3(absf(next[0].x)*1.76,0.11,0.30),TIMBER)
	for end: int in [0,4]:
		var cap: PackedVector3Array = sections[end]
		_panel(cap[0],cap[1],cap[3],cap[4],Vector3.FORWARD if end==0 else Vector3.BACK,paint)

# Metric UVs are attached to each physical board/roof pitch before the
# boathouse rotates to follow the inlet. All fronts share a single draw.
func _face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,outward: Vector3,tint: Color,_finish := PAINT) -> void:
	_panel(a,b,c,d,outward,tint,Finish.SOLID)

func _panel(a: Vector3,b: Vector3,c: Vector3,d: Vector3,outward: Vector3,tint: Color,finish := Finish.SOLID) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var vertices := PackedVector3Array([a,c,b,a,d,c])
	if normal.dot(outward)<0:
		normal = -normal
		vertices = PackedVector3Array([a,b,c,a,c,d])
	if c==d: vertices.resize(3)
	var sidewall := absf(normal.x)>absf(normal.z)
	var along_roof := Vector2(normal.x,normal.y).orthogonal().normalized()
	for vertex in vertices:
		var uv := Vector2(vertex.z if sidewall else vertex.x,-vertex.y)*0.75
		if normal.y>0.55 and (finish==Finish.TILE or finish==Finish.TIN):
			uv = Vector2(vertex.z,-Vector2(vertex.x,vertex.y).dot(along_roof))*0.84
		if finish==Finish.GLASS:
			uv = Vector2(vertex.x-a.x,vertex.y-a.y)
		if finish==Finish.ROCK:
			uv = Vector2(vertex.z,vertex.x if absf(normal.y)>0.6 else vertex.y)*0.23
		surfaces[0].set_normal(pose.basis*normal)
		surfaces[0].set_uv(uv)
		surfaces[0].set_uv2(Vector2(finish,window_power))
		surfaces[0].set_color(tint)
		surfaces[0].add_vertex(pose*vertex)
