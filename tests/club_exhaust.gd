extends SceneTree
## Verify combustion order, throttle transitions and the trackside source at the normal race entry.
const Bank = preload("res://exhaust_recordings.gd")
const Gearbox = preload("res://drivetrain.gd")
const DT := 1.0/60
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		failed = true
		push_error(detail)

func order_amplitude(pcm: PackedFloat32Array, order: int) -> float:
	var phasor := Vector2.ZERO
	# All 40 crank cycles are present at 4200 rpm at the reference rate.
	var step := TAU*order/630.0
	for i in pcm.size()-1:
		phasor += Vector2.from_angle(step*i)*pcm[i]
	return 2.0*phasor.length()/(pcm.size()-1)

func check_banks(voice: int, cylinders: int) -> void:
	var bank := Bank.new(voice)
	var frames := 40*630
	check(bank.pull.size()==frames+1 and bank.runout.size()==frames+1 and bank.overrun.size()==frames+1,"three aligned PCM banks for voice %d"%voice)
	var loss := 0.0
	var cross := 0.0
	for i in 4096:
		var high := bank.sample(Bank.REFERENCE_HZ[voice],1.0)
		bank.phase = i
		var closed := bank.sample(Bank.REFERENCE_HZ[voice],0.0,1.0)
		loss += pow(high-closed,2.0)
		cross += absf(high-bank.runout[i+1])+absf(closed-bank.overrun[i+1])
	check(cross<0.0001 and sqrt(loss/4096.0)>0.06,"opening and lifting select distinct recorded pressure waves at the same crank angle")
	for pcm: PackedFloat32Array in [bank.pull,bank.runout,bank.overrun]:
		var expected := order_amplitude(pcm,cylinders)
		var other := order_amplitude(pcm,4 if cylinders==6 else 6)
		check(expected>0.08 and expected>other*1.6,"the %d-cylinder firing line dominates the alternative layout"%cylinders)
		var body := 0.0
		for i in frames:
			var blend := 0.5*(pcm[i]+bank.pull[i])
			body += blend*blend
		check(sqrt(body/frames)>0.11,"the exhaust body remains audible at half blend")

func _test() -> void:
	var game = load("res://game.tscn").instantiate()
	var path := "user://club-voice-test-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".none"
	root.add_child(game)
	game.set_physics_process(false)
	for slot in [3,4]:
		game.buttons[slot].pressed.emit()
		var other_slot: int = 7-slot
		game.harbor_button.pressed.emit()
		var rival = game.rivals.filter(func(other): return other.car_index==other_slot).front()
		check(game.sound.voice==slot and rival.spec.voice==other_slot,"player and rival select the actual club engine from the garage")
		check_banks(slot,6 if slot==3 else 4)
		var sync := rival.exhaust.stream as AudioStreamSynchronized
		check(sync!=null and sync.stream_count==3 and sync.get_sync_stream(1)==Bank.UPPER[other_slot],"the moving competitor carries this engine's synchronized recordings")
		if sync:
			game._restart(1640.0)
			rival.blend_exhaust(Vector2(0.8,0.65))
			var snapshot = game.corner_film._snapshot(game,false,false)
			rival.blend_exhaust(Vector2.ZERO)
			game.corner_film._apply(game,snapshot,0.0,false)
			check(is_equal_approx(db_to_linear(sync.get_sync_stream_volume(2)),0.65) and is_equal_approx(db_to_linear(sync.get_sync_stream_volume(1)),0.28),"the roadside replay restores both the load and rpm blend")
		game._back_to_garage()
	var box := Gearbox.new()
	box.reset(0,100)
	for tick in 60:
		box.torque(DT,0.0,100.0,0.8)
	var launch := box.rpm
	for tick in 90:
		box.torque(DT,0.0,100.0)
	check(launch>0.17 and box.rpm<0.0001,"the clutch permits a launch blip and a stationary car returns to idle")
	# Hold road speed at the first shift point to isolate clutch transfer.
	box.reset(17.9,100.0)
	var reconnect := PackedFloat32Array()
	var kick := 0.0
	for tick in 9:
		reconnect.append(box.torque(DT,18.1,100.0,0.8))
		kick = maxf(kick,box.takeup)
	check(box.gear==2 and reconnect[2]<0.01 and reconnect[4]>reconnect[3] and reconnect[5]>reconnect[4] and reconnect[6]>reconnect[5] and reconnect[7]>reconnect[6] and absf(reconnect[8]-reconnect[7])<0.03,
		"the upshift unloads the driven axle and returns torque progressively before full engagement")
	check(kick>0.7 and box.takeup==0.0 and box.coupling==1.0,"the loaded clutch produces a brief seat cue that ends at engagement")
	box.reset(17.9,100.0)
	for tick in 10:
		box.torque(DT,18.1,100.0,0.0)
		check(box.takeup==0.0,"coasting through a ratio change adds no seat vibration")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
