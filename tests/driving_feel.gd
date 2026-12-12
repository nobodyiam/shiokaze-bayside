extends SceneTree
## Real controller events go straight to the shared offline / LAN solver.
## A pace note can suggest a brake point, but only the driver acts on it.
const DT := 1.0/60
const Guide = preload("res://corner_guide.gd")
var game
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		push_error(message)
		failed = true

func input_turn(value: float, stick: bool) -> void:
	if stick:
		var axis := InputEventJoypadMotion.new()
		axis.axis = JOY_AXIS_LEFT_X
		axis.axis_value = value
		Input.parse_input_event(axis)
	else:
		for key in [KEY_A,KEY_D]:
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = value<0 if key==KEY_A else value>0
			Input.parse_input_event(event)
	Input.flush_buffered_events()

func place(s: float, v: float, x: float) -> void:
	game._restart(s)
	game.lateral = x
	game.speed_value = v
	game.transmission.reset(v,game.car.spec.top)
	game._place(0.0)

func check_controls() -> void:
	for stick in [false,true]:
		for side in [-1.0,1.0]:
			place(1740.0 if side<0 else 2075.0,46.0,-side*2.4)
			input_turn(side,stick)
			for tick in 36: game._physics_process(DT)
			check(game.steer_echo*side>0.97 and game.brake_pressure==0.0 and game.hits==0,
				"keys and stick retain full lock on a loaded bend")
			input_turn(0.0,stick)
	place(80.0,60.0,0.0)
	input_turn(1.0,false)
	for tick in 24:
		game._physics_process(DT)
		if tick==5: check(game.steer_echo<0.19,"a short high-speed tap stays small")
	check(game.steer_echo>0.90,"a held key reaches useful lock in 400 ms")
	input_turn(-1.0,false)
	for tick in 9: game._physics_process(DT)
	check(game.steer_echo<0.0,"reversing a held key unloads the old direction promptly")
	input_turn(0.0,false)

func check_guide() -> void:
	var guide = game.corner_guide
	place(1400.0,75.0,0.0)
	game.track.weather.wetness = 0.85
	game.track.weather.local_film = 0.0
	game._update_hud()
	var wet: int = guide.target_kmh
	check(guide.visible and guide.direction<0 and guide.distance_m==280 and wet in range(130,156),
		"the dry tunnel previews the wet left beyond it with a speed and turn-in distance")
	game.route_s = 1450.0
	game._update_hud()
	check(guide.cue==Guide.Cue.BRAKE,"at 270 km/h braking is called before the old 175 m lift point")
	game.speed_value = 61.0
	game.route_s = 1530.0
	game.brakes.decel = 9.0
	game.brake_pressure = 1.0
	game._update_hud()
	check(guide.cue==Guide.Cue.BRAKE,"the braking cue remains steady while speed drops")
	game.speed_value = wet/3.6+4.0
	game.route_s = 1615.0
	game._update_hud()
	check(guide.cue==Guide.Cue.RELEASE,"the driver sees when to start releasing the brakes")
	game.brakes.decel = 0.0
	game.brake_pressure = 0.0
	game.speed_value = wet/3.6
	game.route_s = 1681.0
	game._update_hud()
	check(guide.cue==Guide.Cue.ON_PACE and guide.distance_m==0,"reaching the suggested speed clears the brake call")
	game.track.weather.wetness = 0.0
	game._update_hud()
	check(guide.target_kmh>wet,"a dry apex carries a higher recommendation")
	game.route_s = 1950.0
	game._update_hud()
	check(guide.direction>0 and guide.distance_m==30,"the second half of the S changes the arrow to the right")
	game._restart(game.START)
	check(not guide.visible,"restarting removes the previous corner note")

func follow_cues(brake: bool) -> void:
	place(1250.0,75.0,3.55)
	var guide = game.corner_guide
	var cue := -1
	var previous := -1
	var delay := 0
	var calls := 0
	var entry := 0.0
	var rail_hit := false
	for tick in 850:
		var next: int = guide.cue if guide.visible else -1
		if previous!=next:
			if next==Guide.Cue.BRAKE: calls+=1
			previous = next
			delay = 19 # just over 0.3 s to react
		if delay<=0: cue = next
		delay -= 1
		var gas := float(cue<1 and game.route_s<game.track.tunnel_end)
		var pedal := float(brake and cue==Guide.Cue.BRAKE)
		var steer := -1.0 if game.route_s>1710 and game.lateral>2.65 and game.lateral_v>-0.9 else 0.0
		game._run_step(DT,gas,pedal,steer,0.0,0.0,true)
		if entry==0.0 and game.route_s>=game.track.tunnel_end: entry=game.speed_value*3.6
		rail_hit = rail_hit or game.rail.entered
		if game.route_s>=1816: break
	print("270 km/h run, brake=",brake," portal km/h=",entry," rail=",rail_hit," calls=",calls)
	if brake:
		check(calls==1 and not rail_hit and game.hits==0 and entry>120 and entry<170 and game.route_s>=1816,
			"a single prompted brake application clears the first left through traffic")
	else:
		check(entry>230 and rail_hit,"steering alone cannot rescue a full-speed approach on lift")

