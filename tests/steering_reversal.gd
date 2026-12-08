extends SceneTree
## The actual front axle unloads through centre as the handwheel reverses.
## Run from the playable free drive in both directions on the bridge approach.
const DT := 1.0/60
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game = preload("res://game.tscn").instantiate()
	var path := "user://turn-in-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game._start_harbor(false)
	for slot in game.Car.GARAGE.size():
		if slot!=0:
			game._back_to_garage()
			game.buttons[slot].pressed.emit()
			game._start_harbor(false)
		for direction: float in [-1,1]:
			_pass(game,direction)
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)

func _pass(game, direction: float) -> void:
	game._restart(64.0)
	game.speed_value = 54.0
	game.lateral = -direction*1.8
	game.transmission.reset(54.0,game.car.spec.top)
	game._place(0.0)
	var front_lead := 0.0
	var reverse_front := -1
	var reverse_rear := -1
	var reversed_at := INF
	var peak_rate := 0.0
	var previous := 0.0
	for tick in 84:
		var steer := 0.0
		if tick>=20: steer = (0.90 if tick<48 else -0.75)*direction
		game._run_step(DT,0.0,0.0,steer)
		var axle: Vector2 = game.axle_slip.side_force*direction
		var share: float = game.car.spec.balance.y
		var wheel: float = -rad_to_deg(game.car.rack_angle*game.car.STEERING_RATIO)*direction
		peak_rate = maxf(peak_rate,absf(wheel-previous)/DT)
		previous = wheel
		if tick>=20 and tick<24:
			front_lead = maxf(front_lead,axle.x/share-axle.y/(1.0-share))
		if tick>=48 and axle.x < -0.8 and reverse_front<0:
			reverse_front = tick
			reversed_at = wheel
		if tick>=48 and axle.y < -0.8 and reverse_rear<0:
			reverse_rear = tick
	var ok: bool = front_lead>0.8 and reverse_front>=50 and reverse_rear>reverse_front and reversed_at<22.0 and peak_rate<821.0 and game.hits==0
	print("TURN ",game.car.spec.name," ",direction," lead m/s² ",front_lead," front/rear ticks ",reverse_front,"/",reverse_rear," wheel deg ",reversed_at," peak deg/s ",peak_rate)
	if not ok:
		failed = true
		push_error("A rolling axle reversed out of sequence or before the rack could unwind.")
