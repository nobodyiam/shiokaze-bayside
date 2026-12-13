extends RefCounted
## One draw per installation. Keep the cores at the actual service lamps so
## the superstructure occludes them as the driver crosses the waterfront.
const WARM := Color("#ffc077")
const COOL := Color("#b2eafa")
const RED := Color("#fc3b21")
var points: Array[Vector3] = []
var apertures: Array[Color] = []
static var glass: ShaderMaterial
static var dipped: ShaderMaterial

func add(position: Vector3, hue: Color, radius: float) -> void:
	points.append(position)
	apertures.append(Color(hue,radius))

func mount(frame: Node3D, layers: int = 5, headlights := false) -> MultiMeshInstance3D:
	if glass==null:
		glass = ShaderMaterial.new()
		glass.shader = preload("res://shaders/port_glow.gdshader")
	if headlights and dipped==null:
		dipped = ShaderMaterial.new()
		dipped.shader = preload("res://shaders/dipped_glare.gdshader")
	var lamps := MultiMesh.new()
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	lamps.use_custom_data = true
	lamps.mesh = QuadMesh.new()
	lamps.instance_count = points.size()
	for i in points.size():
		lamps.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
		lamps.set_instance_custom_data(i,apertures[i])
	var lens := MultiMeshInstance3D.new()
	lens.layers = layers
	lens.extra_cull_margin = 18.0
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.multimesh = lamps
	lens.material_override = dipped if headlights else glass
	frame.add_child(lens)
	return lens
