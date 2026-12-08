extends Node3D
## Working waterfront across the channel. Coordinates are metres from the tunnel exit.
const Form = preload("res://coupe.gd")
const Freighter = preload("res://coastal_freighter.gd")
const Glow = preload("res://port_glow.gd")
var steel := Form.material(Color("#495354"),0.46,0.55)
var ivory := Form.material(Color("#d0c5ad"),0.24,0.49)
var oxide := Form.material(Color("#8c5b44"),0.34,0.57)
var dark := Form.material(Color("#253239"),0.24,0.63)
var sodium := Form.material(Color("#ffbc74"),0.06,0.31,2.3)
var white := Form.material(Color("#dce7e4"),0.06,0.32,2.2)
var red := Form.material(Color("#ed4938"),0.06,0.32,2.0)
var cladding := ShaderMaterial.new()
var vessel := Freighter.new()
var water_lamps := PackedVector4Array()
var beacons := Glow.new()
var plume := ShaderMaterial.new()

func build() -> void:
	cladding.shader = preload("res://shaders/port_shed.gdshader")
	# At berth, broadside to the portal, behind the foreground crane apron.
	vessel.name = "Freighter"
	add_child(vessel)
	vessel.position = Vector3(-24,0,-276)
	vessel.rotation.y = 0.11
	vessel.build()
	for p: Vector3 in Freighter.DECK_LAMPS:
		_flood(vessel,p,Vector3(p.x-5.8,4.2,4.9),28.0,Color("#ffc581"))
		var lamp := vessel.to_global(p)
		water_lamps.append(Vector4(lamp.x,lamp.y,lamp.z,1.0))
	_flood(vessel,Vector3(32.4,14.18,7.85),Vector3(39.2,6.0,6.95),15.0,Color("#ffe6be"))
	_beam(self,vessel.transform*Vector3(-53,7.4,-4),Vector3(-112,1,-295),0.18,dark)
	_beam(self,vessel.transform*Vector3(50,5.2,-6),Vector3(49,1,-295),0.18,dark)
	Form.box(self,Vector3(-10,-2.45,-348),Vector3(344,5.3,108),steel)
	for x in range(-160,150,14):
		Form.box(self,Vector3(x,-1.45,-293.65),Vector3(0.94,3.8,0.74),dark)
	_shed(Vector3(-94,0,-340),72.0,12.5,41.0)
	_shed(Vector3(22,0,-350),106.0,9.2,54.0)
	for x in [-132.0,-66.0,12.0,90.0]:
		_yard_lamp(Vector3(x,0,-300),18.0)
		if x==-66.0 or x==12.0:
			_flood(self,Vector3(x,17.8,-300),Vector3(x+7,2.4,-280),45.0,Color("#f7d7a6"))
	# The tank farm comes into view along the next sightline during the left turn.
	Form.box(self,Vector3(-517,-2.6,-365),Vector3(174,5.4,258),steel)
	for i in 5:
		var base := Vector3(-462.0-41.0*(i%2),0,-260.0-40.0*i)
		var radius := 12.0+2.5*(i%3)
		var height_m := 14.0+3.3*(i%2)
		Form.cyl(self,base+Vector3.UP*(height_m/2.0),radius,height_m,ivory)
		for level in [0.9,height_m-1.0,height_m]:
			Form.cyl(self,base+Vector3.UP*level,radius+0.22,0.28,steel)
		Form.box(self,base+Vector3(radius,0.52*height_m,0),Vector3(0.9,height_m,0.44),steel)
		Form.box(self,base+Vector3(radius,height_m,0),Vector3(1.4,0.34,1.2),sodium)
	for z in [-281.0,-343.0,-431.0]:
		_yard_lamp(Vector3(-435,0,z),19.0)
		if z==-343.0:
			_flood(self,Vector3(-435,18.7,z),Vector3(-470,8,z-4),68.0,Color("#efcba0"))
	_shed(Vector3(-552,0,-356),45.0,19.0,69.0)
	# Banded exhaust stacks and their access decks define the working skyline.
	plume.shader = preload("res://shaders/stack_vapour.gdshader")
	plume.set_shader_parameter("billows",preload("res://shaders/port_turbulence.tres"))
	for base in [Vector3(-116,0,-389),Vector3(-546,0,-393)]:
		for i in 2:
			var stack: Vector3 = base+Vector3(10.0*i,0,3.0*i)
			var h := 47.0-float(i)*9.0
			for j in 6:
				Form.cyl(self,stack+Vector3.UP*(j+0.5)*h/6.0,1.8-float(j)*0.13,h/6.0,oxide if j%2==1 else ivory,16)
			Form.cyl(self,stack+Vector3.UP*h*0.75,1.9,0.40,steel,16)
			var rim: Vector3 = stack+Vector3(0,h-0.36,1.32)
			Form.box(self,rim,Vector3(0.64,0.45,0.48),red)
			beacons.add(rim+Vector3.BACK*0.28,Glow.RED,0.83)
			if i==int(stack.x < -300.0):
				_steam(stack+Vector3.UP*h,1.0 if i==0 else 0.72)
		for j in 3:
			Form.box(self,base+Vector3(5,10+j*9,1.5),Vector3(11.5,0.58,3.1),steel)
			Form.box(self,base+Vector3(3,10.4+j*9,3.12),Vector3(1.0,0.5,0.25),sodium)
	var process := ShaderMaterial.new()
	process.shader = preload("res://shaders/terminal_pipework.gdshader")
	process.set_shader_parameter("patina",preload("res://assets/harbor/quay-steel.jpg"))
	_terminal(process,Vector3(-154,0.18,-345),0.0,1.0)
	Form.box(self,Vector3(-470,-2.49,-503),Vector3(143,5.26,122),steel)
	_terminal(process,Vector3(-435,0.14,-506),PI,1.12)
	beacons.mount(self)
	_merge_shore_fittings()
	# Shore floods illuminate the berth without entering the road/car light lists.
	for mesh: GeometryInstance3D in find_children("*","GeometryInstance3D",true,false):
		mesh.layers = 5

