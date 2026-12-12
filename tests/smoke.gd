extends SceneTree
var game
var failed:=false
const DT:=1.0/60.0
const Pilot=preload("res://tests/pilot.gd")

func _initialize()->void:
	call_deferred("_run")

func require(ok:bool,msg:String)->void:
	if ok:
		print("PASS: ",msg)
	else:
		failed=true
		push_error(msg)

func key(code:Key,pressed:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func drag_at(point: Vector2, delta: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = point
	game._input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = point+delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	game._input(motion)
	press.position = motion.position
	press.pressed = false
	game._input(press)

func _run()->void:
	game=load("res://game.tscn").instantiate()
	game.profiles.path = "user://smoke-%s.save" % OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".legacy"
	root.add_child(game)
	await process_frame
	require(game.menu.visible and game.buttons.size()==5,"garage: five selectable cars")
	for i in game.Car.GARAGE.size():
		key(KEY_1 + i, true)
		key(KEY_1 + i, false)
		var source: PackedScene = game.car.spec["model"]
		require(game.picked == i and game.car.visual.get_child(0).scene_file_path == source.resource_path,
			"garage: instantiate " + game.car.spec["name"])
		require(game.car.wheels.size() == 2 and game.car.spin_wheels.size() == 4,
			"four rolling wheels and two steering pivots")
		var caster: MeshInstance3D = game.car.coachwork.get_node("ShadowGeometry")
		require(caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and game.car.coachwork.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"the imported body uses its own moving shadow caster")
		for surface in game.car.coachwork.mesh.get_surface_count():
			if game.car.coachwork.mesh.surface_get_material(surface).resource_name=="Smoked laminated glass":
				var slot: int = caster.mesh.surface_find_by_name(str(surface))
				require(slot>=0 and caster.get_active_material(slot)==game.car.coachwork.get_active_material(surface),
					"the casting glass follows the visible glazing material")
		require(game.car.tail_material != null, "bind the brake lens")
		game.car.highway_pose(game.car.position, game.car.yaw, 15.0, 0, 0.5, true, DT)
		require(absf(game.car.wheels[0].rotation.y) > 0.01 and absf(game.car.spin_wheels[0].rotation.x) > 0.01,
			"steer and roll on independent axes")
		if i==0:
			var lit: float = game.car.cluster.get_shader_parameter("filament")
			require(lit>0.25 and lit<0.6 and game.car.stop_lights.size()==2,
				"the Z's two incandescent stop lamps begin to heat in the first frame")
		else:
			require(game.car.tail_material != null and game.car.tail_material.emission_energy_multiplier > 3.0,
				"braking illuminates the stop lens")
		var rim: MeshInstance3D = game.car.wheel_exposure.wheels[0]
		var axle: MeshInstance3D = game.car.wheel_surfaces[0]
		require(rim.visible and rim.layers!=0 and axle.layers==0,
			"expose rotating spokes without drawing the static rim behind them")
		game.car.reset_at(game.car.position,-game.car.basis.z)
		require(not rim.visible and axle.layers==rim.layers,
			"restore the modeled wheel when the car stops")
	game._select(0)
	var cam_front:Vector3=game.camera.position
	require(game.garage_bay.visible and not game.free_track.visible and not game.traffic.visible and not game.environment.fog_enabled,
		"garage: inspection bay and daylight are active")
	drag_at(game.menu.get_global_rect().get_center(),Vector2(35,0))
	require(cam_front.is_equal_approx(game.camera.position),"garage: dragging on the controls leaves the camera still")
	drag_at(Vector2(810,310),Vector2(-170,0))
	require(cam_front.distance_to(game.camera.position)>2.0 and absf(cam_front.distance_to(game.car.position)-game.camera.position.distance_to(game.car.position))<0.001 and not game.orbit_drag,
		"garage: orbit changes bearing at a fixed viewing distance and releases cleanly")
	key(KEY_V,true)
	key(KEY_V,false)
	require(game.garage_rear and cam_front.distance_to(game.camera.position)>7.0,"V: front and rear garage views")
	key(KEY_V,true)
	key(KEY_V,false)
	require(absf(game.FINISH-game.START-2260.0)<0.001 and game.track.points.size()==580,"route: 2260 m time trial on a non-looping road")
	for index in game.SONGS.size():
		var title: String = game.SONGS[index].replace("-"," ").to_upper()
		var main: AudioStream = game.music.stream
		if game.SONGS[index] in game.LAYERED_SONGS:
			var mix := main as AudioStreamSynchronized
			main = mix.get_sync_stream(0)
			var stem := mix.get_sync_stream(1) as AudioStreamOggVorbis
			require(mix.stream_count==2 and main.get_length()>150.0 and stem!=null and not stem.loop
				and absf(main.get_length()-stem.get_length())<0.0001,
				"audio: the racing layer ends on the same sample as "+title)
		require(main!=null and main.get_length()>20.0 and not main.loop
			and title in game.music_label.text,"audio: playable track and title for "+title)
		game.music.finished.emit()
	require(game.song_index==0,"audio: playlist wraps at the end")
	key(KEY_M,true)
	key(KEY_M,false)
	require(not game.music_on and game.music.volume_db<-70.0,"audio: M mutes")
	key(KEY_N,true)
	key(KEY_N,false)
	require(game.song_index==1 and game.music.volume_db<-70.0,"audio: manual skip preserves mute")
	key(KEY_M,true)
	key(KEY_M,false)
	key(KEY_2,true)
	key(KEY_2,false)
	require(game.picked==1 and game.car.spin_wheels.size()==4,"garage: select Blackbird and bind wheel meshes")
	key(KEY_ENTER,true)
	key(KEY_ENTER,false)
	require(not game.garage_bay.visible and game.traffic.visible and game.environment.fog_enabled,"solo: road lighting and traffic replace the garage")
	require(game.driving and not game.chase and game.track==game.harbor_track and game.environment.sky==game.port_sky and game.rivals.is_empty(),"Enter starts the solo port with its full weather and lighting")
	key(KEY_C,true)
	key(KEY_C,false)
	require(game.hood and game.camera.position.distance_to(game.car.position)<3.0,"camera: switch to hood")
	key(KEY_C,true)
	key(KEY_C,false)
	require(game.cockpit and game.sound.cabin,"camera: switch into the selected car's seat")
	key(KEY_C,true)
	key(KEY_C,false)
	require(not game.hood,"camera: switch to chase")
	# Compare the same one-second input window from the same rolling start.
	game.set_physics_process(false)
	game._restart(game.START)
	var p:float=game.route_s
	var v:float=game.speed_value
	key(KEY_W,true)
	key(KEY_D,true)
	for tick in 60:
		game._physics_process(DT)
	key(KEY_D,false)
	key(KEY_W,false)
	var combined_gain: float = game.speed_value-v
	require(game.route_s>p+10.0 and combined_gain>1.0 and game.lateral>0.5,"keyboard: accelerate and change lane simultaneously")
	var largest_offset := 0.0
	for i in game.car.wheel_surfaces.size():
		var axle: MeshInstance3D = game.car.wheel_surfaces[i]
		largest_offset = maxf(largest_offset,axle.position.distance_to(game.car.wheel_rest[i].origin))
	require(largest_offset<0.001,"frame interpolation rotates each wheel around its axle without shifting its center")
	game._restart(game.START)
	var straight_start: float = game.speed_value
	key(KEY_W,true)
	for tick in 60:
		game._physics_process(DT)
	key(KEY_W,false)
	require(game.speed_value-straight_start>1.35*combined_gain,"the same throttle accelerates harder with straight tyres")
	game._restart(game.START)
	for i in 600:
		game._run_step(DT,true,false,0.0)
		if game.hits>0:
			break
	require(game.hits==1 and game.speed_value<=float(game.traffic.active[0].speed)+0.051 and game.route_s<float(game.traffic.active[0]["s"]),"collision: touch the first car, lose speed, never drive through")
	key(KEY_R,true)
	key(KEY_R,false)
	require(game.hits==0 and game.route_s==game.START,"restart: same traffic seed and clear stats")
	# Place the player beside the first sedan with a 28 cm lateral safety gap.
	game.lateral=-2.00
	for i in 650:
		game._run_step(DT,true,false,0.0)
		if game.near>0:
			break
	require(game.near==1 and game.hits==0 and game.passed>=1,"close pass: gap is counted once without contact")
	var pilot:=Pilot.new()
	game._restart(game.START)
	var tunnel_speed:=0.0
	var min_after_rolling:=INF
	var visits:=0
	var coast_flags:=0
	for i in 6000:
		# Reach the speed gate at full throttle, then brake for the wet left.
		var pedals := pilot.pedals(game) if game.route_s>=1440.0 else Vector2(1.0,0.0)
		game._run_step(DT,pedals.x,pedals.y,pilot.steer(game,DT))
		if game.route_s>=1440.0 and game.route_s<=1670.0:
			tunnel_speed=maxf(tunnel_speed,game.speed_value)
			visits+=1
		if game.route_s>250.0:
			min_after_rolling=minf(min_after_rolling,game.speed_value)
		if i%240==0:
			await process_frame
		if game.route_s>=game.track.finish_line:
			break
	print("RUN %0.2fs | %d pass | %d near | %d hits | tunnel %0.1f km/h | min %0.1f km/h" % [game.elapsed,game.passed,game.near,game.hits,tunnel_speed*3.6,min_after_rolling*3.6])
	require(not game.finished and not game.result.visible and game.route_s>=game.track.finish_line and game.passed>=7,"the Blackbird passes traffic and continues through the old finish in free drive")
	require(game.hits==0 and tunnel_speed>78.0 and visits>50,"the full-throttle tunnel approach and braked corners finish clean")
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,false)
	require(not game.driving and game.menu.visible,"Esc: return to car selection")
	DirAccess.remove_absolute(game.profiles.path)
	# Manual simulation can finish the lap between two actual physics ticks.
	# Let the 3D players deliver their stop requests while still in the tree.
	await physics_frame
	await physics_frame
	await create_timer(maxf(0.20,2.0*AudioServer.get_output_latency())).timeout
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
