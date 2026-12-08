extends "res://rail_sound.gd"
## Two shells flex and rebound with a short, dull attack. Tangential motion
## excites intermittent higher panel modes while the paint is under pressure.
func _init() -> void:
	reference_slide_speed = 18.0

func _response(sliding: bool) -> AudioStreamWAV:
	var count := roundi(RATE*(1.71 if sliding else 0.32))
	var overlap := 768 if sliding else 0
	var samples := PackedFloat32Array()
	samples.resize(count+overlap)
	var random := RandomNumberGenerator.new()
	random.seed = 919 if sliding else 921
	var grain := 0.0
	var force := 0.0
	var panel := Vector2.ZERO
	var trim := Vector2.ZERO
	for i in samples.size():
		var t := float(i)/RATE
		var noise := random.randf_range(-1,1)
		grain += 0.19*(noise-grain)
		if sliding:
			if random.randf()<0.009: force = random.randf_range(0.20,1.0)
			force *= 0.991
			var drive := (noise-grain)*force
			panel.y += 0.073*(drive-panel.x-0.16*panel.y)
			panel.x += 0.073*panel.y
			trim.y += 0.24*(drive-trim.x-0.19*trim.y)
			trim.x += 0.24*trim.y
			samples[i] = 0.56*panel.x+0.29*trim.x+0.36*grain*force
		else:
			var body := 0.65*sin(TAU*62*t)*exp(-29*t)+0.23*sin(TAU*151*t)*exp(-39*t)
			var buckle := 0.38*exp(-absf(t-0.013)*190)+0.19*exp(-absf(t-0.044)*150)
			var clip := 0.18*sin(TAU*468*t)*exp(-65*t)
			samples[i] = (body+clip+grain*buckle*2.7)*(1.0-exp(-t*1500.0))
	return _pcm(samples,count,overlap)
