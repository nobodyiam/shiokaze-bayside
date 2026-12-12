extends Node3D
const Form=preload("res://coupe.gd")
const Car = preload("res://car.gd")
const PassSound = preload("res://traffic_sound.gd")
const RoadMotor = preload("res://traffic_powertrain.gd")
const Outline = preload("res://rail_contact.gd")
const FLEET_MASS := [1480.0,1830.0,7800.0] # saloon, wagon, loaded box truck, kg
const HALF_TRACK := [0.765,0.803,0.877]
const MODELS := [preload("res://assets/garage/saloon.glb"),
	preload("res://assets/garage/wagon.glb"), preload("res://assets/garage/freight.glb")]
const OPTIC := [Vector3(0.544,0.585,-2.212), Vector3(0.59,0.751,-2.493), Vector3(0.73,0.741,-3.991)]
# Centres of the rear lens faces and their emitting apertures. The freight
# pair spans the two round red inserts in each rear combination lamp.
const REAR_OPTIC := [Vector3(0.509,0.721,2.230),Vector3(0.743,0.866,2.489),Vector3(0.720,0.603,4.003)]
const LENS := [Vector4(0.408,0.135,0.36,0.158),Vector4(0.426,0.177,0.201,0.36),Vector4(0.322,0.189,0.213,0.101)]
const COAT := preload("res://shaders/fleet.gdshader")
const GLASS := preload("res://shaders/fleet_glass.gdshader")
const AXLES := [[-1.35,1.46],[-1.35,1.46],[-2.64,0.76,2.56]]
const ROLL_RADIUS := [0.322,0.343,0.380]
# Lateral acceleration in g and service deceleration in m/s². A loaded
# box truck enters a bend with more reserve than a passenger car.
const CORNER_RESERVE := [0.37,0.30,0.24]
const SERVICE_DECEL := [2.8,2.4,1.9]
const HEADWAY := [1.32,1.48,1.72]
# Route positions, lane (-1/0/1), m/s, type (sedan/van/truck).
# Two adjacent occupied lanes always leave a readable out. No lane changes in this demo.
const SCHEDULE=[
	[89.0,0,15.0,0],[132.0,-1,22.0,1],[176.0,1,25.0,0],
	[267.0,1,24.0,2],[280.0,0,23.0,0],[359.0,-1,34.0,0],
	[465.0,-1,26.0,1],[493.0,1,22.0,0],[546.0,0,27.0,2],
	[648.0,0,17.0,0],[674.0,-1,21.0,1],[798.0,1,33.0,0],
	[905.0,1,22.0,1],[948.0,0,25.0,1],[1060.0,-1,29.0,0],
	[1142.0,0,20.0,2],[1185.0,-1,29.0,0],[1278.0,1,26.0,0],
	[1407.0,1,22.0,2],[1429.0,0,29.0,0],[1510.0,-1,31.0,1],
	[1613.0,0,24.0,0],[1705.0,1,28.0,0],[1766.0,-1,25.0,1],
	[1894.0,0,24.0,0],[1948.0,1,28.0,2],[2070.0,1,22.0,0],
	[2084.0,-1,23.0,0],[2160.0,0,28.0,1]
]
# Chase traffic starts together at race time zero, independently of either driver.
# The box truck in the right lane reaches the tunnel alongside the rival.
const CHASE_SCHEDULE = [
	[150,-1,31,0], [218,0,36,1], [452,-1,37,0], [630,0,35,0],
	[835,-1,31,1], [1000,-1,30,0], [1030,0,37,0], [1350,1,44,2],
	[1720,0,34,1],
	[2250,-1,46,0], [2430,-1,38,1], [3010,1,32,0]
]
# Release in small groups. Similar cruise speeds preserve a passing lane
# through a group, with room to switch sides between groups. All stations
# are at the green light, not where the player will meet the cars.
const HARBOR_SCHEDULE = [
	[170,0,32,1], [320,-1,30,0], [595,1,31,2], [840,0,40,0],
	[1050,1,36,0], [1260,-1,37,1], [1490,0,32,2], [1850,1,40,0],
	[4100,-1,34,1], [5450,0,37,0], [6850,1,35,1], [8290,-1,39,0],
	[548,-1,31,0], [962,0,31,1], [1570,1,32,0], [1780,-1,32,0],
	[1930,0,34,1], [2180,1,30,2], [2240,-1,30,0], [2480,0,32,0],
	[2660,-1,32,1], [2830,1,31,0], [3000,0,32,0], [3170,1,32,1],
	[3450,-1,32,0], [3490,1,32,0], [3680,0,34,1], [3920,1,34,0],
	[4230,0,33,0], [4540,1,32,2], [4700,-1,33,0], [5020,1,32,0],
	[5190,0,32,1], [5560,-1,36,0], [5820,1,35,0], [6080,0,33,2],
	[6250,-1,34,0], [6570,0,36,1], [7030,-1,35,0], [7250,1,33,2],
	[7560,0,34,0], [7910,1,36,1], [8550,0,33,0], [8820,1,33,0]
]
# 17 lamp slots in the road, air and car shaders. Reserve five for racers.
const LIT_TRAFFIC := 12
var schedule: Array = SCHEDULE
var track:Node3D
var cursor:=0
var active:Array[Dictionary]=[]
var last_ear := Vector3.INF
var closed_glass := 0.0
var exterior_bus := -1
var glass_filter: AudioEffectHighShelfFilter
var retired: Array[Node3D] = []
var paint_palette=[Color("#76889d"),Color("#c1bfba"),Color("#5e7891"),Color("#765468"),Color("#847e71"),Color("#404e66")]
var dark:=Form.material(Color("#131923"),0.17,0.51)
var trim:=Form.material(Color("#a9b5b9"),0.49,0.45)
var truck := ShaderMaterial.new()
var coachwork: Array[ArrayMesh] = []
var bumpers: Array[PackedVector2Array] = []
var impact := preload("res://fleet_impact.gd").new()
var contact_patch := Vector2.ZERO
var contact_hit := 0.0
var contact_rub := 0.0
var contact_slide := 0.0
var impact_load := Vector2.ZERO # leftward and forward accelerations at the shell
var panes: Array[ArrayMesh] = []
var glazing: Array[ShaderMaterial] = []
var cargo: ArrayMesh
var finish: ShaderMaterial
var contacts: Array[ShaderMaterial] = []
var racers: Array[Car] = []
var driver_x := 0.0
var returned_light := false
var frames := PackedVector4Array()
var optics := PackedVector4Array()
var lens_sizes := PackedVector4Array()
var hulls := PackedVector4Array()
var tails := PackedVector4Array()
var shadow_poses := PackedVector4Array()

