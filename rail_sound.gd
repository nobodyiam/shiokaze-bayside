extends Node3D
## Airborne contact travels from the actual fender, through the same glass
## and tunnel return as other emitters. Both voices are silent clear of the rail.
const RATE := 22050
var reference_slide_speed := 50.0
var panel := AudioStreamPlayer3D.new()
var scrape := AudioStreamPlayer3D.new()

func _ready() -> void:
	for source in [panel,scrape]:
		source.bus = preload("res://traffic_sound.gd").BUS
		source.area_mask = preload("res://port_reverb.gd").AREA_LAYER
		source.unit_size = 3.3
		source.max_distance = 65.0
		add_child(source)
	if DisplayServer.get_name()!="headless":
		panel.stream = _response(false)
		scrape.stream = _response(true)

func reset() -> void:
	panel.stop()
	scrape.stop()

func follow(patch: Vector2, hit: float, sliding: float, speed: float, dt: float) -> void:
	var local := Vector3(patch.x,0.42,-patch.y)
	if hit>0.0001 and panel.stream:
		panel.position = local
		panel.volume_db = linear_to_db(sqrt(hit)*1.25)
		panel.play()
	if sliding>0.008 and scrape.stream:
		if not scrape.playing:
			scrape.position = local
			scrape.play()
		else:
			scrape.position = scrape.position.lerp(local,1.0-exp(-dt*12.0))
		scrape.volume_db = linear_to_db(0.46*sliding)
		scrape.pitch_scale = clampf(sqrt(speed/reference_slide_speed),0.50,1.35)
	elif scrape.playing:
		scrape.stop()

func _response(sliding: bool) -> AudioStreamWAV:
	var count := roundi(RATE*(1.64 if sliding else 0.25))
	var overlap := 768 if sliding else 0
	var samples := PackedFloat32Array()
	samples.resize(count+overlap)
	var random := RandomNumberGenerator.new()
	random.seed = 711 if sliding else 709
	var fine := 0.0
	var grain := 0.0
	var low := 0.0
	var pressure := 0.0
	var group := 0.0
	for i in samples.size():
		var t := float(i)/RATE
		var noise := random.randf_range(-1,1)
		fine += 0.61*(noise-fine)
		grain += 0.095*(fine-grain)
		if sliding:
			# Irregular asperities load and release the sheet against concrete.
			# A damped panel resonance carries the lower, rougher part of the sound.
			if random.randf()<0.019: group = random.randf_range(0.14,1.0)
			group *= 0.984
			var force := group*(fine-grain)
			pressure += 0.091*(force-low-0.28*pressure)
			low += 0.091*pressure
			samples[i] = 0.84*force+0.70*low+0.25*grain
		else:
			var body := 0.48*sin(TAU*74*t)*exp(-32*t)+0.30*sin(TAU*143*t)*exp(-43*t)
			var skin := 0.19*sin(TAU*386*t)*exp(-69*t)+0.10*sin(TAU*703*t)*exp(-96*t)
			samples[i] = (body+skin+(fine-grain)*0.82*exp(-190*t))*(1-exp(-1900*t))
	return _pcm(samples,count,overlap)

func _pcm(samples: PackedFloat32Array, count: int, overlap: int) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(2*count)
	for i in count:
		var value := samples[i]
		if i<overlap:
			value = lerpf(samples[count+i],value,smoothstep(0.0,float(overlap),i))
		pcm.encode_s16(2*i,roundi(clampf(value,-1,1)*32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	if overlap>0:
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = count
	return clip
