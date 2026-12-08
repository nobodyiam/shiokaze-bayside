extends SceneTree
## Check the sharp and rough ends of the port's environment reflection with
## two active eyes. The macOS release also publishes the two ends together.
const Port = preload("res://harbor.gd")
var sky := Sky.new()
var surface := ShaderMaterial.new()
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func set_time(night: bool) -> void:
	surface.set_shader_parameter("after_dark",night)
	surface.set_shader_parameter("skyline",preload("res://assets/harbor/city-moon.png") if night else preload("res://assets/harbor/city-dusk.png"))

func reflection() -> Array[Image]:
	var rid := sky.get_rid()
	return [RenderingServer.sky_bake_panorama(rid,1.0,false,Vector2i(128,64)),
		RenderingServer.sky_bake_panorama(rid,1.0,true,Vector2i(32,16))]

func difference(a: Array[Image], b: Array[Image]) -> float:
	var largest := 0.0
	for level in a.size():
		for y in a[level].get_height():
			for x in a[level].get_width():
				var d := a[level].get_pixel(x,y)-b[level].get_pixel(x,y)
				largest = maxf(largest,maxf(absf(d.r),maxf(absf(d.g),absf(d.b))))
	return largest

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size = Vector2i(640,360)
	surface.shader = preload("res://shaders/port_sky.gdshader")
	Port.bind_bay(surface)
	set_time(false)
	surface.set_shader_parameter("light_anchor",Vector3(26,1,-1080))
	RenderingServer.global_shader_parameter_set("port_front",Vector4(85,26,1,0.8))
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.sky_material = surface
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	var driver := Camera3D.new()
	driver.environment = env
	root.add_child(driver)
	var mirror := SubViewport.new()
	mirror.size = Vector2i(192,96)
	mirror.world_3d = root.world_3d
	mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(mirror)
	var rear := Camera3D.new()
	rear.environment = env.duplicate()
	rear.rotation.y = PI
	mirror.add_child(rear)
	await frames(5)
	var dusk := reflection()
	set_time(true)
	await frames(4)
	var moon := reflection()
	check(difference(dusk,moon)>0.08,"the reference captures distinguish the dusk and moonlit port")

	var whole_cube := "--whole-cube" in OS.get_cmdline_user_args()
	# The stock GLES3 filter can differ from a fresh quality capture by one
	# RGB10 code. The release must reproduce the published reference.
	var tolerance := 0.0001 if whole_cube else 1.0/1023.0
	if whole_cube:
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.10
		rear.environment.tonemap_exposure = 0.60
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	await frames(12)
	set_time(false)
	var complete := true
	var latest: Array[Image]
	for i in 12:
		await frames(1)
		latest = reflection()
		if whole_cube:
			complete = complete and minf(difference(latest,moon),difference(latest,dusk))<tolerance
	if whole_cube:
		check(complete,"the two views share a complete sky reflection independent of either display exposure")
	check(difference(latest,dusk)<tolerance,"incremental reflections converge to the fully filtered dusk reference")

	for night: bool in [true,false,true]:
		set_time(night)
		await frames(1)
	await frames(20)
	check(difference(reflection(),moon)<tolerance,"a change received during filtering reaches both eyes with the latest sky")
	quit(1 if failed else 0)