func _ready()->void:
	exterior_bus = AudioServer.get_bus_index(PassSound.BUS)
	if exterior_bus>=0:
		glass_filter = AudioServer.get_bus_effect(exterior_bus,0)
	set_process(false)
	truck.shader = preload("res://shaders/van_aluminium.gdshader")
	truck.set_shader_parameter("vinyl",preload("res://assets/harbor/delivery-vinyl.png"))
	frames.resize(LIT_TRAFFIC+Car.GARAGE.size())
	lens_sizes.resize(frames.size())
	optics.resize(frames.size())
	tails.resize(frames.size())
	shadow_poses.resize(frames.size())
	hulls.resize(frames.size())
	cargo = _cargo_mesh()
	for kind in MODELS.size():
		var source := (MODELS[kind] as PackedScene).instantiate()
		coachwork.append(source.get_node("Shell").mesh)
		var points := PackedVector2Array()
		Outline.append_bumper_points(points,coachwork[-1],Transform3D.IDENTITY)
		if kind==2: Outline.append_bumper_points(points,cargo,Transform3D.IDENTITY)
		var hull := Geometry2D.convex_hull(points)
		hull.resize(hull.size()-1)
		bumpers.append(hull)
		panes.append(source.get_node("Windows").mesh)
		source.free()
	for kind in AXLES.size():
		var contact := ShaderMaterial.new()
		contact.shader = preload("res://shaders/contact.gdshader")
		contact.set_shader_parameter("front",Vector2(HALF_TRACK[kind],AXLES[kind][0]))
		contact.set_shader_parameter("rear",Vector2(HALF_TRACK[kind],AXLES[kind][-1]))
		if AXLES[kind].size()==3:
			contact.set_shader_parameter("middle",Vector2(HALF_TRACK[kind],AXLES[kind][1]))
		contacts.append(contact)

func reset(start:float, chase:bool=false, empty_road := false)->void:
	last_ear = Vector3.INF
	contact_patch = Vector2.ZERO
	contact_hit = 0.0
	contact_rub = 0.0
	contact_slide = 0.0
	impact_load = Vector2.ZERO
	_fit_glass(0.0)
	schedule = CHASE_SCHEDULE if chase else SCHEDULE
	set_process(track.course_id=="harbor")
	if track.course_id == "harbor":
		schedule = [] if empty_road else HARBOR_SCHEDULE
	finish = _coat(COAT)
	finish.set_shader_parameter("vinyl",truck.get_shader_parameter("vinyl"))
	finish.set_shader_parameter("casing_stamp",preload("res://assets/garage/freight-sidewall.png"))
	# All windows of one model use the same material. Leave the limited
	# GLES instance buffer for moving wheels, brake lights and suspension.
	glazing.clear()
	for kind in MODELS.size():
		var glass := _coat(GLASS)
		glass.set_shader_parameter("drops",preload("res://assets/garage/water-beads.png"))
		glass.set_shader_parameter("kind",kind)
		glazing.append(glass)
	finish.set_shader_parameter("plates",preload("res://assets/garage/registrations.png"))
	for row in active:
		retired.append(row.node)
	# A new course may cache its lights before the next deferred deletion.
	for vehicle in retired:
		remove_child(vehicle)
		vehicle.queue_free()
	retired.clear()
	active.clear()
	cursor=0
	while not track.is_circuit and cursor<schedule.size() and float(schedule[cursor][0])<start-20.0:
		cursor+=1
	_spawn_until(INF if chase or track.course_id=="harbor" else start)
	if track.is_circuit: align_fleet(start)

func align_fleet(station: float) -> void:
	for row in active:
		var shift: float = roundf((station-float(row.s))/track.length)*track.length
		if shift==0.0: continue
		var was_behind: bool = row.s<station
		row.s += shift
		row.previous.y += shift
		if was_behind and row.s>station:
			row.bad = false
			row.counted = false
			row.closest = INF

