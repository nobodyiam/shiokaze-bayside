extends "res://harbor_steel.gd"
## Rail-mounted container crane. The seaward boom pivots at the end of the
## fixed trolley rail. The hoist is parked over the apron when the boom is up.
const Yard = preload("res://container_yard.gd")
const Transfer = preload("res://quay_transfer.gd")
const Glow = preload("res://port_glow.gd")
const RED := Color("#b55d48")
const WHITE := Color("#d4cbb5")
const IRON := Color("#465257")
const RUBBER := Color("#343c3e")
const CAB := Color("#53686b")
const DECK := Color("#8d8171")
const WORK_LIGHT := Vector3(2.4,23.5,5.8)
const GANTRY_LIGHT := Vector3(-9.1,13.2,10.7)
const DECK_LIGHT := Vector3(-8.25,27.6,6.88)
const OBSTRUCTION := Vector3(-8.3,41.27,3.82)
const AMBER := Color("#ffe4bb")
var badge := QuadMesh.new()
var shared: Dictionary = {}

func _init() -> void:
	super()
	var lettering := StandardMaterial3D.new()
	lettering.albedo_texture = preload("res://assets/harbor/quay-machinery.png")
	lettering.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lettering.roughness = 0.58
	badge.material = lettering
	badge.size = Vector2(6.6,1.98)

func _mount_batches(parent: Node3D, model: Array[MultiMesh], static_frame := false) -> void:
	for multi: MultiMesh in model:
		var geometry := MultiMeshInstance3D.new()
		geometry.layers = 9
		geometry.multimesh = multi
		if static_frame and multi.mesh==parts[BEAM]:
			var finish: ShaderMaterial = parts[BEAM].material.duplicate()
			finish.set_shader_parameter("work_lights",true)
			finish.set_shader_parameter("frame_from_world",parent.global_transform.affine_inverse())
			finish.set_shader_parameter("gantry",GANTRY_LIGHT)
			finish.set_shader_parameter("deck",DECK_LIGHT)
			finish.set_shader_parameter("apron",WORK_LIGHT)
			geometry.material_override = finish
		parent.add_child(geometry)

func install(mount: Node3D, raised: bool, flood_apron: bool, working := false) -> void:
	var kind := Vector2i(int(raised),int(working))
	if not shared.has(kind):
		var pieces := {}
		for group: int in parts:
			pieces[group] = []
		_portal(pieces)
		_boom(pieces,raised)
		if not working:
			var trolley := 3.2 if raised else -33.2
			var level := 23.7 if raised else 24.5
			var hook := 17.8 if raised else 11.6
			_carriage(pieces,trolley,level)
			_suspension(pieces,trolley,level,hook)
			_spreader(pieces,trolley,hook)
		shared[kind] = _batches(pieces)
	_mount_batches(mount,shared[kind],true)
	var glare := Glow.new()
	glare.add(OBSTRUCTION+Vector3.UP*0.23,Glow.RED,0.72)
	for side: float in [-1.0,1.0]:
		var plate := MeshInstance3D.new()
		plate.mesh = badge
		plate.layers = 9
		plate.rotation.y = 0.0 if side>0.0 else PI
		plate.position = Vector3(6.1,29.4,side*4.44)
		mount.add_child(plate)
	for side: float in [-1.0,1.0]:
		var at := WORK_LIGHT*Vector3(1,1,side)
		glare.add(at+Vector3(0,-0.18,side*0.35),Glow.WARM,0.92)
		glare.add(GANTRY_LIGHT*Vector3(1,1,side)+Vector3(0,0.05,side*0.20),Glow.COOL,0.45)
		glare.add(DECK_LIGHT*Vector3(1,1,side)+Vector3(0,0.05,side*0.20),Glow.WARM,0.55)
		if flood_apron:
			var light := SpotLight3D.new()
			light.light_cull_mask = 8
			light.light_color = Color("#ffdcac")
			light.light_energy = 5.2
			light.spot_range = 42.0
			light.spot_angle = 51.0
			light.spot_attenuation = 0.72
			light.distance_fade_enabled = true
			light.distance_fade_begin = 145.0
			light.distance_fade_length = 65.0
			mount.add_child(light)
			light.position = at
			light.basis = Basis.looking_at(Vector3(0.13,-1,side*0.49))
	glare.mount(mount,9)

