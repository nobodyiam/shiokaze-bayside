extends SceneTree

const DT := 1.0/60.0
const Pilot = preload("res://tests/pilot.gd")
var game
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
	game = load("res://game.tscn").instantiate()
	game.profiles.path = "user://harbor-test-%d.save" % OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game.profiles.name_account("Jason",true)
	game._set_race_option("laps",1)
	game.harbor_button.pressed.emit()
	check(game.chase and game.track.course_id=="harbor" and game.run_key=="harbor_gallery_1lap/0/0","garage opens the port race with a separate course record")
	check(game.track.curvature_at(1816)>0.004 and game.track.curvature_at(2130)<-0.004 and absf(game.track.curvature_at(3550))>2*absf(game.track.curvature_at(3260)),"the tunnel leads to left-right bends and a tightening right ramp")
	check_quay_transfer()
	check_reflection_range()
	check_terminal_lighting()
	check_bay(false)
	check_weather_field()
	check_roadside()
	check_service_clearance()
	check_front_trim()
	check_cabin()
	var pcm: AudioStreamWAV = preload("res://assets/audio/z-pull.wav")
	var high: AudioStreamWAV = preload("res://assets/audio/z-runout.wav")
	check(pcm.format==AudioStreamWAV.FORMAT_16_BITS and high.format==pcm.format and pcm.mix_rate==22050 and high.mix_rate==pcm.mix_rate and not pcm.stereo and not high.stereo,"both exhaust loops import as mono PCM at the synthesizer rate")
	var coast: AudioStreamWAV = preload("res://assets/audio/z-overrun.wav")
	check(pcm.data.size()==60*6*105*2 and high.data.size()==pcm.data.size() and coast.data.size()==pcm.data.size(),"the three 280Z throttle banks have the same 60 complete combustion cycles")
	for bank: AudioStreamWAV in [pcm,high]:
		check(firing_edge_residual(bank)<0.42,"%s keeps upper exhaust detail coherent between successive firings under load" % bank.resource_path.get_file())
		check(power_loop_swell_db(bank)<4.0,"%s holds its exhaust edge steady through a loop at constant throttle" % bank.resource_path.get_file())
	check(coast.format==AudioStreamWAV.FORMAT_16_BITS and not coast.stereo and coast.mix_rate==22050 and coast.loop_mode==AudioStreamWAV.LOOP_FORWARD,"the 280Z lift recording remains PCM for sample-accurate engine-order playback")
	var exhaust := preload("res://exhaust_recordings.gd").new(0)
	var energy := 0.0
	for sample in 4096:
		var v := exhaust.sample(128,0.5)
		energy += v*v
	check(energy/4096>0.005 and energy/4096<0.2,"decoded 280Z exhaust has a non-silent usable level")
	var lifting := preload("res://exhaust_recordings.gd").new(0)
	var dry_pcm := coast.data
	var max_error := 0.0
	for i in 4096:
		var recorded: float = dry_pcm.decode_s16((i+1)*2)/32768.0
		max_error = maxf(max_error,absf(lifting.sample(105,0.0,1.0)-recorded))
	check(max_error<0.00001,"a closed throttle plays the actual coast pressure waveform at its measured firing order")
	var inlet := preload("res://engine_mix.gd").new()
	inlet.rpm = 0.9
	for tick in 90:
		inlet._update_induction(DT,1.0)
	var peak_release := 0.0
	for tick in 17:
		inlet._update_induction(DT,1.0-tick/16.0)
		peak_release = maxf(peak_release,inlet.release_air)
	for tick in 90:
		inlet._update_induction(DT,0.0)
	check(peak_release>0.15 and inlet.release_air<0.01,"gradually lifting a boosted analogue throttle releases pressure and a sustained lift drains it")
	var bore := preload("res://port_reverb.gd").new()
	bore.locate(1500,1500,1216,1680)
	bore.begin_block(1)
	var first := -1
	var late_energy := 0.0
	for i in 5600:
		var wet := bore.sample(1.0 if i==0 else 0.0)
		if first<0 and wet.length_squared()>0.00001:
			first = i
		if i>=2205:
			late_energy += wet.length_squared()
	check(first==727 and late_energy>0.005,"a tunnel impulse generates delayed reflections and a tail after the source stops")
	bore.locate(1704,1700,1216,1680)
	check(bore.target.x==0.0 and bore.target.y>0.0 and absf(bore.target.z/22050.0-20.0/343.0)<0.0001,"after the tailpipe exits, the mouth still returns earlier sound with the listener's travel delay")
	bore.clear()
	check(not bore.begin_block(128) and bore.sample(0.0)==Vector2.ZERO,"clearing the tunnel removes its residual field")
	for bank: AudioStreamWAV in preload("res://exhaust_recordings.gd").LOOPS:
		check(bank.loop_mode==AudioStreamWAV.LOOP_FORWARD and bank.loop_end>15000 and bank.format==AudioStreamWAV.FORMAT_16_BITS and bank.mix_rate==22050,"rival engine sample imports with a complete PCM loop")
	check(game.rivals[0].exhaust.stream==preload("res://assets/audio/flat-six.wav") and game.rivals[0].exhaust.doppler_tracking==AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP,"the selected Blackbird carries a moving flat-six source")
	var room_bus := AudioServer.get_bus_index(preload("res://port_reverb.gd").SPATIAL_BUS)
	check(room_bus>0 and AudioServer.get_bus_effect(room_bus,0) is AudioEffectReverb and game.rivals[0].exhaust.area_mask==preload("res://port_reverb.gd").AREA_LAYER,"the harbor rival can feed the tunnel reverb from its own position")
	check(game.track.crossed_joint(983.0,984.0)==984.0 and game.track.crossed_joint(984.0,984.9)<0,"crossing exactly onto a joint triggers it once")
	var painted: Vector4 = game.track.pavement.get_shader_parameter("joint_stations")
	for i in 4:
		check(is_equal_approx(painted[i],game.track.crossed_joint(painted[i]-0.5,painted[i]+0.5)),
			"visible joint %d and the physical axle contact share the same station"%i)
	check_paired_audio_clock()
	check_slip_sound()
	for kmh: float in [180.0,270.0]:
		var joints: PackedFloat32Array = game.track.deck_joints
		game.track.deck_joints = PackedFloat32Array()
		var control := cross_at_speed(kmh)
		game.track.deck_joints = joints
		var crossing := cross_at_speed(kmh)
		var excursion := 0.0
		for i in crossing.size(): excursion = maxf(excursion,absf(crossing[i]-control[i]))
		var interval_ms: float = 1000.0*(game.sound.mixer.joint_start[1]-game.sound.mixer.joint_start[0])/game.sound.RATE
		var expected_ms := 2305.0/(kmh/3.6)
		print("AXLES at %.0f km/h: %.2f ms, %.3f mm vs smooth deck" % [kmh,interval_ms,1000.0*excursion])
		check(absf(interval_ms-expected_ms)<0.9 and excursion>0.00015,"axle hits and shell respond to road travel at %.0f km/h" % kmh)
		check(game.harbor_track.weather.local_film>0.5 and game.sound.spray_level>0.5,"tire sound and surface film follow the exposed bridge")
		check(game.harbor_track.weather.wakes[0].multimesh.visible_instance_count>=2,"both rear contact patches shed water on the bridge")
		var paths = game.harbor_track.weather.paths
		var front: Color = paths.stations.get_pixel(984%paths.METRES,0)
		var rear: Color = paths.stations.get_pixel(984%paths.METRES,1)
		var wiped: Color = paths.stations.get_pixel(984%paths.METRES,paths.ROWS)
		check(wiped.r>0.065 and wiped.r<0.112 and wiped.g>0.065 and wiped.g<0.112,
			"the water history stores both measured tread widths at the joint")
		check(rear.a==984.0 and absf(rear.r-rear.g)>1.30 and absf((rear.b-front.b)*1000.0-expected_ms)<1.0,
			"the wet footprint crosses the bridge joint at both axle times at %.0f km/h" % kmh)
	game._replay_run()
	var fresh = game.harbor_track.weather.paths
	check(fresh.stations.get_pixel(984%fresh.METRES,1).a<0.0,"restart clears the previous race's wet tracks")
	check(game.sound.mixer.joint_strength==Vector2.ZERO and game.car.heave_rate==0.0,"restart clears bridge impact sound and motion")
	var dry_deceleration := steady_braking(1400.0)
	var wet_deceleration := steady_braking(1110.0)
	check(wet_deceleration>6.0 and absf(dry_deceleration-wet_deceleration)<0.4 and dry_deceleration<10.0,
		"below breakaway the same hydraulic pressure gives consistent straight-line braking")
	var dry_limit := steady_braking(1400.0,1.0)
	var wet_limit := steady_braking(1090.0,1.0)
	print("Harbor full brake %.2f / %.2f m/s² (dry bore / wet bridge)"%[dry_limit,wet_limit])
	check(dry_limit>wet_limit+0.9 and wet_limit>5.0,"wet-deck braking loses force as the tyres pass their grip peak")
	check(game.sound.port_air.x>0.0 and game.sound.port_air.y>0.0 and absf(game.sound.port_air.x-game.sound.port_air.y)>0.1,"an exposed bridge has a windward and a sheltered side")
	game._replay_run()
	check(is_zero_approx(game.brake_pressure) and is_zero_approx(game.lateral_acceleration),"restart releases hydraulic pressure and corner load")

	game.starting_lights.advance(game.StartingLights.SECONDS)
	# At this approach speed the automatic changes from sixth to fifth while braking.
	game.speed_value = game.car.spec.top*0.68
	game.transmission.reset(game.car.spec.top*0.94,game.car.spec.top)
	var blip := 0.0
	var audible_rpm := 0.0
	for tick in 7:
		game._run_step(DT,0.0,0.78,0.0)
		if tick==0:
			audible_rpm = game.sound.rpm
		blip = maxf(blip,game.sound.rev_match)
	check(game.transmission.gear==5 and game.sound.rpm>audible_rpm and blip>0.40 and game.sound.throttle==0.0 and game.sound.rev_match==0.0,"downshift opens and closes the throttle plate at lift while engine speed catches the lower gear")
	game._replay_run()
	game.starting_lights.advance(game.StartingLights.SECONDS)
	var start_sun: float = game.skylight.light_energy
	game.route_s = game.track.tunnel_start-6.0
	game._place(0.0)
	game._update_camera(1.0,true)
	var bridge_sun: float = game.skylight.light_energy
	game.route_s = game.track.tunnel_start+8
	game.speed_value = 55.0
	game._place(0.0)
	var axle_y: float = game.car.spin_wheels[2].global_position.y
	check(absf(axle_y-game.car.spec.radius)<0.002,"the S30 tire touches the asphalt at the portal")
	for tick in 15:
		game._run_step(DT,0.0,0.7,0.0)
	check(game.car.filament>0.99 and not game.car.brake_light.visible and game.car.stop_lights.size()==2,
		"holding the brake lights both rear lamps without illuminating the cabin")
	for lamp: SpotLight3D in game.car.stop_lights:
		check(lamp.get_parent()==game.car.coachwork and -lamp.basis.z.z>0.9 and lamp.light_energy>1.6,
			"the stop lamp pitches with the rear panel and projects rearwards")
	check(game.car.coachwork.rotation.x < -0.015 and game.car.uprights[2].position.y>axle_y+0.001 and game.car.uprights[0].position.y<axle_y-0.001,
		"braking compresses the front tyre and unloads the rear as the sprung body pitches")
	check(game.sound.tunnel and game.track.fixture_lights.any(func(light): return light.visible),
		"the tunnel enables enclosed sound and local fixture lighting")
	check(bridge_sun>start_sun*3.0 and absf(game.skylight.light_energy-bridge_sun)<0.02
		and game.skylight.shadow_enabled and is_equal_approx(game.skylight.shadow_opacity,1.0),
		"entering the bore keeps outdoor daylight steady and lets the roof cast its shadow")
	game.route_s = game.track.tunnel_start-40.0
	game._update_hud()
	var walls: Vector4 = game.sound.wall_profile
	check(walls.x>7.08 and walls.y>walls.x and walls.z>walls.w and walls.w>0.1 and is_zero_approx(game.sound.enclosed),"approach wing walls return a stereo early reflection under open sky")
	game.route_s = game.track.tunnel_end+34.0
	game._update_hud()
	check(is_zero_approx(game.sound.wall_profile.z) and game.sound.wall_profile.w>0.05 and is_zero_approx(game.sound.enclosed),"the inner wall clears first as the road bends left beyond the roof")
	game.route_s = 1410.0
	game._run_step(DT,0.0,0.0,0.0)
	check(game.car.filament>0.65 and game.car.filament<0.95,"the hot filaments fade after brake release")
	check(game.sound.enclosed>0.99 and is_zero_approx(game.sound.spray_level) and not game.harbor_track.weather.rain_mesh.visible,"the sheltered central bay has enclosed engine sound and dry tire noise")
	check(game.sound.port_air.is_zero_approx(),"the closed bore shelters both windows from coastal wind")
	var weather = game.harbor_track.weather
	var entry_film: float = weather.body_film
	for tick in 80:
		game._run_step(DT,0.0,0.0,0.0)
	check(weather.body_film>0.0 and weather.body_film<entry_film and is_zero_approx(weather.local_film),"beads already on the hatch drain gradually while the tunnel pavement stays dry")
	check(weather.wakes[0].multimesh.visible_instance_count==0,"the tire wake dies away after entering the dry bore")
	game._replay_run()
	check(game.car.filament==0.0 and game.car.stop_lights.size()==2,"restart restores running lights without duplicating the lamps")
	check(is_zero_approx(game.car.coachwork.rotation.x) and not game.sound.tunnel and not game.track.fixture_lights.any(func(light): return light.visible),"restart clears shell movement and tunnel lighting")

	var full := drive_corner(0.0)
	var early := drive_corner(3540.0)
	var late := drive_corner(3630.0)
	print("RAMP exit km/h | full %.1f | early lift %.1f | late lift %.1f" % [full,early,late])
	check(early>full+2.0 and early>late+10.0,"changing lift timing on the same line changes exit speed")

	var last_delay := INF
	for level in 3:
		var attack := pass_slow_player(level)
		check(attack.clear and attack.lead>12 and attack.delay<last_delay,"difficulty %d safely changes lane and retakes the lead" % level)
		last_delay = attack.delay
	var blocked := pass_slow_player(2,true)
	check(blocked.clear and blocked.delay==INF and blocked.lead<0,"rival follows when traffic occupies the passing lane")

	game._replay_run()
	var pilot := Pilot.new()
	for tick in 16000:
		var pedals := pilot.pedals(game)
		game._run_step(DT,pedals.x,pedals.y,pilot.steer(game,DT))
		if game.finished:
			break
	print("HARBOR %.2fs | hits %d | passes %d" % [game.elapsed,game.hits,game.passed])
	check(game.finished and game.standings.place in range(1,6) and game.passed>3 and game.elapsed>110 and game.elapsed<210,"the beginner circuit records the finishing position after a full lap through traffic")
	game.retry.pressed.emit()
	check(game.track==game.harbor_track and game.elapsed==0 and game.rivals[0].level==0 and game.ghost_owner==0,"retry keeps the harbor course and loads its best run")
	game._back_to_garage()
	check(game.harbor_button.has_focus() and game.track==game.free_track,"return from the harbor restores the garage and controller focus")
	game.time_button.pressed.emit()
	game.harbor_button.pressed.emit()
	game._run_step(DT,1.0,0.0,0.0)
	check(game.harbor_track.weather.after_dark and game.skylight.light_energy<0.25 and game.track.street_lights.any(func(lamp): return lamp.visible),"garage moonlit harbor enters a wet night with working street lamps")
	check_bay(true)
	game._back_to_garage()
	check(game.environment.sky==game.open_sky and game.skylight.light_energy>0.6,"returning from a moonlit race restores the garage exposure")
	game.time_button.pressed.emit()
	game._start_harbor(false)
	for seconds: float in [0.0,12.0,298.0,7200.0]:
		for station: float in [824.0,1460.0,1890.0]:
			game.route_s = station
			game._place(0.0)
			weather.advance(DT,seconds,station,game.track,game.car,game.rivals,game.camera,game.traffic.active)
			check(weather.sunny and not weather.after_dark and weather.local_film==0.0 and weather.wetness==0.0
				and weather.body_film==0.0 and weather.wheel_water_mm==Vector4.ZERO and weather.field_clock==Vector2.ZERO
				and weather.rainfall==0.0 and not weather.rain_mesh.visible and game.car.wipers.stroke.x==0.0,
				"clear daylight stays dry at %d m after %d s"%[station,seconds])
	game._back_to_garage()
	game.time_button.pressed.emit()
	check(game.profiles.current().port_weather==game.Profiles.Weather.DUSK,"the harbor selector cycles back to dusk")
	game.profiles.name_account("Ethan",false)
	game._set_race_option("laps",1)
	game._select(2)
	game._start_harbor()
	check(game.track==game.harbor_track and game.ghost_owner==0,"the same lap count finds the saved harbor record")
	check(game.rivals[0].exhaust.area_mask==preload("res://port_reverb.gd").AREA_LAYER,"the rival routes into the harbor acoustic volume")
	game._back_to_garage()
	game._start()
	check(game.track==game.harbor_track and game.ghost_owner==-1 and game.rivals.is_empty(),"the solo port uses its own records and has no opponent")
	game._back_to_garage()
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	game.starting_lights.advance(game.StartingLights.SECONDS)
	for tick in 120:
		game._run_step(DT,0,0,0)
	check(game.picked==2 and game.rivals.any(func(other): return other.car_index==1) and game.replay.ghost_index==0 and game.replay.nameplate.is_visible_in_tree() and game.replay.nameplate.text==tr("Ghost · %s")%"Jason","H starts Ethan's R32 against the named course-record Z")
	check(game.dipped.lens==game.car.spec.head,"the two dipped beams follow the R32 lens centres")
	for racer in [game.car,game.rivals[1]]:
		var body: MeshInstance3D = racer.coachwork
		check(body.mesh==body.get_meta("racing_shell") and body.mesh.get_surface_count()==3
			and body.get_active_material(0)==racer.port_enamel,
			"the port coupe retains separate glazing over a batched body and driver")
		racer._light_rear(false,0.0)
		racer._light_rear(true,DT)
		check(racer.filament>0.0 and racer.filament<1.0 and racer.cluster==racer.port_enamel
			and racer.stop_lights.size()==2,"both rear lenses warm up with the brake pedal")
	game.traffic._process(0.0)
	var last: int = game.track.pavement.get_shader_parameter("fleet_size")-1
	check(last>=1 and game.traffic.tails[last].w==1.0 and game.traffic.tails[last-1].w==0.0
		and is_equal_approx(game.traffic.tails[last].z,game.car.spec.stop.z)
		and is_equal_approx(game.traffic.tails[last-1].z,game.rivals[0].spec.stop.z),
		"the player and rival publish their own rear overhangs without adding a ghost lamp")
	game._back_to_garage()
	game.ghost_button.pressed.emit()
	game.harbor_button.pressed.emit()
	check(not game.replay.nameplate.is_visible_in_tree(),"turning off the ghost hides its nameplate")
	DirAccess.remove_absolute(game.profiles.path)
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)

