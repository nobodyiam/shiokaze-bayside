extends RefCounted
## High-cube forty-foot freight boxes in longitudinal blocks on the curved apron.
const Form = preload("res://coupe.gd")
const WIDTH := 2.438
const HEIGHT := 2.896
const LENGTH := 12.192
const SLOT_Z := [-24.4,-12.0,8.0,20.4]
const SLOT_ROWS := [-20.3,-17.65,-7.2,-4.55,-1.9,0.75,13.2,15.85]
var box_mesh: ArrayMesh
var galvanized := Form.material(Color("#737b79"),0.44,0.54)
var lens := Form.material(Color("#ffedce"),0.02,0.32,2.4)
var enamel := ShaderMaterial.new()

func _init() -> void:
	enamel.shader = preload("res://shaders/port_container.gdshader")
	enamel.set_shader_parameter("enamel",preload("res://assets/harbor/freight-enamel.jpg"))
	enamel.set_shader_parameter("pressing",preload("res://assets/harbor/freight-pressing.png"))
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0,1.0]:
		_face(body,Vector3.RIGHT*side*WIDTH/2,Vector3.FORWARD*side*LENGTH,Vector3.UP*HEIGHT,12,1208)
	_face(body,Vector3.BACK*LENGTH/2,Vector3.RIGHT*WIDTH,Vector3.UP*HEIGHT,1258,236)
	_face(body,Vector3.FORWARD*LENGTH/2,Vector3.LEFT*WIDTH,Vector3.UP*HEIGHT,1528,236)
	for side: float in [-1.0,1.0]:
		_face(body,Vector3.UP*side*HEIGHT/2,Vector3.RIGHT*WIDTH,Vector3.FORWARD*side*LENGTH,1790,237)
	body.index()
	body.generate_tangents()
	box_mesh = body.commit()

func _face(surface: SurfaceTool, center: Vector3, across: Vector3, up: Vector3, start: int, width: int) -> void:
	var normal := across.cross(up).normalized()
	for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		surface.set_normal(normal)
		surface.set_uv(Vector2(start+0.5+uv.x*(width-1),4.5+uv.y*247.0)/2048.0)
		surface.add_vertex(center+(uv.x-0.5)*across+(0.5-uv.y)*up)

func fill_bay(parent: Node3D, index: int, random: RandomNumberGenerator) -> void:
	var heights := PackedInt32Array()
	var poses: Array[Transform3D] = []
	var finish := PackedColorArray()
	for row in SLOT_ROWS.size():
		var block_height := random.randi_range(1,4)
		for slot in SLOT_Z.size():
			var count := clampi(block_height+random.randi_range(-1,1),1,4)
			var truck_lane := row>=6 and ((index<=1 and slot>=2) or (index==2 and slot in [1,2]))
			if truck_lane or (index+row*3+slot)%8==0:
				count = 0
			elif row>=6:
				count = mini(count,2 if index%3!=1 else 3)
			heights.append(count)
	for row in SLOT_ROWS.size():
		var owner := random.randi_range(0,7)
		for slot in SLOT_Z.size():
			var cell := row*SLOT_Z.size()+slot
			for level in heights[cell]:
				var p := Vector3(SLOT_ROWS[row],-1.5+HEIGHT/2+level*(HEIGHT+0.012),SLOT_Z[slot])
				var turned := random.randi()%2==0
				poses.append(Transform3D(Basis(Vector3.UP,PI) if turned else Basis.IDENTITY,p))
				# Pack the four adjoining faces and the box overhead. Adjacent
				# steelwork reduces skylight in the narrow gaps between stacks.
				var shade := 0
				for sign_i: int in [-1,1]:
					var r := row+sign_i
					if r>=0 and r<SLOT_ROWS.size() and absf(SLOT_ROWS[r]-SLOT_ROWS[row])<3.0 and heights[r*4+slot]>level:
						shade |= 1 if (sign_i>0)!=turned else 2
					var k := slot+sign_i
					if k>=0 and k<SLOT_Z.size() and absf(SLOT_Z[k]-SLOT_Z[slot])<13.0 and heights[row*4+k]>level:
						shade |= 4 if (sign_i>0)!=turned else 8
				if level+1<heights[cell]:
					shade |= 16
				var paint := owner if random.randf()<0.50 else random.randi_range(0,7)
				finish.append(Color((paint+0.5)/8.0,shade/31.0,random.randf(),1))
	stack(parent,poses,finish)

func single_box(parent: Node3D, paint: int) -> MultiMeshInstance3D:
	return stack(parent,[Transform3D.IDENTITY],PackedColorArray([Color((paint+0.5)/8.0,0,0.64,1)]))

func stack(parent: Node3D, poses: Array[Transform3D], finish: PackedColorArray) -> MultiMeshInstance3D:
	var freight := MultiMesh.new()
	freight.transform_format = MultiMesh.TRANSFORM_3D
	freight.use_custom_data = true
	freight.mesh = box_mesh
	freight.instance_count = poses.size()
	for i in poses.size():
		freight.set_instance_transform(i,poses[i])
		freight.set_instance_custom_data(i,finish[i])
	var stacks := MultiMeshInstance3D.new()
	stacks.layers = 9
	stacks.multimesh = freight
	stacks.material_override = enamel
	parent.add_child(stacks)
	return stacks

func light_lane(parent: Node3D) -> void:
	var mast := Node3D.new()
	parent.add_child(mast)
	mast.position = Vector3(19.8,-1.5,-1.0)
	var post := Form.cyl(mast,Vector3.UP*9.5,0.22,19.0,galvanized,10)
	post.layers = 9
	Form.box(mast,Vector3(-0.49,18.86,0),Vector3(1.46,0.34,2.95),galvanized).layers = 9
	for z in [-1.0,0.0,1.0]:
		var lamp := Form.box(mast,Vector3(-0.95,18.6,z),Vector3(0.92,0.19,0.76),lens)
		lamp.layers = 9
		lamp.rotation.z = -0.62
	var spill := SpotLight3D.new()
	spill.light_cull_mask = 8
	spill.light_color = Color("#ffe4c2")
	spill.light_energy = 9.0
	spill.spot_range = 52.0
	spill.spot_angle = 51.0
	spill.spot_angle_attenuation = 0.77
	spill.spot_attenuation = 0.55
	spill.distance_fade_enabled = true
	spill.distance_fade_begin = 136.0
	spill.distance_fade_length = 65.0
	mast.add_child(spill)
	spill.position = Vector3(-1.0,18.48,0)
	spill.basis = Basis.looking_at(Vector3(-19,-18,4))
