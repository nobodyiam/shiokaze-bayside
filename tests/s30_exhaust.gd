extends SceneTree
## Exercise the same PCM source and stereo output that feed the game mixer.
const Mix = preload("res://engine_mix.gd")
const Outlet = preload("res://s30_outlet.gd")
const Bank = preload("res://exhaust_recordings.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func energy_at(pcm: PackedFloat32Array, hz: float) -> float:
	const WINDOW := 2048
	var step := TAU*hz/Mix.RATE
	var energy := 0.0
	var windows := pcm.size()/WINDOW
	# Average power across short-time windows. Complex pressure from
	# distinct combustions would otherwise cancel across the entire clip.
	for block in windows:
		var sum := Vector2.ZERO
		for i in WINDOW:
			var hann := 0.5-0.5*cos(TAU*i/WINDOW)
			sum += Vector2.from_angle(step*i)*pcm[block*WINDOW+i]*hann
		energy += sum.length_squared()
	return energy/(windows*float(WINDOW*WINDOW))

func listen(position_m: Vector3, interior: bool, pedal: float) -> Vector4:
	var mix := Mix.new()
	mix.prepare()
	mix.noise.seed = 4971
	mix.on = true
	mix.rpm = 0.905
	mix.throttle = pedal
	mix.terminal_load = 1.0
	mix.cabin = interior
	mix.fit_cabin(Vector3(0.353,1.11,0.384),Outlet.MOTOR,0.74)
	mix.outlet.target = Outlet.pickup(Transform3D(Basis.IDENTITY,position_m),Transform3D.IDENTITY,interior)
	var samples := PackedFloat32Array()
	var peak := 0.0
	for block in 180:
		var stereo := mix.render(384/Mix.RATE,384)
		if block>=60:
			for ears in stereo:
				peak = maxf(peak,maxf(absf(ears.x),absf(ears.y)))
				samples.append(0.5*(ears.x+ears.y))
	var hz := mix.rendered_rpm/20.0
	var firing := energy_at(samples,hz)
	var upper := 0.0
	for harmonic in range(2,6): upper += energy_at(samples,hz*harmonic)
	var energy := 0.0
	for value in samples: energy += value*value
	return Vector4(hz,firing,upper,peak) if energy>1.0 else Vector4.ZERO

func tread(driven: bool, film: float) -> Vector2:
	var rubber := preload("res://tire_sound.gd").new()
	rubber.noise.seed = 230
	var power := 0.0
	var change := 0.0
	var previous := 0.0
	for block in 65:
		rubber.begin(384,Mix.RATE,0.9,0.92,film,4.0,float(driven))
		for i in 384:
			var pressure := rubber.sample().x
			power += pressure*pressure
			change += pow(pressure-previous,2.0)
			previous = pressure
	return Vector2(power,change/power)

func firing_swing(source: AudioStreamWAV) -> float:
	var pcm := Bank._decode(source)
	var carrier := PackedVector2Array()
	for i in Outlet.CYCLE:
		carrier.append(Vector2.from_angle(TAU*6.0*i/Outlet.CYCLE))
	var levels := PackedFloat32Array()
	for cycle in (pcm.size()-1)/Outlet.CYCLE:
		var pressure := Vector2.ZERO
		for i in Outlet.CYCLE:
			pressure += carrier[i]*pcm[cycle*Outlet.CYCLE+i]
		levels.append(linear_to_db(pressure.length()))
	levels.sort()
	return levels[floori(0.95*levels.size())]-levels[floori(0.05*levels.size())]

func check_passages() -> void:
	for closed: float in [0.0,1.0]:
		var bank := Bank.new(0)
		var length := bank.pull.size()-1
		var history := PackedFloat32Array()
		history.resize(length)
		var change := 0.0
		var phase_error := 0.0
		for i in 2*length:
			var pressure := bank.sample(bank.reference,1.0,closed)
			if i>=length: change += pow(pressure-history[i%length],2)
			history[i%length] = pressure
			phase_error = maxf(phase_error,absf(fmod(bank.passages.position,Outlet.CYCLE)-(i+1)%Outlet.CYCLE))
		check(sqrt(change/length)>0.015 and phase_error<0.00001,
			"constant rpm keeps cylinder phase while successive passes through the recording differ, coast %.0f"%closed)

func check_throttle_edge(opening: bool) -> void:
	var held := Mix.new()
	var changed := Mix.new()
	for mix in [held,changed]:
		mix.prepare()
		mix.noise.seed = 932
		mix.rpm = 6000.0/6650.0
		mix.on = true
		mix.throttle = 0.0 if opening else 1.0
		mix.cabin = true
		for i in 65: mix.render(384/Mix.RATE,384)
	changed.throttle = 1.0-held.throttle
	var reference := held.render(384/Mix.RATE,384)
	var transition := changed.render(384/Mix.RATE,384)
	var start := 0.0
	var end := 0.0
	for i in 16:
		start += reference[i].distance_squared_to(transition[i])
		end += reference[-1-i].distance_squared_to(transition[-1-i])
	check(end>0.0001 and start<0.01*end,
		"the throttle changes pressure progressively within the audio block on %s"%("reopening" if opening else "lift"))

func _test() -> void:
	check_passages()
	check_throttle_edge(true)
	check_throttle_edge(false)
	var road := preload("res://traffic_sound.gd")
	for sample: AudioStreamWAV in [road.CONTACT,road.WATER]:
		var expected := roundi(sample.get_length()*Mix.RATE)
		var pcm_ok := sample.format==AudioStreamWAV.FORMAT_16_BITS and not sample.stereo and sample.mix_rate==Mix.RATE
		check(pcm_ok and sample.data.size()==2*expected,
			"wheel-travel playback receives the full mono PCM recording for "+sample.resource_path.get_file())
		if not pcm_ok:
			quit(1)
			return
	var surface := preload("res://tire_sound.gd").new()
	surface.load_surface()
	check(surface.road.size()==surface.water.size() and surface.road.size()-1==roundi(road.CONTACT.get_length()*Mix.RATE),
		"both wheel paths cover the recorded duration and their interpolation guards align")
	var dry_motion := 0.0
	var wet_motion := 0.0
	for i in range(1,surface.road.size()-1):
		dry_motion += pow(surface.road[i]-surface.road[i-1],2)
		wet_motion += pow(surface.water[i]-surface.water[i-1],2)
	check(wet_motion>dry_motion*5.0,"the spray retains a brighter spectrum than the underlying rolling contact")
	for source: AudioStreamWAV in [Bank.UPPER[0],Outlet.BANK]:
		var swing := firing_swing(source)
		check(swing>0.8 and swing<5.5,"the loaded Z retains cycle variation without a repeated level sweep in "+source.resource_path.get_file())

	var plain := Mix.new()
	var splash := Mix.new()
	for mix in [plain,splash]:
		mix.prepare()
		mix.noise.seed = 84
		mix.on = true
		mix.rpm = 0.73
		mix.road_speed = 0.56
		mix.spray_level = 0.82
	var through := Vector2.ZERO
	var settled := Vector2.ZERO
	for block in 45:
		splash.puddle_mm = Vector2(0.0,9.0) if block<10 else Vector2.ZERO
		var reference := plain.render(384/Mix.RATE,384)
		var actual := splash.render(384/Mix.RATE,384)
		for i in reference.size():
			var delta := actual[i]-reference[i]
			if block>=2 and block<10: through += delta*delta
			if block>=37: settled += delta*delta
	check(through.y>through.x*12.0 and through.y>0.0001 and settled.y<0.001*through.y,
		"the right-hand splash reaches the right stereo channel and decays after leaving the water")
	var grain := Vector2.ZERO
	var quiet := Vector2.ZERO
	for block in 54:
		for mix in [plain,splash]: mix.load_transfer = 8.5
		splash.shoulder_slip = 0.80 if block>=12 and block<28 else 0.0
		var reference := plain.render(384/Mix.RATE,384)
		var actual := splash.render(384/Mix.RATE,384)
		for i in reference.size():
			var delta := actual[i]-reference[i]
			if block>=18 and block<28: grain += delta*delta
			if block>=44: quiet += delta*delta
	check(grain.y>8.0*grain.x and grain.y>0.03 and quiet.y<0.0001*grain.y,
		"front shoulder grain moves to the loaded outside wheel and dies away after unwinding")
	var source := Outlet.BANK
	var frames := source.data.size()/2
	check(source.format==AudioStreamWAV.FORMAT_16_BITS and not source.stereo and source.mix_rate==Mix.RATE
		and frames%Outlet.CYCLE==0 and frames>100*Outlet.CYCLE,
		"the decoder receives complete uncompressed six-cylinder cycles at its declared sample rate")
	var rival := Bank.spatial_stream(0) as AudioStreamSynchronized
	check(rival.get_sync_stream(2)==Outlet.COAST and Outlet.COAST.loop_mode==AudioStreamWAV.LOOP_FORWARD
		and Outlet.COAST.data.size()%(2*Outlet.CYCLE)==0 and Outlet.COAST!=Bank.COAST[0],
		"the spatial Z exhaust retains its own crank-aligned exterior lift recording")
	check(rival.get_sync_stream(1)==source and source.loop_mode==AudioStreamWAV.LOOP_FORWARD
		and Bank.UPPER[0].loop_mode==AudioStreamWAV.LOOP_FORWARD,
		"the driven and rival high-load recordings have complete forward loops")
	var rear := listen(Vector3(0,1.67,4.4),false,1.0)
	var seat := listen(Vector3(0.353,1.11,0.384),true,1.0)
	var part := listen(Vector3(0.353,1.11,0.384),true,0.4)
	var closed := listen(Vector3(0,1.67,4.4),false,0.0)
	var closed_seat := listen(Vector3(0.353,1.11,0.384),true,0.0)
	print("firing Hz, fundamental, harmonics 2-5, peak: rear ",rear," cabin ",seat," lift ",closed)
	check(absf(rear.x-0.905*Bank.REDLINE_RPM[0]/20.0)<0.1 and absf(rear.x-closed.x)<0.001 and absf(rear.x-seat.x)<0.001 and rear.w<0.92 and seat.w<0.92,
		"exterior and cockpit retain the same firing pitch with unclipped output")
	check(rear.z/rear.y>1.4*seat.z/seat.y and seat.z/seat.y>0.04 and closed.z<rear.z*0.14 and closed_seat.z<seat.z*0.14,
		"rear and cabin have distinct loaded harmonics and both unload on closing the throttle")
	check(absf(part.x-seat.x)<0.001 and part.y>closed_seat.y and seat.z/seat.y>2.5*part.z/part.y,
		"at the same shaft speed, partial throttle changes the cabin spectrum independently of level")
	var path := Outlet.new()
	path.prepare()
	path.target = Vector3(1,-1,1)
	path.clear()
	path.begin(32)
	var right := -1
	for i in 32:
		var pair := path.listen(0.0,1.0 if i==0 else 0.0)
		if i==0: check(pair.x>1.0 and pair.y==0.0,"a source to the left reaches the nearer ear first")
		if pair.y>0.05 and right<0: right = i
	check(right==13,"interaural arrival stays within the physical head width")
	var wet_spin := tread(true,0.78)
	var wet_slide := tread(false,0.78)
	check(wet_spin.x<0.62*wet_slide.x and wet_spin.y<0.85*wet_slide.y and tread(true,0.0)==tread(false,0.0),
		"wet wheelspin excites a quieter lower tread band while dry breakaway retains the measured cue")
	quit(int(failed))
