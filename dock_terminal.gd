extends RefCounted
## All distances are in the straight tunnel's frame. Group fixed equipment by
## material and 96 m bay so the renderer can cull whole sections at once.
const Paths = preload("res://port_sound_paths.gd")
const Form = preload("res://coupe.gd")
const Crane = preload("res://quay_crane.gd")
const Glow = preload("res://port_glow.gd")
var origin: Node3D
var halo_mesh := QuadMesh.new()
var halo_material := ShaderMaterial.new()
var batches: Dictionary = {}
var iron := Form.material(Color("#34434b"),0.52,0.46)
var concrete := Form.material(Color("#53616b"),0.08,0.83)
var dark := Form.material(Color("#1a252d"),0.24,0.72)
var quay_lamp: Vector3
const Transfer = preload("res://quay_transfer.gd")
const Yard = preload("res://container_yard.gd")
var transfer: Transfer
var cool := Form.material(Color("#ceeaff"),0.05,0.30,1.6)
var warm := Form.material(Color("#ffd69b"),0.04,0.32,2.1)
var marker := Form.material(Color("#ff5c46"),0.02,0.35,2.2)
var lining := ShaderMaterial.new()
var cabinet_face := QuadMesh.new()
var cabinet_enamel := StandardMaterial3D.new()

func build(parent: Node3D, length_m: float, apron: Material, cranes: Crane, yard: Yard, field: Paths) -> void:
	origin = parent
	halo_material.shader = preload("res://shaders/lamp_halo.gdshader")
	halo_material.set_shader_parameter("glow",Color("#ffd49c"))
	halo_mesh.size = Vector2(2.8,2.8)
	_lining(length_m,field)
	for s in range(8, int(length_m), 32):
		var lamp := warm if (s-8)%128==96 else cool
		_box(Vector3(0,6.18,-s), Vector3(11.9,0.24,0.82), iron)
		for side: float in [-1.0,1.0]:
			_box(Vector3(side*2.2,6.025,-s),Vector3(4.1,0.09,0.42),lamp)
			_box(Vector3(side*7.02,1.02,-s),Vector3(0.15,0.22,0.52),dark)
			_box(Vector3(side*6.935,1.02,-s),Vector3(0.04,0.15,0.4),lamp)
	cabinet_face.size = Vector2(1.46,0.79)
	cabinet_enamel.albedo_texture = preload("res://assets/harbor/fire-cabinet.png")
	cabinet_enamel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cabinet_enamel.roughness = 0.41
	for station in range(22,int(length_m),48):
		_fire_cabinet(-float(station),1.0 if station%96==22 else -1.0)
	_vent_station(-23.0,1.0)
	_vent_station(-length_m+25.0,-1.0)
	_approach_yard()
	var landing := Form.box(origin,Vector3(79,-2.2,-length_m-108),Vector3(134,4.6,256),apron)
	landing.layers = 10
	# Equipment parked beyond the crane rails gives the crane a human scale.
	for i in 5:
		var z := -length_m-38.0-float(i)*31.0
		var x := 55.0+float(i%2)*12.0
		_box(Vector3(x,0.56,z),Vector3(2.48,0.34,11.4),iron)
		_box(Vector3(x,1.14,z+4.35),Vector3(2.22,1.66,1.82),concrete)
		_box(Vector3(x,1.56,z+5.269),Vector3(1.90,0.53,0.056),dark)
		for side: float in [-1.0,1.0]:
			_box(Vector3(x+side,0.42,z-3.5),Vector3(0.38,0.74,1.45),dark)
			_box(Vector3(x+side,0.41,z+3.8),Vector3(0.38,0.74,0.78),dark)
	for i in 3:
		var z := -length_m-42.0-72.0*i
		_box(Vector3(72,8.8,z),Vector3(0.34,17.4,0.34),iron)
		_box(Vector3(72,17.55,z),Vector3(3.3,0.22,0.35),iron)
		for x in [70.85,71.6,72.4,73.15]:
			_box(Vector3(x,17.4,z+0.15),Vector3(0.53,0.32,0.32),warm)
	var rail := _crane_mount(Vector3(40.7,0.1,-length_m-94),1.0)
	cranes.install(rail,false,true,true)
	transfer = cranes.rig_working_hoist(rail,yard)
	# An empty skeletal trailer waits under the landside rail. The twistlock
	# pads stand at exactly the cargo floor height used by the hoist.
	var chassis := rail.position+Vector3.RIGHT*Transfer.TRAILER
	_box(chassis+Vector3.UP*(Transfer.TRAILER_DECK-0.17),Vector3(2.43,0.34,12.2),iron)
	for x: float in [-1.04,1.04]:
		for z in [-4.75,-3.46]:
			_box(chassis+Vector3(x,0.44,z),Vector3(0.41,0.88,1.02),dark)
		_box(chassis+Vector3(x,0.46,4.14),Vector3(0.22,0.92,0.25),iron)
	quay_lamp = rail.to_global(cranes.WORK_LIGHT)
	cranes.install(_crane_mount(Vector3(86,0.1,-length_m-197),0.80),true,true)
	cranes.install(_crane_mount(Vector3(-88,-0.18,80),0.86),false,true)
	for i in 9:
		var z := -length_m+10-i*28
		_box(Vector3(16,2,z),Vector3(0.22,4.0,0.22),iron)
		_box(Vector3(16,4.25,z),Vector3(0.56,0.42,0.56),warm)
		_glow(Vector3(16,4.25,z+0.32))
	_flush()

