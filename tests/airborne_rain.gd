extends SceneTree
## Actual transparent drop shader, including rain on either side of curved glass.
const Weather = preload("res://port_weather.gd")
const CARS := ["devil-z","blackbird","reina-r32","akashio-mr","umitsubame-r"]
var material := ShaderMaterial.new()
var drops := MultiMesh.new()
var camera := Camera3D.new()
var failed := false

class Carrier extends Node3D:
	var velocity := Vector3(0,0,-52)
	var coachwork := Node3D.new()
	var garage_index := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failed = true
		push_error(label)

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	# Sum the light across each streak before the display transfer.
	root.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	root.size = Vector2i(768,432)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(camera)
	camera.near = 0.05
	camera.fov = 43
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.fog_enabled = false
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	material.shader = preload("res://shaders/road_rain.gdshader")
	material.set_shader_parameter("shells",preload("res://assets/garage/rain-shells.png"))
	material.set_shader_parameter("extent_m",Weather.AIR_EXTENT)
	material.set_shader_parameter("casters",preload("res://assets/harbor/air-shadows.png"))
	material.set_shader_parameter("to_light",Weather.light_space(false).affine_inverse())
	material.set_shader_parameter("rain_band",Vector2(1.0,0.0))
	var volume := MultiMeshInstance3D.new()
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.use_custom_data = true
	drops.mesh = QuadMesh.new()
	drops.instance_count = 1
	drops.set_instance_transform(0,Transform3D.IDENTITY)
	volume.multimesh = drops
	volume.material_override = material
	volume.custom_aabb = AABB(-Vector3.ONE*24.0,Vector3.ONE*48.0)
	root.add_child(volume)

	for slot in CARS.size():
		var model = load("res://assets/garage/"+CARS[slot]+".glb").instantiate()
		var shell: MeshInstance3D = model.find_child("Coachwork",true,false)
		var hull := (shell.mesh as ArrayMesh).generate_triangle_mesh()
		var body := Transform3D(Basis.from_euler(Vector3(0.06,0.43,-0.08)),Vector3(1,0.16,-2))
		var racer := &"rival" if slot==1 else &"player"
		var inverse := &"world_to_rival" if slot==1 else &"world_to_player"
		material.set_shader_parameter(racer,Vector4(0,0,0,slot))
		material.set_shader_parameter(inverse,body.affine_inverse())
		for xz: Vector2 in [Vector2(0.29,-0.19),Vector2(0.29,0.54),Vector2(0.69,0.42)]:
			var hit := hull.intersect_ray(Vector3(xz.x,2.1,xz.y),Vector3.DOWN)
			assert(not hit.is_empty())
			var surface: Vector3 = hit.position
			var inside := body*(surface-Vector3.UP*0.07)
			var outside := body*(surface+Vector3.UP*0.07)
			var covered := await _sample(inside,inside+Vector3(0,0,0.65))
			var clear := await _sample(outside,outside+Vector3(0,0,0.65))
			print(CARS[slot]," surface=",surface," interior/exterior energy ",covered.x," / ",clear.x)
			check(covered.x==0.0 and clear.x>0.35,"falling water stops at the drawn "+CARS[slot]+" surface at "+str(xz))
			if slot==0 and xz.y<0.0:
				var viewpoint := body*(surface+Vector3(0.7,0.0,0.3))
				var travel := body.basis*Vector3.FORWARD*54.0
				material.set_shader_parameter("motion",travel)
				material.set_shader_parameter(racer,Vector4(travel.x,travel.y,travel.z,slot))
				var crossing := await _sample(body*surface,viewpoint)
				material.set_shader_parameter(racer,Vector4(0,0,0,-1))
				var unmasked := await _sample(body*surface,viewpoint)
				print("moving screen energy ",crossing.x," of ",unmasked.x)
				check(crossing.x>0.22*unmasked.x and crossing.x<0.78*unmasked.x,
					"the shutter retains only the part of a moving streak outside the windscreen")
				material.set_shader_parameter("motion",Vector3.ZERO)
				material.set_shader_parameter(racer,Vector4(0,0,0,slot))
		material.set_shader_parameter(racer,Vector4(0,0,0,-1))
		model.free()

	var p := Vector3(0.29,1.34,-0.17)
	var eye := p+Vector3.BACK*0.92
	material.set_shader_parameter("motion",Vector3(8,0,0))
	var slow := await _sample(p,eye)
	material.set_shader_parameter("motion",Vector3(40,0,0))
	var fast := await _sample(p,eye)
	print("slow/fast [energy,peak,width,height] ",slow," ",fast)
	check(fast.z>slow.z*3.0 and fast.y<slow.y*0.70 and fast.x>0.55*slow.x and fast.x<1.6*slow.x,
		"a longer exposure trace spreads the same drop over a longer, dimmer streak")
	material.set_shader_parameter("motion",Vector3.ZERO)
	var fine := await _sample(p,p+Vector3.BACK*0.45)
	material.set_shader_parameter("pupil_diameter",0.0045)
	var wide := await _sample(p,p+Vector3.BACK*0.45)
	print("day/night pupil at equal illumination ",fine," ",wide)
	check(wide.z>=fine.z and wide.y<fine.y,"the larger night pupil softens the same near-field drop")
	await _check_density(volume,p,eye)
	material.set_shader_parameter("near_tunnel",true)
	material.set_shader_parameter("portal",Vector3(0,0,0.5))
	material.set_shader_parameter("forward",Vector2(0,-1))
	material.set_shader_parameter("tunnel_length",12.0)
	var roof := await _sample(p,eye)
	check(roof.x==0.0,"airborne rain is clipped under the tunnel roof")
	_check_view_motion()
	volume.queue_free()
	camera.queue_free()
	await process_frame
	quit(1 if failed else 0)

