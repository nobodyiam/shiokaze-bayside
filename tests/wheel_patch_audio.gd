extends SceneTree
## Check the signal leaving the wheel mixer against physical ear distances.
const Mix=preload("res://engine_mix.gd")
const RATE:=Mix.RATE
var failed:=false

func _initialize(): call_deferred("_test")
func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failed=true
		push_error(label)

func capture(patch, support: Vector4, shear: Vector4, wet: Vector4, head: Transform3D, brake := Vector4.ZERO) -> PackedVector2Array:
	patch.clear()
	patch.phase=0.0
	patch.lateral_shear=shear
	patch.longitudinal_shear=brake
	patch.support=support
	patch.speed=42.0
	patch.water=wet
	patch.listen(head)
	var result:=PackedVector2Array()
	for block in 29:
		var active:bool=patch.begin(256,true)
		for s in 256:
			var pressure:Vector2=patch.sample() if active else Vector2.ZERO
			if block>=10: result.append(pressure)
	return result

func energy(pcm: PackedVector2Array) -> Vector2:
	var value:=Vector2.ZERO
	for p in pcm:value+=p*p
	return value/pcm.size()

func lag(pcm: PackedVector2Array) -> int:
	var best:=-INF
	var found:=0
	for k in range(-13,14):
		var power:=Vector2.ZERO
		var cov:=0.0
		for i in range(14,pcm.size()-14):
			var pair:=Vector2(pcm[i].x,pcm[i+k].y)
			cov+=pair.x*pair.y
			power+=pair*pair
		var coeff:=cov/sqrt(maxf(1e-20,power.x*power.y))
		if coeff>best:
			best=coeff
			found=k
	return found

func check_tread_velocity(car) -> void:
	# All four wheels follow concentric circles around the rear axle's
	# instantaneous turn centre. Full steering lock alone cannot make them slide.
	var yaw_rate := 0.48
	var forward := 11.5
	var side: float = yaw_rate*car.rear_station
	var speed := Vector2(forward,side).length()
	car.body_slip = atan2(-side,forward)
	var rack: float = atan((car.front_station-car.rear_station)*yaw_rate/forward)
	car._steer_rack(1.0,speed,yaw_rate,0.0,1.0/60,rack)
	car._roll_tyres(speed,yaw_rate,0.0,0.0,1.0/60)
	check(car.tread_side_speed.length()<0.0001,"four aligned wheel planes roll around the same turn centre without scuffing")
	car._steer_rack(0.0,speed,0.0,0.0,1.0/60,0.0)
	car.body_slip = 0.22
	car._roll_tyres(speed,0.0,0.0,0.0,1.0/60)
	check((car.tread_side_speed+Vector4.ONE*speed*sin(0.22)).length()<0.0001,
		"a car sliding across its heading has the measured transverse speed at all four tyres")

