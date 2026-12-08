extends SceneTree
## Measure light in an empty volume, with no pavement or headlight-lit mesh.
const Lamps = preload("res://s30_headlamps.gd")
var camera := Camera3D.new()
var veil := ShaderMaterial.new()
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func measure() -> float:
	for frame in 4:
		await RenderingServer.frame_post_draw
	var field := root.get_texture().get_image()
	var total := 0.0
	for y in range(-4,5):
		for x in range(-4,5):
			total += field.get_pixelv(field.get_size()/2+Vector2i(x,y)).get_luminance()
	return total/81.0

func check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		failed = true
		push_error(detail)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,360)
	var world := Node3D.new()
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(world)
	var body := MeshInstance3D.new()
	world.add_child(body)
	var lamps := Lamps.new()
	world.add_child(lamps)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	world.add_child(camera)
	camera.position = Vector3(6,0.65,-14)
	camera.look_at(Vector3(0,0.44,-14))
	camera.far = 150.0
	var air := MeshInstance3D.new()
	var frame := QuadMesh.new()
	frame.size = Vector2(2,2)
	air.mesh = frame
	air.custom_aabb = AABB(Vector3.ONE*-200.0,Vector3.ONE*400.0)
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.shader = preload("res://shaders/sea_mist.gdshader")
	veil.set_shader_parameter("turbulence",preload("res://assets/harbor/air-shadows.png"))
	veil.set_shader_parameter("casters",preload("res://assets/harbor/air-shadows.png"))
	veil.set_shader_parameter("extent_m",Vector3.ONE*400.0)
	veil.set_shader_parameter("to_light",Transform3D.IDENTITY)
	veil.set_shader_parameter("portal",Vector3(0,0,500))
	veil.set_shader_parameter("forward",Vector2(0,-1))
	veil.set_shader_parameter("tunnel_length",100.0)
	air.material_override = veil
	world.add_child(air)
	RenderingServer.global_shader_parameter_set("port_night",true)
	RenderingServer.global_shader_parameter_set("port_front",Vector4(0,810,1,1))
	var unlit := await measure()
	lamps.use(body,true)
	var lit := await measure()
	print("Across beam: unlit %.4f, dipped %.4f"%[unlit,lit])
	check(lit>unlit+0.006,"the lamps illuminate suspended moisture across the view ray")
	var blocker := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(10,4,0.4)
	blocker.mesh = slab
	blocker.position = Vector3(0,1.3,-5.5)
	blocker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	world.add_child(blocker)
	blocker.add_to_group("port_lamp_occluder")
	var shadow := await measure()
	print("Across beam behind blocker: %.4f"%shadow)
	check(absf(shadow-unlit)<0.006,"the two depth views shadow the air downstream of an opaque vehicle")
	blocker.hide()
	var clear := await measure()
	check(absf(clear-lit)<0.006,"the beam returns when the occluder leaves")
	veil.set_shader_parameter("portal",Vector3.ZERO)
	var dry := await measure()
	lamps.use(body,false)
	var dry_unlit := await measure()
	check(absf(dry-dry_unlit)<0.002,"a sideways view within the covered bore contributes no outdoor headlight mist")
	world.free()
	await process_frame
	quit(1 if failed else 0)
