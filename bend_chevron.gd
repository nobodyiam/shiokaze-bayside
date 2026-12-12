extends RefCounted
## Folded aluminium edge, continuous printed face and bare reverse.
const HALF := Vector2(0.55,0.355)
const RADIUS := 0.035
# All left signs share one sheet. All right signs share the other.
static var plates: Array[ArrayMesh] = [null,null]

static func _vertex(surface: SurfaceTool, p: Vector2, z: float, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.set_uv(p)
	surface.add_vertex(Vector3(p.x,p.y,z))

static func mesh(direction := 1.0) -> ArrayMesh:
	var index := int(direction<0.0)
	if plates[index]:
		return plates[index]
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://shaders/bend_chevron.gdshader")
	finish.set_shader_parameter("direction",direction)
	var rim := PackedVector2Array()
	for corner in 4:
		var centre := Vector2.from_angle((corner+0.5)*PI/2.0).sign()*(HALF-Vector2.ONE*RADIUS)
		for i in 5:
			rim.append(centre+RADIUS*Vector2.from_angle((corner+i/4.0)*PI/2.0))
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	sheet.set_material(finish)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i+1)%rim.size()]
		for p: Vector2 in [Vector2.ZERO,b,a]:
			_vertex(sheet,p,0.0,Vector3.BACK)
		for p: Vector2 in [Vector2.ZERO,a,b]:
			_vertex(sheet,p,-0.016,Vector3.FORWARD)
		var edge := (b-a).normalized()
		var normal := Vector3(edge.y,-edge.x,0)
		for corner: int in [0,1,2,0,2,3]:
			_vertex(sheet,a if corner==0 or corner==3 else b,-0.016 if corner>=2 else 0.0,normal)
	plates[index] = sheet.commit()
	return plates[index]
