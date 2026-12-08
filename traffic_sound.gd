extends Node3D
## The case, exhaust mouth and contact patches move with the vehicle. Their
## individual propagation paths reach the listener and the tunnel return.
const BUS := &"Outside vehicles"
const RANGE := 67.0
const CAR := preload("res://assets/audio/traffic-saloon.wav")
const DIESEL := preload("res://assets/audio/traffic-diesel.wav")
const CAR_OUT := preload("res://assets/audio/traffic-saloon-outlet.wav")
const TRUCK_OUT := preload("res://assets/audio/traffic-diesel-outlet.wav")
const CONTACT := preload("res://assets/audio/road-contact.wav")
const WATER := preload("res://assets/audio/road-water.wav")
const OUTLETS := [Vector3(-0.511,0.212,2.225),Vector3(0.58,0.212,2.507),Vector3(-0.986,0.42,-1.24)]
const Motor = preload("res://traffic_powertrain.gd")
var motor := AudioStreamPlayer3D.new()
var outlet := AudioStreamPlayer3D.new()
var tyres: Array[AudioStreamPlayer3D] = []
var road_mix: Array[AudioStreamSynchronized] = []
var contact_levels := PackedVector2Array()
var last_clock := -1.0
var kind := 0
var block := Vector3.ZERO
var sounding := false

func _mount_speaker(speaker: AudioStreamPlayer3D, at: Vector3, stream: AudioStream) -> void:
	speaker.bus = BUS
	speaker.unit_size = 3.2
	speaker.max_distance = RANGE
	speaker.max_db = 1.0
	speaker.attenuation_filter_cutoff_hz = 5700.0
	speaker.area_mask = preload("res://port_reverb.gd").AREA_LAYER
	speaker.stream = stream
	speaker.position = at
	add_child(speaker)

func mount(type: int, axles: Array, width: float) -> void:
	kind = type
	block = Vector3(0,1.08 if kind==2 else 0.61,axles[0])
	_mount_speaker(motor,block,DIESEL if kind==2 else CAR)
	_mount_speaker(outlet,OUTLETS[kind],TRUCK_OUT if kind==2 else CAR_OUT)
	for z: float in axles:
		for side: float in [-1,1]:
			var patch := AudioStreamPlayer3D.new()
			var mix := AudioStreamSynchronized.new()
			mix.stream_count = 2
			mix.set_sync_stream(0,CONTACT)
			mix.set_sync_stream(1,WATER)
			_mount_speaker(patch,Vector3(side*width,0.085,z),mix)
			tyres.append(patch)
			road_mix.append(mix)
			contact_levels.append(Vector2(-1,-1))
	visibility_changed.connect(_check_visible)

func _check_visible() -> void:
	if not is_visible_in_tree(): silence()

func silence() -> void:
	if not sounding: return
	motor.stop()
	outlet.stop()
	for patch in tyres: patch.stop()
	sounding = false

static func doppler(ray: Vector3, source_velocity: Vector3, ear_velocity: Vector3) -> float:
	var direction := ray.normalized()
	return clampf((343.0+ear_velocity.dot(direction))/(343.0+source_velocity.dot(direction)),0.58,1.62)

func _pitch(voice: AudioStreamPlayer3D, ear: Vector3, ear_velocity: Vector3, motion: Vector3, turn: Vector3) -> float:
	var source := voice.global_position
	return doppler(source-ear,motion+turn.cross(source-global_position),ear_velocity)

func drive(ear: Vector3, ear_velocity: Vector3, track, row: Dictionary, clock: float) -> void:
	if sounding and (clock<last_clock-0.0001 or clock>last_clock+0.20): silence()
	last_clock = clock
	var speed:float = row.speed
	var shaft: Motor = row.powertrain
	var road: Basis = track.road_basis(row.s,row.x)
	var motion := road*Vector3(row.side_speed,0,-speed)
	var turn: Vector3 = road.y*(speed*track.curvature_at(row.s)/track.metres_per_station(row.s,row.x)-row.spin)
	motor.position = row.sprung.transform*block
	outlet.position = row.sprung.transform*OUTLETS[kind]
	var rate: float = shaft.rpm/Motor.REFERENCE_RPM[kind]
	motor.pitch_scale = rate*_pitch(motor,ear,ear_velocity,motion,turn)
	outlet.pitch_scale = rate*_pitch(outlet,ear,ear_velocity,motion,turn)
	var local_ear := to_local(ear)
	var back := (local_ear-block).normalized().z
	var axis := Vector3.LEFT if kind==2 else Vector3.BACK
	var off_axis := 1.0-maxf(0.0,axis.dot((local_ear-outlet.position).normalized()))
	var trim := -0.5 if kind==2 else -4.5
	motor.volume_db = trim+linear_to_db(0.86+0.38*shaft.load)-3.0*maxf(0.0,back)
	var idle := (1.0-smoothstep(1.0,7.0,speed))*0.31
	outlet.volume_db = trim+linear_to_db(0.25+idle+1.70*sqrt(shaft.load))-2.3*off_axis
	if not sounding:
		motor.play(shaft.phase)
		var pipe_time := block.distance_to(OUTLETS[kind])/460.0
		outlet.play(fposmod(shaft.phase-rate*pipe_time,outlet.stream.get_length()))
	var rolling := smoothstep(0.35,28.0,speed)
	var contact_db := linear_to_db(maxf(0.00001,rolling/sqrt(tyres.size())))+(-2.8 if kind!=2 else 0.0)
	var spin_ratio := clampf(0.48+speed*0.018,0.48,1.44)
	for axle in tyres.size()/2:
		var z := tyres[2*axle].position.z
		var field := Vector4.ZERO
		if track.course_id=="harbor":
			var contact:Vector3 = track.weather.traffic_contact(row,z)
			field = track.weather.traffic_water(track,row,z,contact)
		for side in 2:
			var i := 2*axle+side
			var patch := tyres[i]
			var film := field[side]
			var depth := field[2+side]
			# Thin wet tread hisses even without standing water. The stronger
			# splash follows water displaced at this particular contact.
			var water := 0.53*film+0.82*(1.0-exp(-depth/1.65))
			var levels := Vector2(0.50+0.20*film,maxf(0.00001,water))
			if not levels.is_equal_approx(contact_levels[i]):
				road_mix[i].set_sync_stream_volume(0,linear_to_db(levels.x))
				road_mix[i].set_sync_stream_volume(1,linear_to_db(levels.y))
				contact_levels[i] = levels
			patch.volume_db = contact_db
			patch.pitch_scale = spin_ratio*_pitch(patch,ear,ear_velocity,motion,turn)
			if not sounding:
				patch.play(fposmod(clock+row.slot*0.47+i*0.347,CONTACT.get_length()))
	sounding = true
