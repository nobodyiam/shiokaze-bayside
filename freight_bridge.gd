extends "res://harbor_steel.gd"
## A tied-arch rail span and a pair of approach viaducts. Local -Z follows
## the rail into the east siding. All dimensions below are metres.
const Glow = preload("res://port_glow.gd")
const Form = preload("res://coupe.gd")
const RAIL := 9.40
const HALF_SPAN := 44.0
const GAUGE := 1.067
const TEAL := Color("#59766e")
const FLANGE := Color("#779086")
const DARK := Color("#364c48")
const TIE := Color("#665d53")
const WEB := Color("#534940")
const CROWN := Color("#a9a69a")
const CEMENT := Color("#aaa59a")
const LIGHT_LAYER := 1<<14

func _mount(parent: Node3D, pieces: Dictionary) -> void:
	for batch in _batches(pieces):
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = batch
		draw.layers = 9 | LIGHT_LAYER
		parent.add_child(draw)

func _rise(z: float) -> float:
	return RAIL+0.38+16.8*(1.0-pow(z/HALF_SPAN,2.0))

func build(origin: Node3D) -> void:
	var steel := {BEAM:[],LAMP:[]}
	var cores := Glow.new()
	for side: float in [-1,1]:
		var x := side*3.0
		_part(steel,BEAM,Vector3(x,RAIL-0.69,0),Vector3(0.31,1.56,88.8),TEAL)
		for y: float in [RAIL-1.42,RAIL+0.13]:
			_part(steel,BEAM,Vector3(x,y,0),Vector3(0.73,0.12,88.8),FLANGE)
		for bay in 16:
			var z := -HALF_SPAN+bay*5.5
			var a := Vector3(x,_rise(z),z)
			var b := Vector3(x,_rise(z+5.5),z+5.5)
			_bar(steel,a,b,0.82,0.79,TEAL)
			_bar(steel,a+Vector3.UP*0.36,b+Vector3.UP*0.36,0.99,0.13,FLANGE)
			if bay>0:
				_bar(steel,a-Vector3.UP*0.28,Vector3(x,RAIL+0.14,z),0.105,0.16,DARK)
				_part(steel,BEAM,Vector3(x,RAIL-0.60,z),Vector3(0.48,1.45,0.14),FLANGE)
			if bay>1 and bay<14 and bay%2==0 and side>0:
				_bar(steel,Vector3(-x,_rise(z),z),a,0.24,0.25,TEAL)
				_bar(steel,Vector3(-x,_rise(z),z),Vector3(x,_rise(z+5.5),z+5.5),0.16,0.13,DARK)
				_bar(steel,a,Vector3(-x,_rise(z+5.5),z+5.5),0.16,0.13,DARK)
		for end: float in [-1,1]:
			var foot := Vector3(x,RAIL-1.61,end*HALF_SPAN)
			_part(steel,BEAM,foot,Vector3(1.11,0.32,1.37),DARK)
			var lamp := Vector3(x+side*0.68,RAIL+0.68,end*38.0)
			_part(steel,BEAM,lamp,Vector3(0.36,0.28,0.38),DARK)
			var light := SpotLight3D.new()
			light.light_cull_mask = LIGHT_LAYER
			light.light_color = Color("#ffc398")
			light.light_energy = 20.0
			light.spot_range = 38.0
			light.spot_angle = 33.0
			light.spot_attenuation = 0.68
			light.distance_fade_enabled = true
			light.distance_fade_begin = 235.0
			light.distance_fade_length = 65.0
			origin.add_child(light)
			light.position = lamp+Vector3.UP*0.16
			light.look_at(origin.to_global(Vector3(x,RAIL+12.3,end*23.0)))
	for j in 17:
		var z := -HALF_SPAN+j*5.5
		_part(steel,BEAM,Vector3(0,RAIL-0.75,z),Vector3(6.39,1.14,0.31),TEAL)
		_part(steel,BEAM,Vector3(0,RAIL-1.32,z),Vector3(6.53,0.12,0.54),FLANGE)
		if j>0 and j<16 and j%2==0:
			_part(steel,BEAM,Vector3(3.43,RAIL+0.92,z),Vector3(0.08,1.73,0.08),DARK)
	for y: float in [RAIL+1.68,RAIL+1.15]:
		_part(steel,BEAM,Vector3(3.43,y,0),Vector3(0.07,0.075,87.6),FLANGE)
	_part(steel,BEAM,Vector3(2.42,RAIL-0.07,0),Vector3(2.02,0.15,87.9),TIE)
	_bridge_plate(origin,steel)
	for z: float in [-24.0,24.0]:
		var pole := Vector3(3.55,RAIL+5.25,z)
		_part(steel,BEAM,pole-Vector3.UP*2.50,Vector3(0.12,5.08,0.12),DARK)
		var fixture := pole+Vector3.RIGHT*0.68
		_part(steel,BEAM,pole+Vector3.RIGHT*0.34,Vector3(0.79,0.12,0.14),FLANGE)
		_part(steel,LAMP,fixture,Vector3(0.37,0.08,0.54),Color("#ffe3c3"))
		cores.add(fixture-Vector3.UP*0.07,Glow.WARM,0.31)
		_flood(origin,fixture-Vector3.UP*0.12,Vector3(-0.2,RAIL+1.6,z*0.65),LIGHT_LAYER,24.0,58.0)
	for z: float in [-6.0,6.0]:
		var at := Vector3(-1.64,RAIL-1.37,z)
		_part(steel,LAMP,at,Vector3(0.20,0.08,1.3),Color("#ffe3b6"))
		cores.add(at-Vector3.UP*0.10,Glow.WARM,0.31)
		_flood(origin,at-Vector3.UP*0.05,Vector3(0,0,z*0.65),4096|2|preload("res://car.gd").VEHICLE_LAYER,5.8,53.0)
	_mount(origin,steel)
	cores.mount(origin,9)
	# Chunk the long track by spans for frustum culling in all three views.
	for i in range(-7,7):
		var span := Node3D.new()
		origin.add_child(span)
		span.position.z = i*44.0+22.0
		_approach(span,absf(span.position.z)<HALF_SPAN)
	for i in range(-7,8):
		if i==0: continue
		var z := i*44.0
		var pier := {BEAM:[]}
		_part(pier,BEAM,Vector3(0,RAIL-2.26,z),Vector3(8.43,1.04,2.29),CEMENT)
		for x: float in [-2.27,2.27]:
			_part(pier,BEAM,Vector3(x,0.52,z),Vector3(1.54,12.6,1.90),CEMENT)
		_mount(origin,pier)
	for direction: float in [-1,1]:
		_siding(origin,direction)

