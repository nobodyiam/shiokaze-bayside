extends SceneTree
## The liquid state, the rendered normal field, and a light transmitted through
## the windscreen are checked independently at their respective units.
const Rain = preload("res://windscreen_rain.gd")
const WaterMap = preload("res://windscreen_map.gd")
const Wipers = preload("res://s30_wipers.gd")
const ORIGIN := Vector3(0,0.816,-0.437)
const UP_PANE := Vector3(0,0.611162,0.791505)
const NORMAL := Vector3(0,0.791505,-0.611162)
const DT := 1.0/60.0
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func _run() -> void:
	dynamics()
	sound_response()
	await atlas()
	await optics()
	quit(int(failed))

func dynamics() -> void:
	var rain := Rain.new()
	rain.seed_film = false
	var a := rain.deposit(Vector2(0.19,0.22),0.002)
	var b := rain.deposit(Vector2(0.1922,0.22),0.001)
	var volume := a.volume+b.volume
	var centre := (a.p*a.volume+b.p*b.volume)/volume
	rain._merge()
	check(rain.beads.size()==1 and absf(a.volume-volume)<1e-6 and a.p.distance_to(centre)<1e-6
		and absf(pow(a.radius*1000.0,3)-volume)<1e-5,"contact merges two drops at their volume-weighted centre and conserves water")
	rain.reset()
	rain.seed_film = false
	var small := rain.deposit(Vector2(-0.2,0.25),0.0007)
	var large := rain.deposit(Vector2(0.2,0.25),0.0027)
	for i in 12: rain.advance(DT,0.0,0.0,0.0,0.0,0.0,Wipers.BLADES)
	check(small.p.y==0.25 and large.p.y<0.24,"contact-line pinning holds a fine drop while a larger one runs down at rest")
	var old_y := large.p.y
	for i in 18: rain.advance(DT,0.0,60.0,0.0,0.0,0.0,Wipers.BLADES)
	check(large.p.y>old_y+0.07 and large.p.x>0.20,"headwind strips a mobile drop toward the roof and the outside pillar")
	rain.reset()
	rain.seed_film = false
	var theta := Rain.angle(0.62)
	var touched := rain.deposit(Rain.on_blade(Wipers.DRIVER,0.42,theta),0.0014)
	rain.advance(DT,0.0,0.0,0.0,0.60,0.64,Wipers.BLADES)
	check(touched.blade==0 and touched.station>0.42,"the actual driver blade catches a bead and carries it toward the tip")
	var near_reversal := Rain.on_blade(Wipers.DRIVER,touched.station,Rain.angle(0.98))
	touched.p = near_reversal
	rain.advance(DT,0.0,0.0,0.0,0.98,1.015,Wipers.BLADES)
	check(touched.blade==-1 and touched.p.distance_to(near_reversal)<0.02,"water leaves the rubber at reversal, even between physics ticks")
	rain.reset()
	rain.seed_film = false
	for i in 60: rain.advance(DT,0.9,0.0,0.0,0.0,0.0,Wipers.BLADES)
	var count := rain.beads.size()
	for i in 45: rain.advance(DT,0.0,0.0,0.0,0.0,0.0,Wipers.BLADES)
	check(count>40 and rain.beads.size()<=count,"a covered pane receives no further impacts while existing drops persist")
	rain.reset()
	check(rain.beads.is_empty() and rain.influx==0.0,"restarting removes old drops and residual incident rain")

	rain.advance(0.0,0.0,0.0,0.8,0.0,0.0,Wipers.BLADES)
	check(not rain.beads.is_empty() and rain.impacts.is_empty(),"water already on the pane makes no airborne impact")
	rain.advance(DT,1.3,25.0,0.8,0.0,0.0,Wipers.BLADES)
	check(rain.impacts.size()>=2 and rain.impacts[0].w<rain.impacts[1].w,"fresh drops retain separate sub-tick arrival times")
	rain.advance(DT,0.0,25.0,0.8,0.0,0.0,Wipers.BLADES)
	check(rain.impacts.is_empty(),"moving drops under a roof generate no new impact sounds")
	rain.reset()
	rain.seed_film = false
	rain.advance(DT,0,15,0.9,0.55,0.60,Wipers.BLADES,1.0,Vector4(1,1,-8,-8))
	var carried := 0
	for bead in rain.beads:
		if bead.blade>=0: carried += 1
	check(carried>0 and rain.impacts.is_empty(),"swept pinned water gathers on rubber without generating false raindrop sounds")
	rain.reset()
	rain.seed_film = false
	var runner := rain.deposit(Vector2(0,0.23),0.0035)
	var before := runner.volume
	for i in 12: rain.advance(DT,0.001,53,0.8,0,0,Wipers.BLADES)
	var left_behind := 0.0
	for mark in rain.trails:
		left_behind += mark.start.distance_to(mark.end)*mark.width*16000.0
	check(left_behind>0.0 and absf(runner.volume+left_behind-before)<0.0001,
		"the water in a newly shed trail comes from the moving drop")
	rain.beads.clear() # The source has left this portion of glass.
	for i in 65: rain.advance(DT,0.0,0.0,0.0,0,0,Wipers.BLADES)
	check(rain.trails.is_empty(),"a thin trail retracts after its source passes")

	rain.reset()
	var lump := rain.deposit(Vector2(0,0.23),0.009)
	before = lump.volume
	rain._strip_large_drops(75.0)
	var total := rain.shed_volume
	var biggest := 0.0
	for bead in rain.beads:
		total += bead.volume
		biggest = maxf(biggest,bead.radius)
	check(biggest<0.0024 and rain.beads.size()>1 and rain.shed_volume>0.0 and absf(total-before)<0.0001,
		"an unstable centimetre-scale drop sheds water and smaller satellites while conserving total volume")

