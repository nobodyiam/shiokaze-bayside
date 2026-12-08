extends SceneTree
## Native readbacks from the shipping mist and seawater materials at fixed bearings.
const Beacon = preload("res://west_light.gd")
var camera := Camera3D.new()
var failures := 0

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if ok: print("PASS: ",detail)
	else:
		failures += 1
		push_error(detail)

func green() -> float:
	for frame in 4:
		await RenderingServer.frame_post_draw
	var field := root.get_texture().get_image()
	var box := Rect2i(field.get_size()/2-Vector2i(3,3),Vector2i(7,7))
	var sum := 0.0
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			sum += field.get_pixel(x,y).g
	return sum/float(box.get_area())

func _test() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,360)
	var world := Node3D.new()
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(world)
	var road := preload("res://harbor.gd").new()
	world.add_child(road)
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://shaders/port_sky.gdshader")
	road.set_night(true,sky)
	road.weather.reset()
	road.hide()
	road.process_mode = Node.PROCESS_MODE_DISABLED
	var lamp := road.get_node("WestLight") as Node3D
	var focus := lamp.to_global(Vector3.UP*Beacon.FOCAL_HEIGHT)
	var parameter: Vector4 = road.harbor_water.get_shader_parameter("west_light")
	check(parameter.is_equal_approx(Vector4(focus.x,focus.y,focus.z,1.0))
		and parameter==road.weather.mist.material_override.get_shader_parameter("west_light"),"water and air use the built lantern's focal plane")
	check(Beacon.direction(17.25).is_equal_approx(-Beacon.direction(17.25+Beacon.REVOLUTION/2.0)),"the opposite panel revisits a fixed bearing after half a revolution")
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.far = 1500.0
	world.add_child(camera)
	var mist := road.weather.mist.duplicate() as MeshInstance3D
	world.add_child(mist)
	camera.position = focus+Vector3(50,-1.0,70)
	camera.look_at(focus+Vector3(50,-1.0,0))
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.UP)
	var dark := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.RIGHT)
	var bright := await green()
	print("AIR away %.4f, across %.4f"%[dark,bright])
	check(bright>dark+0.012,"suspended droplets brighten where the turning panel crosses the sightline")
	camera.environment.background_color = Color(0.26,0.26,0.26)
	var sky_bright := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.UP)
	var sky_dark := await green()
	var dark_gain := Color(bright,bright,bright).srgb_to_linear().g-Color(dark,dark,dark).srgb_to_linear().g
	var sky_gain := Color(sky_bright,sky_bright,sky_bright).srgb_to_linear().g-Color(sky_dark,sky_dark,sky_dark).srgb_to_linear().g
	print("AIR panel contribution over black %.5f, over grey %.5f"%[dark_gain,sky_gain])
	check(sky_gain>0.001 and absf(sky_gain-dark_gain)<0.0018,"the panel adds the same light over the night sea and a brighter sky within display quantization")
	camera.environment.background_color = Color.BLACK
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.RIGHT)
	var wall := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(12,12,0.5)
	wall.mesh = slab
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	wall.material_override = black
	wall.position = focus+Vector3(50,-1.0,30)
	world.add_child(wall)
	var blocked := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.UP)
	var behind := await green()
	check(absf(blocked-behind)<0.008,"a nearer solid surface cuts the sweep off at its real depth")
	wall.free()
	mist.free()
	var sea := MeshInstance3D.new()
	var expanse := PlaneMesh.new()
	expanse.size = Vector2(1300,1300)
	sea.mesh = expanse
	sea.material_override = road.harbor_water
	sea.position = Vector3(focus.x,-4.05,focus.z)
	world.add_child(sea)
	camera.position = sea.position+Vector3(420,7,0)
	var bounce := 420.0*(focus.y-sea.position.y)/(focus.y-sea.position.y+7.0)
	camera.look_at(sea.position+Vector3(bounce,0,0))
	Engine.time_scale = 0.0
	var water_dark := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.RIGHT)
	var glint := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.LEFT)
	var second := await green()
	print("WATER away %.4f, first %.4f, opposite %.4f"%[water_dark,glint,second])
	check(glint>water_dark+0.025 and absf(second-glint)<0.012,"water facets return both panel flashes at the specular bearing")
	# Move an opening rain band over the midpoint of the incident ray.
	# Freeze the waves and subtract the background at each weather setting.
	var middle := sea.position+Vector3(bounce*0.5,0,0)
	RenderingServer.global_shader_parameter_set("port_front",Vector4(0,middle.z+0.28*middle.x+824.0,1.0,1.0))
	var wet_flash := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.UP)
	var wet_dark := await green()
	RenderingServer.global_shader_parameter_set("port_front",Vector4(0,middle.z+6000.0,1.0,0.0))
	var clear_dark := await green()
	RenderingServer.global_shader_parameter_set("west_optic",Vector2.RIGHT)
	var clear_flash := await green()
	print("WATER clear pulse %.4f, through rain %.4f"%[clear_flash-clear_dark,wet_flash-wet_dark])
	check(clear_flash-clear_dark>wet_flash-wet_dark+0.025,"the moving rain between the lantern and the water subdues its reflected flash")
	Engine.time_scale = 1.0
	world.free()
	await process_frame
	quit(1 if failures else 0)