func check_quay_transfer() -> void:
	var hoist = game.harbor_track.quay_transfer
	var start: Vector3 = hoist.load_box.position
	game.elapsed = 25.0
	game._place(0.0)
	var cargo: Vector3 = hoist.load_box.position
	check(cargo.y>start.y+7.0 and cargo.x>start.x and cargo.x<hoist.TRAILER,"the working quay crane lifts its container clear before crossing the apron")
	var box_top: Vector3 = hoist.load_box.to_global(Vector3.UP*0.5*preload("res://container_yard.gd").HEIGHT)
	var lock_point: Vector3 = hoist.spreader.to_global(Vector3.DOWN*hoist.CONTACT)
	check(box_top.distance_to(lock_point)<0.002,"the spreader stays locked to the roof of the box in transit")
	game.elapsed = 60.0
	game._place(0.0)
	var floor_y: float = hoist.load_box.position.y-0.5*preload("res://container_yard.gd").HEIGHT
	check(is_equal_approx(floor_y,hoist.TRAILER_DECK) and hoist.spreader.position.y>hoist.load_box.position.y+7.0,"the released box rests on the trailer while the spreader lifts clear")
	game._replay_run()
	check(hoist.load_box.position.is_equal_approx(start),"restarting the race restores the lift to the pickup stack")

