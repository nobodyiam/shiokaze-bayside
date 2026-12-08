extends SceneTree
## The regular driving loop supplies the wheel rotations, brakes, road history and sound.
const DT := 1.0/60.0
var race
var failed := false

class Run:
	var peak := Vector2.ZERO
	var wheel_ratio := Vector2.ZERO
	var rolling_at_max_brake := Vector4.ONE
	var events := 0
	var lane := 0.0
	var scrub := 0.0

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func enter(station: float, speed: float, lane: float) -> void:
	# Let the preceding fleet retire before replacing it during a render test.
	await process_frame
	race._restart(station)
	race.speed_value = speed
	race.lateral = lane
	race.transmission.reset(speed,race.car.spec.top)
	race._place(0.0)

func turn(taper: bool) -> Run:
	await enter(1705.0,38.0,3.0)
	var result := Run.new()
	var opens: Array = race.brakes.venting.duplicate()
	for i in 115:
		race.harbor_track.weather.local_film = 0.86
		var pedal := 1.0 if i<68 else 0.0
		if taper and i>=18:
			pedal = clampf(1.0-(i-18)/30.0,0.0,1.0)
		var steer := -0.68 if i>=20 and i<65 else 0.0
		race._run_step(DT,0.0,pedal,steer)
		result.peak = result.peak.max(race.brakes.slip)
		result.scrub = maxf(result.scrub,race.sound.scrub)
		for wheel in 4:
			if race.brakes.venting[wheel] and not opens[wheel]: result.events += 1
			opens[wheel] = race.brakes.venting[wheel]
		if i<68:
			var step: Vector4 = race.car.roll_step
			var ratio: Vector2 = Vector2(absf(step.x+step.y),absf(step.z+step.w))*race.car.spec.radius/(2.0*DT*race.speed_value)
			if i==46:
				result.wheel_ratio = ratio
				result.rolling_at_max_brake = step.abs()*race.car.spec.radius/(DT*race.speed_value)
	result.lane = race.lateral
	check(race.hits==0 and race.car.rear_lock==0.0 and race.car.brake_slip.length()<0.015,
		"the car clears the bend and the wheels recover after the service pedal is released")
	return result

func stopping_distance(film: float) -> float:
	await enter(60.0,120.0/3.6,0.0)
	for i in 500:
		race.harbor_track.weather.local_film = film
		race._run_step(DT,0.0,1.0,0.0)
		if race.speed_value<0.01: break
	check(race.speed_value<0.01 and race.hits==0,"the car stops on the original straight")
	return race.route_s-60.0

func light_braking() -> void:
	await enter(60.0,36.0,0.0)
	var peak := 0.0
	for tick in 50:
		race._run_step(DT,0.0,0.38,0.0)
		peak = maxf(peak,race.sound.scrub)
	var span: Vector2 = race.harbor_track.weather.paths.rubber_span
	check(peak<0.02 and span.x>span.y and race.brakes.slip.x>0.015 and race.brakes.slip.x<0.13,
		"normal braking produces rolling tyre creep with quiet tyres and clean pavement")

func rubber_history(parking := false) -> void:
	# Laid from the actual contacts within the dry tunnel.
	await enter(1470.0,36.0,2.4)
	for i in 110:
		race._run_step(DT,0.0,0.0 if parking else 1.0,-0.75 if i>14 and i<67 else 0.0,1.0 if parking else 0.0)
	var paths = race.harbor_track.weather.paths
	var left := Vector3.ZERO
	var strongest := 0.0
	var clear_road_end := floori(race.route_s-9.0)
	var axle := 1 if parking else 0
	for metre in range(1472,clear_road_end):
		var slot: int = posmod(metre,paths.METRES)
		var centre: Color = paths.stations.get_pixel(slot,axle)
		var shape: Color = paths.stations.get_pixel(slot,paths.ROWS+axle)
		if centre.a==metre and shape.b>strongest:
			strongest = shape.b
			left = Vector3(centre.r,shape.r,metre)
	print("Recorded tyre deposit on axle ",axle,": ",snappedf(strongest,0.001)," at ",left)
	check(strongest>0.70 and left.y>0.05 and paths.rubber_span.x<=left.z and paths.rubber_span.y>=left.z,
		"locked rubber lands at the recorded wheel and tread width on axle %d inside the tunnel"%axle)
	if "--render-marks" in OS.get_cmdline_user_args() and strongest>0.7:
		await rendered_mark(left)
		await physics_frame
	race._restart(1470)
	check(race.brakes.slip==Vector2.ZERO and race.car.brake_slip==Vector4.ZERO and race.brakes.line==Vector4.ZERO
		and paths.rubber_span.x>paths.rubber_span.y,"restarting clears both circuits, wheel slip and rubber marks")