func _portal(p: Dictionary) -> void:
	for z: float in [-5.8,5.8]:
		for x: float in [-11.2,9.8]:
			var foot := Vector3(x,1.45,z*1.52)
			var knee := Vector3(x*0.92,12.5,z*1.42)
			var cap := Vector3(x*0.85,24.5,z*0.90)
			for offset: float in [-1.55,-0.52,0.52,1.55]:
				_part(p,WHEEL,Vector3(x,0.53,z*1.52+offset),Vector3(1.06,0.75,1.06),RUBBER,Basis(Vector3.BACK,PI/2))
			_part(p,BEAM,foot,Vector3(1.34,1.05,4.7),IRON)
			_bar(p,foot,knee,1.44,1.74,RED)
			_bar(p,knee,cap,1.58,1.92,WHITE)
			_bar(p,knee+Vector3.UP*0.6,Vector3(x*0.31,22.9,z*0.90),0.72,0.81,RED)
		_bar(p,Vector3(-10.4,12.5,z*1.42),Vector3(9.2,12.5,z*1.42),0.78,1.18,RED)
		# A-frame above the hinge, plus fixed backstay to the machinery deck.
		_bar(p,Vector3(-11.2,25.9,z*0.90),Vector3(-8.3,40.5,z*0.65),0.96,1.31,WHITE)
		_bar(p,Vector3(1.4,26.8,z*0.9),Vector3(-8.3,40.5,z*0.65),0.83,0.93,RED)
		_bar(p,Vector3(-8.3,40.5,z*0.65),Vector3(17.2,26.7,z*0.90),0.25,0.32,IRON)
	for x: float in [-11.2,9.8]:
		_part(p,BEAM,Vector3(x,0.015,0),Vector3(0.15,0.07,70.0),IRON)
		_bar(p,Vector3(x,2.4,-8.8),Vector3(x,2.4,8.8),1.25,1.85,RED)
		_bar(p,Vector3(x*0.87,21.6,-6.0),Vector3(x*0.87,21.6,6.0),0.92,1.12,WHITE)
		for side: float in [-1.0,1.0]:
			_bar(p,Vector3(x*0.90,17.4,side*7.0),Vector3(x*0.87,21.5,side*3.4),0.56,0.62,RED)
	_bar(p,Vector3(-8.3,40.5,-3.9),Vector3(-8.3,40.5,3.9),1.04,1.11,RED)
	_part(p,BEAM,Vector3(6.0,29.2,0),Vector3(12.4,4.6,8.8),WHITE)
	_part(p,BEAM,Vector3(6.0,31.63,0),Vector3(12.8,0.28,9.12),RED)
	for x in [9.9,11.0]:
		for z in [-2.15,0.0,2.15]:
			_part(p,BEAM,Vector3(x,31.99,z),Vector3(0.79,0.53,1.75),IRON)
	for i in 12:
		_part(p,BEAM,Vector3(2.0+i*0.67,28.5,-4.43),Vector3(0.24,1.85,0.12),IRON)
	# The stair cage is carried by the landside bogie sill and tied back
	# to the machinery deck. Both landings of every flight bear on posts.
	for z: float in [-3.65,3.65]:
		for x: float in [10.12,11.58]:
			_bar(p,Vector3(x,2.4,z),Vector3(x,26.5,z),0.17,0.19,IRON)
		_bar(p,Vector3(9.70,2.4,z),Vector3(11.7,2.4,z),0.38,0.37,RED)
		_bar(p,Vector3(8.65,26.35,z),Vector3(11.7,26.35,z),0.33,0.38,WHITE)
	for i in 3:
		var y := 2.45+i*7.9
		_bar(p,Vector3(10.12,y,-3.65),Vector3(10.12,y+7.8,3.65),0.14,0.16,IRON)
	_bar(p,Vector3(10.85,25.05,-3.1),Vector3(10.85,26.72,-5.1),1.10,0.24,DECK)
	_part(p,BEAM,Vector3(10.85,25.05,-3.1),Vector3(1.70,0.27,1.68),IRON)
	# Return flights alternate sides inside the stair tower outside the legs.
	for storey in 5:
		var y := 2.75+storey*4.46
		var side := 1.0 if storey%2==0 else -1.0
		var a := Vector3(10.85,y,side*3.1)
		var b := Vector3(10.85,y+4.46,-side*3.1)
		_bar(p,a,b,1.08,0.27,DECK)
		_bar(p,a+Vector3(0.60,1,0),b+Vector3(0.60,1,0),0.09,0.09,WHITE)
		_part(p,BEAM,a,Vector3(1.7,0.27,1.65),IRON)
		for j in 9:
			_part(p,BEAM,a.lerp(b,(j+0.5)/9.0),Vector3(1.13,0.12,0.45),IRON)