func cross_at_speed(kmh: float) -> PackedFloat32Array:
	game._replay_run()
	game.starting_lights.advance(game.StartingLights.SECONDS)
	game.route_s = 981.0
	game.speed_value = kmh/3.6
	game._place(0.0)
	var positions := PackedFloat32Array()
	for tick in 9:
		game._run_step(DT,0.0,0.0,0.0)
		positions.append(game.car.coachwork.position.y)
	return positions

func check_reflection_range() -> void:
	var track = game.harbor_track
	var camera: Camera3D = game.camera
	var saved := camera.global_transform
	camera.global_position = track.point(1360,0,1.8)
	camera.look_at(track.point(1380,0,1.8))
	check(not track._wet_pavement_in_view(camera),"a forward driving view deep inside the dry bore needs no reflected image")
	var temporary: bool = track.mirror==null
	if temporary:
		track.mirror = preload("res://wet_reflection.gd").new()
		track.add_child(track.mirror)
		track.mirror.attach_to(camera,track.to_global(track.point((track.LEFT_ENTRY+track.RIGHT_ENTRY)*0.5)))
	track.reflect_wet_road(camera)
	check(track.mirror.render_target_update_mode==SubViewport.UPDATE_DISABLED and track.mirror.eye.global_position.is_equal_approx(camera.global_position*Vector3(1,-1,1)),
		"the mirror tracks the moving camera while the dry bore suspends rendering")
	camera.look_at(track.point(1340,0,1.8))
	check(track._wet_pavement_in_view(camera),"looking back toward the wet approach requests a fresh reflection")
	camera.global_position = track.point(1550,0,1.8)
	camera.look_at(track.point(1570,0,1.8))
	check(track._wet_pavement_in_view(camera),"the wet exit resumes live reflections before it is within range")
	camera.global_position = track.point(1820,0,1.8)
	track.reflect_wet_road(camera)
	var berth = track.find_child("CommercialBerth",true,false)
	var far_lights := berth.to_global(Vector3(-154,47,-389)) as Vector3
	check(track.mirror.eye.far>track.mirror.eye.global_position.distance_to(far_lights),
		"puddles in the bend can reflect the structures behind the ship")
	camera.global_position = track.point(984,0,1.8)
	track.reflect_wet_road(camera)
	check(track.mirror.eye.far<215,"wet bridge pavement does not redraw the distant terminal")
	var mirror = track.mirror
	check(not mirror.cropped,"the elevated bridge keeps the full reflected horizon above the channel")
	camera.global_position = track.point(24,0,1.8)
	camera.look_at(track.point(54,0,1.8))
	track.reflect_wet_road(camera,24.0)
	var full := Vector2i((Vector2(preload("res://port_render_size.gd").pixels(camera.get_viewport()))*0.39).round()).max(Vector2i(64,36))
	check(mirror.cropped and mirror.size.x==full.x and absf(mirror.size.y*mirror.texcoord_scale-full.y)<0.001,
		"the wet road retains the original density when the unused sky rows are cropped")
	var top := tan(deg_to_rad(camera.fov)*0.5)*camera.near
	var rendered_top: float = mirror.eye.frustum_offset.y+0.5*mirror.eye.size
	check(absf(rendered_top-top)<0.00001,"cropping fixes the top edge of the reflected frustum in place")
	camera.rotate_object_local(Vector3.BACK,deg_to_rad(52.0))
	track.reflect_wet_road(camera)
	check(not mirror.cropped and mirror.size.x==full.x and mirror.color_height==full.y and mirror.size.y>mirror.color_height,"a steeply banked eye retains the whole color image above the optical-depth shelf")
	if temporary:
		track.mirror.free()
		track.mirror = null
	camera.global_transform = saved