func _steam(source: Vector3, size_m: float) -> void:
	var cloud := Form.box(self,source,Vector3(92,38,36),plume)
	cloud.add_to_group("port_vapour")
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.rotation = Vector3(0,-0.425,0.34)
	cloud.scale = Vector3.ONE*size_m
	cloud.position += cloud.basis*Vector3(43,6,0)

func _terminal(material: ShaderMaterial, base: Vector3, azimuth: float, scale_factor: float) -> void:
	var unit := preload("res://assets/harbor/terminal.glb").instantiate() as Node3D
	var light := Glow.new()
	for node: Node3D in unit.get_children():
		if node is MeshInstance3D:
			node.material_override = material
		else:
			var warm := String(node.name).begins_with("Warm")
			light.add(node.position,Glow.WARM if warm else Glow.COOL,0.66)
			node.free()
	light.mount(unit)
	add_child(unit)
	unit.position = base
	unit.rotation.y = azimuth
	unit.scale = Vector3.ONE*scale_factor

# Static pipework, roof edges and tank bands share materials. Merge within
# each part of the waterfront so one ship-side view need not submit every ring.
func _merge_shore_fittings() -> void:
	var regions := [{},{}]
	for item in get_children():
		var piece := item as MeshInstance3D
		if not piece or not piece.material_override is StandardMaterial3D:
			continue
		var region: Dictionary = regions[int(piece.position.x < -300.0)]
		var material := piece.material_override
		if not region.has(material):
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			region[material] = surface
		region[material].append_from(piece.mesh,0,piece.transform)
		piece.free()
	for region: Dictionary in regions:
		for material: Material in region:
			Form.put(self,region[material].commit(),Vector3.ZERO,material)

func _shed(base: Vector3, width: float, height_m: float, depth: float) -> void:
	var siding := cladding.duplicate() as ShaderMaterial
	siding.set_shader_parameter("facade_m",Vector2(width,height_m))
	Form.box(self,base+Vector3.UP*height_m/2,Vector3(width,height_m,depth),siding)
	for side: float in [-1.0,1.0]:
		var roof := Form.box(self,base+Vector3(0,height_m+1.0,side*depth/4),Vector3(width+1.2,0.56,depth/2+0.8),steel)
		roof.rotation.x = side*atan(4.0/depth)
	for x in range(4,int(width)-4,12):
		var front := base+Vector3(x-width/2,0,depth/2+0.1)
		for post: float in [-2.72,2.72]:
			Form.box(self,front+Vector3(post,3.5,0),Vector3(0.22,7.0,0.27),steel)
		Form.box(self,front+Vector3(0,7.6,0.45),Vector3(6.2,0.27,1.55),steel)
		Form.box(self,front+Vector3(0,7.40,0.58),Vector3(1.75,0.18,0.38),sodium)
		beacons.add(front+Vector3(0,7.33,0.79),Glow.WARM,0.5)

func _yard_lamp(base: Vector3, height_m: float) -> void:
	Form.cyl(self,base+Vector3.UP*height_m/2,0.21,height_m,steel,12)
	Form.box(self,base+Vector3.UP*height_m,Vector3(3.55,0.48,1.26),steel)
	for x in [-1.13,0.0,1.13]:
		var face := Form.box(self,base+Vector3(x,height_m-0.19,0.59),Vector3(0.82,0.61,0.27),white)
		face.rotation.x = 0.54
	var emitter := to_global(base+Vector3.UP*height_m)
	beacons.add(base+Vector3(0,height_m-0.23,1.0),Glow.COOL,2.1)
	water_lamps.append(Vector4(emitter.x,emitter.y,emitter.z,-1.0))

func _flood(parent: Node3D, p: Vector3, target: Vector3, reach: float, tint: Color) -> void:
	var lamp := SpotLight3D.new()
	parent.add_child(lamp)
	lamp.position = p
	lamp.basis = Basis.looking_at(target-p)
	lamp.spot_range = reach
	lamp.spot_angle = 43.0
	lamp.spot_attenuation = 0.82
	lamp.light_energy = 4.8
	lamp.light_color = tint
	lamp.light_cull_mask = 4

func _beam(parent: Node3D, a: Vector3, b: Vector3, thickness: float, paint: Material) -> void:
	var beam := Form.box(parent,(a+b)*0.5,Vector3(thickness,thickness,a.distance_to(b)),paint)
	beam.basis = Basis.looking_at(b-a)