func _test() -> void:
	var game=preload("res://game.tscn").instantiate()
	var path:="user://tread-test-%d.save"%OS.get_process_id()
	game.profiles.path=path
	game.profiles.legacy_path=path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	var mix:=Mix.new()
	mix.prepare()
	var patch:=mix.patches
	var ear:=Vector3(0.353,1.11,0.384)
	var head:=Transform3D(Basis.IDENTITY,ear)
	for i in game.buttons.size():
		game.buttons[i].pressed.emit()
		var wheel=game.car.uprights
		var installed=game.sound.mixer.patches
		check(installed.hubs.size()==4 and is_equal_approx(installed.radius,game.car.spec.radius)
			and is_equal_approx(installed.hubs[0].x,wheel[0].position.x)
			and is_equal_approx(installed.hubs[3].z,wheel[3].position.z),"four road contacts fitted to "+str(game.car.spec.name))
	game.buttons[0].pressed.emit()
	check_tread_velocity(game.car)
	patch.fit(game.car.uprights,game.car.spec.radius)
	for yaw:float in [0.0,1.13]:
		head.basis=Basis(Vector3.UP,yaw)
		for i in 4:
			var used:=Vector4.ZERO
			used[i]=1.0
			var pcm:=capture(patch,used,Vector4.ONE*4.0,Vector4.ZERO,head)
			var delta:Vector3=patch.hubs[i]-ear
			var left:=delta+head.basis.x*patch.EAR
			var right:=delta-head.basis.x*patch.EAR
			var expected:float=(right.length()-left.length())*RATE/343.0
			var actual:=lag(pcm)
			var p:=energy(pcm)
			check(absf(actual-expected)<1.1 and (p.x-p.y)*expected>0.0,"wheel %d, head %.0f°: PCM delay %d vs geometry %.2f samples"%[i,rad_to_deg(yaw),actual,expected])
	head.basis=Basis.IDENTITY
	for i in 2:
		var force:=Vector4.ZERO
		force[i]=7.0
		var loaded:=Vector4.ONE
		var voice:=capture(patch,loaded,Vector4.ZERO,Vector4.ZERO,head,force)
		var unit:Vector3=patch.hubs[i]-head.origin
		var predicted:float=((unit-Vector3.RIGHT*patch.EAR).length()-(unit+Vector3.RIGHT*patch.EAR).length())*RATE/343.0
		check(energy(voice).length_squared()>0.0 and absf(lag(voice)-predicted)<1.1,"an independently braked front wheel reaches each ear from its own contact")
		loaded[i]=0.0
		check(energy(capture(patch,loaded,Vector4.ZERO,Vector4.ZERO,head,force))==Vector2.ZERO,"a lifted wheel can lock under the pedal without sounding at the other three contacts")
	var load:=Vector4(0,0,1,1)
	var dry:=energy(capture(patch,load,Vector4.ZERO,Vector4.ZERO,head,Vector4(0,0,9,9)))
	var wet:=energy(capture(patch,load,Vector4.ZERO,Vector4.ONE,head,Vector4(0,0,9,9)))
	check(not dry.is_equal_approx(wet) and dry.length_squared()>0.0 and wet.length_squared()>0.0,"sliding rear tyres have separate wet and dry responses")
	var lifted:=energy(capture(patch,Vector4(1,1,0,0),Vector4.ZERO,Vector4.ONE,head,Vector4(0,0,9,9)))
	check(lifted==Vector2.ZERO,"unloaded rear tyres generate no sound even with large rear slip")
	game._start()
	game._restart(1020.0)
	game.lateral=0.0
	game.speed_value=45.0
	game.transmission.reset(45.0,game.car.spec.top)
	var straight:=0.0
	for tick in 65:
		game._run_step(1.0/60,0.32,0,0)
		patch.lateral_shear=game.sound.lateral_shear
		patch.longitudinal_shear=game.sound.longitudinal_shear
		patch.speed=game.speed_value
		patch.support=game.sound.wheel_support
		if patch.begin(256,true):
			for j in 256:straight=maxf(straight,patch.sample().length())
	print("Straight peak ",straight)
	check(straight<0.0001,"ordinary straight-line acceleration adds no sliding contact voice")
	game._restart(1684.0)
	game.speed_value=38.5
	game.lateral=3.65
	game.transmission.reset(38.5,game.car.spec.top)
	game._place(0.0)
	var rear_sliding := 0.0
	for tick in 78:
		game._run_step(1.0/60,0.05 if tick<33 else 0.42,0.0,-0.90 if tick<33 else 0.94,float(tick>7 and tick<33))
		rear_sliding = maxf(rear_sliding,game.sound.lateral_shear.z)
	check(rear_sliding>5.0 and game.hits==0,"a real wet-curve slide still drives the rear contact voice through countersteer")
	mix.on=true
	mix.voice=0
	mix.cabin=true
	mix.in_port=true
	mix.located_tyres=true
	mix.rpm=0.77
	mix.throttle=0.68
	mix.road_speed=0.67
	mix.enclosed=1.0
	patch.lateral_shear=Vector4(4.1,2.4,6.1,8.0)
	patch.support=Vector4(0.55,1.59,0.68,1.18)
	patch.water=Vector4(0.1,0.75,0.2,0.76)
	var times:=PackedFloat64Array()
	for block in 128:
		var start:=Time.get_ticks_usec()
		var out:=mix.render(384/RATE,384)
		if block>=8:times.append((Time.get_ticks_usec()-start)*0.001)
		if not out[383].is_finite():
			check(false,"the complete wet corner mix must stay finite")
			break
	times.sort()
	print("Full corner mix block of 384 samples, median / p95 / max ms ",times[times.size()/2]," ",times[int(0.95*times.size())]," ",times[-1])
	check(times[int(0.95*times.size())]<384000.0/RATE,"the full active mixer generates audio ahead of the device clock")
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))
