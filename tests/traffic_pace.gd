extends SceneTree
## Drive the ordinary port fleet through a bend and a queue on the lap seam.
const DT := 1.0/60
var game
var failed := false

func _initialize() -> void: call_deferred("_test")
func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		push_error(message)
		failed = true

func _test() -> void:
	game = preload("res://game.tscn").instantiate()
	var path := "user://port-traffic-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	await game._start_harbor(false)
	var dry := _east_bend(0.0)
	var wet := _east_bend(0.90)
	check(wet<dry-1.6,"the same scheduled van carries less speed round a wet breakwater")
	_queue(true)
	_queue(false)
	_stop_behind_player()
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))

func _east_bend(water: float) -> float:
	var fleet=game.traffic
	game._restart(4058.0)
	game.track.weather.wetness=water
	var van:Dictionary=fleet.active[8]
	var onset := INF
	var minimum:float = van.speed
	var recovered := 0.0
	var lift := INF
	var max_roll := 0.0
	var pitch := 0.0
	var least_accel := 0.0
	for tick in 2200:
		var before:float = van.speed
		fleet.tick(DT,van.s)
		if van.braking>0.42: onset = minf(onset,van.s)
		if onset<INF and van.braking<0.05: lift = minf(lift,van.s)
		minimum = minf(minimum,van.speed)
		if van.s>4650 and van.s<4880: recovered = maxf(recovered,van.speed)
		least_accel = minf(least_accel,(van.speed-before)/DT)
		pitch = minf(pitch,van.tilt.x)
		max_roll = maxf(max_roll,van.tilt.y)
		if van.s>5010: break
	print("East van, film ",water," lamp on/off m ",onset," ",lift," minimum m/s ",minimum," exit ",recovered," crest ",van.speed,
			" pitch / roll degrees ",rad_to_deg(pitch)," ",rad_to_deg(max_roll)," strongest decel ",least_accel)
	check(onset>4150 and onset<4424 and minimum<van.cruise-0.5,"the van signals its own deceleration before reaching the constant-radius turn")
	check(lift>onset+10 and lift<4850 and recovered>van.cruise-0.2,"the driver releases the brake in the bend and recovers cruising speed on exit")
	check(van.speed<recovered-1.0,"the driver slows again before the reverse bend at the crest")
	check(pitch< -0.003 and max_roll>0.012 and least_accel> -3.8,"the body dives under service braking and rolls outwards while speed changes continuously")
	return minimum

func _queue(player_leads: bool) -> void:
	game._restart(game.track.length-150.0)
	var fleet=game.traffic
	for i in fleet.active.size():
		fleet.active[i].s=2300.0+i*135
	var van:Dictionary=fleet.active[0]
	van.s=game.track.length-155.0
	van.speed=34.0
	van.cruise=34.0
	var lead:Dictionary=fleet.active[3] # same middle lane as slot zero
	if not player_leads:
		lead.s=18.0
		lead.speed=11.0
		lead.cruise=11.0
	var lead_s := 18.0
	var lead_speed := 11.0
	var closest := INF
	var biggest_brake := 0.0
	var advance := 0.0
	var first_brake := INF
	for tick in 900:
		var station:float = fposmod(van.s,game.track.length)
		var racer := Vector3(lead_s,van.x,lead_speed) if player_leads else Vector3.INF
		var before:float = van.speed
		fleet.tick(DT,station,racer)
		lead_s = fposmod(lead_s+lead_speed*DT,game.track.length) if player_leads else fposmod(lead.s,game.track.length)
		var gap:float = fposmod(lead_s-van.s,game.track.length)-van.l-(0.5*game.car.spec.size.z if player_leads else lead.l)
		closest = minf(closest,gap)
		if van.braking>0.18 and first_brake==INF: first_brake=gap
		biggest_brake = maxf(biggest_brake,(before-van.speed)/DT)
		advance += van.speed*DT
	print("Queue, player ",player_leads," first stop light at gap ",first_brake," closest ",closest," final m/s ",van.speed," peak decel ",biggest_brake)
	check(advance>155.0 and first_brake<150.0 and first_brake>55.0 and closest>12.0 and biggest_brake<=6.82,
			"the following van starts braking before the lap seam and closes the gap without a speed step")
	check(absf(van.speed-lead_speed)<1.5,"the van settles to its leader's pace across the start line")
	if player_leads:
		var speed:float=van.speed
		for i in 150:
			lead_s+=lead_speed*DT
			fleet.tick(DT,fposmod(van.s,game.track.length),Vector3(lead_s,game.track.LANE_WIDTH,lead_speed))
		check(van.speed>speed+2.0 and van.braking<0.01,"a player moving into the next lane frees the van to accelerate")

func _stop_behind_player() -> void:
	game._restart(22.0)
	var fleet=game.traffic
	var van:Dictionary=fleet.active[0]
	van.speed = 22.0
	var parked := Vector3(van.s+108.0,van.x,0)
	for tick in 1800: fleet.tick(DT,parked.x,parked)
	var gap:float = parked.x-van.s-van.l-0.5*game.car.spec.size.z
	check(van.speed<0.03 and gap>4.75 and gap<5.4 and van.braking>0.99,
			"the driver holds the service brake behind a stopped player without touching either bumper")
