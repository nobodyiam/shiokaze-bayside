extends RefCounted
## Integrate only the rotating spokes over the shutter. The disc, calliper
## and open space behind them keep their own depths in both representations.
const EXPOSURE := 1.0/120.0
const SECTORS := 72
static var meshes: Dictionary[Vector3,ArrayMesh] = {}
var wheels: Array[MeshInstance3D] = []
var opaque: Array[ShaderMaterial] = []
var swept: Array[ShaderMaterial] = []
var compounds: Array[ShaderMaterial] = []
var section_half := Vector4.ZERO
var water := 0.0
var disc := ShaderMaterial.new()
var count: int

func mount(assemblies: Array[MeshInstance3D], radius: float, spokes: int, rim: float) -> void:
	count = spokes
	disc.shader = preload("res://shaders/brake_iron.gdshader")
	disc.set_shader_parameter("rim",rim)
	for source in assemblies:
		# The outward lip protrudes beyond the widest part of the tyre.
		var box := source.mesh.get_aabb()
		var half := box.end.x if box.get_center().x<0.0 else box.position.x
		section_half[wheels.size()] = absf(half)
		var shape := Vector3(-half,radius,rim)
		if not meshes.has(shape):
			meshes[shape] = _revolve(shape)
		var solid := ShaderMaterial.new()
		solid.shader = preload("res://shaders/rolling_wheel.gdshader")
		var row := 0 if spokes==8 else (3 if spokes==5 else (2 if absf(half)>0.115 else 1))
		solid.set_shader_parameter("mold_map",preload("res://assets/garage/tire-molds.png"))
		solid.set_shader_parameter("fit_row",row)
		solid.set_shader_parameter("rim",rim)
		solid.set_shader_parameter("nominal_radius",radius)
		solid.set_shader_parameter("spokes",spokes)
		var exposure := ShaderMaterial.new()
		exposure.shader = preload("res://shaders/swept_spokes.gdshader")
		exposure.set_shader_parameter("rim",rim)
		exposure.set_shader_parameter("spokes",spokes)
		var wheel := MeshInstance3D.new()
		wheel.mesh = meshes[shape]
		wheel.layers = source.layers
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wheel.set_surface_override_material(0,solid)
		wheel.set_surface_override_material(1,exposure)
		wheel.hide()
		source.add_child(wheel)
		wheels.append(wheel)
		opaque.append(solid)
		swept.append(exposure)
		for name in ["Tyre compound","Intake cavities"]:
			for i in source.mesh.get_surface_count():
				var original := source.mesh.surface_get_material(i) as StandardMaterial3D
				if original.resource_name!=name:
					continue
				var skin := ShaderMaterial.new()
				skin.shader = preload("res://shaders/tire_compound.gdshader")
				skin.set_shader_parameter("mold_map",preload("res://assets/garage/tire-molds.png"))
				skin.set_shader_parameter("fit_row",row)
				skin.set_shader_parameter("rim",rim)
				skin.set_shader_parameter("nominal_radius",radius)
				skin.set_shader_parameter("compound",original.albedo_color)
				skin.set_shader_parameter("rough",original.roughness)
				source.set_surface_override_material(i,skin)
				compounds.append(skin)
				if name=="Tyre compound":
					solid.set_shader_parameter("rubber",original.albedo_color)
		for i in source.mesh.get_surface_count():
			var metal := source.mesh.surface_get_material(i) as StandardMaterial3D
			if metal.resource_name=="Brake iron":
				disc.set_shader_parameter("iron",metal.albedo_color)
				solid.set_shader_parameter("iron",metal.albedo_color)
				source.set_surface_override_material(i,disc)
	match_paint(assemblies[0])

func match_paint(source: MeshInstance3D) -> void:
	for i in source.mesh.get_surface_count():
		var mat := source.get_active_material(i) as StandardMaterial3D
		if mat==null:
			continue
		var key := ""
		match mat.resource_name:
			"Cast magnesium", "Forged champagne alloy": key = "alloy"
			"Polished aluminium": key = "lip"
			"Window seals and satin mouldings": key = "cap"
			_: continue
		for solid in opaque:
			solid.set_shader_parameter(key,mat.albedo_color)
			if key=="lip" and count!=8:
				solid.set_shader_parameter("cap",mat.albedo_color)
		if key=="alloy":
			for spokes in swept:
				spokes.set_shader_parameter(key,mat.albedo_color)

func ride(i: int, height: float) -> void:
	opaque[i].set_shader_parameter("ride_height",height)
	for compound in range(i*2,i*2+2):
		compounds[compound].set_shader_parameter("ride_height",height)

func wet(film: float, speed: float, dt: float) -> void:
	var target := film*smoothstep(0.0,8.0,speed)
	var next := lerpf(water,target,1.0-exp(-dt*(0.13+speed/(4.8 if target>water else 22.0))))
	set_water(target if absf(next-target)<0.0005 else next)