func _coat(shader: Shader) -> ShaderMaterial:
	if track.course_id=="harbor":
		var coat: ShaderMaterial = track.coat_material(shader)
		coat.set_shader_parameter("coastal",true)
		coat.set_shader_parameter("travel_m",0.30)
		return coat
	var plain := ShaderMaterial.new()
	plain.shader = shader
	return plain

func _spawn_until(s:float)->void:
	while cursor<schedule.size() and float(schedule[cursor][0])-s<197.0:
		var r:Array=schedule[cursor]
		var car:=Node3D.new()
		add_child(car)
		var body := _build(car,int(r[3]),cursor)
		var is_heavy:bool=int(r[3])==2
		var motor := RoadMotor.new(int(r[3]),ROLL_RADIUS[int(r[3])],float(r[2]),
				PassSound.DIESEL.get_length() if is_heavy else PassSound.CAR.get_length(),cursor)
		var row:Dictionary={
			"powertrain":motor,
			"wheel_travel": fposmod(float(r[0]),TAU*ROLL_RADIUS[int(r[3])]), "rubber_film": 0.0,
			"slot":cursor, "height":preload("res://vehicle_wake.gd").ROOFS[int(r[3])], "rear":Vector2(HALF_TRACK[r[3]],AXLES[r[3]][-1]), "front_z":AXLES[r[3]][0],
			"s":float(r[0]), "x":float(r[1])*track.LANE_WIDTH, "speed":float(r[2]), "cruise":float(r[2]), "node":car, "body":body, "braking":0.0,
			"previous":Vector2(float(r[1])*track.LANE_WIDTH,float(r[0])), "side_speed":0.0, "yaw":0.0, "spin":0.0, "contact_hold":0.0,
			"sprung":car.get_node("Sprung"), "tilt":Vector2.ZERO, "tilt_speed":Vector2.ZERO,
			"pace_timer":0.0, "bend_pace":float(r[2]), "road_car":{"top":float(r[2]),"grip":4.3},
			"accel":0.0, "pedal":false,
			"w":1.05 if is_heavy else (0.90 if int(r[3])==1 else 0.84),
			"l":4.05 if is_heavy else (2.54 if int(r[3])==1 else 2.26),
			"bad":false, "counted":false,"closest":INF
		}
		active.append(row)
		_position(row)
		car.reset_physics_interpolation()
		cursor+=1

func tick(dt:float,s:float,player := Vector3.INF)->void:
	_spawn_until(s)
	if track.is_circuit: align_fleet(s)
	var order:=active.duplicate()
	order.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return float(a["s"])>float(b["s"]))
	var leaders:Dictionary={}
	if track.is_circuit:
		# The frontmost car sees the rearmost car in its lane one lap ahead.
		for row in order:
			leaders[int(schedule[row.slot][1])] = row
	for row in order:
		row.previous = Vector2(row.x,row.s)
		var lane := int(schedule[row.slot][1])
		if row.side_speed!=0.0 or row.spin!=0.0 or row.yaw!=0.0 or row.x!=lane*track.LANE_WIDTH:
			_recover_lane(row,lane,dt)
		var kind := int(schedule[row.slot][3])
		var port: bool = track.course_id=="harbor"
		var speed: float = row.speed
		var desire := move_toward(speed,float(row.cruise),dt*1.7)
		var metric: float = track.metres_per_station(row.s,row.x)
		var safe_end := INF
		var follow := INF
		if leaders.has(lane):
			var lead:Dictionary=leaders[lane]
			safe_end=float(lead.s)-float(lead.l)-float(row.l)-5.0
			if track.is_circuit and (float(lead.s)<float(row.s) or lead.slot==row.slot): safe_end += track.length
			follow = _following_accel((safe_end-row.s)*metric,lead.speed,speed,kind)
		if port:
			follow = minf(follow,_racer_ahead(row,player,0,metric,kind))
			for index in range(1,racers.size()):
				var other = racers[index]
				follow = minf(follow,_racer_ahead(row,Vector3(other.s,other.x,other.pace),index,metric,kind))
			desire = _drive_pedals(row,kind,follow,dt)
		var next := minf(float(row.s)+desire*dt/metric,maxf(float(row.s),safe_end))
		desire = (next-float(row.s))*metric/dt
		var acceleration := (desire-speed)/dt
		var load := Vector2.ZERO
		var service := -acceleration
		var grade:float = track.vertical_profile(row.s).y
		var thrust := acceleration+9.81*grade/sqrt(1.0+grade*grade)
		row.powertrain.advance(dt,desire,thrust)
		if port:
			# Remove free coasting and the longitudinal component of gravity
			# before deciding whether the driver's service brake is engaged.
			service = -thrust-(0.16+0.00023*speed*speed)
			var bank:float = track.bank_at(row.s)
			var lateral:float = track.curvature_at(row.s)/metric*desire*desire*cos(bank)-9.81*sin(bank)
			var compliance := 0.0065 if kind==2 else (0.0082 if kind==1 else 0.0056)
			load = Vector2(thrust*0.0048,-lateral*compliance).clamp(Vector2(-0.066,-0.079),Vector2(0.055,0.079))
		if load.length_squared()>0.00000001 or row.tilt_speed!=Vector2.ZERO or row.tilt!=Vector2.ZERO:
			_settle(row,dt,load)
		_stop_lamps(row,service,port and desire<0.3 and follow<0.35,dt)
		row["speed"]=desire
		row["s"]=next
		# Lane distance differs from centreline station in a banked turn.
		# Keep angular phase when the circuit rebases the station by a lap.
		row.wheel_travel = fposmod(row.wheel_travel+desire*dt,TAU*ROLL_RADIUS[int(schedule[row.slot][3])])
		if int(schedule[row.slot][3])==2 and track.course_id=="harbor":
			var film: float = track.weather.road_film(next,track)
			var roll := desire*dt
			var wet := lerpf(row.rubber_film,film,1.0-exp(-roll/(4.8 if film>row.rubber_film else 22.0)))
			if absf(wet-row.rubber_film)>0.0001:
				row.rubber_film = wet
				row.body.set_instance_shader_parameter("rubber_film",wet)
		leaders[lane]=row
	# Keep following harbour traffic past the mirror's far plane, even if
	# the driver switches into the seat several seconds after passing.
	var behind := preload("res://s30_rearview.gd").RANGE+60.0 if track.course_id=="harbor" else 26.0
	for i in range(active.size()-1,-1,-1):
		var row:=active[i]
		if not track.is_circuit and (row["s"]<s-behind or row["s"]>track.length-2.0):
			if track.course_id=="harbor":
				# The port has a fixed fleet. Retain its GPU instances until
				# the race ends so releasing an overtaken car cannot stall a draw.
				row.node.hide()
				retired.append(row.node)
			else:
				row.node.queue_free()
			active.remove_at(i)
		else:
			_position(row)

