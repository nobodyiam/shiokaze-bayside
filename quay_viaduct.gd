extends RefCounted
## A continuous box-girder deck from the portal, carried above the fixed
## quay and waterline on upright piers. Distances are in metres.
const PIER_SPAN := 48
const SOFFIT := 1.65
const Form = preload("res://coupe.gd")
const PROFILE := [Vector2(-6.72,-0.06),Vector2(6.72,-0.06),Vector2(6.72,-0.37),
	Vector2(4.21,-0.74),Vector2(3.66,-SOFFIT),Vector2(-3.66,-SOFFIT),
	Vector2(-4.21,-0.74),Vector2(-6.72,-0.37)]

func build(road, first: int, last: int, cable_span := Vector2.ZERO) -> void:
	var structure := Node3D.new()
	structure.name = "BridgeDeck" if cable_span!=Vector2.ZERO else "QuayViaduct"
	road.add_child(structure)
	var casting := ShaderMaterial.new()
	casting.shader = preload("res://shaders/port_concrete.gdshader")
	casting.set_shader_parameter("form_color",preload("res://assets/harbor/portal-concrete.jpg"))
	casting.set_shader_parameter("form_normal",preload("res://assets/harbor/portal-concrete-normal.jpg"))
	for start in range(first,last,PIER_SPAN*2):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(casting)
		for s in range(start,mini(start+2*PIER_SPAN,last),4):
			for i in PROFILE.size():
				var a: Vector2 = PROFILE[i]
				var b: Vector2 = PROFILE[(i+1)%PROFILE.size()]
				var corners := PackedVector3Array([road.point(s,a.x,a.y),road.point(s,b.x,b.y),
					road.point(s+4,b.x,b.y),road.point(s+4,a.x,a.y)])
				var normal := (corners[1]-corners[0]).cross(corners[3]-corners[0]).normalized()
				for index: int in [0,2,1,0,3,2]:
					surface.set_normal(normal)
					surface.set_uv(Vector2(s+4 if index>=2 else s,a.distance_to(b) if index in [1,2] else 0.0))
					surface.add_vertex(corners[index])
		surface.index()
		surface.generate_tangents()
		var span := MeshInstance3D.new()
		span.mesh = surface.commit()
		# The wet-road camera sits underneath its own reflecting surface.
		# Use the same visibility layer as the road deck for the box girder.
		span.layers = 2
		structure.add_child(span)
	for s in range(first+PIER_SPAN,last,PIER_SPAN):
		# The stay fans carry the navigation spans between the three towers.
		if s>=cable_span.x and s<=cable_span.y: continue
		var pier := Node3D.new()
		pier.name = "Pier%d"%s
		structure.add_child(pier)
		pier.position = road.point(s)
		pier.position.y = 0.0
		pier.rotation.y = road.heading_at(s)
		var lower: float = minf(road.point(s,-2.62,-SOFFIT).y,road.point(s,2.62,-SOFFIT).y)
		var cap_top := lower-0.31
		Form.box(pier,Vector3(0,cap_top-0.49,0),Vector3(7.82,0.98,2.10),road.concrete)
		for x: float in [-2.62,2.62]:
			var foot := -6.25
			var stem := cap_top-0.98-foot
			Form.box(pier,Vector3(x*0.68,foot+stem*0.5,0),Vector3(1.43,stem,1.66),road.concrete)
			var seat: Vector3 = pier.to_local(road.to_global(road.point(s,x,-SOFFIT)))
			var height := seat.y-cap_top
			Form.box(pier,Vector3(seat.x,cap_top+(height-0.16)*0.5,seat.z),Vector3(1.10,height-0.16,1.17),road.concrete)
			Form.box(pier,seat-Vector3.UP*0.075,Vector3(0.82,0.18,0.86),road.steel)