func hold_throttle() -> void:
	place(1250.0,75.0,3.55)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event.duplicate())
	Input.flush_buffered_events()
	var prompt := false
	var max_pedal := 0.0
	var min_throttle := 1.0
	for tick in 460:
		game._physics_process(DT)
		if game.corner_guide.visible and game.corner_guide.cue==Guide.Cue.BRAKE: prompt = true
		max_pedal = maxf(max_pedal,game.brake_pressure)
		min_throttle = minf(min_throttle,game.throttle)
		if game.route_s>=game.track.tunnel_end: break
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	print("Held W at the portal, km/h ",game.speed_value*3.6," brake ",max_pedal," throttle ",min_throttle)
	check(prompt and game.route_s>=game.track.tunnel_end and game.speed_value*3.6>265.0 and game.hits==0,
		"a brake suggestion alone cannot slow the car before the wet left")
	check(max_pedal==0.0 and min_throttle>0.94 and game.steer_echo==0.0,
		"holding W does not apply the service brakes, lift the throttle or steer")

func check_speed() -> void:
	place(900.0,32.0,0.0)
	game._update_camera(DT,true)
	var slow: Vector3 = game.car.to_local(game.camera.position)
	var narrow: float = game.camera.fov
	game.speed_value = 75.0
	game._place(0.0)
	game._update_camera(DT,true)
	var fast: Vector3 = game.car.to_local(game.camera.position)
	check(fast.y<slow.y-0.15 and fast.z<slow.z and game.camera.fov>narrow+12.0,
		"the high-speed chase view moves lower and closer as the view opens")
	game._pass_by(0,2.1,75,0.9,2.0)
	game._pass_by(0,-6,25,0.9,2.0)
	check(game.sound.passing_air==Vector2.ZERO,"pacing a car and a distant pass both stay quiet")
	game._pass_by(0,-2.1,27,0.9,2.0)
	var rush: Vector2 = game.sound.passing_air
	check(rush.x>0.85 and rush.y==0.0,"a fast pass on the left excites the left window")
	var mix := preload("res://engine_mix.gd").new()
	mix.prepare()
	mix.on = true
	mix.passing_air = rush
	mix.render(0.10,2205)
	check(mix.window_gain.x>1.0 and mix.window_gain.y==0.0 and mix.buffet_gain.x>0.30,
		"the sheltered side remains quiet in the stereo mixer")
	mix.clear_road_audio()
	check(mix.passing_air==Vector2.ZERO and mix.window_gain==Vector2.ZERO,"audio reset clears the pass")

func check_ghost() -> void:
	var replay = game.replay
	var lap: float = game.track.length
	var trace := PackedVector3Array([Vector3(0,20,0),Vector3(5,220,0),Vector3(7,220,0),
		Vector3(9,300,0),Vector3(160,lap+20,0),Vector3(164,lap+220,0)])
	game.ghost_owner = game.profiles.driver
	var owner_name: String = game.profiles.driver_name(game.ghost_owner)
	replay.start(0,20.0,{"trace":trace},owner_name)
	check(is_equal_approx(replay._time_at(220),5.0) and is_equal_approx(replay._time_at(260),8.0)
		and is_equal_approx(replay._time_at(lap+120),162.0) and is_equal_approx(replay._time_at(120),2.5),
		"split times interpolate by distance, including stops, laps and a correction backwards")
	game.sector_clock = 10.0
	for t in [4.5,5.75]:
		game.elapsed = game.sector_clock+t
		replay.tick(t,220.0,0.0,game.track,DT,false)
		game._update_hud()
		var line := tr("Ahead of %s’s ghost by %.2f s") if t<5.0 else tr("Behind %s’s ghost by %.2f s")
		check(game.race_info.visible and game.race_info.text==line % [owner_name,absf(t-5.0)],
			"the live split switches from ahead to behind while stopped at the same station")

func _test() -> void:
	game = preload("res://game.tscn").instantiate()
	var path := "user://road-feel-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	check(not game.profiles.current().has("steering_assist"),"new profiles use the driver's input directly")
	game.profiles.current().steering_assist = true
	game.profiles.current().port_weather = 1
	game.profiles.save()
	game.profiles.read_save()
	check(not game.profiles.current().has("steering_assist") and game.profiles.current().port_weather==1,
		"a legacy setting cannot bring back automatic braking or discard the driver's setup")
	game.profiles.current().port_weather = 0
	game._start_harbor(false)
	check_controls()
	check_guide()
	follow_cues(true)
	follow_cues(false)
	hold_throttle()
	check_speed()
	check_ghost()
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))
