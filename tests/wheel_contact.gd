extends SceneTree
## Inspect the rendered contact edge and the actual transmission of light
## through the spinning assembly. Run with the normal graphics driver.
const Car = preload("res://car.gd")
const STEP := 1.0/60.0
const LAYER := 512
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
	for tick in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func footprint(image: Image, wheel: Vector3, y: float) -> float:
	var a := camera.unproject_position(Vector3(wheel.x,y,wheel.z))
	var b := camera.unproject_position(Vector3(wheel.x,y,wheel.z+0.1))
	var scale := absf(a.x-b.x)*10.0
	var dark := 0
	for x in range(roundi(a.x-scale*0.25),roundi(a.x+scale*0.25)):
		var color := image.get_pixel(x,roundi(a.y))
		if color.r<0.7 or color.b<0.7:
			dark += 1
	return dark/scale

func backdrop(first: Image, second: Image, hub: Vector3, radius: float) -> float:
	var difference := 0.0
	for j in 128:
		var angle := TAU*j/128.0
		var point := hub+Vector3(0,cos(angle),sin(angle))*radius
		var px := Vector2i(camera.unproject_position(point))
		difference += absf(first.get_pixelv(px).g-second.get_pixelv(px).g)
	return difference/128.0

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(700,500)
	root.add_child(car)
	car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(camera)
	camera.cull_mask = LAYER
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.81
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.MAGENTA
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.8
	for model in Car.GARAGE.size():
		car.pick(model)
		var axle := car.uprights[1]
		var caliper := axle.get_node("WheelFrontRCaliper") as MeshInstance3D
		caliper.layers = LAYER
		car.wheel_surfaces[1].layers = LAYER
		car.wheel_exposure.wheels[1].layers = LAYER
		var hub := axle.global_position
		var aim := Vector3(hub.x,0.31,hub.z)
		camera.position = aim+Vector3(2,0,0)
		camera.look_at(aim)
		var still := await photo()
		var rest := footprint(still,hub,0.002)
		var caliper_origin := caliper.position
		# Brake and turn left for long enough to reach the transferred load.
		for tick in 90:
			car._roll_tyres(53.0,0.23,-6.5,8.0,STEP)
		hub = axle.global_position
		var rolling := await photo()
		var loaded := footprint(rolling,hub,0.002)
		var below := footprint(rolling,hub,-0.005)
		if model==0:
			# At constant load the silhouette must not visibly shorten when a
			# different tread sector reaches the road.
			var spin := car.spin_wheels[1]
			var saved := spin.transform
			var lengths: Array[float] = [loaded]
			for phase in 5:
				spin.rotate_x(deg_to_rad(1.0))
				lengths.append(footprint(await photo(),hub,0.002))
			spin.transform = saved
			check(lengths.max()-lengths.min()<0.008,"the Z holds its loaded contact length through a rotating tread sector")
		camera.environment.background_color = Color.GREEN
		var green := await photo()
		var rim := 0.198 if model==0 else 0.220
		var open := backdrop(rolling,green,hub,0.85*rim)
		var closed := backdrop(rolling,green,hub,0.56*rim)
		print("model %d footprint rest/loaded/below %.4f %.4f %.4f m, aperture / iron %.3f %.3f" % [model,rest,loaded,below,open,closed])
		check(rest>0.13 and rest<0.23 and loaded>rest+0.035 and below<0.005,
			"the rendered tyre flattens under load and stays on the pavement, model %d"%model)
		check(open>0.22 and closed<0.03,"the rolling spoke gaps reveal the backdrop beyond the solid rotor, model %d"%model)
		check(caliper.get_parent()==axle and caliper.position==caliper_origin and caliper.basis.is_equal_approx(Basis.IDENTITY),
			"the brake caliper stays fixed to the upright through rotation, model %d"%model)
		check(absf(car.roll_step[1])>absf(car.roll_step[0]) and car.footprint_width[1]>car.footprint_width[0],
			"the loaded outside tyre rolls farther and clears a wider wet track, model %d"%model)
		var radius: float = car.spec.radius
		var balanced := 0.0
		for i in car.uprights.size():
			var static_share := car.suspension.static_load[i]/car.suspension.static_load.dot(Vector4.ONE)
			balanced += static_share*(radius*1.042-car.uprights[i].position.y)/(0.042*radius)
		check(absf(balanced-1.0)<0.004,"load transfer preserves total supported weight, model %d"%model)
		car.wheel_exposure.wet(0.7,53.0,0.12)
		var fresh := car.wheel_exposure.water
		car.wheel_exposure.wet(0.0,53.0,0.12)
		var carried := car.wheel_exposure.water
		car.reset_at(Vector3.ZERO,Vector3.FORWARD)
		check(fresh>carried and carried>0.1 and car.wheel_exposure.water==0.0,
			"wet rubber carries film into shelter and a new drive clears it, model %d"%model)
		camera.environment.background_color = Color.MAGENTA
	car.queue_free()
	camera.queue_free()
	await process_frame
	quit(1 if failed else 0)