func _approach_yard() -> void:
	var lights := Glow.new()
	_box(Vector3(-88,-2.50,103),Vector3(108,4.6,355),concrete)
	# Crane travel occupies z = 50..110. The tank bund is behind
	# the warehouses, across the fire lane on the seaward side.
	for i in 5:
		var base := Vector3(-119,-0.25,139+i*27)
		var height := 13.5 if i<3 else 10.8
		Form.cyl(origin,base+Vector3.UP*height*0.5,10.0,height,concrete,32)
		Form.cyl(origin,base+Vector3.UP*height,10.25,0.34,iron,32)
		_box(base+Vector3(10.13,height*0.5,0),Vector3(0.35,height,0.94),iron)
		_box(base+Vector3(10.03,height+0.37,0),Vector3(0.47,0.47,0.48),marker)
		lights.add(base+Vector3(10.19,height+0.61,0),Glow.RED,0.43)
	_loading_hall(lights,Vector3(-74,-0.2,3),64,11.0,44,false)
	_loading_hall(lights,Vector3(-72,-0.2,140),52,9.4,38,false)
	_loading_hall(lights,Vector3(-76,-0.2,218),76,14.4,46,true)
	for z in range(-60,273,19):
		_box(Vector3(-33.70,-1.63,z),Vector3(0.66,3.26,1.22),dark)
		_box(Vector3(-36,0.37,z),Vector3(0.54,1.12,0.48),iron)
		_box(Vector3(-36,0.83,z),Vector3(1.05,0.26,0.61),dark)
	lights.mount(origin,1)

func _loading_hall(lights: Glow, base: Vector3, span: float, h: float, depth: float, entrance: bool) -> void:
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://shaders/port_shed.gdshader")
	finish.set_shader_parameter("facade_m",Vector2(span,h))
	finish.set_shader_parameter("signed_end",entrance)
	finish.set_shader_parameter("lettering",preload("res://assets/harbor/quay-machinery.png"))
	var shell := Form.box(origin,base+Vector3.UP*h/2,Vector3(span,h,depth),finish)
	shell.rotation.y = PI*0.5
	_box(base+Vector3.UP*(h+0.22),Vector3(depth+1.74,0.44,span+0.86),iron)
	for dz in [-0.3,0.02,0.27]:
		var condenser := base+Vector3(depth*0.25,h+1.51,span*dz)
		_box(condenser,Vector3(5.72,2.13,9.61),concrete)
		_box(condenser+Vector3.RIGHT*2.86,Vector3(0.12,1.55,8.66),dark)
		_box(condenser+Vector3.UP*1.09,Vector3(6.18,0.32,10.05),iron)
	var quay := base+Vector3.RIGHT*(depth*0.5)
	_box(quay+Vector3(2.28,0.57,0),Vector3(4.58,1.13,span),concrete)
	_box(quay+Vector3(2.34,7.76,0),Vector3(4.80,0.42,span+0.82),iron)
	for bay in range(4,int(span)-4,12):
		var door := quay+Vector3.BACK*(span/2.0-bay)
		for dz in [-2.72,2.72]:
			_box(door+Vector3(0.18,4.1,dz),Vector3(0.39,6.34,0.22),iron)
			_box(door+Vector3(4.55,0.68,dz*0.43),Vector3(0.32,0.84,0.24),dark)
		_box(door+Vector3(4.12,4.35,-5.46),Vector3(0.23,6.51,0.23),iron)
		_box(door+Vector3(1.03,7.40,0),Vector3(0.38,0.23,1.78),warm)
		lights.add(door+Vector3(1.24,7.26,0),Glow.WARM,0.47)
	if entrance:
		for dx in [-9.0,0.0,9.0]:
			var at := base+Vector3(dx,2.48,span/2.0+0.94)
			_box(at-Vector3.BACK*0.34,Vector3(0.88,0.30,1.37),iron)
			_box(at+Vector3.UP*0.22,Vector3(0.78,0.13,0.46),cool)
			lights.add(at+Vector3(0,0.29,0.22),Glow.COOL,0.38)

func _fire_cabinet(z: float, side: float) -> void:
	# Flush doors over the service walk. Only the red locator protrudes above the frame.
	_box(Vector3(side*6.86,1.23,z),Vector3(0.27,0.87,1.54),iron)
	var doors := Form.put(origin,cabinet_face,Vector3(side*6.717,1.23,z),cabinet_enamel)
	doors.rotation.y = -side*PI/2
	for offset in [0.20,0.59]:
		_box(Vector3(side*6.69,1.20,z+side*offset),Vector3(0.052,0.125,0.040),iron)
	_box(Vector3(side*6.83,1.76,z+side*0.52),Vector3(0.20,0.15,0.17),dark)
	_box(Vector3(side*6.70,1.76,z+side*0.52),Vector3(0.10,0.098,0.110),marker)