func check_bay(night: bool) -> void:
	var course = game.harbor_track
	var sky: ShaderMaterial = game.port_sky.sky_material
	var lights: Texture2D = sky.get_shader_parameter("skyline")
	var ridges: Texture2D = sky.get_shader_parameter("ridges")
	check(lights==course.harbor_water.get_shader_parameter("skyline")
		and ridges==course.harbor_water.get_shader_parameter("ridges")
		and lights.get_size()==Vector2(4096,1600)
		and lights.resource_path.ends_with("city-moon.png" if night else "city-dusk.png"),
		"the harbor skyline and its water reflection switch together at %s"%("night" if night else "dusk"))
	if night:
		return
	var towers: PackedVector4Array = game.car.port_glazing.get_shader_parameter("pylon_frames")
	var mapped: bool = towers.size()==3 and towers==game.car.port_enamel.get_shader_parameter("pylon_frames")
	for i in towers.size():
		var frame := towers[i]
		var at: Vector3 = course.point(344+320*i)
		mapped = mapped and Vector2(at.x-frame.x,at.z-frame.y).length()<0.02
		mapped = mapped and absf(Vector2(frame.z,frame.w).length_squared()-1.0)<0.0001
	check(mapped,"paint and hatch glass trace all three bridge towers at the expansion joints")