func set_water(next: float) -> void:
	if is_equal_approx(next,water):
		return
	water = next
	for material in opaque:
		material.set_shader_parameter("wet_rubber",water)
	for skin in compounds:
		skin.set_shader_parameter("wet_rubber",water)

func expose(i: int, angular_speed: float) -> void:
	var sweep := absf(angular_speed)*count*EXPOSURE/TAU
	var wheel := wheels[i]
	var turns := sweep/count
	var enabled := sweep>(0.22 if wheel.visible else 0.25)
	if enabled:
		opaque[i].set_shader_parameter("exposure_turns",turns)
		opaque[i].set_shader_parameter("sweep",sweep)
		swept[i].set_shader_parameter("sweep",sweep)
	else:
		for j in range(2*i,2*i+2):
			compounds[j].set_shader_parameter("exposure_turns",turns)
	if enabled!=wheel.visible:
		var source := wheel.get_parent() as MeshInstance3D
		source.layers = 0 if enabled else wheel.layers
		wheel.visible = enabled

static func _ring(surface: SurfaceTool, section: Array, side: float, w: float, part: int, start: int, sectors := SECTORS) -> int:
	# A fresh row of indices on each side of a material boundary keeps a
	# machined face from inheriting the adjacent shoulder normal.
	for i in section.size():
		var point: Vector2 = section[i]
		var before: Vector2 = point-section[maxi(0,i-1)]
		var after: Vector2 = section[mini(i+1,section.size()-1)]-point
		var tangent := (before.normalized()+after.normalized()).normalized()
		for j in sectors:
			var radial := Vector2.from_angle(j*TAU/sectors)
			surface.set_normal(Vector3(-side*tangent.y,tangent.x*radial.x,tangent.x*radial.y))
			surface.set_uv(Vector2(point.y,point.x/w))
			surface.set_uv2(Vector2(part,0))
			surface.add_vertex(Vector3(side*point.x,point.y*radial.x,point.y*radial.y))
	for i in section.size()-1:
		for j in sectors:
			var a := start+i*sectors+j
			var b := start+i*sectors+posmod(j+int(side),sectors)
			for corner: int in [a,a+sectors,b,b,a+sectors,b+sectors]:
				surface.add_index(corner)

	return start+section.size()*sectors

static func _revolve(shape: Vector3) -> ArrayMesh:
	var side := signf(shape.x)
	var w := absf(shape.x)
	var r := shape.y
	var rim := shape.z
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := 0
	# Extra tread vertices resolve the changing intersection with the road
	# as a loaded tyre rolls through a sector. The rim stays rigid.
	start = _ring(solid,[Vector2(-0.93*w,0.67*r),Vector2(-w,0.80*r),Vector2(-0.99*w,0.90*r),
		Vector2(-0.83*w,0.972*r),Vector2(-0.65*w,0.994*r),Vector2(-0.48*w,r),
		Vector2(0.48*w,r),Vector2(0.65*w,0.994*r),Vector2(0.83*w,0.972*r),
		Vector2(0.99*w,0.90*r),Vector2(w,0.80*r),Vector2(0.93*w,0.67*r)],side,w,0,start,3*SECTORS)
	start = _ring(solid,[Vector2(-0.72*w,rim),Vector2(-0.72*w,rim+0.010),Vector2(0.93*w,rim+0.010),
		Vector2(1.025*w,rim+0.006),Vector2(1.025*w,rim-0.002),
		Vector2(0.84*w,rim-0.010),Vector2(0.52*w,rim-0.022)],side,w,1,start)
	start = _ring(solid,[Vector2(-0.019,0.001),Vector2(-0.019,0.78*rim),
		Vector2(-0.012,0.78*rim),Vector2(-0.012,0.715*rim),Vector2(0.002,0.715*rim),
		Vector2(0.002,0.78*rim),Vector2(0.009,0.78*rim),Vector2(0.010,0.765*rim),
		Vector2(0.010,0.48*rim),Vector2(0.016,0.44*rim),Vector2(0.017,0.001)],side,w,2,start)
	start = _ring(solid,[Vector2(0.053,0.064),Vector2(0.081,0.066),Vector2(0.091,0.048),
		Vector2(0.094,0.032),Vector2(0.101,0.030),Vector2(0.103,0.001)],side,w,3,start)
	var result := solid.commit()
	var spokes := SurfaceTool.new()
	spokes.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(spokes,[Vector2(0.71*w,0.94*rim),Vector2(0.83*w,0.76*rim),
		Vector2(0.74*w,0.42*rim),Vector2(0.65*w,0.20*rim)],side,w,0,0)
	return spokes.commit(result)
