extends SceneTree
## GPU checks for the open intake and the resolved image in the pressed low-beam glass.
const Car = preload("res://car.gd")
var car := Car.new()
var camera := Camera3D.new()
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failed = true
		push_error(label)

func photo() -> Image:
	for frame in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func face(name: String) -> int:
	for slot in car.coachwork.mesh.get_surface_count():
		if car.coachwork.mesh.surface_get_material(slot).resource_name==name:
			return slot
	return -1

func from_pose(aim: Vector3, offset: Vector3, fov: float) -> void:
	camera.fov = fov
	camera.position = aim+offset
	camera.look_at(aim)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(832,520)
	car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(car)
	car.pick(0)
	root.add_child(camera)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	await check_intake()
	await check_glass()
	car.queue_free()
	camera.queue_free()
	await process_frame
	quit(1 if failed else 0)

func check_intake() -> void:
	var core := face("S30 radiator matrix")
	var cooler := face("S30 intercooler matrix")
	check(core>=0 and cooler>=0,"separate upper radiator and lower charge cooler")
	if core<0 or cooler<0:
		return
	var radiator := car.coachwork.get_active_material(core)
	var intercooler := car.coachwork.get_active_material(cooler)
	var tag := StandardMaterial3D.new()
	tag.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tag.albedo_color = Color.MAGENTA
	car.coachwork.set_surface_override_material(core,tag)
	car.coachwork.set_surface_override_material(cooler,tag)
	var samples: Array[PackedByteArray] = []
	for slope: float in [0.0,0.12]:
		from_pose(Vector3(0,0.41,-1.92),Vector3(-0.09,2.4*slope,-2.4),18.0)
		var frame := await photo()
		var mask := PackedByteArray()
		for y in 90:
			for x in 47:
				var p := Vector3(lerpf(-0.31,0.31,x/46.0),lerpf(0.370,0.490,y/89.0),-1.887)
				var px := Vector2i(camera.unproject_position(p))
				var rgb := frame.get_pixelv(px)
				mask.append(int(rgb.r>0.5 and rgb.b>0.5 and rgb.g<0.24))
		samples.append(mask)
		var open := mask.count(1)/float(mask.size())
		print("Radiator visibility at slope %.2f = %.3f"%[slope,open])
		check(open>0.25 and open<0.93,"the grille exposes and occludes real core samples at slope %.2f"%slope)
		var px := Vector2i(camera.unproject_position(Vector3(-0.17,0.26,-1.954)))
		var below := frame.get_pixelv(px)
		check(below.r>0.5 and below.b>0.5 and below.g<0.24,"the lower mouth opens onto its separate cooler")
	var changed := 0
	for i in samples[0].size():
		changed += int(samples[0][i]!=samples[1][i])
	var parallax := float(changed)/samples[0].size()
	print("Upper core samples changing occlusion with view angle = %.3f"%parallax)
	check(parallax>0.14,"view elevation changes which points on the fixed radiator are visible past the louvres")
	car.coachwork.set_surface_override_material(core,radiator)
	car.coachwork.set_surface_override_material(cooler,intercooler)

func check_glass() -> void:
	car.fit_headlights(0)
	car.head_glow.hide()
	var slot := face("Clear prismatic headlamp cover")
	var cover := car.coachwork.get_active_material(slot)
	var optics := cover.next_pass
	var axis := Vector3(0.045,sin(0.25),-cos(0.25)).normalized()
	var u := (Vector3.RIGHT-axis*axis.x).normalized()
	var v := u.cross(axis)
	var centre := Vector3(0.626,0.636,-1.825)
	var images: Array[PackedFloat32Array] = []
	for angle: float in [-0.10,0.07]:
		from_pose(centre,Vector3(1.7*angle,-0.057,-1.7),15.0)
		cover.next_pass = null
		var off := await photo()
		cover.next_pass = optics
		var on := await photo()
		var values := PackedFloat32Array()
		var clipped := 0
		for j in 59:
			for i in 59:
				var p := 0.136*Vector2(i/29.0-1.0,j/29.0-1.0)
				if p.length()>0.119: continue
				var crown := 0.048-0.032*p.length_squared()/(0.136*0.136)
				var px := Vector2i(camera.unproject_position(centre+u*p.x+v*p.y+axis*crown))
				var lit := on.get_pixelv(px)
				values.append(lit.get_luminance()-off.get_pixelv(px).get_luminance())
				clipped += int(lit.r>0.97 and lit.g>0.97 and lit.b>0.97)
		images.append(values)
		var sorted := values.duplicate()
		sorted.sort()
		print("Prism return at %.2f rad: P10 %.3f P90 %.3f, white %.3f"%[angle,sorted[int(sorted.size()*0.1)],sorted[int(sorted.size()*0.9)],float(clipped)/values.size()])
		check(sorted[int(sorted.size()*0.9)]-sorted[int(sorted.size()*0.1)]>0.11 and clipped<0.40*values.size(),
			"the bright filament return retains dark detail on the resolved glass")
	var delta := 0.0
	for i in images[0].size():
		delta += absf(images[0][i]-images[1][i])
	print("Mean optic change in fixed lens coordinates %.3f"%(delta/images[0].size()))
	check(delta/images[0].size()>0.076,"the reflector image moves across fixed glass coordinates with the observer")