func rendered_mark(mark: Vector3) -> void:
	var road = race.harbor_track
	var eye: Camera3D = race.camera
	var point: Vector3 = road.point(mark.z,mark.x)
	eye.global_position = point+Vector3.UP*1.85+Vector3.BACK*0.24
	eye.look_at(point,Vector3.FORWARD)
	eye.fov = 43.0
	eye.reset_physics_interpolation()
	race.menu.get_parent().hide()
	var span: Vector2 = road.weather.paths.rubber_span
	var samples := PackedFloat32Array()
	for enabled in [false,true]:
		road.pavement.set_shader_parameter("rubber_span",span if enabled else Vector2(1e8,-1e8))
		for hold in 3: await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		for position: Vector3 in [point,road.point(mark.z,mark.x+0.38)]:
			var pixel := Vector2i(eye.unproject_position(position))*picture.get_size()/Vector2i(root.get_visible_rect().size)
			var light := 0.0
			for dx in range(-2,3):
				for dy in range(-2,3): light += picture.get_pixelv(pixel+Vector2i(dx,dy)).get_luminance()
			samples.append(light/25.0)
	print("Rendered luminance [tyre, adjacent asphalt] without / with deposit ",samples)
	check(samples[0]>0.003 and samples[2]<samples[0]*0.89 and absf(samples[1]-samples[3])<0.02,
		"the renderer darkens the recorded contact while leaving adjacent pavement intact")

# Identical approach speed and steering for each pass. The brake pedal is
# keyed to metres so a slower car still turns at exactly the same location.
static func entry_input(mode: String, station: float) -> Vector2:
	var steer := -0.26*smoothstep(1694.0,1706.0,station)*(1.0-smoothstep(1722.0,1734.0,station))
	var pedal: float
	match mode:
		"early": pedal = 0.71*smoothstep(1642.0,1647.0,station)*(1.0-smoothstep(1672.0,1684.0,station))
		"late": pedal = 0.85*smoothstep(1686.0,1696.0,station)*(1.0-smoothstep(1722.0,1732.0,station))
		"trail": pedal = 0.71*smoothstep(1650.0,1657.0,station)*(1.0-smoothstep(1680.0,1722.0,station))
	return Vector2(pedal,steer)

func compare_entries() -> void:
	var lanes := {}
	for mode: String in ["early","late","trail"]:
		await enter(1640.0,45.0,2.7)
		var onset := -1
		var lock := -1
		var front_peak := Vector2.ZERO
		var split_marks := false
		for i in 235:
			var input := entry_input(mode,race.route_s)
			race._run_step(DT,0.0,input.x,input.y)
			var slip: Vector4 = race.brakes.wheel_slip
			front_peak = front_peak.max(Vector2(slip.x,slip.y))
			if onset<0 and race._pad_forces().x>0.065: onset=i
			if lock<0 and slip.x>=0.85: lock=i
			if not lanes.has(mode) and race.route_s>=1740.0: lanes[mode]=race.lateral
			if mode=="late" and slip.x>0.85 and slip.y<0.30:
				var station := floori(race.route_s+race.car.front_station-2.0)
				var tracks = race.harbor_track.weather.paths
				var column := posmod(station,tracks.METRES)
				var address: Color = tracks.stations.get_pixel(column,0)
				var marks: Color = tracks.stations.get_pixel(column,tracks.ROWS)
				split_marks = split_marks or (address.a==station and marks.b>marks.a+0.12
					and race.sound.longitudinal_shear.x>3.0*race.sound.longitudinal_shear.y)
		print(mode," wet left entry: front peak ",front_peak,"; motor/85% slip ticks ",onset,"/",lock,"; lane at 1740 m ",lanes[mode])
		check(race.hits==0,"the %s approach clears traffic and the rail"%mode)
		if mode=="late":
			check(onset>=0 and lock-onset>=9 and front_peak.x>0.97 and front_peak.y<0.38 and split_marks,
				"the front motor builds before inside lock, while outside steering, localised scrub and separate tyre marks survive")
		else:
			check(front_peak.x<0.15 and front_peak.y<0.15 and onset<0 and lock<0,
				"%s braking keeps both front tyres rolling without a false lock warning"%mode)
	check(lanes.late>maxf(lanes.trail,lanes.early)+0.65,"late braking opens the line relative to both rolling entries")