func sound_response() -> void:
	var sound = preload("res://windscreen_sound.gd")
	for x: float in [-0.38,0.54]:
		var clip: AudioStreamWAV = sound.impulse(Vector2(x,0.28),1)
		var data := clip.data
		var energy := Vector2.ZERO
		var first := Vector2i(-1,-1)
		var last := 0
		for i in data.size()/4:
			for side in 2:
				var v := data.decode_s16(4*i+side*2)/32768.0
				energy[side] += v*v
				if absf(v)>0.001:
					if first[side]<0: first[side]=i
					last=i
		var near_ear := int(x>0.353)
		check(energy[near_ear]>energy[1-near_ear] and first[near_ear]<first[1-near_ear],
			"a drop at %.2f m reaches the nearer ear earlier and with more energy"%x)
		check(float(last-first[near_ear])/clip.mix_rate<0.046 and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED,
			"the laminated-glass impulse decays within its finite recording")

func frame() -> void:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw

func atlas() -> void:
	var water := WaterMap.new()
	root.add_child(water)
	var rain := Rain.new()
	var b := rain.deposit(Vector2(0.21,0.24),0.008)
	b.previous = b.p-Vector2(0.04,0)
	water.upload(rain)
	for f: float in [0.0,0.5,1.0]:
		water.expose(f)
		await frame()
		var field := water.get_texture().get_image()
		var centre := b.previous.lerp(b.p,f)
		var texel := (centre-Rain.LOW)/Rain.SPAN*Vector2(field.get_size())
		var c := Vector2i(texel)
		var l := field.get_pixelv(c+Vector2i(-3,0))
		var r := field.get_pixelv(c+Vector2i(3,0))
		var t := field.get_pixelv(c+Vector2i(0,3))
		check(l.a>0.83 and r.r>l.r+0.18 and t.g>0.55 and field.get_pixelv(c+Vector2i(22,0)).a<0.01,
			"optical field follows the interpolated bead with outward slopes at %.1f tick"%f)
	water.queue_free()
	await process_frame

func uniform_drop(slope: Vector2) -> ImageTexture:
	var pixels := Image.create_empty(4,4,false,Image.FORMAT_RGBAF)
	pixels.fill(Color(0.5+slope.x/2.70,0.5+slope.y/2.70,1.0,1.0))
	return ImageTexture.create_from_image(pixels)

func plane_material(color: Color) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.albedo_color = color
	return finish

