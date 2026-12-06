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

func _run()->void:
	game=load("res://game.tscn").instantiate()
	game.profiles.path = "user://smoke-%s.save" % OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path+".legacy"
	root.add_child(game)
	await process_frame
	require(game.menu.visible and game.buttons.size()==3,"garage: 3 cars")
	for i in 3:
		key(KEY_1 + i, true)
		key(KEY_1 + i, false)
		var source: PackedScene = game.car.spec["model"]
		require(game.picked == i and game.car.visual.get_child(0).scene_file_path == source.resource_path,
			"garage: instantiate " + game.car.spec["name"])
		require(game.car.wheels.size() == 2 and game.car.spin_wheels.size() == 4,
			"four rolling wheels and two steering pivots")
		require(game.car.tail_material != null, "bind the brake lens")
		game.car.highway_pose(game.car.position, game.car.yaw, 15.0, 0, 0.5, true, DT)
		require(absf(game.car.wheels[0].rotation.y) > 0.01 and absf(game.car.spin_wheels[0].rotation.x) > 0.01,
			"steer and roll on independent axes")
		require(game.car.tail_material != null and game.car.tail_material.emission_energy_multiplier > 3.0,
			"braking illuminates the stop lens")
	game._select(0)
	var cam_front:Vector3=game.camera.position
	key(KEY_V,true)
	key(KEY_V,false)
	require(game.garage_rear and cam_front.distance_to(game.camera.position)>7.0,"V: front and rear garage views")
	key(KEY_V,true)
	key(KEY_V,false)
	require(absf(game.FINISH-game.START-2260.0)<0.001 and game.track.points.size()==580,"route: 2260 m time trial on a non-looping road")
	require(game.music.stream!=null and game.music.stream.get_length()>20.0 and game.music.stream.loop,"audio: soundtrack loaded, looping")
	key(KEY_M,true)
	key(KEY_M,false)
	require(not game.music_on and game.music.volume_db<-70.0,"audio: M mutes")
	key(KEY_M,true)
	key(KEY_M,false)
	key(KEY_2,true)
	key(KEY_2,false)
	require(game.picked==1 and game.car.spin_wheels.size()==4,"garage: select Blackbird and bind wheel meshes")
	key(KEY_ENTER,true)
	key(KEY_ENTER,false)
	require(game.driving and not game.menu.visible,"start: Enter enters the course")
	key(KEY_C,true)
	key(KEY_C,false)
	require(game.hood and game.camera.position.distance_to(game.car.position)<3.0,"camera: switch to hood")
	key(KEY_C,true)
	key(KEY_C,false)
	require(not game.hood,"camera: switch to chase")
	var p:float=game.route_s
	var v:float=game.speed_value
	key(KEY_W,true)
	key(KEY_D,true)
	for j in 35:
		await physics_frame
	key(KEY_D,false)
	key(KEY_W,false)
	require(game.route_s>p+10.0 and game.speed_value>v+3.0 and game.lateral>0.5,"keyboard: accelerate and change lane simultaneously")
	game.set_physics_process(false)
	game._restart(game.START)
	for i in 240:
		game._run_step(DT,true,false,0.0)
	require(game.hits==1 and game.speed_value<25.0 and game.route_s<float(game.traffic.active[0]["s"]),"collision: touch the first car, lose speed, never drive through")
	key(KEY_R,true)
	key(KEY_R,false)
	require(game.hits==0 and game.route_s==game.START,"restart: same traffic seed and clear stats")
	# Place the player beside the first sedan with a 28 cm lateral safety gap.
	game.lateral=-2.00
	for i in 250:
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
	for i in 3600:
		game._run_step(DT,true,false,pilot.steer(game,DT))
		if game.route_s>=1440.0 and game.route_s<=1670.0:
			tunnel_speed=maxf(tunnel_speed,game.speed_value)
			visits+=1
		if game.route_s>250.0:
			min_after_rolling=minf(min_after_rolling,game.speed_value)
		if i%240==0:
			await process_frame
		if game.finished:
			break
	print("RUN %0.2fs | %d pass | %d near | %d hits | tunnel %0.1f km/h | min %0.1f km/h" % [game.elapsed,game.passed,game.near,game.hits,tunnel_speed*3.6,min_after_rolling*3.6])
	require(game.finished and game.result.visible and game.passed>=16,"full throttle: finish using steering only, pass populated traffic")
	require(game.hits==0 and tunnel_speed>78.0 and visits>50,"full throttle: clear tunnel at speed and finish clean")
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,false)
	require(not game.driving and game.menu.visible,"Esc: return to car selection")
	DirAccess.remove_absolute(game.profiles.path)
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
