extends RefCounted
## Service equipment in the straight portal frame. Distances also locate
## light spill on the lining and highlights on the moving bodywork.
const KERB_CENTRE := 6.67
const KERB_WIDTH := 0.85
const FANS := [86.0,212.0]
const DOORS := [-118.0,237.0,-377.0]
const CELL := 96
enum { ZINC, BLACK, RAIL, KERB, ROTOR, BAND, DOOR, SIGN, BEACON, LED, STEEL }

var finish := ShaderMaterial.new()
var cells := {}
var cube := BoxMesh.new().surface_get_arrays(0)

func build(parent: Node3D, length_m: float) -> void:
	finish.shader = preload("res://shaders/bore_service.gdshader")
	finish.set_shader_parameter("cement",preload("res://assets/harbor/portal-concrete.jpg"))
	finish.set_shader_parameter("placards",preload("res://assets/harbor/refuge.png"))
	finish.set_shader_parameter("led_face",preload("res://assets/harbor/port-bend-display.png"))
	finish.set_shader_parameter("length_m",length_m)
	for side: float in [-1.0,1.0]:
		for start in range(0,int(length_m),CELL):
			var length := minf(float(CELL),length_m-start)
			var z := -start-0.5*length
			_box(Vector3(side*KERB_CENTRE,0.27,z),Vector3(KERB_WIDTH,0.52,length),KERB)
			_box(Vector3(side*7.00,3.55,z),Vector3(0.17,0.09,length),ZINC)
			_box(Vector3(side*5.95,5.42,z),Vector3(0.50,0.22,length),RAIL,-side*PI/4)
			_box(Vector3(side*3.52,6.17,z),Vector3(0.34,0.11,length),BLACK)
			for rail in [-1,1]:
				_box(Vector3(side*3.52+rail*0.17,6.14,z),Vector3(0.04,0.17,length),STEEL)
		for s in range(6,int(length_m),8):
			_box(Vector3(side*5.95,5.42,-s-0.52),Vector3(0.54,0.24,0.08),STEEL,-side*PI/4)
			_box(Vector3(side*3.52,6.11,-s),Vector3(0.47,0.16,0.09),ZINC)
		for d: float in FANS:
			_fan(Vector3(side*1.28,5.38,-d))
	for i in DOORS.size():
		_egress(i,signf(DOORS[i]),-absf(DOORS[i]))
	_warning(length_m-186.0)
	for key: int in cells:
		var surface: SurfaceTool = cells[key]
		surface.index()
		var mesh := MeshInstance3D.new()
		mesh.name = "TunnelService%d"%key
		mesh.mesh = surface.commit()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mesh)
	cells.clear()

func _surface(z: float) -> SurfaceTool:
	var cell := floori(-z/CELL)
	if not cells.has(cell):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(finish)
		cells[cell] = st
	return cells[cell]

func _box(center: Vector3, size_m: Vector3, material_id: int, angle := 0.0) -> void:
	var st := _surface(center.z)
	var basis := Basis(Vector3.BACK,angle)
	var v: PackedVector3Array = cube[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = cube[Mesh.ARRAY_NORMAL]
	for idx: int in cube[Mesh.ARRAY_INDEX]:
		st.set_uv2(Vector2(material_id,0.0))
		st.set_uv(Vector2.ZERO)
		st.set_normal(basis*n[idx])
		st.add_vertex(center+basis*(v[idx]*size_m))

func _face(center: Vector3, right: Vector3, height: float, material_id: int, row := 0) -> void:
	var st := _surface(center.z)
	for i: int in [0,1,2,0,2,3]:
		var uv := Vector2(1 if i==1 or i==2 else 0,1 if i>=2 else 0)
		st.set_uv2(Vector2(material_id,row))
		st.set_uv(uv)
		st.set_normal(right.cross(Vector3.UP).normalized())
		st.add_vertex(center+right*(uv.x-0.5)+Vector3.UP*height*(0.5-uv.y))

func _fan(hub: Vector3) -> void:
	# Both mouths have a rolled steel rim, a recessed impeller, and a
	# central spinner. The lowest edge is 4.71 m above the road.
	var st := _surface(hub.z)
	for face: float in [-1.0,1.0]:
		for line in [-1,1]:
			_box(hub+Vector3(line*0.34,0.63,face*1.38),Vector3(0.08,0.51,0.19),STEEL)
		var profile := [Vector2(0,0.60),Vector2(1.30,0.60),Vector2(1.32,0.64),
			Vector2(1.44,0.64),Vector2(1.46,0.60),Vector2(2.31,0.60),Vector2(2.43,0.67),
			Vector2(2.51,0.65),Vector2(2.51,0.585),Vector2(2.34,0.53),
			Vector2(2.07,0.53),Vector2(2.07,0.145),Vector2(2.24,0.14),
			Vector2(2.33,0.095),Vector2(2.36,0.0)]
		var finishes := [ZINC,STEEL,BAND,STEEL,ZINC,STEEL,ZINC,ZINC,STEEL,BLACK,ROTOR,STEEL,ZINC,ZINC]
		for j in finishes.size():
			var a: Vector2 = profile[j]
			var b: Vector2 = profile[j+1]
			var normal := Vector2(b.x-a.x,face*(a.y-b.y)).normalized()
			for k in 32:
				for corner: int in [0,1,2,0,2,3]:
					var angle := TAU*(k+(1 if corner==1 or corner==2 else 0))/32.0
					var point := a if corner<2 else b
					var radial := Vector2(cos(angle),sin(angle))
					st.set_normal(Vector3(radial.x*normal.x,radial.y*normal.x,normal.y))
					st.set_uv(radial*point.y)
					st.set_uv2(Vector2(finishes[j],0))
					st.add_vertex(hub+Vector3(radial.x*point.y,radial.y*point.y,face*point.x))

func _egress(row: int, side: float, z: float) -> void:
	_box(Vector3(side*6.97,1.935,z),Vector3(0.25,2.81,2.72),BLACK)
	for panel: float in [-1.0,1.0]:
		_box(Vector3(side*6.835,1.62,z+panel*0.562),Vector3(0.05,2.15,1.11),DOOR)
		_box(Vector3(side*6.767,1.44,z+panel*0.562),Vector3(0.09,0.065,0.91),ZINC)
		_box(Vector3(side*6.79,1.95,z+panel*1.25),Vector3(0.24,2.84,0.14),ZINC)
	_face(Vector3(side*6.835,3.026,z),Vector3.BACK*side*2.26,0.56,SIGN,row)
	_box(Vector3(side*6.48,2.94,z+1.23),Vector3(0.77,0.72,0.18),BLACK)
	for facing: float in [-1.0,1.0]:
		_face(Vector3(side*6.48,2.94,z+1.23+facing*0.096),Vector3.RIGHT*facing*0.63,0.63,BEACON,row)

func _warning(d: float) -> void:
	for side: float in [-1.0,1.0]:
		_box(Vector3(side*2.61,6.015,-d),Vector3(0.13,0.54,0.18),STEEL)
	_box(Vector3(0,5.26,-d),Vector3(6.62,1.20,0.34),BLACK)
	_face(Vector3(0,5.26,0.183-d),Vector3.RIGHT*6.20,1.05,LED)