func check_weather_field() -> void:
	const Forecast = preload("res://port_weather.gd")
	var course = game.harbor_track
	var weather: Forecast = course.weather
	var bridge := Vector2(0,-824)
	var rain := weather.local_rain(bridge+Forecast.WIND*12.0,12.0)
	check(rain>0.9 and weather.local_rain(Vector2(0,-1260),12.0)<0.25
		and is_equal_approx(rain,weather.local_rain(bridge+Forecast.WIND*16.0,16.0)),
		"local rain follows the wind across the bridge during steady regional precipitation")
	var sky: ShaderMaterial = game.port_sky.sky_material
	var cloud: Texture2D = sky.get_shader_parameter("squall")
	check(cloud==course.harbor_water.get_shader_parameter("squall")
		and cloud==game.car.port_glazing.get_shader_parameter("squall")
		and cloud==game.car.port_enamel.get_shader_parameter("squall"),
		"waves, glass and paint see the same cloud bank as the sky")
	var mask: Texture2D = game.car.port_glazing.get_shader_parameter("sky_openings")
	var openings := mask.get_image()
	check(openings.has_mipmaps() and openings.get_pixel(512,16)==Color.WHITE
		and openings.get_pixel(512,480)==Color(0,0,0,0),
		"the four reflection records preserve visible sky above and opaque road below")
	var mat := weather.mist.material_override as ShaderMaterial
	var casters: Texture2D = mat.get_shader_parameter("casters")
	check(casters==weather.rain_material.get_shader_parameter("casters")
		and casters==weather.spray_material.get_shader_parameter("casters")
		and mat.get_shader_parameter("to_light")==weather.spray_material.get_shader_parameter("to_light")
		and mat.get_shader_parameter("to_light")==weather.rain_material.get_shader_parameter("to_light"),
		"air, rain streaks and tyre spray share the same light and shadow field")
	var depth := casters.get_image()
	var tower: Node3D = get_nodes_in_group("bridge_pylon")[1]
	var beam := tower.to_global(Vector3.UP*55.0)
	for moon: bool in [false,true]:
		var p := (Forecast.light_space(moon).affine_inverse()*beam)/Forecast.AIR_EXTENT
		var pixel := Vector2i(Vector2(0.5+p.x,0.5-p.y)*Vector2(depth.get_size()))
		var value := depth.get_pixelv(pixel)
		var stored := value.b if moon else value.r
		var coverage := value.a if moon else value.g
		check(coverage>0.99 and absf(stored-0.5-p.z)<0.004,
			"mist shadow depth matches the measured crossbeam in %s"%("moonlight" if moon else "sunlight"))

func sleeve_wrist(driver, side: int) -> Vector3:
	var arm: MeshInstance3D = driver.arms[side]
	var turn: Vector2 = arm.get_instance_shader_parameter(&"elbow_turn")
	var from_elbow := Vector3(0,-turn.y,turn.x)*float(driver.FOREARM)
	return arm.transform*(Vector3.BACK*float(driver.UPPER_ARM)+from_elbow)