func _boom(p: Dictionary, raised: bool) -> void:
	var hinge := Vector3(-11.2,24.2,0)
	var angle := deg_to_rad(52.0 if raised else 2.0)
	var out := Vector3(-cos(angle),sin(angle),0)
	var top := Vector3(sin(angle),cos(angle),0)
	for side: float in [-1.0,1.0]:
		var fixed := hinge+Vector3.BACK*side*3.85
		_bar(p,fixed,fixed+Vector3.RIGHT*30.0,0.67,1.08,RED)
		_bar(p,fixed+Vector3.UP*2.7,fixed+Vector3(30,2.7,0),0.59,0.68,WHITE)
		for i in 8:
			var h := 2.7 if i%2==0 else 0.0
			_bar(p,fixed+Vector3(i*3.75,h,0),fixed+Vector3((i+1)*3.75,2.7-h,0),0.39,0.44,RED)
		for i in 10:
			var a := fixed+out*(i*3.8)
			var b := a+out*3.8
			var h0 := lerpf(3.35,1.45,i/10.0)
			var h1 := lerpf(3.35,1.45,(i+1)/10.0)
			var paint := WHITE if floori(i/2.0)%2==1 else RED
			_bar(p,a,b,0.57,0.78,paint)
			_bar(p,a+top*h0,b+top*h1,0.45,0.55,paint)
			_bar(p,a+top*(h0 if i%2==0 else 0.0),b+top*(h1 if i%2==1 else 0.0),0.29,0.36,paint)
			if i%2==0:
				_bar(p,a,a+top*h0,0.28,0.35,paint)
		for reach in [17.0,33.2]:
			var head := Vector3(-8.3,40.6,side*3.76)
			_bar(p,head,fixed+out*reach+top*(3.35-0.05*reach),0.20,0.20,IRON)
	for i in range(0,11,2):
		var joint := hinge+out*(3.8*i)
		_bar(p,joint+Vector3.FORWARD*3.95,joint+Vector3.BACK*3.95,0.40,0.51,RED if i%4==0 else WHITE)
	_part(p,BEAM,Vector3(3.5,26.5,0),Vector3(30,0.48,10.6),DECK)
	for side: float in [-1.,1.]:
		for j in 13:
			_part(p,BEAM,Vector3(-11+j*2.4,27.18,side*5.15),Vector3(0.09,1.13,0.10),WHITE)
		_part(p,BEAM,Vector3(3.5,27.73,side*5.15),Vector3(29.2,0.10,0.10),WHITE)
		_bar(p,Vector3(2.4,24.25,side*3.85),Vector3(2.4,23.84,side*5.7),0.17,0.19,IRON)
		_part(p,LAMP,WORK_LIGHT*Vector3(1,1,side),Vector3(1.16,0.30,0.73),AMBER)
		_part(p,BEAM,Vector3(2.4,23.82,side*5.46),Vector3(1.54,0.36,1.45),IRON)
		for lamp: Vector3 in [GANTRY_LIGHT,DECK_LIGHT]:
			var at := lamp*Vector3(1,1,side)
			var heel := Vector3(at.x,12.5,side*8.22) if lamp==GANTRY_LIGHT else Vector3(at.x,26.5,side*5.1)
			_bar(p,heel,at-Vector3.UP*0.22,0.18,0.14,IRON)
			_part(p,BEAM,at-Vector3.UP*0.22,Vector3(0.91,0.32,0.49),IRON)
			_part(p,LAMP,at,Vector3(0.76,0.13,0.34),WHITE)
	_part(p,LAMP,OBSTRUCTION,Vector3(0.40,0.38,0.40),Color("#ee7253"))

func _carriage(p: Dictionary, trolley: float, level: float) -> void:
	_part(p,BEAM,Vector3(trolley,level,0),Vector3(6.7,1.39,8.18),IRON)
	_part(p,BEAM,Vector3(trolley-0.4,level-1.6,4.12),Vector3(3.1,2.55,2.0),WHITE)
	_part(p,BEAM,Vector3(trolley-0.4,level-1.45,5.15),Vector3(2.83,1.31,0.095),CAB)
	_part(p,BEAM,Vector3(trolley+1.18,level-1.45,4.15),Vector3(0.075,1.29,1.75),CAB)

func _suspension(p: Dictionary, trolley: float, level: float, hook: float) -> void:
	for x: float in [-1.14,1.14]:
		for z: float in [-3.35,3.35]:
			_bar(p,Vector3(trolley+x,level-0.75,z*0.85),Vector3(trolley+x,hook,z*1.41),0.085,0.085,IRON)

func _spreader(p: Dictionary, trolley: float, hook: float) -> void:
	_part(p,BEAM,Vector3(trolley,hook,0),Vector3(2.45,0.54,12.05),Color("#bd8d43"))
	for z: float in [-5.87,5.87]:
		_part(p,BEAM,Vector3(trolley,hook-0.18,z),Vector3(2.46,0.22,0.48),IRON)

func rig_working_hoist(mount: Node3D, yard: Yard) -> Transfer:
	var hoist := Transfer.new()
	mount.add_child(hoist)
	var carriage := {BEAM:[]}
	_carriage(carriage,0,0)
	_mount_batches(hoist.carriage,_batches(carriage))
	var spreader := {BEAM:[]}
	_spreader(spreader,0,0)
	_mount_batches(hoist.spreader,_batches(spreader))
	var wires := {BEAM:[]}
	_suspension(wires,0,0,-12.0)
	var rigging := _batches(wires)
	_mount_batches(hoist.carriage,rigging)
	hoist.wires = rigging[0]
	hoist.load_box = yard.single_box(hoist,3)
	var base := yard.single_box(hoist,0)
	base.position = Vector3(hoist.STACK,0.5*yard.HEIGHT,0)
	hoist.place(0.0)
	return hoist
