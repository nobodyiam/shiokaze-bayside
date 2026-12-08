extends SceneTree
var game
var failed := false
func _initialize(): call_deferred("_test")
func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func drive(dt: float, side: float, steering: float, start: float) -> Vector4:
	game._restart(start)
	game.speed_value = 65.0
	game.lateral = side*4.75
	game.steer_echo = side*steering
	game.lateral_v = side*steering*7.0
	game.heading_offset = asin(game.lateral_v/game.speed_value)
	game.transmission.reset(game.speed_value,game.car.spec.top)
	game._place(0.0)
	var first := Vector4.ZERO
	var overlap := 0.0
	var max_marks := 0
	var marked_surface := true
	for tick in ceili(3.2/dt):
		var time := tick*dt
		var previous: float = game.speed_value
		var old_angle: float = game.heading_offset+game.axle_slip.angle
		game._run_step(dt,0.65,0,side*(steering if time<1.6 else -0.5))
		if game.rail.entered:
			first = Vector4(previous-game.speed_value,game.rail.attack,
				absf(angle_difference(old_angle,game.heading_offset+game.axle_slip.angle)),side*game.rail.seat_load)
		var heading: float = game.heading_offset+game.axle_slip.angle
		for p: Vector2 in game.rail.hull:
			var fore := p.y*cos(heading)-p.x*sin(heading)
			var extent: float = side*(game.lateral+p.x*cos(heading)+p.y*sin(heading))
			overlap = maxf(overlap,extent-game.track.barrier_face(game.route_s+fore,side))
		var marks: MultiMesh = game.rail_marks.multimesh
		while max_marks<marks.visible_instance_count:
			# Dummy rendering backends do not retain the GPU's instance buffer.
			if DisplayServer.get_name()!="headless":
				var pose := marks.get_instance_transform(max_marks)
				var born := marks.get_instance_custom_data(max_marks)
				var end: float = game.rail_marks.previous_station
				var middle := end-0.5*pose.basis.x.length()
				var wall: Vector3 = game.track.barrier_surface(middle,side,0.37)
				marked_surface = marked_surface and pose.origin.distance_to(wall)<0.16 and absf(born.r+born.b-game.elapsed)<0.002
			max_marks += 1
	check(game.hits==1 and game.rail.side==0.0 and first.w>0.0,"one contact, correctly signed seat load, separation on steering away")
	check(overlap<0.035 and first.z<0.028,"the body's contact outline stays inside the face and its yaw is continuous at the hit")
	check(max_marks>1 and marked_surface and game.rail.rub<0.001,"rubbing transfers a trace to the contact face and falls silent after release")
	return first

func release_from_bend(side: float, pace: float, power_slide: bool) -> void:
	var dt := 1.0/60
	game._restart(1706.0)
	game.speed_value = pace
	game.lateral = side*4.8
	game.transmission.reset(pace,game.car.spec.top)
	game._place(0.0)
	for tick in 44:
		var handbrake := float(power_slide and tick>=5 and tick<23)
		game._run_step(dt,float(power_slide),0.0,side,handbrake,0.0,true)
	var rub_lane: float = game.lateral
	var settle_ticks := 108 if power_slide else 66
	for tick in settle_ticks:
		game._run_step(dt,float(power_slide),0.0,0.0,0.0,0.0,true)
	check(game.hits==1 and game.rail.side==0.0 and side*(rub_lane-game.lateral)>0.65,
		"releasing steering frees the car on the exit bend at %.0f km/h, full throttle %s"%[pace*3.6,power_slide])

func _test() -> void:
	game = load("res://game.tscn").instantiate()
	var path := "user://rail-test-%d.save"%OS.get_process_id()
	game.profiles.path=path
	game.profiles.legacy_path=path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	var widths := PackedFloat32Array()
	for i in game.Car.GARAGE.size():
		game.buttons[i].pressed.emit()
		await process_frame
		var width := 0.0
		for p: Vector2 in game.rail.hull: width = maxf(width,p.x)
		widths.append(width)
		check(width>0.70 and width<1.10 and game.rail.hull.size()>=8,"bumper-height contact outline for "+game.car.spec.name)
	check(widths[3]>widths[4]+0.055,"the wider MR and narrow hatch have different side clearance")
	game.buttons[0].pressed.emit()
	game._start_harbor(false)
	for side: float in [-1,1]:
		release_from_bend(side,42.0,false)
	release_from_bend(1.0,62.0,true)
	var light := drive(1.0/60,1.0,0.18,300.0)
	var heavy := drive(1.0/60,1.0,1.0,300.0)
	var mirror := drive(1.0/60,-1.0,1.0,300.0)
	var fast := drive(1.0/120,1.0,1.0,300.0)
	print("graze / strike initial delta-v, sound, angle step, filtered seat acceleration: ",light," / ",heavy)
	check(light.x>0.0 and light.x<0.60 and heavy.x>light.x*2.7 and heavy.y>light.y*3.0,"a shallow brush and a nose strike lose different speeds and sound different")
	check(absf(mirror.x-heavy.x)<0.26 and absf(fast.x-heavy.x)<0.30,"mirrored strikes and a doubled physics rate give comparable first impulses")
	drive(1.0/60,1.0,0.45,game.track.tunnel_start+30.0)
	check(absf(game.track.barrier_face(game.track.tunnel_start+10.0,1.0)-6.245)<0.003,"the tunnel walkway sets its own contact face")
	game._back_to_garage()
	check(game.rail_marks.multimesh.visible_instance_count==0 and game.rail.side==0.0 and not game.rail_sound.scrape.playing,"returning to the garage clears contact, audio and surface marks")
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))
