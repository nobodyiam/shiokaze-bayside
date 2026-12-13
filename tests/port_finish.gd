extends SceneTree
## The import contract and the presentation transform are both renderer independent.
const Finish = preload("res://port_finish.gd")
const Garage = preload("res://car.gd").GARAGE
var failed := false

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		push_error(label)
		failed = true

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var look := Finish.new()
	for i in Garage.size():
		var model: Node = Garage[i].model.instantiate()
		var shell := model.find_child("Coachwork",true,false) as MeshInstance3D
		var mesh: ArrayMesh = shell.mesh if i==0 else shell.get_meta("racing_shell")
		var slot := 0
		if i==0:
			for j in mesh.get_surface_count():
				if mesh.surface_get_material(j).resource_name=="Anthracite cabin": slot = j
			var seat: ArrayMesh = shell.get_meta("seat_mesh")
			var cabin := seat.surface_find_by_name(str(slot))
			check(cabin>=0 and seat.surface_get_arrays(cabin)[Mesh.ARRAY_TEX_UV2]!=null,
				"the seated Z retains the same baked cabin")
		var data := mesh.surface_get_arrays(slot)
		var present: bool = data[Mesh.ARRAY_TEX_UV2]!=null
		check(present,"%s has imported contact shadows"%Garage[i].name)
		if present:
			var shade: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
			var low := 1.0
			var high := 0.0
			for value in shade:
				low = minf(low,value.x)
				high = maxf(high,value.x)
			check(shade.size()==mesh.surface_get_array_len(slot) and low>=0.0 and high<=1.0 and high-low>0.38,
				"%s has a bounded, non-flat shadow at every vertex"%Garage[i].name)
			var geometry := RenderingServer.mesh_get_surface(mesh.get_rid(),slot)
			check(not geometry.get("lods",[]).is_empty(),"%s keeps distance LODs"%Garage[i].name)
		model.free()
	for mode in 3:
		for hdr in [false,true]:
			var curve := look.curve(mode,hdr)
			var colors := curve.gradient.colors
			var ordered := colors.size()==256 and colors[0].r==0.0 and colors[255].r==1.0
			for i in range(1,colors.size()):
				ordered = ordered and colors[i].r>colors[i-1].r
			check(ordered and curve==look.curve(mode,hdr),"monotone cached display curve, mode %d HDR %s"%[mode,hdr])
		var valid: bool = Finish.Light.PROBES[mode].size()==4
		for site: Array in Finish.Light.PROBES[mode]:
			valid = valid and site.size()==6
			for sample: Vector3 in site:
				valid = valid and sample.is_finite() and sample.length_squared()>0.0
		check(valid,"all four six-direction samples present, mode %d"%mode)
	var road := {"tunnel_start":1216.0,"tunnel_end":1680.0}
	check(look.weights(road,1224.0).z==0.5 and look.weights(road,1672.0).z==0.5
			and look.weights(road,1450.0).z==0.0, "outdoor fill fades at both tunnel mouths")
	check(look.weights(road,Finish.Harbor.COURSE_LENGTH-1.0)==Vector3(3.0,1.0,1.0)
			and look.weights(road,0.0)==Vector3(0.0,0.0,1.0),"the loop rejoins the first probe continuously")
	var game = preload("res://game.tscn").instantiate()
	game.profiles.path = "user://port-finish-%d.save"%OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".old"
	game.display_settings_path = game.profiles.path+".cfg"
	root.add_child(game)
	game.set_physics_process(false)
	game._select(2)
	game.profiles.current().port_weather = 2
	game.primed_port_modes[game._port_mode(true,2)] = true
	await game._start_harbor(true)
	game._update_camera(0.0,true)
	# Let the four opponents finish uploading their materials before teardown.
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		await process_frame
	var paint: ShaderMaterial = game.car.port_paint
	check(paint and game.environment.adjustment_enabled and game.rivals.size()==4 and
		game.rivals.all(func(other): return other.port_paint!=null),"the player and all four rivals have independent paint receivers")
	check(paint.get_shader_parameter("port_bounce")[2].length()>0.0,"sunny paint uses measured light")
	var dipped := preload("res://port_glow.gd").dipped
	var traffic: Array = game.traffic.active
	check(dipped!=null and not traffic.is_empty() and traffic.all(func(row):
		for child in row.sprung.get_children():
			if child is MultiMeshInstance3D and child.material_override==dipped: return true
		return false),"ordinary traffic shares one fixed dipped light material")
	game.car.show_main_beam(1.0)
	var flare: ShaderMaterial = game.car.head_flare
	check(flare and flare!=dipped and flare.get_shader_parameter("main_beam")==1.0 and
		is_equal_approx(flare.get_shader_parameter("main_inset"),0.156) and
		game.rivals.all(func(other): return other.head_flare!=null and other.head_flare!=flare),
		"the Skyline can switch to its inset high beams without changing the other cars")
	game.car.show_main_beam(0.0)
	check(flare.get_shader_parameter("main_beam")==0.0,"the player's glare returns to dipped power")
	game.route_s = 1450.0
	game._update_camera(0.0,true)
	check(paint.get_shader_parameter("port_bounce")[2]==Vector3.ZERO,"the roof blocks outdoor light")
	game.route_s = 1750.0
	game.port_finish.enabled = false
	game._update_camera(0.0,true)
	check(not game.environment.adjustment_enabled and paint.get_shader_parameter("port_bounce")[2]==Vector3.ZERO,
		"the lighting switch removes the LUT and paint irradiance")
	game.port_finish.enabled = true
	game._update_camera(0.0,true)
	check(game.environment.adjustment_enabled and paint.get_shader_parameter("port_bounce")[2].length()>0.0,
		"the lighting switch restores the port")
	game._back_to_garage()
	check(not game.environment.adjustment_enabled and game.environment.adjustment_color_correction==null,
		"the garage does not inherit the port display curve")
	var profile: String = game.profiles.path
	# Flush the final stop commands before destroying the virtual audio players.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D","AudioStreamPlayer2D"]:
		for speaker in game.find_children("*",kind,true,false):
			speaker.stop()
	var release := Time.get_ticks_msec()+220
	while Time.get_ticks_msec()<release: await process_frame
	game.queue_free()
	await process_frame
	for file in [profile,profile+".old",profile+".cfg"]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	await process_frame
	if not failed: print("PORT_FINISH_OK")
	quit(1 if failed else 0)