func rear_roll_up(speed: float, support: Vector4, drive: float, dt: float, water := Vector4.ZERO) -> Vector2:
	var brake := preload("res://service_brakes.gd").new()
	var track_width := Vector4(-0.74,0.74,-0.74,0.74)
	for tick in roundi(0.7/dt):
		brake.advance(dt,0.0,speed,Vector2.ZERO,9.3,0.8,support,track_width,0.72,true,1.0,water)
	check(brake.wheel_slip==Vector4(0,0,1,1) and brake.line==Vector4.ZERO and brake.pulse==0.0,
		"the mechanical cable locks only the rear wheels with the ABS valves idle")
	var recovered := Vector2(-1,-1)
	for tick in roundi(1.2/dt):
		brake.advance(dt,0.0,speed,Vector2.ZERO,9.3,0.8,support,track_width,0.72,true,0.0,water,drive)
		if brake.absorbed_drive>drive+0.00001: check(false,"drive torque cannot be spent twice while a wheel spins up")
		for i in 2:
			if recovered[i]<0.0 and brake.wheel_slip[2+i]<=0.10: recovered[i]=(tick+1)*dt
	return recovered

func check_rear_roll_up() -> void:
	var normal := Vector4.ONE*3100.0
	var slow := rear_roll_up(22.0,normal,0.0,DT)
	var quick := rear_roll_up(61.0,normal,0.0,DT)
	var split := rear_roll_up(39.0,normal,0.0,DT,Vector4(0,0,1600,0))
	var driven := rear_roll_up(39.0,normal,2.4,DT,Vector4(0,0,1600,0))
	var fine := rear_roll_up(39.0,normal,0.0,0.5*DT,Vector4(0,0,1600,0))
	check(quick.x>1.8*slow.x and slow.x>0.0 and is_equal_approx(quick.x,quick.y),
		"more road speed takes longer to recover rolling speed with the same rear inertia")
	check(split.x>1.45*split.y and driven.x<split.x and driven.y<split.y and driven.y>0.0,
		"the water-supported rear catches later, and available drive spins up both hubs")
	check((fine-split).abs().length()<=1.5*DT,"rear grip recovery timing survives a change of physics step")

func _test() -> void:
	check_rear_roll_up()
	race = load("res://game.tscn").instantiate()
	var path := "user://brake-entry-%d.save"%OS.get_process_id()
	race.profiles.path = path
	race.profiles.legacy_path = path+".old"
	root.add_child(race)
	race.set_physics_process(false)
	race._start_harbor(false)
	await compare_entries()
	await light_braking()
	var locked := await turn(false)
	var released := await turn(true)
	var wheels := locked.rolling_at_max_brake
	check(maxf(wheels.x,maxf(wheels.y,wheels.z))<0.08 and wheels.w>0.55 and locked.scrub>0.75 and locked.events==0,
		"the held Z pedal locks both fronts and the inside rear while the loaded outside rear still rolls")
	check(released.lane<locked.lane-0.45 and released.wheel_ratio.y>0.6,
		"easing pressure restores wheel rotation and tightens the line")
	var wet := await stopping_distance(0.90)
	var dry := await stopping_distance(0.12)
	await rubber_history()
	await rubber_history(true)
	race._back_to_garage()
	race.buttons[2].pressed.emit()
	race._start_harbor(false)
	var controlled := await turn(false)
	check(controlled.events>=2 and controlled.peak.x<0.4 and controlled.peak.y<0.4 and controlled.wheel_ratio.x>0.65
		and controlled.wheel_ratio.y>0.65 and controlled.lane<locked.lane-1.0,
		"the R32 cycles its valves, keeps both axles rolling and responds to steering at full pedal")
	var abs_stop := await stopping_distance(0.90)
	race.car.spec.antilock = false
	var passive_stop := await stopping_distance(0.90)
	print("120–0 km/h, Z dry %.2f m, Z wet %.2f m, R32 wet %.2f m (same R32 without valve control %.2f m)" % [dry,wet,abs_stop,passive_stop])
	check(wet>dry*1.15 and abs_stop<passive_stop-2.0,"the same wet R32 stops sooner with valve control and the Z needs more road on water")
	race.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
