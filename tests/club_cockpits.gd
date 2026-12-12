extends SceneTree
## Render a target reflected through the actual glass and exercise seat,
## controls, gauges and cameras through the normal garage entries.
const DT := 1.0/60
const Rain = preload("res://windscreen_rain.gd")
const Wipers = preload("res://s30_wipers.gd")
var failed := false
var game
var target := MeshInstance3D.new()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		failed = true
		push_error(detail)

func press(event: InputEvent) -> void:
	event.set("pressed",true)
	Input.parse_input_event(event.duplicate())
	Input.flush_buffered_events()
	event.set("pressed",false)
	Input.parse_input_event(event.duplicate())
	Input.flush_buffered_events()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	press(event)

func pad_view() -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_Y
	press(event)

func frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
	await process_frame

func reflected_target(mirror, horizontal: float) -> void:
	var frame: Transform3D = mirror.glass.global_transform
	# Away from the centre, a simple rear-view camera gives the wrong pixel.
	var on_glass := frame*Vector3(horizontal*mirror.half_size.x,0,0)
	var ray: Vector3 = (on_glass-game.camera.global_position).normalized().bounce(frame.basis.z)
	target.global_position = on_glass+ray*10.0
	target.reset_physics_interpolation()
	await frames(5)
	var view := root.get_texture().get_image()
	var pos: Vector2i = game.camera.unproject_position(on_glass).round()
	var peak := 0.0
	for y in range(pos.y-2,pos.y+3):
		for x in range(pos.x-2,pos.x+3):
			var pixel := view.get_pixel(x,y)
			peak = maxf(peak,minf(pixel.r,pixel.b)-pixel.g)
	check(peak>0.15,"a rear marker lands on the predicted off-centre pixel of the visible mirror")

func windscreen(wipers: Wipers, eye: Vector3) -> void:
	var fit := wipers.shape
	var arrays := wipers.pane.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sight_cleared := false
	var faces := 0
	var max_error := 0.0
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if not (fit.front(vertices[a],normals[a]) and fit.front(vertices[b],normals[b]) and fit.front(vertices[c],normals[c])): continue
		faces += 1
		var centre := (vertices[a]+vertices[b]+vertices[c])/3.0
		var uv := (fit.chart(centre)-fit.bounds.position)/fit.bounds.size*Vector2(fit.RES-Vector2i.ONE)
		var texel := Vector2i(uv.floor())
		var delta := uv-Vector2(texel)
		var row0 := lerpf(fit.heights.get_pixelv(texel).r,fit.heights.get_pixelv(texel+Vector2i.RIGHT).r,delta.x)
		var row1 := lerpf(fit.heights.get_pixelv(texel+Vector2i.DOWN).r,fit.heights.get_pixelv(texel+Vector2i.ONE).r,delta.x)
		max_error = maxf(max_error,absf(lerpf(row0,row1,delta.y)-(centre-fit.origin).dot(fit.outward)))
		var hit = Geometry3D.ray_intersects_triangle(eye,Vector3(0,-0.01,-1),vertices[a],vertices[b],vertices[c])
		if hit!=null:
			var angle := Rain._angle_at(fit.chart(hit),wipers.sweeps[0]).x
			sight_cleared = angle>Rain.PARK and angle<Rain.SWEEP
	check(faces>0 and max_error<0.0005 and sight_cleared,"the rubber follows the triangulated glass within 0.5 mm and sweeps the driver's sightline")
	wipers.park()
	for i in 24: wipers.advance(DT,0.0,38.0,0.0,Vector2(1,0))
	var left := 0
	for bead in wipers.rain.beads:
		if bead.p.x*fit.hand<0.0: left += 1
	check(left>8 and left>0.65*wipers.rain.beads.size() and wipers.stroke.x>0.0 and wipers.rain.impacts.is_empty(),
		"spray from the left wets the physical left side and starts the motor, without airborne rain impacts")
	for i in 120: wipers.advance(DT,0.0,38.0)
	check(wipers.stroke.x==0.0 and wipers.history.w>0.0,"both blades finish their return and park under cover")
	wipers.park()

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	game = load("res://game.tscn").instantiate()
	var path := "user://club-cockpit-test-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".none"
	root.add_child(game)
	game.set_physics_process(false)
	var spot := SphereMesh.new()
	spot.radius = 0.38
	spot.height = 0.76
	target.mesh = spot
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color(1,0,1)
	target.material_override = ink
	target.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(target)
	for slot in [1,2,3,4]:
		await process_frame
		key(KEY_1+slot)
		var garage_mesh: ArrayMesh = game.car.coachwork.mesh
		var parked := false
		for i in garage_mesh.get_surface_count():
			if garage_mesh.surface_get_material(i).resource_name=="Parked wiper":
				parked = true
		check(parked,"the garage model keeps its parked wiper arms")
		key(KEY_ENTER if slot%2==1 else KEY_H)
		game._restart(1774.0)
		key(KEY_C)
		pad_view()
		await frames(6)
		var car = game.car
		check(game.picked==slot and game.cockpit and game.sound.cabin and not game.speed.visible,"C and gamepad Y enter the selected car's physical seat")
		var eye: Vector3 = car.coachwork.to_local(game.camera.position)
		check(signf(eye.x)==(-1 if slot==1 else 1) and eye.y>0.96 and eye.y<car.spec.size.y-0.09 and car.driver.grip.visible and not car.driver.neck.visible,"the eyes fit beneath the roof and the driver sees the two gloves")
		check(game.harbor_track.weather.cabin_air.panes.mesh==car.club_pane.mesh,"rain and mist are clipped at this car's own glazing")
		check(car.club_mirrors.size()==3 and car.club_mirrors[0].aperture_visible,"the interior mirror has an active view")
		var side := 1 if slot==1 else 2
		await reflected_target(car.club_mirrors[0],0.26)
		await reflected_target(car.club_mirrors[side],-0.14)
		target.hide()
		if car.wipers and car.wipers.shape:
			check(car.wipers.pane.is_visible_in_tree() and car.wipers.inner==car.club_pane.material_override,"the driver's screen uses this car's rain field")
			check(car.wipers.inner.next_pass.shader==preload("res://shaders/cabin_glass_return.gdshader"),"the active glass reflects the selected car's own dashboard")
			windscreen(car.wipers,eye)
		else:
			check(false,"the selected car must have its own wipers")
		game.speed_value = 40
		game._place(0)
		var peak_dive := 0.0
		for tick in 32:
			game._run_step(DT,0.0,0.8,-0.65)
			peak_dive = minf(peak_dive,car.coachwork.rotation.x)
		var dials: Vector3 = car.gauges.get_shader_parameter("main_dials")
		check(is_equal_approx(dials.x,game.speed_value*3.6/car.CLUB_SPEED_SCALES[slot-1]) and int(dials.z)==game.transmission.gear,"the printed speed and gear read the live transmission")
		check(car.driver.seat_travel.z<-.015 and peak_dive<-.012 and car.coachwork.rotation.x<0 and absf(car.rack_angle)>.01 and car.driver.neck.to_global(car.driver.EYES).distance_to(game.camera.position)<.001,
			"braking loads the nose and belt while the steering rack and eye continue to follow the car")
		var delays: Vector2i = game.sound.mixer.cabin_delay
		check(delays.x<delays.y if slot==1 else delays.y<delays.x,"the near-side cabin return reaches the driver's ear first")
		if slot==2:
			await r32_glass()
			check_r32_instruments()
		key(KEY_C)
		check(not game.cockpit and not game.hood and not game.sound.cabin and not car.driver.visible and car.club_mirrors.all(func(m): return m.render_target_update_mode==SubViewport.UPDATE_DISABLED),"returning to chase restores the exterior and releases the three mirror passes")
		key(KEY_ESCAPE)
		target.show()
	game.queue_free()
	await process_frame
	await create_timer(0.42,true,false,true).timeout
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)