func board(stage: Node3D, size: Vector2, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	part.mesh = quad
	part.material_override = plane_material(color)
	stage.add_child(part)
	return part

func transmitted(ray: Vector3, n: Vector3, index_ratio: float) -> Vector3:
	var tangent := (ray-n*ray.dot(n))*index_ratio
	return tangent+n*sqrt(1.0-tangent.length_squared())

func optics() -> void:
	root.content_scale_size = Vector2i(900,600)
	root.size = root.content_scale_size
	var stage := Node3D.new()
	# Each optical reading uses a stationary target at an exact depth.
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	var centre := ORIGIN+0.27*UP_PANE
	camera.position = centre+Vector3(0.02,0.015,0.48)
	camera.look_at(centre)
	camera.current = true
	camera.near = 0.02
	var glass := MeshInstance3D.new()
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector2 in [Vector2(-1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1),Vector2(1,-1),Vector2(1,1)]:
		mesh.set_normal(NORMAL)
		mesh.add_vertex(centre+Vector3.RIGHT*p.x*0.3+UP_PANE*p.y*0.24)
	glass.mesh = mesh.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/s30_inner_glass.gdshader")
	material.set_shader_parameter("port_maps",preload("res://harbor.gd").reflection_maps(false))
	material.set_shader_parameter("drop_chart",Vector4(Rain.LOW.x,Rain.LOW.y,1.0/Rain.SPAN.x,1.0/Rain.SPAN.y))
	material.set_shader_parameter("driver_wipe",Wipers.DRIVER)
	material.set_shader_parameter("passenger_wipe",Wipers.PASSENGER)
	glass.material_override = material
	stage.add_child(glass)
	var back := board(stage,Vector2(16,12),Color(0.11,0.08,0.09))
	var lamp := board(stage,Vector2.ONE,Color(0.13,0.94,0.34))
	var incoming := (centre-camera.position).normalized()
	var inside := transmitted(incoming,NORMAL,1.0/1.333)
	for distance: float in [0.68,6.0]:
		back.position.z = centre.z-distance-0.002
		for slope: Vector2 in [Vector2(-0.28,0),Vector2(0.23,0.056)]:
			if distance>1.0: camera.rotation.z=0.20
			var outer := (NORMAL+Vector3.RIGHT*slope.x+UP_PANE*slope.y).normalized()
			var outgoing := transmitted(inside,outer,1.333)
			lamp.position = centre+outgoing*(-distance/outgoing.z)
			lamp.scale = Vector3.ONE*(0.012+distance*0.035)
			material.set_shader_parameter("screen_drops",uniform_drop(slope))
			glass.hide()
			await frame()
			var clear := root.get_texture().get_image()
			var direct := Vector2i(camera.unproject_position(centre))
			var target := Vector2i(camera.unproject_position(lamp.position))
			var original := clear.get_pixelv(direct)
			var source := clear.get_pixelv(target)
			glass.show()
			await frame()
			var through := root.get_texture().get_image().get_pixelv(direct)
			print("prism ",distance," m, ",slope," direct ",original," target ",source," received ",through)
			check(original.g<0.30 and source.g>0.78 and through.g>0.76 and through.g>through.r*2.0,
				"refracted light reaches its geometric target at %.2f m with incline %s"%[distance,str(slope)])
	camera.rotation.z = 0.0
	var rubber := board(stage,Vector2(0.018,0.22),Color(0.04,0.06,0.28))
	rubber.position = centre+incoming*0.009
	lamp.hide()
	back.position.z = -5.0
	back.material_override = plane_material(Color(0.2,0.95,0.15))
	material.set_shader_parameter("screen_drops",uniform_drop(Vector2(0.39,0)))
	await frame()
	var rubber_color := root.get_texture().get_image().get_pixelv(Vector2i(camera.unproject_position(centre)))
	check(rubber_color.b>rubber_color.g*2.0 and rubber_color.g<0.2,
		"water touching the wiper resolves nearby rubber in front of a bright distant background")
	if "--check-aperture" in OS.get_cmdline_user_args():
		rubber.hide()
		await moving_light(back,glass,camera.unproject_position(centre))
	rubber.hide()
	await cabin_reflection(centre,glass,camera,back,lamp)
	stage.queue_free()
	await process_frame

func cabin_reflection(centre: Vector3, glass: MeshInstance3D, camera: Camera3D, back: MeshInstance3D, marker: MeshInstance3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/cabin_glass_return.gdshader")
	glass.material_override = material
	back.material_override = plane_material(Color(0.055,0.055,0.055))
	marker.show()
	marker.material_override = plane_material(Color(0.06,0.94,0.08))
	marker.rotation.x = -PI/2
	marker.scale = Vector3(0.07,0.06,1)
	for eye in [Vector3(0,0.07,0.63),Vector3(-0.035,0.062,0.58)]:
		marker.rotation = Vector3(-PI/2,0,0)
		camera.position = centre+eye
		camera.look_at(centre)
		var ray := (centre-camera.position).normalized().bounce(NORMAL)
		var reflection := centre+ray*((0.832-centre.y)/ray.y)
		marker.position = reflection
		glass.hide()
		await frame()
		var p := Vector2i(camera.unproject_position(centre))
		var clear := root.get_texture().get_image().get_pixelv(p)
		glass.show()
		await frame()
		var returned := root.get_texture().get_image().get_pixelv(p)
		marker.position.x += 0.12
		await frame()
		var away := root.get_texture().get_image().get_pixelv(p)
		print("cabin return ",eye," clear ",clear," reflected ",returned," displaced ",away)
		check(returned.g>clear.g+0.12 and returned.g>returned.r*2.0 and absf(away.g-clear.g)<0.04,
				"the real dashboard light follows its specular ray as the eye moves; scenery beyond the dash is rejected")
		# The driver can still see this one-sided emitter directly. Aim it
		# so the reflected ray reaches the dark reverse instead of the face.
		marker.position = reflection
		var towards_eye := (camera.position-reflection).normalized()
		var towards_glass := (centre-reflection).normalized()
		marker.look_at(reflection+(towards_eye-towards_glass).normalized(),Vector3.UP,true)
		await frame()
		var reverse := root.get_texture().get_image().get_pixelv(p)
		check(absf(reverse.g-clear.g)<0.04,"a driver-visible dial facing away from the glass does not print its numbers on the road")

func moving_light(back: MeshInstance3D, glass: MeshInstance3D, centre: Vector2i) -> void:
	# A two-pixel shift interchanges bright and dark stripes. Measure the same
	# pixels first through a clean pane, then through a partly covered pupil.
	var stripes := ShaderMaterial.new()
	stripes.shader = Shader.new()
	stripes.shader.code = """shader_type spatial;
	render_mode unshaded;
	uniform float shift;
	void fragment() {
		ALBEDO = vec3(mix(0.10, 0.82, mod(floor((FRAGCOORD.x + shift) / 2.0), 2.0)));
	}"""
	back.material_override = stripes
	var water := Image.create_empty(4,4,false,Image.FORMAT_RGBAF)
	water.fill(Color(0.35,0.35,1.0,0.70))
	glass.material_override.set_shader_parameter("screen_drops",ImageTexture.create_from_image(water))
	var clean_motion := 0.0
	for wet in [false,true]:
		glass.visible = wet
		stripes.set_shader_parameter("shift",0.0)
		await frame()
		var first := root.get_texture().get_image()
		stripes.set_shader_parameter("shift",2.0)
		await frame()
		var next := root.get_texture().get_image()
		var motion := 0.0
		var dark := 0.0
		var bright := 0.0
		for x in 64:
			var p := centre+Vector2i(x-32,0)
			var a := first.get_pixelv(p).r
			var b := next.get_pixelv(p).r
			motion += absf(a-b)/64.0
			dark += minf(a,b)/64.0
			bright += maxf(a,b)/64.0
		if wet:
			print("aperture clean/wet modulation ",clean_motion," / ",motion," wet dark/bright ",dark," / ",bright)
			check(motion<0.45*clean_motion and motion>0.15*clean_motion,
				"sub-pupil water integrates a moving light while the uncovered part of the pupil stays sharp")
			check(dark>0.36 and bright>0.57,
				"thin bright stripes retain their light through a scattering drop")
		else:
			clean_motion = motion
			check(clean_motion>0.55,"a clear pane resolves the moving two-pixel stripes")
