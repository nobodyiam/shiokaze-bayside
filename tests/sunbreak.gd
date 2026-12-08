extends SceneTree
## Compare the projected beam with the original cloud bank and a rendered quay.
const Sun = preload("res://port_sunlight.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failed = true
		push_error(label)

func original(bank: Image, point: Vector3, key: Vector3, seconds: float) -> float:
	var local := point-Sun.CENTRE-Vector3(Sun.WIND.x,0,Sun.WIND.y)*seconds
	var horizontal := Vector2(key.x,key.z)
	var origin := Vector2(local.x,local.z)
	var b := origin.dot(horizontal)
	var a := horizontal.length_squared()
	var distance_m := (sqrt(b*b+a*(3850.0*3850.0-origin.length_squared()))-b)/a
	var hit := local+key*distance_m
	var uv := Vector2(0.5+atan2(hit.x,-hit.z)/TAU,(2750.0-hit.y)/2850.0)
	var pixel := Vector2i(uv*Vector2(bank.get_size())).clamp(Vector2i.ZERO,bank.get_size()-Vector2i.ONE)
	return 1.0-bank.get_pixelv(pixel).r

func _run() -> void:
	var bank := preload("res://assets/harbor/squall.png").get_image()
	if bank.is_compressed(): bank.decompress()
	for night in [false,true]:
		var key := Basis.from_euler((Sun.MOON if night else Sun.SUN)*(PI/180.0)).z
		var worst := 0.0
		var total := 0.0
		var invariant := true
		for i in 144:
			var point := Vector3(127.0*sin(i*0.81),fmod(13.71*i,80.0),-i*23.0)
			var seconds := fmod(i*1.71,80.0)
			var actual := Sun.transmission(point,seconds,night)
			var difference := absf(actual-original(bank,point,key,seconds))
			worst = maxf(worst,difference)
			total += difference
			var moved := point+Vector3(Sun.WIND.x,0,Sun.WIND.y)*26.0
			invariant = invariant and absf(actual-Sun.transmission(moved+key*175.0,seconds+26.0,night))<0.0001
		print("cloud reference mean/max ",total/144.0," / ",worst," night ",night)
		check(total/144.0<0.025 and worst<0.18,"beam agrees with the full-resolution cloud bank")
		check(invariant,"light is constant along its ray and follows the wind in world metres")
	if DisplayServer.get_name()!="headless":
		await rendered_quay()
	quit(int(failed))

func levels(eye: Camera3D) -> Vector2:
	for frame in 5: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var values := Vector2.ZERO
	for slot in 2:
		var centre := Vector2i(eye.unproject_position(Vector3(0,0,-80-slot*920)))
		for y in range(-4,5):
			for x in range(-18,19):
				values[slot] += image.get_pixelv(centre+Vector2i(x,y)).srgb_to_linear().get_luminance()
	return values/(9.0*37.0)

func rendered_quay() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(480,380)
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.set_orthogonal(1260.0,0.1,2200.0)
	eye.position = Vector3(0,1100,-540)
	eye.rotation.x = -PI/2.0
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	eye.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var quay := MeshInstance3D.new()
	var concrete := ShaderMaterial.new()
	concrete.shader = preload("res://shaders/quay_apron.gdshader")
	concrete.set_shader_parameter("along",Vector2(0,-1))
	var slab := PlaneMesh.new()
	slab.size = Vector2(400,1350)
	quay.mesh = slab
	quay.material_override = concrete
	quay.position.z = -540
	root.add_child(quay)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Sun.SUN
	root.add_child(sun)
	RenderingServer.global_shader_parameter_set("port_cloud_paths",Sun.PATHS)
	RenderingServer.global_shader_parameter_set("port_front",Vector4(0,0,1,0))
	RenderingServer.global_shader_parameter_set("port_key_fraction",Vector2(1,0))
	sun.light_energy = 1.64
	var clear := await levels(eye)
	RenderingServer.global_shader_parameter_set("port_key_fraction",Vector2(0.09,0))
	sun.light_energy *= 0.09
	var shaded := await levels(eye)
	print("linear quay, two points observed from two exposures ",clear," ",shaded)
	check(clear.y>clear.x*3 and clear.y>0.008,"sunlight and cloud shadow coexist on one continuous concrete slab")
	check(clear.distance_to(shaded)<clear.y*0.045,"the same receivers keep their light when the driver's reference enters shade")
