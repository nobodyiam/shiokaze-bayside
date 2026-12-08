extends SceneTree
## Drive the first left with identical pedals, steering, and initial speed.
const DT := 1.0/60.0
var race
var failed := false

class Exit:
	var angle := 0.0
	var caught := 0.0
	var spin := Vector2.ZERO
	var tyre_speed := Vector2.ZERO
	var front_overspeed := 0.0
	var pad := Vector2.ZERO
	var rpm_rise := 0.0

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func drive(film: float, light_pedal := false, counter := true) -> Exit:
	race._restart(1704.0)
	race.speed_value = 25.0
	race.lateral = 3.65
	race.transmission.reset(25.0,race.car.spec.top)
	race._place(0.0)
	var result := Exit.new()
	for i in 115:
		var steer := -0.76 if i<49 else (0.64 if counter and i<77 else 0.0)
		var gas := 0.10 if i<9 else (0.99 if i<64 else 0.30)
		race.harbor_track.weather.local_film = film
		race._run_step(DT,0.22 if light_pedal else gas,0.0,steer)
		if i<49:
			result.spin = result.spin.max(race.axle_slip.wheelspin)
			var step: Vector4 = race.car.roll_step
			var overspeed := (absf(step.x+step.y)-absf(step.z+step.w))*float(race.car.spec.radius)/(2.0*DT)
			result.front_overspeed = maxf(result.front_overspeed,overspeed)
			result.pad = result.pad.max(race._pad_forces())
			var box = race.transmission
			var road_rpm: float = race.speed_value/(race.car.spec.top*box.REDLINES[box.gear-1])
			if box.shift_left==0.0:
				result.rpm_rise = maxf(result.rpm_rise,race.sound.rpm-road_rpm)
		if i==48:
			result.angle = rad_to_deg(race.axle_slip.angle)
			var roll: Vector4 = race.car.roll_step
			result.tyre_speed = Vector2(absf(roll.x+roll.y),absf(roll.z+roll.w))*race.car.spec.radius/(2.0*DT)
		if i==74:
			result.caught = rad_to_deg(race.axle_slip.angle)
	check(race.hits==0 and race.axle_slip.rear_lock==0.0,"the power exit clears traffic and barriers with the handbrake released")
	return result

func _test() -> void:
	race = load("res://game.tscn").instantiate()
	var path := "user://power-exit-%d.save"%OS.get_process_id()
	race.profiles.path = path
	race.profiles.legacy_path = path+".old"
	root.add_child(race)
	race.set_physics_process(false)
	race._start_harbor(false)
	var wet := drive(0.84)
	var light := drive(0.84,true)
	var dry := drive(0.12)
	var neutral := drive(0.84,false,false)
	check(wet.angle < -7.0 and absf(light.angle)<2.0 and absf(dry.angle)<absf(wet.angle),
		"the Z steps out progressively with exit throttle and surface water")
	check(absf(wet.caught)<3.0 and absf(neutral.caught)>absf(wet.caught)+3.0,
		"lifting and steering into the slide catches the rear before a neutral wheel")
	check(wet.spin.x==0.0 and wet.spin.y>5.0 and wet.tyre_speed.y>wet.tyre_speed.x+4.0
		and wet.rpm_rise>0.14 and light.rpm_rise<0.05,"rear wheel motion and engine pitch follow the slipping rear axle")
	check(wet.pad.y>0.30 and light.pad.y<wet.pad.y*0.5,"the seat motor follows rear breakaway and fades with a lighter exit pedal")
	race._restart(60.0)
	check(race.car.wheelspin==Vector2.ZERO and race.axle_slip.wheelspin==Vector2.ZERO,"restarting removes tyre slip from the body and gearbox")
	var straight_scrub := 0.0
	for tick in 60:
		race._run_step(DT,1.0,0.0,0.0)
		straight_scrub = maxf(straight_scrub,race.sound.scrub)
	check(straight_scrub<0.02,"a straight full-throttle pull keeps tyre scrub silent")
	race._back_to_garage()
	race.buttons[4].pressed.emit()
	race._start_harbor(false)
	var front := drive(0.84)
	check(front.angle>1.0 and front.spin.x>4.0 and front.spin.y==0.0
		and front.front_overspeed>3.0 and front.tyre_speed.x>front.tyre_speed.y and front.rpm_rise>0.1,
		"the front-drive hatch spins its front wheels and pushes wide on the same input")
	check(front.pad.x>0.25 and front.pad.y<front.pad.x*0.5,"front-drive power understeer comes through the fast motor")
	race._back_to_garage()
	race.buttons[2].pressed.emit()
	race._start_harbor(false)
	var all := drive(0.84)
	check(all.spin.x>2.0 and all.spin.y>2.0 and absf(all.angle)<absf(wet.angle)*0.55,
		"the R32 drives both axles and holds a smaller exit angle")
	race.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
