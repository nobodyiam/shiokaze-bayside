extends AudioStreamPlayer
## A short laminated-panel response for each airborne impact. Contact area
## and the two acoustic paths depend on where the drop actually landed.
const Rain = preload("res://windscreen_rain.gd")
const RATE := 24000
const LEAD := 0.022
const COLS := 8
const ROWS := 4
const PITCHES: Array[float] = [263,467,739,1123,1687,2531]
const MODES: Array[Vector2] = [Vector2(1,1),Vector2(2,1),Vector2(1,2),Vector2(3,1),Vector2(2,3),Vector2(4,2)]
const Shape = preload("res://windscreen_shape.gd")
var shape: Shape
var ear := Vector3(0.353,1.11,0.384)
var bounds := Rect2(Rain.LOW,Rain.SPAN)
static var s30_bank: Array[AudioStreamWAV] = []
var responses: Array[AudioStreamWAV] = []
var voices: AudioStreamPlaybackPolyphonic
var door_players: Array[AudioStreamPlayer3D] = []
var door_bank: Array[AudioStreamWAV] = []
var door_chart := Rect2()

func _ready() -> void:
	if DisplayServer.get_name()=="headless": return
	if shape: bounds = shape.bounds
	if shape and shape.has_meta(&"rain_audio"):
		responses = shape.get_meta(&"rain_audio")
	elif not shape and not s30_bank.is_empty():
		responses = s30_bank
	else:
		for size_band in 2:
			for y in ROWS:
				for x in COLS:
					var centre := bounds.position+bounds.size*Vector2((x+0.5)/COLS,(y+0.5)/ROWS)
					responses.append(impulse(centre,size_band,shape,ear))
		if shape: shape.set_meta(&"rain_audio",responses)
		else: s30_bank = responses
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 32
	stream = poly

func listen(inside: bool) -> void:
	if not stream or inside==(voices!=null): return
	if inside:
		play()
		voices = get_stream_playback() as AudioStreamPlaybackPolyphonic
	else:
		stop()
		voices = null
	for player in door_players:
		if inside: player.play()
		else: player.stop()

func fit_doors(water) -> void:
	if not stream or not door_players.is_empty(): return
	door_chart = water.pane_bounds
	# Flexural modes scale with the inverse square of the unsupported span.
	# The guides and lower waist seal damp the tempered door pane.
	var height := maxf(0.24,door_chart.size.y-2.0*water.BORDER)
	var length_m := maxf(0.52,door_chart.size.x*0.52)
	var pitches := PackedFloat32Array()
	for mode in MODES:
		pitches.append(12.5*(pow(mode.x/length_m,2)+pow(mode.y/height,2)))
	for size_band in 2:
		for row in 3:
			for col in 4:
				var wave := panel_wave(Vector2((col+0.5)/4.0,(row+0.5)/3.0),size_band,pitches,155.0)
				var lead := roundi(LEAD*RATE)
				var pcm := PackedByteArray()
				pcm.resize(2*(wave.size()+lead))
				for i in wave.size():
					pcm.encode_s16(2*(lead+i),roundi(32767.0*clampf(wave[i]*0.55,-1,1)))
				var clip := AudioStreamWAV.new()
				clip.format = AudioStreamWAV.FORMAT_16_BITS
				clip.mix_rate = RATE
				clip.data = pcm
				door_bank.append(clip)
	for at: Vector3 in water.sources:
		var player := AudioStreamPlayer3D.new()
		var sounds := AudioStreamPolyphonic.new()
		sounds.polyphony = 12
		player.stream = sounds
		player.position = at
		player.unit_size = 0.60
		player.max_db = 0.0
		get_parent().add_child(player)
		door_players.append(player)

