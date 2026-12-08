extends SceneTree
## Brake on a lead car's wet tyre tracks with the same car, surface and entry.
const DT := 1.0/60.0
const WetTracks = preload("res://wet_tracks.gd")
var race
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failed = true
		push_error(label)

const ENTRY_SPEED := 120.0/3.6

func stop_behind_van(offset: float, movie: bool) -> Vector4:
	race._restart(151.0)
	race.lateral = offset
	race.speed_value = ENTRY_SPEED
	race.transmission.reset(ENTRY_SPEED,race.car.spec.top)
	race._place(0.0)
	race._update_camera(1.0,true)
	race.reset_physics_interpolation()
	race.harbor_track.weather.wetness = 0.90
	var lead: Dictionary = race.traffic.active[0]
	var mark := 0.0
	var result := Vector4.ZERO # entry speed, brake distance, overlap, lead
	for tick in 505:
		if movie: await physics_frame
		var pedal := 1.0 if tick>=128 else 0.0
		var gas := clampf(0.018+(ENTRY_SPEED-race.speed_value)*0.45,0.0,0.4) if tick<128 else 0.0
		if tick==20 and movie: print("START_FRAME ",Engine.get_process_frames())
		if tick==128:
			# Match entry speed after the two approaches have crossed different depths.
			race.speed_value = ENTRY_SPEED
			mark = race.route_s
			result.x = race.speed_value*3.6
			result.w = lead.s-mark
			if movie: print("BRAKE_FRAME ",Engine.get_process_frames())
		race._run_step(DT,gas,pedal,0.0)
		if tick>=128:
			var swept: Vector4 = race.harbor_track.weather.wheel_sweep
			result.z = maxf(result.z,(swept.x+swept.y)*0.5)
			if result.y==0.0 and race.speed_value<0.01:
				result.y = race.route_s-mark
				if movie: print("STOP_FRAME ",Engine.get_process_frames())
	check(race.speed_value<0.01 and race.hits==0,"the car stops clear of traffic and the barriers")
	print("BRAKING %.4f km/h, %.4f m, front overlap %.4f, lead %.2f m"%[result.x,result.y,result.z,result.w])
	return result

func cross_pool(lane: float) -> Vector4:
	race._restart(1664.0)
	race.speed_value = 44.0
	race.lateral = lane
	race.transmission.reset(44.0,race.car.spec.top)
	race.harbor_track.weather.wetness = 0.88
	race._place(0.0)
	var peak := Vector4.ZERO
	var cue := Vector2.ZERO
	var front_tick := -1
	var rear_tick := -1
	var peak_drag := 0.0
	var yaw_rate := 0.0
	for tick in 65:
		race._run_step(DT,0.0,0.0,0.0)
		# Measure the exit depression after both axles clear the upstream rut.
		if race.route_s<1685.0 or race.route_s>1702.0: continue
		peak_drag = maxf(peak_drag,race.axle_slip.water_drag.y)
		yaw_rate = maxf(yaw_rate,race.axle_slip.rate)
		var mm: Vector4 = race.harbor_track.weather.wheel_water_mm
		peak = peak.max(mm)
		cue = cue.max(race.sound.puddle_mm)
		if mm.y>0.5 and front_tick<0: front_tick = tick
		if mm.w>0.5 and rear_tick<0: rear_tick = tick
	if lane>0.0:
		print("EXIT POOL peak mm ",peak," | right-front deceleration %.3f m/s² | peak right yaw %.2f deg/s"%
			[peak_drag,rad_to_deg(yaw_rate)])
		check(peak_drag>0.30 and yaw_rate>deg_to_rad(0.35),"the unscripted right-hand pool pulls the freely coasting car to the right")
		check(peak.y>8.0 and peak.x<0.7 and cue.y>8.0 and cue.x<0.7,"the pool reaches the right-front arch and its audio on the same road contact")
		check(rear_tick>front_tick and peak.w<0.24*peak.y and peak.w>0.4,
			"the following rear tyre sheds the water remaining in the swept front track")
	check(race.hits==0,"the pool crossing clears the barriers and moving traffic")
	return peak

func brake_over_pool(speed: float, lane: float) -> Vector3:
	race._restart(1664.0)
	race.lateral = lane
	race.speed_value = speed
	race.transmission.reset(speed,race.car.spec.top)
	race._place(0.0)
	race.harbor_track.weather.wetness = 0.88
	var peak := Vector3.ZERO # water-supported fraction R front/rear, R front braking slip
	for tick in 155:
		var s: float = race.route_s
		var turn := smoothstep(1683,1690,s)*(1.0-smoothstep(1697,1706,s))
		var normal: Vector4 = race.car.suspension.normal_forces()
		race._run_step(DT,0.0,0.60*turn,-0.36*turn)
		if s>=1686.0 and s<1699.0:
			var carried: Vector4 = race.axle_slip.water_support/normal.max(Vector4.ONE)
			peak = peak.max(Vector3(carried.y,carried.w,race.brakes.wheel_slip.y))
		if s>=1715.0: break
	check(race.axle_slip.road_contact.x>0.98 and race.hits==0,"the front contact returns after clearing the exit pool")
	return peak