func _recover_lane(row: Dictionary, lane: int, dt: float) -> void:
	var offset: float = lane*track.LANE_WIDTH-row.x
	row.side_speed += clampf(2.4*offset-2.85*row.side_speed,-5.5,5.5)*dt
	row.x += row.side_speed*dt
	row.spin += clampf(-8.5*row.yaw-3.8*row.spin,-4.5,4.5)*dt
	row.yaw += row.spin*dt
	_inside_barrier(row)
	if absf(offset)+absf(row.side_speed)+absf(row.yaw)+absf(row.spin)<0.002:
		row.x = lane*track.LANE_WIDTH
		row.yaw = 0.0
		row.spin = 0.0
		row.side_speed = 0.0

func _inside_barrier(row: Dictionary) -> void:
	var side := signf(row.x)
	var reach := absf(cos(row.yaw))*float(row.w)+absf(sin(row.yaw))*float(row.l)
	if absf(row.x)+reach<5.9: return
	var limit: float = track.barrier_face(row.s,side)-reach
	if absf(row.x)>limit:
		row.x = side*limit
		row.side_speed = side*minf(0.0,side*row.side_speed)

static func _following_accel(clearance: float, lead_speed: float, speed: float, kind: int) -> float:
	# Clearance is bumper-to-bumper distance beyond a five-metre standstill
	# gap. Match the leader's speed with a time headway as the gap closes.
	return 0.26*(clearance-HEADWAY[kind]*speed)+0.96*(lead_speed-speed)

func _racer_ahead(row: Dictionary, racer: Vector3, index: int, metric: float, kind: int) -> float:
	if not racer.is_finite(): return INF
	var distance:float = racer.x-row.s
	if track.is_circuit: distance = fposmod(distance,track.length)
	if distance<=0.0 or distance>260.0: return INF
	var size:Vector3 = racers[index].spec.size
	if absf(racer.y-row.x)>row.w+0.5*size.x: return INF
	return _following_accel(distance*metric-0.5*size.z-row.l-5.0,racer.z,row.speed,kind)

func _drive_pedals(row: Dictionary, kind: int, following: float, dt: float) -> float:
	row.pace_timer -= dt
	if row.pace_timer<=0.0:
		row.road_car.top = row.cruise
		var ahead:float = row.s+0.65*row.speed
		row.bend_pace = track.approach_pace(ahead,row.road_car,CORNER_RESERVE[kind],SERVICE_DECEL[kind],row.x)
		row.pace_timer += 0.18+0.014*posmod(row.slot,5)
	var request := minf(following,1.8*(float(row.bend_pace)-float(row.speed)))
	var target := clampf(request,-6.8,1.7 if kind!=2 else 1.1)
	var rate := 15.0 if following< -3.0 else 5.2
	row.accel = move_toward(row.accel,target,rate*dt)
	return maxf(0.0,float(row.speed)+float(row.accel)*dt)

func _stop_lamps(row: Dictionary, service: float, holding: bool, dt: float) -> void:
	row.pedal = holding or service>(0.12 if row.pedal else 0.36)
	var target := float(row.pedal)
	var lamp := lerpf(row.braking,target,1.0-exp(-dt*(24.0 if row.pedal else 13.0)))
	if absf(lamp-target)<0.001: lamp = target
	if lamp==row.braking: return
	row.braking = lamp
	row.body.set_instance_shader_parameter("braking",lamp)
	if row.body.get_child_count()>0:
		row.body.get_child(0).set_instance_shader_parameter("braking",lamp)

