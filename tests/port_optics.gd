extends SceneTree
## GPU regression. Compare an exposed roadside fitting to a numerical shutter
## integral, then move a backlit target between the two rear lanes of the S30.
const Batch = preload("res://static_box_batch.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failed = true
		push_error(label)

func image_now() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(800,450)
	var stage := Node3D.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	stage.get_world_3d().environment = env
	var eye := Camera3D.new()
	stage.add_child(eye)
	# On linear renderers integrate before the display transfer, as a sensor would.
	root.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	await check_shutter(stage,eye)
	root.use_hdr_2d = false
	await check_silver(stage,eye)
	stage.queue_free()
	await process_frame
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		await check_port_exposure()
	quit(1 if failed else 0)

func check_port_exposure() -> void:
	var game = load("res://game.tscn").instantiate()
	game.profiles.path = "user://port-meter-%d.save"%OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".old"
	root.add_child(game)
	var initial: Vector2 = Vector2(game.environment.tonemap_exposure,game.environment.tonemap_white)
	game.primed_port_modes[Vector3i(game.picked,game.profiles.current().rival,int(game.profiles.current().port_weather))] = true
	await game._start_harbor()
	game.menu.get_parent().hide()
	var card := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	card.mesh = quad
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
		render_mode unshaded,cull_disabled,fog_disabled;
		void vertex() { POSITION = vec4(VERTEX.xy,1.0,1.0); }
		void fragment() {
			float patches[6] = {0.018,0.18,1.0,2.0,4.0,8.0};
			ALBEDO = vec3(patches[clamp(int(UV.x*6.0),0,5)]);
		}"""
	card.material_override = material
	card.position.z = -0.5
	game.camera.add_child(card)
	await image_now()
	var shot := await image_now()
	var light := PackedFloat32Array()
	for i in 6:
		var color := shot.get_pixel(int((i+0.5)*shot.get_width()/6.0),int(0.52*shot.get_height()))
		light.append(color.r if root.use_hdr_2d else color.srgb_to_linear().r)
	print("Port gray scale, scene inputs 0.018/0.18/1/2/4/8: ",light)
	check(light[0]<0.04 and absf(light[1]-0.18)<0.02,"the port camera meters middle gray with detail in the shadows")
	check(light[3]>light[2]+0.08 and light[4]>light[3]+0.05 and light[5]>light[4]+0.03,
		"three highlight stops remain distinct after the driving camera exposure")
	game._back_to_garage()
	check(Vector2(game.environment.tonemap_exposure,game.environment.tonemap_white).is_equal_approx(initial),
		"returning to the garage restores its exposure")
	game.queue_free()
	await process_frame

func check_shutter(stage: Node3D, eye: Camera3D) -> void:
	var group := Node3D.new()
	stage.add_child(group)
	var finish := StandardMaterial3D.new()
	finish.emission_enabled = true
	finish.emission = Color.WHITE
	var pose := Transform3D(Basis.IDENTITY.scaled(Vector3(0.078,0.10,0.13)),Vector3.ZERO)
	Batch.mount(group,BoxMesh.new(),{finish:[pose]},1,{finish:0},true)
	eye.position = Vector3(4.8,0.7,8.0)
	eye.fov = 17.0
	eye.look_at(Vector3.ZERO)
	var travel := 75.0*preload("res://rolling_wheels.gd").EXPOSURE
	Batch.port_shutter.set_shader_parameter("travel_m",travel)
	await image_now()
	var blurred := await image_now()
	Batch.port_shutter.set_shader_parameter("travel_m",0.0)
	var sharp := await image_now()
	var area := Rect2i(blurred.get_size()/2-Vector2i(100,32),Vector2i(200,64))
	var ref := PackedFloat32Array()
	ref.resize(area.size.x*area.size.y)
	const STEPS := 32
	for step in STEPS:
		group.position.z = travel*((step+0.5)/STEPS-0.5)
		var still := (await image_now()).get_region(area)
		for y in area.size.y:
			for x in area.size.x:
				ref[x+y*area.size.x] += still.get_pixel(x,y).r/STEPS
	var total := 0.0
	var blurred_total := 0.0
	var point_error := 0.0
	var motion_error := 0.0
	for y in area.size.y:
		for x in area.size.x:
			var truth := ref[x+y*area.size.x]
			var px := area.position+Vector2i(x,y)
			var value := blurred.get_pixelv(px).r
			total += truth
			blurred_total += value
			point_error += absf(sharp.get_pixelv(px).r-truth)
			motion_error += absf(value-truth)
	print("Shutter flux, absolute error vs 32 samples: ",blurred_total/maxf(total,1),", ",motion_error/maxf(point_error,1))
	check(total>40.0 and absf(total-blurred_total)<total*0.06,"270 km/h exposure conserves the reflector's brightness")
	check(motion_error<0.12*point_error,"the moving silhouette matches a supersampled exposure")
	group.queue_free()

func check_silver(stage: Node3D, eye: Camera3D) -> void:
	var car := preload("res://car.gd").new()
	stage.add_child(car)
	car.pick(0)
	car.fit_tail()
	car.driver_view(true)
	eye.position = Vector3(0.353,1.11,0.384)
	eye.fov = 58.0
	eye.look_at(eye.position-Vector3(0.0,1.5,16.0))
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color.RED
	var target := preload("res://coupe.gd").box(stage,Vector3(0,1.02,19),Vector3(1.7,0.92,0.3),red)
	await image_now()
	for side: int in [-1,1]:
		target.position.x = side*2.8
		var shot := await image_now()
		var count := Vector3i.ZERO
		for y in shot.get_height():
			for x in shot.get_width():
				var c := shot.get_pixel(x,y)
				if c.r<0.3 or c.r<c.g*4:
					continue
				var u := float(x)/shot.get_width()
				var v := float(y)/shot.get_height()
				if v<0.33 and (u-0.22)*side>0.0:
					count.x += 1
				elif v>0.45 and v<0.69 and u<0.14:
					count.y += 1
				elif v>0.45 and v<0.69 and u>0.56 and u<0.72:
					count.z += 1
		var wing := 1 if side<0 else 2
		check(count.x>80 and count[wing]>4 and count[3-wing]==0,
			"rear lane %d reaches the same side of the cabin glass and the corresponding wing mirror %s"%[side,count])
	# Depth in the lower strip must describe the same pixel as the color
	# directly above it, including off-axis projection and the display transform.
	var rear := car.rearview
	var eye_space := rear.eye.global_transform.affine_inverse()*target.global_position
	var gate: Vector4 = rear.silver.get_shader_parameter("centre_gate")
	var slope := Vector2(eye_space.x,eye_space.y)/(-eye_space.z)
	var uv := Vector2(0.5,0.5)+(slope-Vector2(gate.x,gate.y))*Vector2(gate.z,-gate.w)
	var atlas := rear.get_texture().get_image()
	var strip := Vector2(uv.x,rear.COLOR_ROWS+(1.0-rear.COLOR_ROWS)*uv.y)
	var code := atlas.get_pixelv(Vector2i(strip*Vector2(atlas.get_size())))
	var digits := ((Vector3(code.r,code.g,code.b)-Vector3.ONE*0.18)*(15.0/0.70)).round()
	var packed := digits.dot(Vector3(256,16,1))
	var metres := rear.eye.near*pow(rear.eye.far/rear.eye.near,(packed-1.0)/4094.0)
	print("Rear target range / front face: ",metres,", ",-eye_space.z-0.15)
	check(absf(metres+eye_space.z+0.15)<0.12,
		"the color and packed range both locate the rear vehicle at its measured depth")
	var rest: Vector3 = rear.REST_EYE
	for head in [rest,rest+Vector3(-0.035,0.027,0.018)]:
		eye.position = head
		rear.follow(car.coachwork.global_transform)
		var corner: Vector3 = rear.rims[0][0]
		var outgoing := (corner-eye.position).bounce(rear.normals[0]).normalized()
		check(outgoing.dot((corner-rear.optical_origin).normalized())>0.99999,
			"the cabin glass reflects a corner ray through the virtual driver's eye")
	target.layers = rear.TRAFFIC_LAYER
	target.position = Vector3(3.2,0.9,8.0)
	rear.track_traffic(100.0,[{"s":92.0,"node":target,"w":0.85,"l":2.0}],null)
	rear._process(0.15)
	check(rear.targets[2].render_target_update_mode==SubViewport.UPDATE_ALWAYS
		and rear.targets[1].render_target_update_mode==SubViewport.UPDATE_DISABLED,
		"a car approaching the right flank wakes the right lens independently")
	var close := await image_now()
	var reds := 0
	for y in range(int(close.get_height()*0.45),int(close.get_height()*0.69)):
		for x in range(int(close.get_width()*0.55),int(close.get_width()*0.73)):
			var c := close.get_pixel(x,y)
			if c.r>0.30 and c.r>c.g*4.0: reds += 1
	check(reds>3,"a near car reaches the right glass through its own short-range view")
	rear.track_traffic(200.0,[],null)
	rear._process(0.15)
	check(rear.close_weight==Vector2.ZERO and rear.targets[2].render_target_update_mode==SubViewport.UPDATE_DISABLED,
		"both wing cameras sleep again after the traffic clears")
