extends Node3D
## A port transfer shuttles between two sidings on the race clock. Each
## wheelset excites the deck when it passes the bolted joint above the road.
const Bridge = preload("res://freight_bridge.gd")
const Freight = preload("res://port_freight.gd")
const STATION := 3188.0
const WEST := -115.0
const EAST := 220.0
const SPEED := 7.8
const RUN_UP := 16.0
const TRAVEL := (EAST-WEST)/SPEED+RUN_UP
const DWELL := 26.0
const JOINT := -2.0
var train := Node3D.new()
var wheelsets := PackedFloat32Array()
var strike := AudioStreamPlayer3D.new()
var last_time := -1.0
var last_position := WEST

func build(track) -> void:
	position = track.point(STATION)
	var along: Vector3 = (track.point(STATION,1)-position)+0.29*(track.point(STATION+1)-position)
	basis = Basis.looking_at(along.normalized(),Vector3.UP)
	Bridge.new().build(self)
	add_child(train)
	var rolling := Freight.new()
	rolling.build(train,track.yard)
	wheelsets = rolling.axles
	strike.stream = preload("res://assets/audio/port-rail-joint.wav")
	strike.max_polyphony = 5
	strike.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	strike.unit_size = 12.0
	strike.max_distance = 145.0
	strike.max_db = -4.0
	strike.volume_db = -6.0
	strike.attenuation_filter_cutoff_hz = 4200.0
	add_child(strike)
	strike.position = Vector3(0,Bridge.RAIL-1.10,-JOINT)
	place(0.0,0.0,0.0,false)

static func position_at(seconds: float) -> float:
	var half_cycle := TRAVEL+DWELL
	var clock := fposmod(seconds,2.0*half_cycle)
	var t := clampf(fmod(clock,half_cycle)-DWELL,0.0,TRAVEL)
	var distance_m := SPEED*(t-0.5*RUN_UP)
	if t<RUN_UP:
		distance_m = 0.5*SPEED/RUN_UP*t*t
	elif t>TRAVEL-RUN_UP:
		distance_m = EAST-WEST-0.5*SPEED/RUN_UP*(TRAVEL-t)*(TRAVEL-t)
	return WEST+distance_m if clock<half_cycle else EAST-distance_m

func place(seconds: float, route_s: float, dt: float, cabin: bool) -> void:
	var next := position_at(seconds)
	if next!=last_position or dt<=0.0:
		RenderingServer.global_shader_parameter_set("port_train_z",-next)
	train.position = Vector3(0,Bridge.RAIL,-next)
	if dt<=0 or seconds<last_time or seconds-last_time>dt*1.5:
		train.reset_physics_interpolation()
		strike.stop()
	elif absf(route_s-STATION)<155.0 and next!=last_position:
		var lo := minf(next,last_position)-JOINT
		var hi := maxf(next,last_position)-JOINT
		var index := wheelsets.bsearch(lo,false)
		if index<wheelsets.size() and wheelsets[index]<=hi:
			var pace := absf(next-last_position)/dt
			strike.volume_db = lerpf(-13.0,-5.0,clampf(pace/SPEED,0.0,1.0))-(4.5 if cabin else 0.0)
			strike.play()
	last_position = next
	last_time = seconds