func _settle(row: Dictionary, dt: float, load: Vector2) -> void:
	var hz := 1.65 if int(schedule[row.slot][3])==2 else 1.95
	var omega := TAU*hz
	row.tilt_speed -= dt*(omega*omega*(row.tilt-load)+1.1*omega*row.tilt_speed)
	row.tilt += row.tilt_speed*dt
	if load.length_squared()<0.00000001 and row.tilt.length_squared()+row.tilt_speed.length_squared()<0.0000006:
		row.tilt = Vector2.ZERO
		row.tilt_speed = Vector2.ZERO
	show_suspension(row)

func show_suspension(row: Dictionary) -> void:
	var axes := Basis.from_euler(Vector3(row.tilt.x,0,row.tilt.y))
	var pivot := Vector3(0,0.43,0)
	row.sprung.transform = Transform3D(axes,pivot-axes*pivot)
	row.body.set_instance_shader_parameter("impact_tilt",row.tilt)
	if row.body.get_child_count()>0: row.body.get_child(0).transform = row.sprung.transform

func preview_traffic(seconds: float) -> void:
	# Warm up moving materials at their approximate stations without advancing the race.
	for row in active:
		_position(row,seconds)

func listen(ear: Vector3, fallback_velocity: Vector3, cabin: bool, clock: float, dt: float, running: bool) -> void:
	var velocity := fallback_velocity
	if last_ear.is_finite() and dt>0.0:
		var travel := ear-last_ear
		if travel.length_squared()<pow(128.0*dt,2):
			velocity = travel/dt
	last_ear = ear
	var closed := float(cabin)
	if dt>0.0: closed = move_toward(closed_glass,closed,dt*7.0)
	if closed!=closed_glass: _fit_glass(closed)
	for row in active:
		var emitter := row.get("emitter") as PassSound
		if not running or ear.distance_squared_to(row.node.global_position)>=pow(PassSound.RANGE+row.l,2):
			if emitter: emitter.silence()
			continue
		if emitter==null:
			emitter = PassSound.new()
			row.node.add_child(emitter)
			var kind := int(schedule[row.slot][3])
			emitter.mount(kind,AXLES[kind],HALF_TRACK[kind])
			row.emitter = emitter
		emitter.drive(ear,velocity,track,row,clock)

func _fit_glass(closed: float) -> void:
	closed_glass = closed
	if glass_filter:
		glass_filter.gain = db_to_linear(-14.0*closed)
		AudioServer.set_bus_volume_db(exterior_bus,-4.0*closed)

func _position(row:Dictionary, preview_seconds := 0.0)->void:
	var n:Node3D=row["node"]
	var station: float = row["s"]+preview_seconds*row["speed"]
	n.position=track.point(station,row["x"],0.02)
	n.basis=track.road_basis(station,row["x"])
	if row.yaw!=0.0: n.basis = n.basis*Basis(Vector3.UP,-row.yaw)
	row.body.set_instance_shader_parameter("odometer",Vector4(row.wheel_travel+preview_seconds*row.speed,row.speed,n.position.x,n.position.z))

func _process(_dt:float)->void:
	if track.course_id!="harbor":
		return
	var camera := get_viewport().get_camera_3d()
	var count := 0
	# The shader only visits 80 m of road plus 52 m of projection. Use
	# interpolated poses in both the driver's eye and the rear view.
	var nearby: Array[Dictionary] = []
	if camera:
		var eye := camera.global_position
		for row in active:
			if row.node.is_visible_in_tree() and eye.distance_squared_to(row.node.global_position)<=144.0*144.0:
				nearby.append(row)
		if nearby.size()>LIT_TRAFFIC:
			nearby.sort_custom(func(a,b): return eye.distance_squared_to(a.node.global_position)<eye.distance_squared_to(b.node.global_position))
			nearby.resize(LIT_TRAFFIC)
	for row in nearby:
		var car: Node3D = row.node
		var sprung: Node3D = row.sprung
		var pose := sprung.get_global_transform_interpolated() if car.is_physics_interpolated_and_enabled() else sprung.global_transform
		var kind := int(schedule[row.slot][3])
		var lamp: Vector3 = OPTIC[kind]
		var rear: Vector3 = REAR_OPTIC[kind]
		var across := Vector2(pose.basis.x.x,pose.basis.x.z).normalized()
		frames[count] = Vector4(pose.origin.x,pose.origin.z,across.x,across.y)
		optics[count] = Vector4(-lamp.z,lamp.x,(pose*Vector3(0,lamp.y,lamp.z)).y,row.braking)
		hulls[count] = Vector4(row.w,row.l,row.x,0)
		tails[count] = Vector4(rear.x,(pose*Vector3(0,rear.y,rear.z)).y,rear.z,0)
		lens_sizes[count] = LENS[kind]
		shadow_poses[count] = Vector4(pose.basis.x.y,pose.basis.z.y,pose.origin.y,3+int(schedule[row.slot][3]))
		count += 1
	# The player occupies the last slot. The coating shader stops before
	# that slot, while the road can see the player's own lamps from outside.
	var player := -1
	for index in range(racers.size()-1,-1,-1):
		var car := racers[index]
		if not camera or not car.is_visible_in_tree() or camera.global_position.distance_squared_to(car.global_position)>144.0*144.0:
			continue
		var body := car.coachwork
		var pose := body.get_global_transform_interpolated() if body.is_physics_interpolated_and_enabled() else body.global_transform
		var across := Vector2(pose.basis.x.x,pose.basis.x.z).normalized()
		var size: Vector3 = car.spec.size
		var head: Vector3 = car.spec.head
		var stop: Vector3 = car.spec.stop
		if index==0:
			player = count
		frames[count] = Vector4(pose.origin.x,pose.origin.z,across.x,across.y)
		hulls[count] = Vector4(size.x*0.5,size.z*0.5,driver_x if index==0 else float(car.get("x")),0)
		optics[count] = Vector4(-head.z,head.x,(pose*Vector3(0,head.y,head.z)).y,car.filament)
		shadow_poses[count] = Vector4(pose.basis.x.y,pose.basis.z.y,pose.origin.y,car.spec.shadow)
		lens_sizes[count] = car.spec.lens
		tails[count] = Vector4(stop.x,(pose*Vector3(0,stop.y,stop.z)).y,stop.z,1.0 if index==0 else 0.0)
		count += 1
	# A record ghost never blocks a lamp.
	var following := false
	for i in count:
		var blocked := 0
		for j in count:
			if i==j:
				continue
			var delta := frames[j]-frames[i]
			if delta.x*delta.x+delta.y*delta.y < 57.0*57.0:
				blocked |= 1<<j
				if j==player and delta.x*frames[i].w-delta.y*frames[i].z>0.0:
					following = true
		hulls[i].w = float(blocked)
	var seated := player>=0 and racers[0].coachwork.layers==0
	var lit := count-1 if seated else count
	track.pavement.set_shader_parameter("fleet_size",lit)
	# The player's own headlamps use the dipped-beam depth maps in the air.
	var air: ShaderMaterial = track.weather.airborne.material
	air.set_shader_parameter("fleet_size",count)
	air.set_shader_parameter("driver_slot",player)
	track.pavement.set_shader_parameter("mast_count",count)
	if count>0:
		_publish_lamps(air)
		air.set_shader_parameter("fleet_tail",tails)
		_publish_lamps(track.pavement)
		track.pavement.set_shader_parameter("fleet_tail",tails)
		track.pavement.set_shader_parameter("mast_casters",shadow_poses)
		track.pavement.set_shader_parameter("fleet_lens",lens_sizes)
	if following and not seated:
		_return_lamps(player)
	elif returned_light:
		_return_lamps(0)