func door_impacts(hits: PackedVector4Array, normal_speed: Vector2) -> void:
	if not voices or door_players.is_empty(): return
	for hit in hits:
		var uv := (Vector2(hit.x,hit.y)-door_chart.position)/door_chart.size
		var side := int(uv.y>=1.0)
		var slot := 2*side+int(uv.x>0.5)
		var playback := door_players[slot].get_stream_playback() as AudioStreamPlaybackPolyphonic
		if not playback: continue
		var col := clampi(floori(uv.x*4.0),0,3)
		var row := clampi(floori((uv.y-side)*3.0),0,2)
		var gain := minf(0.032,0.008*pow(hit.z/1.65,2.25)*pow(normal_speed[side]/6.2,0.86))
		playback.play_stream(door_bank[12*int(hit.z>1.75)+4*row+col],maxf(0.0,LEAD-hit.w),linear_to_db(maxf(0.00001,gain)))

func impacts(hits: PackedVector4Array, speed: float) -> void:
	if not voices: return
	var normal_speed := 9.9+0.61*speed
	for hit in hits:
		var uv := (Vector2(hit.x,hit.y)-bounds.position)/bounds.size
		var x := clampi(floori(uv.x*COLS),0,COLS-1)
		var y := clampi(floori(uv.y*ROWS),0,ROWS-1)
		var size_band := int(hit.z>1.75)
		var gain := minf(0.041,0.0105*pow(hit.z/1.65,2.25)*pow(normal_speed/51.0,0.86))
		# Preserve sub-tick spacing when several drops strike in one physics step.
		voices.play_stream(responses[(size_band*ROWS+y)*COLS+x],maxf(0.0,LEAD-hit.w),linear_to_db(gain),1.0,AudioServer.PLAYBACK_TYPE_DEFAULT,bus)

static func impulse(p: Vector2, size_band: int, shape_fit: Shape = null, listener := Vector3(0.353,1.11,0.384)) -> AudioStreamWAV:
	var uv := (p-Rain.LOW)/Rain.SPAN
	var source := Rain.ORIGIN+Vector3.RIGHT*p.x+Rain.RISE*p.y
	if shape_fit:
		uv = (p-shape_fit.bounds.position)/shape_fit.bounds.size
		source = shape_fit.origin+Vector3.RIGHT*p.x*shape_fit.hand+shape_fit.rise*p.y
	var wave := panel_wave(uv,size_band,PackedFloat32Array(PITCHES),123.0)
	var pcm := PackedByteArray()
	pcm.resize(4*(wave.size()+roundi((LEAD+0.006)*RATE)))
	for channel in 2:
		var ear_position := listener+Vector3.RIGHT*(channel*2-1)*0.084
		var path := source-ear_position
		var first := roundi(RATE*(LEAD+path.length()/343.0))
		var level := 0.51/(0.39+path.length())
		var far_ear := maxf(0.0,-(channel*2-1)*path.normalized().x)
		var low := 0.0
		for i in wave.size():
			low += (wave[i]-low)*(0.85-0.58*far_ear)
			pcm.encode_s16((first+i)*4+channel*2,roundi(clampf(level*low,-1,1)*32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.stereo = true
	clip.mix_rate = RATE
	clip.data = pcm
	return clip

static func panel_wave(uv: Vector2, size_band: int, pitches: PackedFloat32Array, decay: float) -> PackedFloat32Array:
	var wave := PackedFloat32Array()
	wave.resize(roundi(0.046*RATE))
	# Short, damped bending modes of a bonded sheet. A larger contact patch
	# excites less of the upper register. Position controls modal coupling.
	for k in pitches.size():
		var shape := sin(PI*MODES[k].x*uv.x)*sin(PI*MODES[k].y*uv.y)
		var level := shape*(0.66 if k==0 else 0.49)*exp(-k*(0.17+size_band*0.095))
		var damping := decay+k*37.0
		for i in wave.size():
			var t := float(i)/RATE
			wave[i] += level*sin(TAU*pitches[k]*t)*exp(-t*damping)*(1.0-exp(-t*2400.0))
	return wave
