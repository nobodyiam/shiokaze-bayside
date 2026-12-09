extends Node3D
## Signal housing mounted above the existing lap-line sign.
const Form = preload("res://coupe.gd")
const GRID_DEPTH := 18.0
const SECONDS := 3.0
var remaining := 0.0
var stage := -1 # 3..1 counts down, 0 is green, -1 is dark.
var lamps: Array[MeshInstance3D] = []
var dark := Form.material(Color("#211f26"),0.18,0.28)
var red := Form.material(Color("#f41908"),0.0,0.24,1.3)
var green := Form.material(Color("#10dd42"),0.0,0.24,1.3)
var speaker := AudioStreamPlayer.new()
var tick := _tone(520.0,0.12)
var go := _tone(880.0,0.36)

func _ready() -> void:
	var steel := Form.material(Color("#536571"),0.62,0.42)
	var shell := Form.material(Color("#171d22"),0.32,0.48)
	for x: float in [-1.22,1.22]:
		Form.box(self,Vector3(x,6.03,0.22),Vector3(0.13,0.54,0.18),steel)
	Form.box(self,Vector3(0,6.64,0.22),Vector3(3.62,1.04,0.38),shell)
	for i in 3:
		var x := (i-1)*1.12
		Form.cyl(self,Vector3(x,6.64,0.42),0.44,0.12,steel).rotation.x = PI/2
		var lens := Form.cyl(self,Vector3(x,6.64,0.50),0.37,0.07,dark)
		lens.rotation.x = PI/2
		lamps.append(lens)
	add_child(speaker)
	speaker.volume_db = -10.0

func arm(audible: bool) -> void:
	show()
	speaker.stop()
	remaining = SECONDS
	_set_stage(3)
	if audible: play_cue()

func advance(dt: float) -> void:
	remaining = maxf(0.0,remaining-dt)
	# Snap exact second boundaries even at non-divisor physics rates.
	var next := ceili(maxf(0.0,remaining-0.000001))
	if next==0: remaining = 0.0
	if stage!=next:
		_set_stage(next)
		play_cue()

func extinguish() -> void:
	_set_stage(-1)

func _set_stage(value: int) -> void:
	stage = value
	for i in lamps.size():
		var glowing := value>0 and i<=3-value
		lamps[i].material_override = green if value==0 else (red if glowing else dark)

func play_cue() -> void:
	if DisplayServer.get_name()!="headless":
		speaker.stream = go if stage==0 else tick
		speaker.play()

static func _tone(hz: float, seconds: float) -> AudioStreamWAV:
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = 22050
	var frames := roundi(tone.mix_rate*seconds)
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in frames:
		var t := float(i)/tone.mix_rate
		var envelope := minf(1.0,t/0.006)*minf(1.0,(seconds-t)/0.025)
		pcm.encode_s16(i*2,roundi(14000.0*envelope*sin(TAU*hz*t)))
	tone.data = pcm
	return tone
