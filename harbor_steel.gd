extends RefCounted
## Weathered steel sections, turned wheels and lamp cores shared by dock machinery.
enum { BEAM, WHEEL, LAMP }
var parts: Dictionary = {}

func _init() -> void:
	var steel := StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	steel.metallic = 0.30
	steel.roughness = 0.53
	var cube := BoxMesh.new()
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://shaders/quay_steel.gdshader")
	enamel.set_shader_parameter("patina",preload("res://assets/harbor/quay-steel.jpg"))
	cube.material = enamel
	var wheel := CylinderMesh.new()
	wheel.radial_segments = 12
	wheel.rings = 0
	wheel.top_radius = 0.5
	wheel.bottom_radius = 0.5
	wheel.height = 1.0
	wheel.material = steel
	var lens := StandardMaterial3D.new()
	lens.vertex_color_use_as_albedo = true
	lens.vertex_color_is_srgb = true
	lens.emission_enabled = true
	lens.emission = Color("#ffdfae")
	lens.emission_energy_multiplier = 1.45
	var bulb := BoxMesh.new()
	bulb.material = lens
	parts = {BEAM:cube,WHEEL:wheel,LAMP:bulb}

func _batches(pieces: Dictionary) -> Array[MultiMesh]:
	var model: Array[MultiMesh] = []
	for group: int in pieces:
		var batch: Array = pieces[group]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.use_custom_data = group==BEAM
		multi.mesh = parts[group]
		multi.instance_count = batch.size()
		for i in batch.size():
			multi.set_instance_transform(i,batch[i][0])
			multi.set_instance_color(i,batch[i][1])
			if group==BEAM:
				var scale_m: Vector3 = batch[i][0].basis.get_scale().abs()
				var plate := scale_m[scale_m.min_axis_index()]>0.29 and scale_m[scale_m.max_axis_index()]>2.5
				multi.set_instance_custom_data(i,Color(float(plate),0,0,1))
		model.append(multi)
	return model

func _part(pieces: Dictionary, group: int, point: Vector3, size_m: Vector3, color: Color, axes := Basis.IDENTITY) -> void:
	pieces[group].append([Transform3D(axes.scaled_local(size_m),point),color])

func _bar(pieces: Dictionary, a: Vector3, b: Vector3, width: float, depth: float, paint: Color) -> void:
	var line := b-a
	var up := Vector3.RIGHT if absf(line.normalized().y)>0.98 else Vector3.UP
	_part(pieces,BEAM,(a+b)*0.5,Vector3(width,depth,line.length()),paint,Basis.looking_at(line,up))