func check_cabin() -> void:
	var driver = game.car.driver
	var motor = game.car.wipers
	game._cycle_camera()
	check(game.hood and not game.cockpit and not game.sound.cabin,"the first camera change retains the hood view")
	game._cycle_camera()
	check(game.cockpit and game.sound.cabin and not game.dial.visible
		and motor.pane.visible and not driver.neck.visible and not driver.torso.visible and driver.grip.visible,
		"driver view swaps the sound perspective and clears the eye without losing the hands")
	var at: Vector3 = game.car.coachwork.to_local(game.camera.global_position)
	check(absf(at.x-0.353)<0.001 and at.y>1.0 and at.z>0.31,"the driver's eyes sit behind the right-hand steering wheel")
	var rear = game.car.rearview
	check(rear.render_target_update_mode==SubViewport.UPDATE_ALWAYS
		and rear.eye.global_basis.z.dot(game.car.coachwork.global_basis.z)<-0.999
		and (rear.eye.cull_mask & rear.seated.layers)==0,
		"the silvered glass looks backward without drawing itself into the rear view")
	check((game.camera.cull_mask & game.car.coachwork.layers)==0 and rear.seated.visible and rear.seated.mesh.get_surface_count()<game.car.coachwork.mesh.get_surface_count()
		and game.car.coachwork.get_node("ShadowGeometry").layers!=0,
		"the driver's view draws a subset of the shell and retains the full exterior shadow")
	var light_mask: int = game.track.fixture_lights[0].light_cull_mask
	check((light_mask & 1)==0 and (light_mask & 2)!=0 and (light_mask & rear.seated.layers)!=0,
		"local tunnel bulbs light the road and car without relighting the fixed wall panels")
	check(game.dash.anchor_left==1.0 and (rear.eye.cull_mask & game.rivals[0].tag.layers)==0,
		"the timer clears the mirror and a rival's name never reflects in it")
	var values: Vector3 = game.car.gauges.get_shader_parameter("main_dials")
	check(absf(values.x*300.0-game.speed_value*3.6)<0.1 and values.z==game.transmission.gear and values.y>0.10,
		"the analogue cluster reads road speed, crank speed and the current gear")
	var wrist: Vector3 = sleeve_wrist(driver,1)
	driver.steer_to(0.38)
	var driven: Vector3 = sleeve_wrist(driver,1)
	var cuff: Vector3 = driver.rim.transform*Vector3(0.186,-0.059,0.070)-driver.position
	check(driver.rim.basis.x.y>0.2 and driven.y>wrist.y and driven.distance_to(cuff)<0.001,
		"steering into a left bend raises the right spoke and follows it with the forearm")
	motor.park()
	for tick in 60:
		motor.advance(DT,0.06,0.0)
	check(motor.stroke.x==0.0 and motor.stroke.y>0 and motor.stroke.z<0,
		"stationary drizzle accumulates and runs down before the next intermittent wipe")
	for tick in 30:
		motor.advance(DT,0.90,60.0)
	check(motor.stroke.x>0 and motor.stroke.z>0.0,"a wet headwind starts the blade and drives runoff up the glass")
	var incident: float = motor.stroke.y
	for tick in 120:
		motor.advance(DT,0.0,70.0)
	check(motor.stroke.x==0 and motor.history.w==incident and motor.stroke.y==incident,
		"under cover the last stroke finishes and the cleared arc stays dry")
	game.traffic.tick(DT,302.0)
	check(game.traffic.active[0].slot==0 and game.traffic.active[0].s<182.0,
		"a passed vehicle remains visible more than 120 m behind the player")
	var overtaken: Node3D = game.traffic.active[0].node
	game.traffic.tick(DT,302.0+rear.RANGE)
	check(game.traffic.active[0].node==overtaken and not overtaken.is_queued_for_deletion(),
		"an overtaken vehicle continues around the circuit for racers further back")
	game._replay_run()
	check(game.cockpit and motor.stroke==Vector3.ZERO and driver.rim.basis.is_equal_approx(driver.rest),
		"restarting centres the rack and parks the blades without leaving the seat")
	game.starting_lights.advance(game.StartingLights.SECONDS)
	check_loaded_seat()
	game._replay_run()
	game._cycle_camera()
	check(not game.hood and not game.cockpit and not motor.pane.visible
		and not game.sound.cabin and driver.neck.visible and driver.torso.visible and game.dial.visible,
		"chase view restores the driver, digital instruments and exterior acoustics")
	check(rear.render_target_update_mode==SubViewport.UPDATE_DISABLED and not rear.is_processing()
		and not rear.seated.visible and game.car.coachwork.layers==rear.shell_layers,"leaving the seat restores body reflections and stops the rear pass")
	game.traffic.reset(game.START,true)
	check(not overtaken.is_inside_tree() and overtaken.is_queued_for_deletion() and game.traffic.active[0].node.is_visible_in_tree(),
		"starting again releases the retired fleet and puts a visible car back in its starting slot")

func check_loaded_seat() -> void:
	var car = game.car
	var driver = car.driver
	game.route_s = 1404.0
	game.speed_value = 57.0
	game._place(0.0)
	for tick in 46:
		game._run_step(DT,0.0,0.88,0.0)
	var rigid_eye: Vector3 = driver.position+driver.NECK_REST+driver.EYES
	var eye: Vector3 = car.coachwork.to_local(game.camera.global_position)
	check(rigid_eye.z-eye.z>0.019 and rigid_eye.z-eye.z<0.056 and car.coachwork.rotation.x<0,
		"under tunnel braking the belted driver moves forward relative to the pitching body")
	check(game.camera.global_position.distance_to(driver.neck.to_global(driver.EYES))<0.001,
		"the cockpit and the driver model share the same eye")
	game._replay_run()
	game.starting_lights.advance(game.StartingLights.SECONDS)
	game.route_s = 1780.0
	game.speed_value = 45.0
	game._place(0.0)
	for tick in 48:
		game._run_step(DT,1.0,0.0,0.0)
	var corner_speed: float = game.speed_value
	for tick in 9:
		game._run_step(DT,1.0,0.0,0.0)
	check(game.speed_value<corner_speed and absf(game.lateral_acceleration)>9.81,
		"holding full throttle at the wet apex leaves no spare traction to accelerate")
	var inner: float = car.wheels[0].rotation.y
	var outer: float = car.wheels[1].rotation.y
	var spoke: float = (driver.rest.inverse()*driver.rim.basis).get_euler().z
	check(inner>car.rack_angle and car.rack_angle>outer and outer>0.0
		and absf(spoke-car.rack_angle*car.STEERING_RATIO)<0.001,
		"both front tyres and the handwheel follow one rack through the left bend")
	check(driver.neck.position.x>0.012 and driver.gaze_yaw>0.04 and car.coachwork.rotation.z<0.0,
		"the driver loads the outer shoulder and looks into the bend as the body rolls")
	game._replay_run()
	check(driver.head_speed.is_zero_approx() and absf(car.rack_angle)<0.0001 and absf(driver.neck.position.x)<0.001,
		"restarting clears previous head velocity and recentres the front wheels")

