extends AudioStreamPlayer
## The scene publishes complete vehicle states. Audio blocks continue on
## the device clock while the graphics driver is compiling or presenting.
const Mix = preload("res://engine_mix.gd")
const RATE = Mix.RATE
var mixer := Mix.new()
var worker := Thread.new()
var ear: Camera3D
var vehicle: Node3D
var engine_mount: Node3D
var driven_slip := 0.0
var playback: AudioStreamGeneratorPlayback
var radio_trim_db := 0.0
var output_lead_seconds := 0.0
var on := false
var rpm := 0.0
var throttle := 0.0
var terminal_load := 0.0
var trackside_gain_db := 0.0
var voice := 0
var shifting := false
var rev_match := 0.0
var scrub := 0.0
var shoulder_slip := 0.0
var longitudinal_shear := Vector4.ZERO # driven or braked sliding speed at each contact
var lateral_shear := Vector4.ZERO
var wheel_support := Vector4.ZERO
var wheel_water := Vector4.ZERO
var load_transfer := 0.0
var road_speed := 0.0
var spray_level := 0.0
var puddle_mm := Vector2.ZERO
var air_pressure := Vector2.ONE
var wake_shear := Vector2.ZERO
var port_air := Vector2.ZERO
var passing_air := Vector2.ZERO
var listener_x := 0.0
var wall_profile := Vector4(7.08,7.08,0,0)
var enclosed := 0.0
var tunnel := false
var in_port := false
var cabin := false
var tunnel_path := Vector4.ZERO
const Paths = preload("res://port_sound_paths.gd")
var field: Paths
# Acoustic centre of the paired outlets, or the single rolled tip.
const TAILS := [preload("res://s30_outlet.gd").TIP,Vector3(0,0.205,1.999),
	Vector3(-0.58,0.205,2.255),Vector3(-0.58,0.205,2.091),Vector3(-0.58,0.205,1.878)]

func _ready() -> void:
	if DisplayServer.get_name()=="headless":
		return
	mixer.prepare()
	var synth := AudioStreamGenerator.new()
	synth.mix_rate = RATE
	synth.buffer_length = 0.080
	stream = synth
	volume_db = -17.0
	play()
	playback = get_stream_playback()
	mixer.playback = playback
	mixer.buffer_capacity = playback.get_frames_available()
	# Offline movies advance the mixer on each rendered frame.
	if Engine.get_write_movie_path().is_empty():
		var result := worker.start(mixer.serve)
		if result!=OK:
			push_warning("Audio worker unavailable. Using frame-synchronous synthesis.")

func _process(dt: float) -> void:
	if playback==null:
		return
	var plate := maxf(throttle,rev_match)
	volume_db = -5.2 if voice==0 else -6.1-(2.2*(1.0-plate) if on else 0.0)
	volume_db += trackside_gain_db+radio_trim_db
	var pickup := Vector3.ZERO
	var seated := cabin and ear!=null and engine_mount!=null
	var head_local := Transform3D.IDENTITY
	var head_at_car := Transform3D.IDENTITY
	var geometry := in_port and field!=null and ear!=null and vehicle!=null
	if ear and vehicle:
		var head := ear.get_global_transform_interpolated()
		var body := vehicle.get_global_transform_interpolated()
		if in_port: head_at_car = body.affine_inverse()*head
		if seated: head_local = engine_mount.get_global_transform_interpolated().affine_inverse()*head
		if voice==0: pickup = mixer.outlet.pickup(head,body,cabin)
		if geometry: field.locate(body*TAILS[voice],vehicle.get("velocity"),body.basis.z,head)
	mixer.mutex.lock()
	mixer.located_tyres = in_port and ear!=null and vehicle!=null and mixer.patches.hubs.size()==4
	if mixer.located_tyres:
		mixer.patches.listen(head_at_car)
		mixer.patches.longitudinal_shear = longitudinal_shear
		mixer.patches.lateral_shear = lateral_shear
		mixer.patches.support = wheel_support
		mixer.patches.water = wheel_water
		mixer.patches.speed = road_speed*80.0
	if seated: mixer.aim_cabin(head_local)
	if pickup.z>0.0: mixer.outlet.target = pickup
	mixer.driven_slip = driven_slip
	mixer.on = on
	mixer.voice = voice
	mixer.rpm = rpm
	mixer.throttle = throttle
	mixer.terminal_load = terminal_load
	mixer.shifting = shifting
	mixer.rev_match = rev_match
	mixer.scrub = scrub
	mixer.shoulder_slip = shoulder_slip
	mixer.load_transfer = load_transfer
	mixer.road_speed = road_speed
	mixer.spray_level = spray_level
	mixer.puddle_mm = puddle_mm
	mixer.port_air = port_air
	mixer.passing_air = passing_air
	mixer.air_pressure = air_pressure
	mixer.wake_shear = wake_shear
	mixer.listener_x = listener_x
	mixer.wall_profile = wall_profile
	mixer.enclosed = enclosed
	mixer.in_port = in_port
	mixer.cabin = cabin
	mixer.geometric_returns = geometry
	if geometry:
		mixer.early.set_paths(field)
		if field.in_range:
			mixer.bore.locate(field.range_s.x,field.range_s.y,0.0,field.length_m)
			mixer.bore.target.x *= field.enclosure.x
			mixer.bore.target.y *= field.enclosure.y
		else:
			mixer.bore.target = Vector4.ZERO
	elif in_port:
		mixer.bore.locate(tunnel_path.x,tunnel_path.y,tunnel_path.z,tunnel_path.w)
	if not worker.is_started():
		playback.push_buffer(mixer.render(dt,playback.get_frames_available()))
	mixer.mutex.unlock()