func _bridge_plate(origin: Node3D, steel: Dictionary) -> void:
	var at := Vector3(3.52,RAIL-0.64,-2.14)
	_part(steel,BEAM,at,Vector3(0.14,1.19,7.23),DARK)
	var sign_mesh := QuadMesh.new()
	sign_mesh.size = Vector2(7.10,1.14)
	var enamel := StandardMaterial3D.new()
	enamel.albedo_texture = preload("res://assets/harbor/railway-plate.png")
	enamel.roughness = 0.51
	enamel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var sign_face := Form.put(origin,sign_mesh,at+Vector3.RIGHT*0.075,enamel)
	sign_face.rotation.y = PI*0.5
	sign_face.layers = 9 | LIGHT_LAYER

func _flood(origin: Node3D, at: Vector3, aim: Vector3, receivers: int, power: float, cone: float) -> void:
	var spot := SpotLight3D.new()
	spot.light_cull_mask = receivers
	spot.light_color = Color("#ffdfb6")
	spot.light_energy = power
	spot.spot_angle = cone
	spot.spot_range = 30.0
	spot.spot_attenuation = 0.57
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 188.0
	spot.distance_fade_length = 56.0
	origin.add_child(spot)
	spot.position = at
	spot.look_at(origin.to_global(aim))

