extends SceneTree
## Drive through the real keyboard and trigger bindings, including at the seam.
const DT := 1.0/60
const Driver = preload("res://lan_driver.gd")
var g
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failed = true
		push_error(label)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func trigger(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func drive(ticks: int) -> void:
	for i in ticks: g._physics_process(DT)

func park(s: float, x := 0.0) -> void:
	g._restart(s)
	g.lateral = x
	g.speed_value = 0.0
	g.transmission.reset(0.0,g.car.spec.top)
	g._place(0.0)
	g._update_camera(DT,true)

func u_turn() -> void:
	key(KEY_U,true)
	key(KEY_U,false)
	drive(1)

func check_reverse() -> void:
	u_turn()
	check(not g.turning,"a U-turn at cruising speed is declined")
	key(KEY_S,true)
	var stopping := 0
	while g.speed_value>0.01 and stopping<360:
		drive(1)
		stopping+=1
	var rest: float = g.route_s
	drive(12)
	check(is_equal_approx(g.route_s,rest) and g.transmission.gear==1,"braking reaches a stable stop before R engages")
	key(KEY_S,false)
	drive(1)
	key(KEY_S,true)
	drive(13)
	check(not g.transmission.backing,"letting go cancels a partial hold")
	drive(100)
	check(g.transmission.gear==-1 and g.route_s<rest-4 and g.car.roll_step.x>0.0 and g.throttle>0.0,"continued brake reverses the wheels, road travel and gearbox")
	check(g.rear_camera and g.camera.basis.z.dot(g.car.basis.z)<-0.8 and g.meta.text.begins_with("R"),"R looks behind and shows the selected gear")
	check(g.car.filament<0.01 and not g.timing_sector and g.ghost_owner<0,"reverse drive releases the stop lamps and cancels the solo split")
	drive(200)
	check(g.speed_value>10.0 and g.speed_value<=12.51 and g.car.velocity.dot(g.car.basis.z)>10.0,"reverse tops out at 45 km/h")
	key(KEY_D,true)
	drive(36)
	key(KEY_D,false)
	check(g.lateral>0.35 and g.heading_offset<0 and g.car.rack_angle<0,"steering right backs the tail right and swings the nose left")
	key(KEY_S,false)
	key(KEY_W,true)
	drive(12)
	check(g.transmission.backing and g.brakes.decel>1.0 and g.car.filament>0.5,"the accelerator first brakes a rolling reverse")
	drive(158)
	check(not g.rear_camera and g.transmission.gear>0 and g.road_motion.y>0.0,"continued accelerator resumes forward travel")
	key(KEY_W,false)
	park(95)
	key(KEY_SHIFT,true)
	key(KEY_DOWN,true)
	drive(50)
	check(not g.transmission.backing and g.speed_value==0.0,"the handbrake holds a stopped car")
	key(KEY_SHIFT,false)
	drive(45)
	check(g.transmission.backing,"the down arrow can select R")
	key(KEY_DOWN,false)
	g._restart(g.START)
	check(not g.transmission.backing and g.facing>0 and not g.rear_camera,"restart clears reverse and its camera")

func check_wrap() -> void:
	park(g.START)
	g._cycle_camera()
	g._cycle_camera()
	trigger(JOY_AXIS_TRIGGER_LEFT,1.0)
	var jump := 0.0
	for tick in 284:
		var old: Vector3 = g.car.position
		drive(1)
		jump = maxf(jump,g.car.position.distance_to(old))
	check(g.rear_camera and not g.cockpit and g.transmission.backing,"LT selects the rear view even from the cockpit")
	check(g.race_station<0 and g.route_s>g.track.length-60 and g.free_lap==1 and jump<0.25,"backing across zero reaches the previous span without a jump or lap")
	check(not g.timing_sector and g.profiles.current().records.is_empty(),"crossing a seam backwards cannot bank a sector")
	trigger(JOY_AXIS_TRIGGER_LEFT,0)
	trigger(JOY_AXIS_TRIGGER_RIGHT,1)
	drive(380)
	check(g.cockpit and not g.rear_camera and g.route_s>g.START and g.circuit_base==0,"RT restores the original camera and crosses back")
	check(g.free_lap==1 and g.timing_sector and g.free_distance>80.0,"recrossing starts a fresh split without adding a lap")
	trigger(JOY_AXIS_TRIGGER_RIGHT,0)
	g._cycle_camera()

func check_history() -> void:
	var wet := preload("res://wet_tracks.gd").new()
	wet.clear()
	for i in 5:
		wet.record(2,2,Vector3(0.74,-0.74,2.2-i),0.02*i)
	check(wet.swept_fraction(0.74,-0.3,0.11,0.1,0.8)>0.95,"wet tracks continue backwards across the seam")
	var trace := PackedVector3Array([Vector3(0,20,0),Vector3(5,120,0),Vector3(8,80,0),Vector3(12,160,0)])
	g.replay.start(0,20.0,{"trace":trace},"Guest")
	check(is_equal_approx(g.replay._time_at(140),11.0) and is_equal_approx(g.replay._time_at(100),4.0),
		"a ghost that backed up measures its first arrival in either query order")
	g.replay.hide()

func check_return() -> void:
	park(120.0)
	u_turn()
	check(g.turning,"a low-speed U-turn begins")
	drive(48)
	check(absf(g.car.basis.z.dot(g.track.road_basis(g.route_s).z))<0.1 and absf(g.lateral)>1.0,"the shell follows a half circle across the road")
	drive(55)
	check(not g.turning and g.facing<0 and absf(g.lateral-3.85)<0.12 and g.hits==0,"a U-turn exits facing the other way without touching a rail")
	key(KEY_W,true)
	drive(230)
	check(g.route_s<100 and g.speed_value>12.5 and g.transmission.gear>0 and not g.rear_camera,"forward gears can drive back down the course")
	check(g.camera.basis.z.dot(g.car.basis.z)>0.7 and cos(g.map.travel_angle)<-0.9,"return camera and map follow the return direction")
	var lane: float = g.lateral
	key(KEY_D,true)
	drive(40)
	key(KEY_D,false)
	key(KEY_W,false)
	check(g.lateral<lane-0.4,"right input remains driver-right after the U-turn")
	g.route_s = 2110.0
	g.speed_value = 55.0
	g._update_hud()
	check(g.corner_guide.visible and g.corner_guide.direction>0 and g.corner_guide.bend_start==1952,"return pace notes use the other entry and mirror the arrow")
	park(100.0,-3.6)
	g.facing = -1
	u_turn()
	drive(108)
	check(g.facing>0 and g.lateral>3.5 and g.hits==0,"a second U-turn restores the outbound road frame")
	park(168.0)
	u_turn()
	check(not g.turning,"a nearby van blocks the turning arc")

func check_traffic() -> void:
	park(192.0)
	key(KEY_S,true)
	drive(145)
	key(KEY_S,false)
	check(g.hits>0 and g.passed==0 and g.near==0 and g.route_s>g.traffic.active[0].s,"a reversing bumper meets traffic without passing through or scoring")

func check_lan() -> void:
	park(60.0)
	var a := Driver.new()
	var b := Driver.new()
	g.add_child(a)
	g.add_child(b)
	for actor: Driver in [a,b]: actor.configure(g.track,g.car,false,60,0)
	for i in 12: a.step(DT,Vector4(0,1,0,0),true,g.traffic,true)
	b.restore(a.pack_state())
	for i in 50:
		a.step(DT,Vector4(0,1,0,0),true,g.traffic,true)
		b.step(DT,Vector4(0,1,0,0),true,g.traffic,false)
	check(a.transmission.backing and b.transmission.backing and absf(a.race_station-b.race_station)<0.01 and a.road_pose()[2]<0,"LAN prediction restores the hold timer and remote signed speed")
	for i in 120: a.step(DT,Vector4(0,0.3,0,0),false,g.traffic,true,Driver.STOP)
	check(a.speed_value<0.01,"a room-menu brake cannot drive the car backwards")
	a.receive(1,PackedVector4Array([Vector4.ZERO]),Driver.TURN<<8)
	a.consume()
	a.step(DT,a.last_input,a.digital,g.traffic,true,a.command)
	b.restore(a.pack_state())
	for i in 110: b.step(DT,Vector4.ZERO,false,g.traffic,false)
	check(b.facing<0 and not b.turning,"a network U-turn survives prediction correction")
	a.free()
	b.free()

func check_race() -> void:
	g._back_to_garage()
	g._start_harbor(true)
	key(KEY_S,true)
	drive(110)
	check(not g.transmission.backing,"staging does not arm reverse")
	g.starting_lights.advance(g.StartingLights.SECONDS)
	drive(190)
	key(KEY_S,false)
	check(g.race_station<0 and g.transmission.backing and not g.finished,"a race can back across zero without finishing")
	u_turn()
	check(not g.turning,"U-turn shortcuts stay out of races")

func _test() -> void:
	g = preload("res://game.tscn").instantiate()
	var path := "user://reverse-%d.save"%OS.get_process_id()
	g.profiles.path = path
	g.profiles.legacy_path = path+".old"
	g.display_settings_path = path+".cfg"
	root.add_child(g)
	g.set_physics_process(false)
	g._start_harbor(false)
	check_reverse()
	check_wrap()
	check_history()
	check_return()
	check_traffic()
	check_lan()
	check_race()
	g.free()
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	quit(int(failed))