func _check_density(volume: MultiMeshInstance3D, p: Vector3, eye: Vector3) -> void:
	var weather := Weather.new()
	weather.rain_mesh = volume
	weather.rain_material = material
	var batch := Weather.DROP_BATCH
	drops.instance_count = 2*batch
	for i in drops.instance_count:
		drops.set_instance_transform(i,Transform3D.IDENTITY)
		drops.set_instance_custom_data(i,Color(0.4,0.0,0.0,1))
	weather._set_drop_count(0.5)
	check(drops.visible_instance_count==batch,"half rainfall submits exactly one of two equal batches")
	var full := await _sample(p,eye)
	weather._set_drop_count(0.25)
	var half := await _sample(p,eye)
	check(half.x>0.42*full.x and half.x<0.58*full.x,"the arriving batch fades without changing the streak exposure")
	weather._set_drop_count(0.75)
	var steady := await _sample(p,eye)
	check(drops.visible_instance_count==2*batch and absf(steady.x-full.x)<0.02*full.x,
		"an established drop holds its light as the next batch arrives")
	weather._set_drop_count(0.0)
	check(drops.visible_instance_count==0,"a dry interval submits no airborne drops")
	drops.instance_count = 1
	drops.set_instance_transform(0,Transform3D.IDENTITY)
	drops.visible_instance_count = 1
	material.set_shader_parameter("rain_band",Vector2(1,0))
	weather.mist.free()
	weather.free()

func _check_view_motion() -> void:
	var weather := Weather.new()
	root.add_child(weather)
	weather.add_child(weather.mist)
	weather.rain_mesh = MultiMeshInstance3D.new()
	weather.add_child(weather.rain_mesh)
	weather.rain_material = material
	var car := Carrier.new()
	root.add_child(car)
	car.add_child(car.coachwork)
	var pose := Transform3D.IDENTITY
	weather.rain_time = 1.0
	weather.expose_rain(pose,car,null)
	var motion: Vector3 = material.get_shader_parameter("motion")
	check(motion.is_equal_approx(car.velocity),"the first exposure after a cut starts with carrier speed")
	pose = Transform3D(Basis(Vector3.UP,0.023),Vector3(-0.2,0,-0.48))
	weather.rain_time += 0.01
	weather.expose_rain(pose,car,null)
	motion = material.get_shader_parameter("motion")
	var spin: Vector3 = material.get_shader_parameter("eye_spin")
	check(motion.distance_to(Vector3(-20,0,-48))<0.01 and spin.distance_to(Vector3.UP*2.3)<0.01,
		"rain follows both the translation and rotation of the presented camera")
	weather.expose_rain(pose,car,null)
	check(motion==material.get_shader_parameter("motion"),"a second draw at the same instant retains the exposure")
	pose.origin.x += 6.0
	weather.rain_time += 0.01
	weather.expose_rain(pose,car,null)
	check(car.velocity==material.get_shader_parameter("motion") and material.get_shader_parameter("eye_spin")==Vector3.ZERO,
		"changing camera across the vehicle cannot create a six-metre streak")
	weather.free()
	car.free()

func _sample(p: Vector3, eye: Vector3) -> Vector4:
	var seed_point := (p/Vector3(22.0,8.0,22.0)).posmod(1.0)
	drops.set_instance_custom_data(0,Color(seed_point.x,seed_point.y,seed_point.z,1.0))
	camera.position = eye
	camera.look_at(p)
	for i in 3: await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	var box := im.get_used_rect()
	var lo := im.get_size()
	var hi := Vector2i(-1,-1)
	var energy := 0.0
	var peak := 0.0
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var level := im.get_pixel(x,y).r
			energy += level
			peak = maxf(peak,level)
			if level>0.008:
				var pos := Vector2i(x,y)
				lo = lo.min(pos)
				hi = hi.max(pos)
	var span := (hi-lo+Vector2i.ONE).max(Vector2i.ZERO)
	return Vector4(energy,peak,span.x,span.y)