func _siding(origin: Node3D, direction: float) -> void:
	# The elevated track lands on a rock-fill freight yard. Give the bank
	# sloping ends and a toe below the waterline, including in the mirror.
	var bank := SurfaceTool.new()
	bank.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = preload("res://assets/harbor/bank-rock.jpg")
	stone.roughness = 0.94
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	bank.set_material(stone)
	var top := PackedVector3Array()
	var toe := PackedVector3Array()
	for xz: Vector2 in [Vector2(-19,216),Vector2(45,221),Vector2(53,344),Vector2(-26,335)]:
		top.append(Vector3(xz.x,RAIL-0.50,xz.y*direction))
		toe.append(Vector3(xz.x+signf(xz.x)*15.0,-5.0,(xz.y+signf(xz.y-278.0)*19.0)*direction))
	if direction<0.0:
		top.reverse()
		toe.reverse()
	for edge in 4:
		var next := (edge+1)%4
		for at: Vector3 in [top[edge],toe[edge],toe[next],top[edge],toe[next],top[next]]:
			bank.set_uv(Vector2(at.x+at.z,at.y)*0.18)
			bank.add_vertex(at)
	for i: int in [0,1,2,0,2,3]:
		bank.set_uv(Vector2(top[i].x,top[i].z)*0.18)
		bank.add_vertex(top[i])
	bank.generate_normals()
	var fill := MeshInstance3D.new()
	fill.mesh = bank.commit()
	fill.layers = 9
	origin.add_child(fill)
	var wall := ShaderMaterial.new()
	wall.shader = preload("res://shaders/port_shed.gdshader")
	wall.set_shader_parameter("facade_m",Vector2(65,13))
	var shed := Form.box(origin,Vector3(24,RAIL+6.01,278*direction),Vector3(65,13,22),wall)
	shed.rotation.y = -PI*0.5
	shed.layers = 9
	var fittings := {BEAM:[]}
	_part(fittings,BEAM,Vector3(24,RAIL+12.65,278*direction),Vector3(23,0.28,66),DARK)
	for x: float in [-0.75,0.75]:
		_bar(fittings,Vector3(x,RAIL,302*direction),Vector3(x,RAIL+1.12,300.6*direction),0.17,0.16,WEB)
	_part(fittings,BEAM,Vector3(0,RAIL+1.03,300.6*direction),Vector3(2.31,0.29,0.27),FLANGE)
	_mount(origin,fittings)

func _approach(span: Node3D, on_arch: bool) -> void:
	var pieces := {BEAM:[]}
	for side: float in [-1,1]:
		var x := side*GAUGE*0.5
		_part(pieces,BEAM,Vector3(x,RAIL-0.07,0),Vector3(0.072,0.10,43.995),WEB)
		_part(pieces,BEAM,Vector3(x,RAIL-0.025,0),Vector3(0.074,0.05,43.994),CROWN)
		_part(pieces,BEAM,Vector3(x,RAIL-0.16,0),Vector3(0.16,0.08,44.0),WEB)
		_part(pieces,BEAM,Vector3(x,RAIL-0.52,0),Vector3(0.34,0.43,43.99),DARK)
	if not on_arch:
		_part(pieces,BEAM,Vector3(0,RAIL-0.98,0),Vector3(4.05,1.43,43.98),CEMENT)
		for x: float in [-2.0,2.0]:
			_part(pieces,BEAM,Vector3(x,RAIL+0.01,0),Vector3(0.21,0.60,43.98),CEMENT)
	for i in 64:
		_part(pieces,BEAM,Vector3(0,RAIL-0.25,(i+0.5)*44.0/64.0-22.0),Vector3(2.27,0.19,0.22),TIE)
	_mount(span,pieces)