func _publish_lamps(material: ShaderMaterial) -> void:
	material.set_shader_parameter("fleet_frame",frames)
	material.set_shader_parameter("fleet_optics",optics)
	material.set_shader_parameter("fleet_hull",hulls)

func _return_lamps(count:int) -> void:
	returned_light = count>0
	for surface in racers[0].lamp_receivers:
		surface.set_shader_parameter("fleet_size",count)
		if count>0:
			_publish_lamps(surface)

func check(proposal: Vector2, previous: Vector2, motion: Vector2, angle: float, spin: float, shell: Outline, dt: float) -> Dictionary:
	var res := {"x":proposal.x,"s":proposal.y,"motion":motion,"yaw_kick":0.0,"pass_side":0.0,"hits":0,"near":0,"pass":0}
	var decay := exp(-dt*20.0)
	impact_load *= decay
	contact_rub *= exp(-dt*26.0)
	contact_hit = 0.0
	for row in active:
		var dist: float = row.s-res.s
		var across: float = res.x-row.x
		var start_dist: float = row.previous.y-previous.y
		var start_across: float = previous.x-row.previous.x
		var broad: float = row.l+shell.radius+0.9
		if minf(start_dist,dist)<broad and maxf(start_dist,dist)> -broad:
			var width := 0.0
			var cs := cos(angle)
			var sn := sin(angle)
			var side := 1.0 if across<0.0 else -1.0
			for p in shell.hull:
				width = maxf(width,side*(p.x*cs+p.y*sn))
			var gap := absf(across)-width-float(row.w)
			row.closest = minf(row.closest,gap)
			var side_broad: float = width+row.w+absf(sin(row.yaw))*row.l+0.30
			if minf(start_across,across)<side_broad and maxf(start_across,across)> -side_broad:
				_touch(row,res,previous,angle,spin+float(res.yaw_kick),shell,dt)
		row.contact_hold = maxf(0.0,row.contact_hold-dt)
		if not row.counted and dist< -broad:
			row.counted = true
			if not row.bad and is_finite(row.closest):
				res.pass += 1
				if row.closest<=0.63:
					res.near += 1
					res.pass_side = -signf(across)
	return res