func check_front_trim() -> void:
	var shell: MeshInstance3D = game.car.coachwork
	var front := false
	var rear := false
	var optics := 0
	for surface in shell.mesh.get_surface_count():
		var material := shell.get_active_material(surface)
		if material.next_pass is ShaderMaterial and material.next_pass.shader==preload("res://shaders/halogen_glass.gdshader"):
			optics += 1
		if shell.mesh.surface_get_material(surface).resource_name=="Enamel number plate":
			var points: PackedVector3Array = shell.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for p in points:
				front = front or (p.z< -2.1 and p.x>0.3)
				rear = rear or p.z>2.04
	check(front and rear,"the S30 carries a front plate beside the intercooler and a recessed rear plate")
	check(optics==1,"only the outer lens adds the filament image over the silver bowl")

func check_roadside() -> void:
	var track = game.harbor_track
	# Portal beds are built directly in track coordinates. The groves offshore
	# have their own local frame and are covered by the headland clearance test.
	var patches: Array = track.get_children().filter(func(node): return node.is_in_group("shore_planting"))
	var gap := INF
	var flex := 0.0
	for patch: MeshInstance3D in patches:
		var data: Array = patch.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var motion: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		for i in points.size():
			var p := points[i]
			var s: float = track.tunnel_start+(p-track.bore_origin).dot(track.bore_forward)
			# Project onto the curved road at the exit, then reserve the
			# whole wind amplitude even for a gust directed into traffic.
			var right := Vector3.RIGHT.rotated(Vector3.UP,track.heading_at(s))
			var x := right.dot(p-track.point(s))
			gap = minf(gap,absf(x)-1.30*motion[i].x)
			flex = maxf(flex,motion[i].x)
	check(patches.size()==4 and gap>track.LANE_WIDTH*1.5+0.18 and flex>0.15,
		"both planted portals keep all three lanes clear in a gust")
	var foliage: Texture2D = track.cutting_faces[1].get_shader_parameter("foliage")
	check(foliage.get_image().has_mipmaps(),"pine and grass silhouettes have filtered samples for distant views")
	const Plant = preload("res://shore_plants.gd")
	var a := PackedVector3Array([Vector3.ZERO,Vector3(1,1,0)])
	var b := PackedVector3Array([Vector3(0,2,1),Vector3(1,0,1)])
	check(Plant.bed(a,b,0.6,0.3).is_equal_approx(Vector3(0.6,0.3,0.3))
		and Plant.bed(a,b,0.3,0.6).is_equal_approx(Vector3(0.3,0.6,0.6)),
		"roots follow each triangle of a twisted revetment")

func check_service_clearance() -> void:
	# Test the built geometry in the portal frame, including triangles
	# whose endpoints are on opposite sides of the road.
	var chunks: Array[Node] = game.track.find_children("TunnelService*","MeshInstance3D",true,false)
	var lowest := INF
	for chunk: MeshInstance3D in chunks:
		var data: Array = chunk.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		for i in range(0,ix.size(),3):
			var a := v[ix[i]]
			var b := v[ix[i+1]]
			var c := v[ix[i+2]]
			if minf(a.x,minf(b.x,c.x))<5.73 and maxf(a.x,maxf(b.x,c.x))>-5.73:
				lowest = minf(lowest,minf(a.y,minf(b.y,c.y)))
	check(chunks.size()==5 and lowest>=4.60 and lowest<4.75,
		"the fans, warning sign and walkways leave 4.60 m of headroom across all three lanes")
	var gear: ShaderMaterial = game.track.service.finish
	var sign: Texture2D = gear.get_shader_parameter("led_face")
	var beacon: Texture2D = gear.get_shader_parameter("placards")
	check(sign==game.car.port_glazing.get_shader_parameter("bend_face") and sign.get_image().has_mipmaps() and beacon.get_image().has_mipmaps(),
		"exit and refuge lights have mipmaps and the hatch reflects the actual warning graphic")

func check_terminal_lighting() -> void:
	# Export or automatic material changes can silently drop either the
	# illumination channels or the empty nodes used to position the halos.
	var plant := preload("res://assets/harbor/terminal.glb").instantiate()
	var mesh: MeshInstance3D
	var warm := 0
	var cool := 0
	for node: Node in plant.get_children():
		if node is MeshInstance3D:
			mesh = node
		elif String(node.name).begins_with("Warm"):
			warm += 1
		elif String(node.name).begins_with("Cool"):
			cool += 1
	check(mesh!=null and warm>0 and cool>0 and warm+cool==plant.get_child_count()-1,
		"the terminal imports as one structure with both colours of service lamps")
	if mesh:
		var data := mesh.mesh.surface_get_arrays(0)
		var energy := Vector2.ZERO
		if data[Mesh.ARRAY_TEX_UV]!=null:
			for pair: Vector2 in data[Mesh.ARRAY_TEX_UV]:
				energy = energy.max(pair)
		check(data[Mesh.ARRAY_COLOR]!=null and energy.x>0.4 and energy.y>0.4,
			"the terminal retains contact shading and both baked light channels")
	plant.free()

