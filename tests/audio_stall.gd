extends SceneTree
## Run with a real audio driver, outside movie mode. Freeze the scene
## thread while the exhaust and an already predicted axle pair are audible.
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func _run() -> void:
	var sound := preload("res://engine.gd").new()
	root.add_child(sound)
	if sound.playback==null or not sound.worker.is_started():
		push_error("This test needs the real-time mixer")
		quit(1)
		return
	sound.clear_road_audio()
	sound.on = true
	sound.voice = 0
	sound.in_port = true
	sound.tunnel_path = Vector4(975,971,1216,1680)
	sound.throttle = 1.0
	sound.rpm = 0.81
	await create_timer(0.40).timeout
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.0
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,capture,slot)
	var skips := sound.playback.get_skips()
	var gap := 2.305/75.0
	sound.approach_axle(true,984,0.12,75,gap)
	sound.approach_axle(false,984,0.12+gap,75,gap)
	var mix := sound.mixer
	mix.mutex.lock()
	var strikes := mix.joint_start.duplicate()
	var start := mix.sample_clock
	mix.mutex.unlock()
	OS.delay_msec(180)
	mix.mutex.lock()
	var advanced := mix.sample_clock-start
	var rendered := mix.sample_clock>strikes[1]
	mix.mutex.unlock()
	check(advanced>int(0.11*mix.RATE) and sound.playback.get_skips()==skips,
		"audio advances without an underrun during a 180 ms render stall")
	sound.strike_axle(true,0.12,75,984)
	sound.strike_axle(false,0.12+gap,75,984)
	mix.mutex.lock()
	var same := strikes==mix.joint_start
	mix.mutex.unlock()
	check(rendered and same and strikes[1]-strikes[0]==roundi(gap*mix.RATE),
		"both axles sound on one sample clock and confirming the crossing does not retrigger them")
	await create_timer(0.12).timeout
	var data := capture.get_buffer(capture.get_frames_available())
	var block := roundi(AudioServer.get_mix_rate()*0.01)
	var floor_rms := 1.0
	for i in range(0,data.size()-block,block):
		var energy := 0.0
		for j in block:
			energy += data[i+j].length_squared()
		floor_rms = minf(floor_rms,sqrt(energy/(2.0*block)))
	print("Frames rendered during stall ",advanced," | lowest 10 ms RMS ",linear_to_db(floor_rms)," dBFS")
	check(data.size()>=18*block and floor_rms>0.01,"all captured 10 ms blocks contain engine sound")
	# Hold full boost between shifts. The old compressor oscillator rang at
	# 2.93 kHz here, between the six-cylinder firing harmonics.
	sound.rpm = 0.87
	sound.in_port = false
	await create_timer(2.0).timeout
	capture.clear_buffer()
	await create_timer(0.35).timeout
	data = capture.get_buffer(capture.get_frames_available())
	var energy := 0.0
	for pair in data:
		energy += pow(0.5*(pair.x+pair.y),2.0)
	var strongest := 0.0
	for hz in range(2924,2936,2):
		var phase := TAU*hz/AudioServer.get_mix_rate()
		var sum := Vector2.ZERO
		for i in data.size():
			var window := 0.5-0.5*cos(TAU*i/data.size())
			sum += Vector2.from_angle(phase*i)*(0.5*(data[i].x+data[i].y)*window)
		strongest = maxf(strongest,sum.length_squared())
	var ratio := 8.0*strongest/maxf(1.0e-12,data.size()*energy)
	check(data.size()>0.25*AudioServer.get_mix_rate() and energy>0.01 and ratio<0.00006,
		"holding full boost retains the exhaust without a stationary inlet whistle")
	AudioServer.remove_bus_effect(0,slot)
	sound.queue_free()
	await process_frame
	quit(1 if failed else 0)
