extends SceneTree
## GPU regression for the projected S30 dipped beams on a matte wall at 25 m.
const Lamps = preload("res://s30_headlamps.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		failed = true
		push_error(detail)

func sample_wall() -> Image:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func level(wall: Image, x: float,y: float) -> float:
	var scale := wall.get_height()/6.0
	return wall.get_pixel(roundi(wall.get_width()*0.5+x*scale),roundi(wall.get_height()*0.5-(y-0.65)*scale)).get_luminance()

func intensity(wall: Image,camera: Camera3D,horizontal: float,down: float) -> float:
	var slope := Vector2(tan(deg_to_rad(horizontal)),-tan(deg_to_rad(down)))
	var spot := Vector3(25.0*slope.x,Lamps.OPTIC.y+25.0*slope.y,Lamps.OPTIC.z-25.0)
	var pixel := Vector2i(camera.unproject_position(spot).round())
	var value := wall.get_pixelv(pixel).get_luminance()
	# Undo inverse square falloff and the incidence cosine on the flat screen.
	return value*pow(1.0+slope.length_squared(),1.5)

func check_distribution(lamps,body,wall,camera) -> void:
	# Co-locate the two lenses to measure one distribution without parallax.
	root.use_hdr_2d = RenderingServer.get_current_rendering_method()!="gl_compatibility"
	lamps.use(body,true,Vector3(0,Lamps.OPTIC.y,Lamps.OPTIC.z))
	RenderingServer.global_shader_parameter_set("s30_dipped_power",160.0)
	wall.mesh.size = Vector2(18,14)
	camera.size = 10.4
	camera.position.y = -1.05
	var frame := await sample_wall()
	var axial := intensity(frame,camera,0.0,1.5)
	var foreground := intensity(frame,camera,0.0,5.0)/maxf(axial,0.0001)
	var apron := intensity(frame,camera,0.0,10.0)/maxf(axial,0.0001)
	var handedness := intensity(frame,camera,-5.0,1.5)/maxf(intensity(frame,camera,5.0,1.5),0.0001)
	print("Dipped wall ratios at 5 and 10 degrees down, and left/right at 5 degrees: ",[foreground,apron,handedness])
	check(axial>0.02 and foreground>0.23 and foreground<0.44 and apron<0.08,
		"the strong forward band gives way to a dimmer foreground instead of a bright pool at the bumper")
	check(handedness>1.55 and handedness<2.6,"the near-side shoulder receives the stronger part of the measured low beam")
	lamps.use(body,false)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("A GPU viewport is required for the headlamp wall test.")
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(850,340)
	var bay := Node3D.new()
	bay.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(bay)
	var body := MeshInstance3D.new()
	bay.add_child(body)
	var lamps := Lamps.new()
	bay.add_child(lamps)
	var camera := Camera3D.new()
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.0
	camera.position = Vector3(0,0.65,-4)
	bay.add_child(camera)
	var wall := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(18,8)
	wall.mesh = sheet
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matte := StandardMaterial3D.new()
	matte.albedo_color = Color(0.55,0.55,0.55)
	wall.material_override = Lamps.finish(matte)
	wall.position = Vector3(0,0.65,Lamps.OPTIC.z-25.0)
	bay.add_child(wall)
	lamps.use(body,true)
	var dipped := await sample_wall()
	check(level(dipped,-4,0.95)>0.20 and level(dipped,4,0.95)<0.035,"the left shoulder rises above the opposing beam")
	check(level(dipped,4,0.15)>0.20 and level(dipped,4,0.65)<0.035,"the right cutoff dips below the headlamp centre")
	body.rotation.x = deg_to_rad(-1.6)
	var braking := await sample_wall()
	check(level(braking,-4,0.95)<0.04 and level(braking,4,-0.65)>0.20,"body dive lowers both beams on the wall")
	body.rotation.x = 0.0
	var van := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.7,2.4,1.5)
	van.mesh = box
	van.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	van.position = Vector3(0,1.1,-13.6)
	bay.add_child(van)
	van.add_to_group("port_lamp_occluder")
	var shadow := await sample_wall()
	for i in lamps.screens.size():
		var depth: Image = lamps.screens[i].get_texture().get_image()
		var front := van.global_position+Vector3.BACK*box.size.z*0.5
		var pixel := Vector2i(lamps.eyes[i].unproject_position(front))
		var code := depth.get_pixelv(pixel)
		var packed := roundi(code.r*255.0)*256+roundi(code.g*255.0)
		var metres := lamps.eyes[i].far*(1.0-packed/65535.0)
		var expected: float = -lamps.eyes[i].to_local(front).z
		check(absf(metres-expected)<0.004,
			"lamp %d reads the van's front face at %.3f m (expected %.3f)"%[i,metres,expected])
	check(level(shadow,0,0.05)<0.03 and level(shadow,4,0.05)>0.20,"a vehicle blocks both lamps without darkening the adjacent lane")
	check(level(shadow,1.70,0.05)>0.06 and level(shadow,1.70,0.05)<level(dipped,1.70,0.05)*0.90,"the two lenses cast separate shadow edges")
	van.position.x = -6
	var moved := await sample_wall()
	check(level(moved,0,0.05)>0.20,"the lane brightens again as the vehicle moves aside")
	van.position.x = 0.0
	await sample_wall()
	van.position.z = 4.0
	var empty := await sample_wall()
	check(level(empty,0,0.05)>=level(dipped,0,0.05)-0.02 and lamps.screens[0].render_target_update_mode==SubViewport.UPDATE_DISABLED,
		"an empty beam suspends the depth views without sampling a stale obstacle")
	van.position.z = -13.6
	check(level(await sample_wall(),0,0.05)<0.03,"the first returning vehicle reactivates both beams")
	lamps.use(body,false)
	var dark := await sample_wall()
	check(level(dark,-4,0.15)<0.02 and level(dark,4,0.15)<0.02,"switching off the lamps removes the projected light")
	van.hide()
	await check_distribution(lamps,body,wall,camera)
	bay.queue_free()
	await process_frame
	quit(1 if failed else 0)