func firing_edge_residual(bank: AudioStreamWAV) -> float:
	# The reference pitch is 210 Hz. A second difference emphasizes the
	# upper band. Compare adjacent firing events across the loop boundary too.
	var pcm := bank.data
	var count := pcm.size()/2
	var period := roundi(bank.mix_rate/210.0)
	if count<=period:
		return INF
	var edge := PackedFloat32Array()
	edge.resize(count)
	var last := pcm.decode_s16(2*(count-1))
	var prior := pcm.decode_s16(2*(count-2))
	for i in count:
		var value := pcm.decode_s16(2*i)
		edge[i] = value-2*last+prior
		prior = last
		last = value
	var error := 0.0
	var energy := 0.0
	for i in count:
		error += pow(edge[i]-edge[posmod(i-period,count)],2)
		energy += edge[i]*edge[i]
	return error/(2.0*energy) if energy>0.0 else INF

func power_loop_swell_db(bank: AudioStreamWAV) -> float:
	# First differences emphasize the raspy upper band. Compare whole 720°
	# cycles so the six separate firing pulses do not count as a loudness swell.
	const SAMPLES_PER_CYCLE := 630
	var data := bank.data
	if data.size()<2*SAMPLES_PER_CYCLE:
		return INF
	var levels := PackedFloat64Array()
	var previous := data.decode_s16(data.size()-2)
	var energy := 0.0
	for i in data.size()/2:
		var sample_now := data.decode_s16(i*2)
		energy += pow(float(sample_now-previous),2)
		previous = sample_now
		if (i+1)%SAMPLES_PER_CYCLE==0:
			levels.append(sqrt(energy/SAMPLES_PER_CYCLE))
			energy = 0.0
	levels.sort()
	var quiet := levels[int(levels.size()*0.1)]
	return linear_to_db(levels[int(levels.size()*0.9)]/quiet) if quiet>0.0 else INF

func check_slip_sound() -> void:
	var tire := preload("res://tire_sound.gd").new()
	check(not tire.begin(384,22050,0.0,1.0,0.8,0.0) and tire.gain==Vector2.ZERO,
		"full speed on a wet straight does not excite tire scrub")
	var energy: Array[Vector2] = []
	for wet in [false,true]:
		tire.clear()
		tire.noise.seed = 800
		var power := Vector2.ZERO
		for block in 48:
			tire.begin(384,22050,0.5,0.78,0.9 if wet else 0.0,-12.0 if wet else 12.0)
			for i in 384:
				var value := tire.sample()
				power += value*value
		energy.append(power)
	check(energy[0].y>3.5*energy[0].x and energy[1].x>3.5*energy[1].y,
		"the outside tire carries more of the slip sound in either direction")
	check(energy[1].x<0.82*energy[0].y,"water damps tire resonance at the same speed and load")
	for block in 36:
		if not tire.begin(384,22050,0.0,0.9,0.9,0.0):
			break
		for i in 384:
			tire.sample()
	check(tire.gain==Vector2.ZERO and tire.u==Vector2.ZERO,"returning to a straight releases and clears the tire sound")

func check_paired_audio_clock() -> void:
	var engine := preload("res://engine_mix.gd").new()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = engine.RATE
	engine.playback = generator.instantiate_playback()
	engine.buffer_capacity = engine.playback.get_frames_available()
	engine.sample_clock = 30000
	var interval := 2.305/75.0
	engine.approach_axle(true,984.0,0.12,75.0)
	var front := engine.joint_start[0]
	# The upstream mixer requests a fresh block between wheel predictions.
	engine.sample_clock += 250
	engine.approach_axle(false,984.0,0.12+interval,75.0,interval)
	var predicted := engine.joint_start[1]-front
	engine.strike_axle(true,10.0,75.0,984.0)
	engine.approach_axle(false,984.0,0.10+interval,75.0,interval)
	check(predicted==678 and engine.joint_start[1]-front==678,"at 270 km/h the rear strike stays 678 audio samples behind the predicted and confirmed front strike")

func steady_braking(station: float, pedal := 0.78) -> float:
	game._replay_run()
	game.starting_lights.advance(game.StartingLights.SECONDS)
	game.traffic.reset(game.track.finish_line,true)
	game.route_s = station
	game.speed_value = 55.0
	game.transmission.reset(game.speed_value,game.car.spec.top)
	game._place(0.0)
	for tick in 12:
		game._run_step(DT,0.0,pedal,0.0)
	var start_speed: float = game.speed_value
	for tick in 24:
		game._run_step(DT,0.0,pedal,0.0)
	return (start_speed-game.speed_value)/(24*DT)

# Keep car, entry speed, lane, and lift length identical. Isolate the ramp
# from the separate variable of whether a traffic car occupies that lane.
func drive_corner(lift_at: float) -> float:
	game._replay_run()
	game.starting_lights.advance(game.StartingLights.SECONDS)
	game.route_s = 3290.0
	game.lateral = 3.6
	game.speed_value = 75.0
	game.traffic.reset(game.track.finish_line,true)
	for tick in 1200:
		var steer := clampf((3.6-game.lateral)*1.65-game.lateral_v*0.26,-1,1)
		var lift: bool = game.route_s>=lift_at and game.route_s<lift_at+40.0
		game._run_step(DT,0.0 if lift else 1.0,0.0,steer)
		if game.route_s>=3670.0:
			return game.speed_value*3.6
	return 0.0

func pass_slow_player(level: int, blocked := false) -> Dictionary:
	var rival = game.rivals[0]
	var width: float = game.track.LANE_WIDTH
	rival.start(game.track,game.START,1,level,game.car.spec)
	rival.s = 300.0
	rival.pace = 67.0
	var leader := 316.0
	var delay := INF
	var clear := true
	for tick in 360:
		leader += 48.0*DT
		var traffic := {"active":[]}
		if blocked:
			traffic.active.append({"s":leader-5.0,"x":0.0,"l":2.3,"speed":48.0})
		rival.step(DT,game.track,traffic,leader,width,48.0)
		if delay==INF and rival.target_lane!=1:
			delay = tick*DT
		if absf(width-rival.x)<1.76 and absf(leader-rival.s)<rival.body_gap-0.01:
			clear = false
	return {"delay":delay,"lead":rival.s-leader,"clear":clear}