func r32_glass() -> void:
	# A small light on the installed dash must appear on the corresponding
	# windscreen triangle. The same eye must also see its source directly.
	game._restart(1742)
	game._update_camera(1.0,true)
	await frames(6)
	var shell: MeshInstance3D = game.car.coachwork
	var pane = game.car.wipers
	var layer: ShaderMaterial = pane.inner.next_pass
	var eye: Vector3 = shell.to_local(game.camera.global_position)
	var arrays: Array = pane.pane.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nearest := INF
	var on_glass := Vector3.ZERO
	var on_dash := Vector3.ZERO
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var p := (vertices[a]+vertices[b]+vertices[c])/3.0
		var normal := (normals[a]+normals[b]+normals[c]).normalized()
		if not pane.shape.front(p,normal): continue
		var ray := (p-eye).normalized().bounce(normal)
		if ray.y>=-0.2 or p.y<=0.928: continue
		var q := p+ray*((0.928-p.y)/ray.y)
		var distance := q.distance_to(Vector3(0.021,0.928,-0.37))
		if distance<nearest:
			nearest = distance
			on_glass = p
			on_dash = q
	var marker := MeshInstance3D.new()
	var plate := PlaneMesh.new()
	plate.size = Vector2(0.16,0.12)
	marker.mesh = plate
	marker.material_override = target.material_override
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(marker)
	marker.position = on_dash
	var pixel: Vector2i = game.camera.unproject_position(shell.to_global(on_glass)).round()
	var source: Vector2i = game.camera.unproject_position(shell.to_global(on_dash)).round()
	var readings := PackedFloat32Array()
	var direct := Color.BLACK
	for enabled: bool in [true,false,true]:
		pane.inner.next_pass = layer if enabled else null
		await frames(6)
		var view := root.get_texture().get_image()
		var color := view.get_pixelv(pixel)
		readings.append(minf(color.r,color.b)-color.g)
		direct = view.get_pixelv(source)
	check(nearest<0.03 and minf(direct.r,direct.b)>direct.g+0.3 and minf(readings[0],readings[2])>readings[1]+0.015,
		"a light on the installed R32 dashboard appears at the predicted pixel on its windscreen")
	marker.queue_free()

func check_r32_instruments() -> void:
	var faces: MeshInstance3D = game.car.coachwork.find_child("ClubInstrumentsAssembly",true,false)
	var channels := {}
	for uv: Vector2 in faces.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
		channels[clampi(floori(uv.x*5),0,4)] = true
	check(channels.size()==5 and faces.get_active_material(0)==game.car.gauges,"two primary dials and three auxiliary dials use the live R32 material")
	game._restart(862.0)
	var senders = game.car.r32_instruments
	for tick in 220: game._run_step(DT,1.0,0.0,0.0)
	var pressure: float = senders.manifold_bar
	var oil: float = senders.oil_c
	for tick in 48: game._run_step(DT,0.0,0.0,0.0)
	check(pressure>0.15 and senders.manifold_bar< -0.4 and oil>82.1 and absf(senders.oil_c-oil)<0.3,
		"the charged manifold returns to vacuum on lift while hot oil retains its temperature")
	check(senders.needles().is_equal_approx(game.car.gauges.get_shader_parameter("auxiliary")),"the dash uses all three live sender readings")
	for tick in 180: senders.advance(DT,0.65,0.65,40.0,1.0)
	var loaded: float = senders.bus_volts
	for tick in 180: senders.advance(DT,0.65,0.65,40.0,0.0)
	check(senders.bus_volts>loaded+0.20,"alternator voltage recovers after the main beams dip")