func _touch(row: Dictionary, result: Dictionary, previous: Vector2, angle: float, spin: float, shell: Outline, dt: float) -> void:
	var road: Basis = track.road_basis(row.s,row.x)
	var player_at: Vector3 = track.point(result.s,result.x)-track.point(row.s,row.x)
	var prior_at: Vector3 = track.point(previous.y,previous.x)-track.point(row.previous.y,row.previous.x)
	var offset := Vector2(road.x.dot(player_at),-road.z.dot(player_at))
	var travel := offset-Vector2(road.x.dot(prior_at),-road.z.dot(prior_at))
	var bearing := angle_difference(track.heading_at(row.s),track.heading_at(result.s))
	var local_angle := angle-bearing
	var kind := int(schedule[row.slot][3])
	if not impact.find(shell.hull,local_angle,bumpers[kind],row.yaw,offset,travel,shell.cg,dt):
		return
	var other_mass: float = FLEET_MASS[kind]
	var other_inertia: float = other_mass*(float(row.l)*row.l+float(row.w)*row.w)/3.0
	var inertia := shell.mass*shell.yaw_inertia
	var player_v: Vector2 = result.motion.rotated(bearing)
	impact.solve(player_v,spin,Vector2(row.side_speed,row.speed),row.spin,shell.mass,inertia,other_mass,other_inertia)
	var share := other_mass/(shell.mass+other_mass)
	var correction := impact.normal*(impact.depth+0.0002)
	var move_player := (share*correction).rotated(-bearing)
	result.x += move_player.x
	result.s += move_player.y/track.metres_per_station(result.s,result.x)
	row.x -= (1.0-share)*correction.x
	row.s -= (1.0-share)*correction.y/track.metres_per_station(row.s,row.x)
	var kick := (impact.impulse/shell.mass).rotated(-bearing)
	result.motion += kick
	result.yaw_kick += (impact.player_arm.y*impact.impulse.x-impact.player_arm.x*impact.impulse.y)/inertia
	row.speed = maxf(0.0,row.speed-impact.impulse.y/other_mass)
	row.side_speed -= impact.impulse.x/other_mass
	row.spin -= (impact.other_arm.y*impact.impulse.x-impact.other_arm.x*impact.impulse.y)/other_inertia
	# A bumper loads below the sprung centre of mass. Pitch and roll
	# recover independently of yaw, with the tyres left on the road.
	var other_kick := (-impact.impulse/other_mass).rotated(row.yaw)
	row.tilt_speed += Vector2(other_kick.y*0.26/(other_inertia/other_mass),other_kick.x*0.29/(float(row.w)*row.w))
	row.tilt_speed = row.tilt_speed.clamp(Vector2(-1.22,-1.55),Vector2(1.22,1.55))
	_inside_barrier(row)
	_position(row)
	row.bad = true
	var strength := impact.normal_impulse/shell.mass
	var onset := smoothstep(0.08,9.0,strength) if row.contact_hold<=0.0 else 0.0
	if row.contact_hold<=0.0:
		result.hits += 1
	row.contact_hold = 0.14
	var rub := smoothstep(0.65,110.0,impact.rubbing_work/(shell.mass*dt))*(1.0-exp(-dt*26.0))
	if onset>contact_hit or rub>0.0:
		contact_patch = impact.player_arm.rotated(local_angle)+Vector2(0,shell.cg)
		contact_slide = impact.sliding_speed
	contact_hit = maxf(contact_hit,onset)
	contact_rub = minf(1.0,contact_rub+rub)
	impact_load += Vector2(-kick.x,kick.y)*(1.0-exp(-dt*20.0))/dt

func _build(n:Node3D,kind:int,index:int) -> MeshInstance3D:
	var l:=2.20 if kind==0 else (2.50 if kind==1 else 3.92)
	var width: float = HALF_TRACK[kind]
	var shad:=PlaneMesh.new()
	shad.size=Vector2(width*2.7,l*2.2)
	var shadow := Form.put(n,shad,Vector3(0,-0.005,0),contacts[kind])
	shadow.layers = 2
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := _piece(n,coachwork[kind],finish,index)
	var pigment: Color = paint_palette[index%paint_palette.size()]
	body.set_instance_shader_parameter("model_paint",Vector4(pigment.r,pigment.g,pigment.b,kind))
	var sprung := Node3D.new()
	sprung.name = "Sprung"
	n.add_child(sprung)
	var windows := Form.put(sprung,panes[kind],Vector3.ZERO,glazing[kind])
	windows.layers = body.layers
	windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind==2:
		_piece(body,cargo,truck,index)
	if track.course_id=="harbor":
		var lamps := preload("res://port_glow.gd").new()
		for side in [-1,1]:
			lamps.add(OPTIC[kind]*Vector3(side,1,1),Color("#ffe8c1"),0.13)
		lamps.mount(sprung,2|Car.Rearview.TRAFFIC_LAYER,true)
	return body

func _piece(parent:Node3D, mesh:ArrayMesh, coat:ShaderMaterial, index:int) -> MeshInstance3D:
	var part := Form.put(parent,mesh,Vector3.ZERO,coat)
	part.layers |= Car.VEHICLE_LAYER|Car.Rearview.TRAFFIC_LAYER
	part.add_to_group("port_lamp_occluder")
	part.set_instance_shader_parameter("fleet_plate",index%8)
	return part

