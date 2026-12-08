extends "res://harbor_steel.gd"
## Centre-cab shunter and coupled intermodal flats. Bogie and wheelset
## locations also drive the rail-joint sound at the centre of the span.
const Yard = preload("res://container_yard.gd")
const Bridge = preload("res://freight_bridge.gd")
const Glow = preload("res://port_glow.gd")
const ENGINE_RED := Color("#9b4332")
const CREAM := Color("#e0d1b3")
const IRON := Color("#494e49")
const GLASS := Color("#638185")
const TYRE := Color("#464646")
const FRAME := Color("#74443b")
const WAGON_PITCH := 15.4
const WAGONS := 10
var axles := PackedFloat32Array()

func build(train: Node3D, yard: Yard) -> void:
	var p := {BEAM:[],WHEEL:[],LAMP:[]}
	var container_poses: Array[Transform3D] = []
	var container_colors := PackedColorArray()
	_engine(p,train)
	for index in WAGONS:
		var z := 15.6+WAGON_PITCH*index
		_bogies(p,z,4.90)
		for side: float in [-1,1]:
			_part(p,BEAM,Vector3(side*1.14,0.83,z),Vector3(0.20,0.43,WAGON_PITCH-0.64),FRAME)
		for end: float in [-1,1]:
			_part(p,BEAM,Vector3(0,0.87,z+end*6.92),Vector3(2.49,0.26,0.52),FRAME)
			_part(p,BEAM,Vector3(0,0.76,z+end*7.42),Vector3(0.29,0.24,0.58),IRON)
		for delta: float in [-4.6,-1.6,1.6,4.6]:
			_part(p,BEAM,Vector3(0,0.88,z+delta),Vector3(2.32,0.19,0.25),IRON)
		if index not in [3,8]:
			var color: int = [5,2,6,0,3,7,2,5,0,1][index]
			container_poses.append(Transform3D(Basis(Vector3.UP,PI) if index%3==0 else Basis.IDENTITY,Vector3(0,1.06+Yard.HEIGHT*0.5,z)))
			container_colors.append(Color((color+0.5)/8.0,0,0.20+0.06*index,1))
	var boxes := yard.stack(train,container_poses,container_colors)
	boxes.layers |= Bridge.LIGHT_LAYER
	for multi in _batches(p):
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = multi
		draw.layers = 9 | Bridge.LIGHT_LAYER
		train.add_child(draw)
	axles.sort()

func _bogies(p: Dictionary, z: float, centres: float) -> void:
	for end: float in [-1,1]:
		var bogie := z+end*centres
		for side: float in [-1,1]:
			_part(p,BEAM,Vector3(side*0.94,0.57,bogie),Vector3(0.18,0.31,2.52),IRON)
		for delta: float in [-0.88,0.88]:
			var wheel := bogie+delta
			axles.append(wheel)
			for side: float in [-1,1]:
				_part(p,WHEEL,Vector3(side*(Bridge.GAUGE*0.5),0.40,wheel),Vector3(0.80,0.15,0.80),TYRE,Basis(Vector3.BACK,PI/2))
				_part(p,BEAM,Vector3(side*0.97,0.43,wheel),Vector3(0.22,0.25,0.26),TYRE)

func _engine(p: Dictionary, train: Node3D) -> void:
	_bogies(p,0,4.73)
	_part(p,BEAM,Vector3(0,0.96,0),Vector3(2.76,0.64,14.18),IRON)
	_part(p,BEAM,Vector3(0,1.31,0),Vector3(2.82,0.14,14.52),CREAM)
	# Longer hood faces the east siding. The central cab clears both bonnets.
	for span: Vector2 in [Vector2(-6.40,-1.71),Vector2(1.63,5.93)]:
		var length_m := span.y-span.x
		var z := (span.y+span.x)*0.5
		_part(p,BEAM,Vector3(0,2.03,z),Vector3(1.77,1.41,length_m),ENGINE_RED)
		_part(p,BEAM,Vector3(0,2.77,z),Vector3(1.68,0.13,length_m-0.10),IRON)
		for side: float in [-1,1]:
			var panel := MeshInstance3D.new()
			var shape := QuadMesh.new()
			shape.size = Vector2(length_m-0.08,1.36)
			shape.material = _hood_finish()
			panel.mesh = shape
			panel.layers = 9 | Bridge.LIGHT_LAYER
			panel.position = Vector3(side*0.891,2.04,z)
			panel.rotation.y = side*PI*0.5
			train.add_child(panel)
	_part(p,BEAM,Vector3(0,2.02,0),Vector3(2.66,1.41,3.54),ENGINE_RED)
	_part(p,BEAM,Vector3(0,2.62,0),Vector3(2.68,0.19,3.56),CREAM)
	_part(p,BEAM,Vector3(0,3.17,0),Vector3(2.52,0.97,3.30),CREAM)
	_part(p,BEAM,Vector3(0,3.69,0),Vector3(2.87,0.20,3.72),IRON)
	for side: float in [-1,1]:
		for z: float in [-0.83,0.77]:
			_part(p,BEAM,Vector3(side*1.275,3.19,z),Vector3(0.04,0.67,1.31),GLASS)
		for z: float in [-1.665,1.665]:
			_part(p,BEAM,Vector3(side*0.62,3.21,z),Vector3(1.02,0.61,0.046),GLASS)
		for z: float in [-6.86,-5.24,-3.65,3.58,5.12,6.83]:
			_part(p,BEAM,Vector3(side*1.34,1.88,z),Vector3(0.05,1.02,0.05),CREAM)
		for z: float in [-4.24,4.24]:
			_part(p,BEAM,Vector3(side*1.34,2.38,z),Vector3(0.061,0.065,5.31),CREAM)
		_part(p,BEAM,Vector3(side*0.81,1.02,-7.16),Vector3(0.27,0.22,0.17),IRON)
	_part(p,WHEEL,Vector3(0.36,3.10,-3.1),Vector3(0.21,0.60,0.21),TYRE)
	_part(p,WHEEL,Vector3(0,2.87,-4.94),Vector3(1.22,0.11,1.22),IRON)
	var glow := Glow.new()
	for side: float in [-1,1]:
		var pos := Vector3(side*0.91,3.58,-1.88)
		_part(p,BEAM,pos,Vector3(0.29,0.24,0.33),IRON)
		_part(p,LAMP,pos+Vector3.FORWARD*0.18,Vector3(0.22,0.17,0.02),CREAM)
		glow.add(pos+Vector3.FORWARD*0.20,Glow.WARM,0.23)
	glow.mount(train,9,true)

var hood: StandardMaterial3D
func _hood_finish() -> StandardMaterial3D:
	if not hood:
		hood = StandardMaterial3D.new()
		hood.albedo_texture = preload("res://assets/harbor/shunter-side.png")
		hood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		hood.roughness = 0.53
		hood.metallic = 0.23
	return hood
