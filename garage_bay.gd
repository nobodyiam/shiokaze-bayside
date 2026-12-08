extends Node3D
## Bounded photo projection gives the slab and trussed walls parallax as
## the player orbits. The same linear light field illuminates the vehicle.
const Form = preload("res://coupe.gd")
const RADIANCE = preload("res://assets/garage/hangar-radiance.jpg")
const HALF_WIDTH := 11.8
const HALF_DEPTH := 22.5
const SLAB := -0.058

var lacquer := ShaderMaterial.new()

func _ready() -> void:
	lacquer.shader = preload("res://shaders/garage_lacquer.gdshader")
	lacquer.set_shader_parameter("hangar",RADIANCE)
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := HALF_WIDTH
	var z := HALF_DEPTH
	var eave := 5.7
	_quad(shell,Vector3(-x,SLAB,-z),Vector3(-x,SLAB,z),Vector3(x,SLAB,z),Vector3(x,SLAB,-z),true)
	for side: float in [-1.0,1.0]:
		_quad(shell,Vector3(side*x,SLAB,-z),Vector3(side*x,eave,-z),Vector3(side*x,eave,z),Vector3(side*x,SLAB,z))
	for i in 16:
		var a := PI*i/16.0
		var b := PI*(i+1)/16.0
		var left := Vector3(x*cos(a),eave+4.8*sin(a),0)
		var right := Vector3(x*cos(b),eave+4.8*sin(b),0)
		_quad(shell,left+Vector3.BACK*z,right+Vector3.BACK*z,right+Vector3.FORWARD*z,left+Vector3.FORWARD*z)
		for end: float in [-z,z]:
			_quad(shell,Vector3(left.x,SLAB,end),left+Vector3.BACK*end,right+Vector3.BACK*end,Vector3(right.x,SLAB,end))
	var room := MeshInstance3D.new()
	room.mesh = shell.commit()
	room.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plaster := ShaderMaterial.new()
	plaster.shader = preload("res://shaders/garage_room.gdshader")
	plaster.set_shader_parameter("hangar",RADIANCE)
	room.material_override = plaster
	add_child(room)
	var deck := ShaderMaterial.new()
	deck.shader = preload("res://shaders/lift_deck.gdshader")
	var ramps := SurfaceTool.new()
	ramps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame := Form.material(Color("#343a38"),0.6,0.65)
	for side: float in [-1.0,1.0]:
		Form.box(self,Vector3(side*0.76,SLAB+0.006,0),Vector3(0.61,0.012,4.87),frame)
		Form.box(self,Vector3(side*0.76,-0.025,0),Vector3(0.535,0.05,4.68),deck)

		for end: float in [-1.0,1.0]:
			var edge := Vector3(side*0.76,0.0,end*2.34)
			var toe := Vector3(side*0.76,SLAB+0.002,end*2.57)
			var width := Vector3.RIGHT*0.2675
			_quad(ramps,edge-width,edge+width,toe+width,toe-width)
	var ramp_mesh := MeshInstance3D.new()
	ramp_mesh.mesh = ramps.commit()
	ramp_mesh.material_override = frame
	add_child(ramp_mesh)

func show_finish(body: MeshInstance3D) -> void:
	lacquer.set_shader_parameter("bay_center",global_position)
	for slot in body.mesh.get_surface_count():
		var mat := body.get_active_material(slot) as StandardMaterial3D
		if mat and mat.resource_name.ends_with(" enamel"):
			var paint := mat.duplicate() as StandardMaterial3D
			paint.resource_name = mat.resource_name
			paint.next_pass = lacquer
			body.set_surface_override_material(slot,paint)

func _quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,slab := false) -> void:
	var normal := Vector3.UP if slab else (b-a).cross(c-a).normalized()
	for pos: Vector3 in [a,b,c,a,c,d]:
		surface.set_normal(normal)
		surface.set_uv(Vector2(float(slab),0))
		surface.add_vertex(pos)
