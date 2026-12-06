extends AudioStreamPlayer
## Small procedural engine oscillator: no samples or licensing dependencies.
var phase_a:=0.0
var phase_b:=0.0
var freq:=51.0
var load_level:=0.0
var on:=false
var rpm:=0.0
var throttle := 0.0
var voice := 0
var tunnel := false
var tunnel_mix := 0.0
var whoosh := 0.0
var scrub := 0.0
var pass_side := 0.0
var noise := RandomNumberGenerator.new()
var echo_line := PackedFloat32Array()
var echo_index := 0
var playback:AudioStreamGeneratorPlayback
const RATE=22050.0

func _ready() -> void:
	if DisplayServer.get_name()=="headless":
		return
	echo_line.resize(2089)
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
	var base: float = [39.0,46.0,49.0][voice]
	tunnel_mix = move_toward(tunnel_mix, 1.0 if tunnel else 0.0, dt*3.0)
	freq=lerpf(freq,base+rpm*119.0,1.0-exp(-dt*12.0))
	load_level=lerpf(load_level,(0.16+0.24*rpm+0.33*throttle) if on else 0.0,1.0-exp(-dt*10.0))
	var step:=TAU*freq/RATE
	var buffer:=PackedVector2Array()
	var n:=playback.get_frames_available()
	buffer.resize(n)
	var harmonics: float = [0.15,0.31,0.21][voice]
	for i in n:
		phase_a=fposmod(phase_a+step,TAU)
		phase_b=fposmod(phase_b+step*0.512,TAU)
		var pulse:=sin(phase_a)*0.43+sin(phase_a*2.0)*harmonics+sin(phase_a*3.0)*0.095+sin(phase_b)*0.24
		var v:=pulse*load_level
		var echo := echo_line[echo_index]
		echo_line[echo_index] = v + echo*0.38*tunnel_mix
		echo_index = (echo_index+1)%echo_line.size()
		var air := 0.0
		if whoosh > 0.0:
			air = noise.randf_range(-0.62,0.62)*sin(PI*whoosh)
			whoosh = maxf(0.0,whoosh-1.0/(0.34*RATE))
		var tire := scrub*0.15*(sin(phase_a*5.0)+noise.randf_range(-0.65,0.65)) if on and scrub>0.01 else 0.0
		var center := v + echo*tunnel_mix*0.58 + tire
		buffer[i]=Vector2(center+air*(0.5-pass_side*0.42),center+air*(0.5+pass_side*0.42))
	playback.push_buffer(buffer)

func _exit_tree() -> void:
	stop()
	playback=null