func water_impulse(side: float) -> Vector4:
	var axle := preload("res://axle_slip.gd").new()
	var widths := Vector4.ONE*0.095
	var arms := Vector4(-0.74,0.74,-0.73,0.73)
	var loads := Vector4.ONE*2700.0
	var result := Vector4.ZERO # speed loss, yaw at exit, rate and angle after recovery
	var mm := Vector4(10.0,10.0,1.3,1.3)
	if side<0.0: mm *= Vector4(1,0,1,0)
	if side>0.0: mm *= Vector4(0,1,0,1)
	var speed := 44.0
	for tick in 160:
		axle.displace_water(mm if tick<12 else Vector4.ZERO,widths,loads,1100.0,speed,arms,0.305)
		speed -= axle.water_drag.dot(Vector4.ONE)*DT
		axle.advance(DT,speed,0.0,0.0,0.0,0.0,9.3,2.38,Vector2(0.46,0.52),Vector2.ONE)
		if tick==11: result.y = axle.rate
	result.x = 44.0-speed
	result.z = axle.rate
	result.w = axle.angle
	return result

func _test() -> void:
	var left := water_impulse(-1.0)
	var right := water_impulse(1.0)
	var both := water_impulse(0.0)
	check(right.y>0.01 and is_equal_approx(left.y,-right.y) and is_equal_approx(left.x,right.x)
		and both.x>1.9*right.x and is_zero_approx(both.y),"mirroring a puddle reverses yaw while symmetric water only slows the car")
	check(absf(right.z)<0.001 and absf(right.w)<0.001,"the yaw transient settles after the tyres clear the water")
	var history := WetTracks.new()
	history.clear()
	for i in 4:
		history.record(4,5,Vector3(-0.74,0.74,100+i),0.02*i)
	var centre := history.swept_fraction(0.74,101.5,0.11,0.1,0.86)
	var edge := history.swept_fraction(0.86,101.5,0.11,0.1,0.86)
	check(centre>0.95 and edge>0.35 and edge<0.65,"crossing one edge gives partial tyre-width overlap")
	check(history.swept_fraction(0.74,613.5,0.11,0.1,0.86)==0.0 and
		history.swept_fraction(0.74,101.5,0.11,4.1,0.86)==0.0 and
		history.swept_fraction(0.74,101.5,0.11,0.0,0.86)==0.0,"wrapped, refilled and future tracks cannot affect grip")
	race = load("res://game.tscn").instantiate()
	var path := "user://wet-line-%d.save"%OS.get_process_id()
	race.profiles.path = path
	race.profiles.legacy_path = path+".old"
	root.add_child(race)
	race._start_harbor(false)
	race._cycle_camera()
	race._cycle_camera()
	race.set_physics_process(false)
	race.music_on = false
	race.music.stop()
	race.menu.get_parent().hide()
	if "--capture" in OS.get_cmdline_user_args():
		await stop_behind_van(0.58 if "--offset" in OS.get_cmdline_user_args() else 0.0,true)
		var skips: int = race.sound.playback.get_skips() if race.sound.playback!=null else 0
		check(skips==0,"full wet-line run has no audio underruns")
	else:
		var filled := cross_pool(2.18)
		var away := cross_pool(-1.5)
		check(maxf(away.x,away.y)<filled.y*0.42,"shifting the line misses the deep exit depression")
		var quick := brake_over_pool(44.0,2.18)
		var slow := brake_over_pool(27.0,2.18)
		var clear := brake_over_pool(44.0,-1.50)
		print("Right front/rear water support and right front brake slip: fast ",quick," slow ",slow," inside ",clear)
		check(quick.x>0.25 and quick.x>1.8*slow.x and quick.x>4.0*clear.x and quick.y<0.08,
			"the deep line unloads the faster front contact; its rear follows the partially drained rut")
		check(quick.z>0.15 and quick.z>1.35*slow.z and quick.z>1.35*clear.z,
			"the same brake and wheel angle give more outside-front brake slip on the flooded line")
		var drainage = preload("res://road_water.gd")
		check(drainage.depth_mm(2.95,1693,0.88)>10.0 and drainage.depth_mm(2.95,1693,0.015)==0.0
			and drainage.depth_mm(2.95,1816,0.88)<0.2,"the bank drains the apex and the dry bore cannot fill a depression")
		race._restart(1350.0)
		check(race.harbor_track.weather.wheel_water_mm==Vector4.ZERO and race.sound.puddle_mm==Vector2.ZERO
			and race.axle_slip.water_support==Vector4.ZERO and race.axle_slip.road_contact==Vector2.ONE,
			"restarting clears both axles and their arch-water sound")
		var following := await stop_behind_van(0.0,false)
		var outside := await stop_behind_van(0.58,false)
		check(absf(following.x-outside.x)<0.02 and absf(following.w-outside.w)<0.02 and following.w>12,
			"both runs start braking at the same speed and gap to the moving port van")
		check(following.z>0.45 and outside.z<0.05 and following.y+1.5<outside.y,
			"the physical tyres overlap the van's fresh tracks and stop earlier at the same pedal pressure")
	race.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	quit(int(failed))
