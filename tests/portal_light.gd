extends SceneTree
## GPU checks for the measured portal field and the approaching headlamp optics.
const Car = preload("res://car.gd")
var camera := Camera3D.new()
var stage := Node3D.new()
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
	for tick in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func level(image: Image, centre: Vector2i, extent: Vector2i) -> float:
	var area := Rect2i(centre-extent,2*extent).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	var sum := 0.0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			sum += image.get_pixel(x,y).srgb_to_linear().get_luminance()
	return sum

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(800,450)
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	stage.add_child(camera)
	camera.fov = 16.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	RenderingServer.global_shader_parameter_set("port_night",true)
	check_field()
	await check_glare()
	for index in 3:
		await check_lens(index)
	for index in [3,4]:
		await check_rectangular(index)
	stage.queue_free()
	await process_frame
	quit(1 if failed else 0)

func check_field() -> void:
	var dusk := preload("res://assets/harbor/portal-dusk.png").get_image()
	var moon := preload("res://assets/harbor/portal-moon.png").get_image()
	var z9 := roundi(sqrt(9.0/96.0)*(dusk.get_width()-1))
	var z30 := roundi(sqrt(30.0/96.0)*(dusk.get_width()-1))
	var left := dusk.get_height()/2+5
	var right := dusk.get_height()/2+8*16+5
	check(dusk.get_pixel(z9,right).a>0.45 and dusk.get_pixel(z9,left).a<0.015,
		"the western sun passes the exit reveal onto the right wall only")
	check(dusk.get_pixel(z30,right).a<0.015 and dusk.get_pixel(z9,8*16+5).a<0.015,
		"the roof and the opposite portal block the solar disk")
	check(dusk.get_pixel(z30,right).r>0.005 and dusk.get_pixel(z30,right).r<dusk.get_pixel(z9,right).r,
		"indirect daylight continues into the shaded tiles and falls with depth")
	check(dusk.get_pixel(z9,right).r>1.5*moon.get_pixel(z9,right).r,
		"the two portal light fields retain the captured change in incident sky radiance")

func check_glare() -> void:
	var emitter := Node3D.new()
	stage.add_child(emitter)
	var cluster := preload("res://port_glow.gd").new()
	cluster.add(Vector3.ZERO,Color.WHITE,0.12)
	cluster.mount(emitter,2,true)
	camera.position = Vector3(0,-0.15,-7)
	camera.look_at(Vector3.ZERO)
	var centre := root.size/2
	var extent := Vector2i(90,90)
	var full := level(await photo(),centre,extent)
	var screen := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.30,0.30,0.04)
	screen.mesh = shape
	stage.add_child(screen)
	screen.position = Vector3(0,0,-0.40)
	var dark := level(await photo(),centre,extent)
	screen.hide()
	camera.position.y = 0.55
	camera.look_at(Vector3.ZERO)
	var above := level(await photo(),centre,extent)
	camera.position = Vector3(0,-0.15,7)
	camera.look_at(Vector3.ZERO)
	var behind := level(await photo(),centre,extent)
	print("Lens halo integrated energy, in beam / shielded / above / behind: ",[full,dark,above,behind])
	check(full>5.0 and above<0.16*full,"the visible headlamp scatter falls above the dipped cutoff")
	check(dark<0.01*full and behind<0.001*full,"a narrow foreground shield extinguishes even the fringe outside its silhouette")
	screen.free()
	emitter.free()

func check_lens(index: int) -> void:
	var car := Car.new()
	stage.add_child(car)
	car.pick(index)
	car.fit_headlights(index)
	car.head_glow.hide()
	var slot := -1
	for i in car.coachwork.mesh.get_surface_count():
		var mat := car.coachwork.get_active_material(i) as StandardMaterial3D
		if mat and mat.next_pass and mat.next_pass is ShaderMaterial:
			slot = i
			break
	check(slot>=0,"vehicle %d fits the optical return to a real cover"%index)
	if slot<0:
		car.free()
		return
	var cover := car.coachwork.get_active_material(slot)
	var optics := cover.next_pass
	var at: Vector3 = car.spec.head
	var flux := PackedFloat32Array()
	for height: float in [-0.038,0.12]:
		camera.position = at+Vector3(0.06,5.0*height,-5)
		camera.look_at(at)
		cover.next_pass = null
		var off := await photo()
		cover.next_pass = optics
		var on := await photo()
		var centre := Vector2i(camera.unproject_position(at))
		var extent := Vector2i(54,44)
		flux.append(level(on,centre,extent)-level(off,centre,extent))
		if index==2 and height<0:
			var hot := Vector2i(camera.unproject_position(at))
			var unlit := Vector2i(camera.unproject_position(at-Vector3(0.156,0,0)))
			var small := Vector2i(6,6)
			var outer := level(on,hot,small)-level(off,hot,small)
			var inner := level(on,unlit,small)-level(off,unlit,small)
			check(outer>3.0 and inner<0.15*outer,"the R32 uses its outboard low beam and leaves the inboard projector unlit")
			car.show_main_beam(1.0)
			var high := await photo()
			check(level(high,unlit,small)-level(on,unlit,small)>outer*0.55,
				"the physical inboard R32 projector lights when the driver selects main beam")
			car.show_main_beam(0.0)
	print("Glass return, below / above cutoff, model ",index,": ",flux)
	check(flux[0]>25.0 and flux[1]<0.82*flux[0],"vehicle %d resolves the below-cutoff return on the actual front glass"%index)
	car.free()

# A rectangular quartz emitter can have a halo without a separate cover layer.
func check_rectangular(index: int) -> void:
	var car := Car.new()
	stage.add_child(car)
	car.pick(index)
	car.fit_headlights(index)
	if not car.head_glow:
		check(false,"missing rectangular lamp glow on vehicle %d"%index)
		car.free()
		return
	var at: Vector3 = car.spec.head
	var ray := Vector3(0,-0.020,-1)
	var shield := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35,0.25,0.12)
	shield.mesh = box
	shield.position = at+10.0*ray
	stage.add_child(shield)
	var centre := root.size/2
	var extent := Vector2i(16,16)
	for distance: float in [20.0,55.0]:
		camera.position = at+distance*ray
		camera.look_at(at)
		shield.hide()
		car.head_glow.hide()
		var base := level(await photo(),centre,extent)
		car.head_glow.show()
		var gain := level(await photo(),centre,extent)-base
		shield.show()
		var masked := level(await photo(),centre,extent)
		car.head_glow.hide()
		masked -= level(await photo(),centre,extent)
		print("Rectangular lamp, model ",index," at ",distance," m, clear / obscured: ",[gain,masked])
		check(gain>0.0 and absf(masked)<0.01*gain,
			"vehicle %d has a depth-tested glow on its rectangular lamps at %d m"%[index,distance])
	shield.free()
	car.free()