func _lining(length_m: float, field: Paths) -> void:
	# The arched shoulders carry the overhead luminaires. UVs are in metres.
	var cross_section := PackedVector2Array()
	const Cutting = preload("res://dock_cutting.gd")
	for i in Cutting.REVEAL.size()-1:
		var p: Vector2 = Cutting.REVEAL[i]
		cross_section.append(Vector2(-p.x,p.y))
	for i in range(Cutting.REVEAL.size()-2,-1,-1):
		cross_section.append(Cutting.REVEAL[i])
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	lining.shader = preload("res://shaders/dock_lining.gdshader")
	lining.set_shader_parameter("length_m",length_m)
	lining.set_shader_parameter("concrete_scan",preload("res://assets/harbor/portal-concrete.jpg"))
	surf.set_material(lining)
	var seam := 0.0
	for i in cross_section.size()-1:
		var a := cross_section[i]
		var b := cross_section[i+1]
		var width := a.distance_to(b)
		var normal := Vector3(b.y-a.y, a.x-b.x, 0.0).normalized()
		var family := Paths.CROWN
		if not is_equal_approx(a.y,b.y):
			if is_equal_approx(a.x,b.x):
				family = Paths.LEFT_WALL if a.x<0 else Paths.RIGHT_WALL
			else:
				family = Paths.LEFT_SHOULDER if a.x<0 else Paths.RIGHT_SHOULDER
		var foot := Vector3(a.x,a.y,0)
		var cap := Vector3(b.x,b.y,0)
		var span := Vector3.FORWARD*length_m
		field.add_panel(family,origin.to_global(foot),origin.to_global(cap),origin.to_global(cap+span),origin.to_global(foot+span),origin.global_basis*normal)
		for corner: int in [0,1,2,0,2,3]:
			var at_end := corner>=2
			var second := corner==1 or corner==2
			var p := b if second else a
			var s := length_m if at_end else 0.0
			surf.set_normal(normal)
			surf.set_uv(Vector2(s, seam+width if second else seam))
			surf.set_uv2(Vector2(i,float(second)))
			surf.add_vertex(Vector3(p.x,p.y,-s))
		seam += width
	var mesh := MeshInstance3D.new()
	mesh.mesh = surf.commit()
	mesh.add_to_group("port_lamp_occluder")
	origin.add_child(mesh)

func _vent_station(z: float, face: float) -> void:
	# Plant on the roof of the buried box, set back behind the headwall.
	var x := -13.1 if face>0.0 else 13.1
	_box(Vector3(x,9.85,z),Vector3(10.2,5.5,17.4),concrete)
	_box(Vector3(x,12.67,z),Vector3(10.55,0.22,17.8),iron)
	for bay in 3:
		var shaft_x := x+(bay-1)*2.87
		_box(Vector3(shaft_x,11.1,z+face*8.74),Vector3(2.42,2.38,0.13),dark)
		for slat in 6:
			_box(Vector3(shaft_x,10.15+slat*0.36,z+face*8.88),Vector3(2.44,0.11,0.32),iron)
	var rail_z := z+face*8.15
	for i in 8:
		_box(Vector3(x-4.9+1.4*i,13.3,rail_z),Vector3(0.06,1.1,0.06),iron)
	for height in [13.28,13.82]:
		_box(Vector3(x,height,rail_z),Vector3(10.0,0.06,0.06),iron)
	_box(Vector3(x-3.85,13.09,z-2.0),Vector3(1.0,0.93,1.4),iron)
	_box(Vector3(x-3.85,13.62,z-2.0),Vector3(1.35,0.16,1.68),dark)

func _crane_mount(base: Vector3, factor: float) -> Node3D:
	var mount := Node3D.new()
	origin.add_child(mount)
	mount.position = base
	mount.scale = Vector3.ONE*factor
	return mount

func _glow(p: Vector3) -> void:
	var halo := Form.put(origin,halo_mesh,p,halo_material)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _box(p: Vector3, size_m: Vector3, material: Material, axes := Basis.IDENTITY) -> void:
	var cell := floori(p.z/96.0)
	if not batches.has(cell):
		batches[cell] = {}
	var materials: Dictionary = batches[cell]
	if not materials.has(material):
		materials[material] = []
	materials[material].append(Transform3D(axes.scaled_local(size_m),p))

func _flush() -> void:
	var cube := BoxMesh.new()
	var palette := {iron:0,concrete:1,dark:0,cool:0,warm:0,marker:0}
	for materials: Dictionary in batches.values():
		preload("res://static_box_batch.gd").mount(origin,cube,materials,1,palette)