func _cargo_mesh() -> ArrayMesh:
	var n := Node3D.new()
	Form.box(n,Vector3(0,1.63,.90),Vector3(2.07,2.15,5.82),truck)
	var door_face := 0.90+5.82*0.5
	for x in [-1.0,1.0]:
		Form.box(n,Vector3(x,1.60,door_face+.003),Vector3(.026,2.1,.029),trim)
	for y in [.81,2.58]:
		Form.box(n,Vector3(0,y,door_face+.003),Vector3(2.05,.043,.033),trim)
	Form.box(n,Vector3(0,1.64,door_face+0.003),Vector3(0.031,2.1,0.031),dark)
	for edge: float in [-1.0,1.0]:
		var bar_x := edge*0.58
		Form.cyl(n,Vector3(bar_x,1.63,door_face+0.035),0.018,1.94,trim,10)
		Form.box(n,Vector3(bar_x+0.068,1.13,door_face+0.057),Vector3(0.17,0.037,0.043),dark)
		for height in [0.85,1.58,2.42]:
			Form.box(n,Vector3(edge*0.929,height,door_face+0.028),Vector3(0.17,0.066,0.045),trim)
		for height in [0.606,2.69]:
			Form.box(n,Vector3(edge*1.038,height,0.90),Vector3(0.038,0.058,5.84),trim)
	# Leave room for the tandem fenders beneath the deck.
	for piece: Node3D in n.get_children():
		piece.position.y += 0.30
	Form.box(n,Vector3(0,0.62,0.83),Vector3(1.424,0.477,6.036),dark)
	Form.box(n,Vector3(0,0.790,3.756),Vector3(2.06,0.151,0.202),dark)
	# The silencer hangs next to the chassis. Its left-facing tip is the
	# acoustic source when the driver's window passes the rear of the cab.
	var mouth:Vector3 = PassSound.OUTLETS[2]
	var silencer := Form.cyl(n,Vector3(-0.74,0.42,-1.62),0.137,0.76,trim,24)
	silencer.rotation.x = PI/2
	var pipe := Form.cyl(n,mouth+Vector3.RIGHT*0.132,0.055,0.264,trim,24)
	pipe.rotation.z = PI/2
	(pipe.mesh as CylinderMesh).cap_top = false
	var throat := Form.cyl(n,mouth+Vector3.RIGHT*0.032,0.052,0.009,dark,24)
	throat.rotation.z = PI/2
	_freight_lights(n)

	# Encode the alloy and black hardware in UV to render the cargo in
	# a single draw and reuse the exact silhouette in the lamp depth maps.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece: MeshInstance3D in n.get_children():
		var material := piece.material_override
		surface.set_uv(Vector2(0 if material==truck else (1 if material==trim else 2),0))
		var data := piece.mesh.surface_get_arrays(0)
		for index: int in data[Mesh.ARRAY_INDEX]:
			surface.set_normal(piece.basis*data[Mesh.ARRAY_NORMAL][index])
			surface.add_vertex(piece.transform*data[Mesh.ARRAY_VERTEX][index])
	surface.index()
	n.free()
	return surface.commit()

func _freight_lights(n: Node3D) -> void:
	# Door sill, rear combination lamps, plate and underrun bar all sit
	# outside the chassis. Keep them within the existing bumper footprint.
	Form.box(n,Vector3(0,0.61,3.865),Vector3(2.07,0.25,0.14),dark)
	Form.box(n,Vector3(0,0.746,3.874),Vector3(2.10,0.038,0.16),trim)
	Form.box(n,Vector3(0,0.378,3.940),Vector3(1.98,0.10,0.104),trim)
	for end: float in [-1.0,1.0]:
		Form.box(n,Vector3(0,0.602,3.966 if end>0.0 else -4.003),Vector3(0.354,0.177,0.084),truck)
	for side: float in [-1.0,1.0]:
		Form.box(n,Vector3(side*0.72,0.603,3.945),Vector3(0.48,0.174,0.056),trim)
		Form.box(n,Vector3(side*0.72,0.603,3.977),Vector3(0.46,0.156,0.016),dark)
		for x in [0.66,0.78]:
			Form.cyl(n,Vector3(side*x,0.603,3.991),0.054,0.025,truck,20).rotation.x=PI/2
		Form.box(n,Vector3(side*0.895,0.602,3.988),Vector3(0.082,0.108,0.018),truck)
		Form.box(n,Vector3(side*0.55,0.602,3.988),Vector3(0.065,0.103,0.018),truck)
		Form.box(n,Vector3(side*0.917,2.958,3.834),Vector3(0.104,0.040,0.035),truck)
		Form.box(n,Vector3(side*0.60,0.428,3.896),Vector3(0.14,0.19,0.07),dark)
		Form.box(n,Vector3(side*0.889,0.340,2.994),Vector3(0.326,0.523,0.030),dark)
		for z in [-1.82,0.01,1.73,3.64]:
			Form.box(n,Vector3(side*1.061,0.908,z),Vector3(0.035,0.047,0.100),truck)
		for height in [0.322,0.448]:
			Form.box(n,Vector3(side*1.01,height,-0.846),Vector3(0.072,0.048,2.05),trim)

# A physical traffic car is shared, but each driver has their own pass and contact history.
func check_driver(history: Dictionary, proposal: Vector2, previous: Vector2, motion: Vector2,
		angle: float, spin: float, shell: Outline, dt: float) -> Dictionary:
	for row in active:
		var gap: float = row.s-previous.y
		var record: Array = history.get(row.slot,[false,false,INF,0.0,gap])
		if gap-record[4]>track.length*0.5: record = [false,false,INF,0.0,gap]
		row.bad = record[0]
		row.counted = record[1]
		row.closest = record[2]
		row.contact_hold = record[3]
	var result := check(proposal,previous,motion,angle,spin,shell,dt)
	for row in active:
		history[row.slot] = [row.bad,row.counted,row.closest,row.contact_hold,row.s-proposal.y]
	return result