func clear_road_audio() -> void:
	longitudinal_shear = Vector4.ZERO
	lateral_shear = Vector4.ZERO
	wheel_support = Vector4.ZERO
	wheel_water = Vector4.ZERO
	scrub = 0.0
	shoulder_slip = 0.0
	puddle_mm = Vector2.ZERO
	driven_slip = 0.0
	load_transfer = 0.0
	if playback!=null:
		output_lead_seconds = AudioServer.get_output_latency()
		if output_lead_seconds<=0.0 and AudioServer.get_driver_name()!="Dummy":
			output_lead_seconds = float(ProjectSettings.get_setting("audio/driver/output_latency",15))*0.001
	air_pressure = Vector2.ONE
	wake_shear = Vector2.ZERO
	port_air = Vector2.ZERO
	passing_air = Vector2.ZERO
	rev_match = 0.0
	enclosed = 0.0
	wall_profile = Vector4(7.08,7.08,0,0)
	mixer.mutex.lock()
	mixer.output_lead_seconds = output_lead_seconds
	mixer.clear_road_audio()
	mixer.mutex.unlock()

# Freeze wheel travel, load and listener geometry when the first samples of
# this crossing leave the generator. Undoing a submitted attack would click.
func _locate_joint(front: bool, station: float, speed: float, skew: float) -> void:
	if station<0.0 or playback==null or vehicle==null or ear==null: return
	var axle := 0 if front else 1
	if mixer.pending_joint[axle]==station and mixer.joint_start[axle]+mixer.deck.first[axle]<mixer.sample_clock:
		return
	var head := vehicle.global_transform.affine_inverse()*ear.global_transform
	var struts = vehicle.get("suspension")
	var support: Vector4 = struts.normal_forces()/struts.static_load
	var uprights: Array = vehicle.get("uprights")
	for i in range(2*axle,2*axle+2):
		var hub: Vector3 = uprights[i].position
		var length_m: float = 2.0*struts.contact_half(i)
		mixer.deck.locate(i,Vector3(hub.x,0.0,hub.z),head,speed,skew if i%2==0 else -skew,length_m,support[i])

func approach_axle(front: bool, station: float, seconds_to_hit: float, speed_mps: float, axle_interval := 0.0, skew := 0.0) -> void:
	mixer.mutex.lock()
	_locate_joint(front,station,speed_mps,skew)
	mixer.approach_axle(front,station,seconds_to_hit,speed_mps,axle_interval)
	mixer.mutex.unlock()

func strike_axle(front: bool, time_s: float, speed_mps: float, station: float, skew := 0.0) -> void:
	mixer.mutex.lock()
	_locate_joint(front,station,speed_mps,skew)
	mixer.strike_axle(front,time_s,speed_mps,station)
	mixer.mutex.unlock()

func _exit_tree() -> void:
	if worker.is_started():
		mixer.mutex.lock()
		mixer.quitting = true
		mixer.mutex.unlock()
		worker.wait_to_finish()
	stop()
	playback = null
	mixer.playback = null
