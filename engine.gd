extends AudioStreamPlayer
## Small procedural engine oscillator: no samples or licensing dependencies.
var phase_a:=0.0
var phase_b:=0.0
var freq:=51.0
var load_level:=0.0
var on:=false
var rpm:=0.0
var playback:AudioStreamGeneratorPlayback
const RATE=22050.0

func _ready() -> void:
	if DisplayServer.get_name()=="headless":
		return
	var synth:=AudioStreamGenerator.new()
	synth.mix_rate=RATE
	synth.buffer_length=0.135
	stream=synth
	volume_db=-17.0
	play()
	playback=get_stream_playback()

func _process(dt: float) -> void:
	if not is_instance_valid(playback):
		return
	freq=lerpf(freq,47.0+rpm*126.0,1.0-exp(-dt*12.0))
	load_level=lerpf(load_level,(0.32+0.38*rpm) if on else 0.0,1.0-exp(-dt*10.0))
	var step:=TAU*freq/RATE
	var buffer:=PackedVector2Array()
	var n:=playback.get_frames_available()
	buffer.resize(n)
	for i in n:
		phase_a=fposmod(phase_a+step,TAU)
		phase_b=fposmod(phase_b+step*0.512,TAU)
		var pulse:=sin(phase_a)*0.43+sin(phase_a*2.0)*0.17+sin(phase_a*3.0)*0.095+sin(phase_b)*0.24
		var v:=pulse*load_level
		buffer[i]=Vector2(v,v)
	playback.push_buffer(buffer)

func _exit_tree() -> void:
	stop()
	playback=null
