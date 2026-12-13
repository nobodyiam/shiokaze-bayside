extends "res://car.gd"
## The rival drives through the same traffic as the player. Position is never set
## from the player's progress; opportunities depend on speed and free space.
const DIFFICULTIES := ["Beginner","Intermediate","Advanced"]
const GRID_ROW_SPACING := 7.0
const POWER := [0.84,1.0,1.12]
const STRAIGHT_ADJUST := [-4.0,0.0,0.50]
const CORNER_ADJUST := [-6.0,0.0,1.15]
const PASS_DELAY := [1.08,0.76,0.48]
const ATTACK_DELAY := [0.85,0.54,0.27]
var tag := Label3D.new()
var car_index := -1
var in_port := false
var moonlit := false
var level := 0
var straight_speed := 0.0
var corner_speed := 0.0
var acceleration := 0.0
var body_gap := 4.3
var circuit_base := 0.0
var s := 0.0
var race_station: float:
	get: return circuit_base+s
var x := 0.0
var pace := 0.0
var target_lane := 1
var blocked_for := 0.0
var finish_time := -1.0
var previous_s := 0.0
var touching := false
var contact_cooldown := 0.0
enum Order { AHEAD, BEHIND, RECLAIMED }
var order := Order.AHEAD
const Exhaust = preload("res://exhaust_recordings.gd")
var exhaust := AudioStreamPlayer3D.new()
var exhaust_blend := Vector2.ZERO
var gearbox := preload("res://drivetrain.gd").new()

func _ready() -> void:
	tag.font_size = 25
	tag.outline_size = 6
	tag.fixed_size = true
	tag.pixel_size = 0.0012
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color("#ffbd79")
	tag.position.y = 2.15
	tag.layers = 32 # Race information belongs only in the primary view.
	add_child(tag)
	exhaust.unit_size = 5.0
	exhaust.max_distance = 140.0
	exhaust.max_db = -6.0
	exhaust.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	exhaust.bus = preload("res://traffic_sound.gd").BUS
	add_child(exhaust)
	visibility_changed.connect(_visibility_changed)

func _visibility_changed() -> void:
	if not is_visible_in_tree():
		exhaust.stop()

func start(track, start_s: float, model_index: int, difficulty: int, player_spec: Dictionary, audible := true, grid_slot := 0, setup := {}) -> void:
	var harbor: bool = track.course_id=="harbor"
	var moon: bool = harbor and track.weather.after_dark
	var change_voice := model_index!=car_index or exhaust.stream==null
	if model_index != car_index or in_port!=harbor or moonlit!=moon:
		pick(model_index)
		# The port materials capture the chosen enamel and wheel finish.
		if not setup.is_empty(): apply_setup(setup)
		car_index = model_index
		in_port = harbor
		moonlit = moon
		if in_port:
			_mount_lamp_returns(track)
			for part: GeometryInstance3D in visual.find_children("*","GeometryInstance3D",true,false):
				if part.layers & 3 and part.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					part.layers |= Rearview.TRAFFIC_LAYER
	elif not setup.is_empty():
		# Cached offline rivals can start another race on a different tune.
		apply_setup(setup)
	level = difficulty
	tag.hide()
	body_gap = 0.5*(spec.size.z+player_spec.size.z)+0.125
	# Pace the duel to the player's class. The rival retains its own top
	# speed, acceleration and cornering traits at all three difficulty levels.
	straight_speed = minf(spec.top,player_spec.top+(spec.top-75.0)*0.15+STRAIGHT_ADJUST[level])
	corner_speed = minf(straight_speed,player_spec.top*0.86+(spec.grip-2.7)*0.75+CORNER_ADJUST[level])
	acceleration = 12.5*(spec.accel/18.8)*POWER[level]
	# Stage the front row first so the next row sees it release on green.
	s = start_s + (2-grid_slot / 2)*GRID_ROW_SPACING
	circuit_base = 0.0
	previous_s = s
	target_lane = 1 if grid_slot%2==0 else -1
	x = target_lane*track.LANE_WIDTH
	pace = 0.0
	gearbox.reset(pace,spec.top)
	exhaust.stop()
	if change_voice:
		exhaust.stream = Exhaust.spatial_stream(spec.voice)
	exhaust.area_mask = preload("res://port_reverb.gd").AREA_LAYER if track.course_id=="harbor" else 1
	exhaust.position = preload("res://s30_outlet.gd").TIP if spec.voice==0 else Vector3(-0.24,0.35,spec.size.z*0.48)
	exhaust.pitch_scale = Exhaust.crank_rpm(spec.voice,gearbox.rpm)*Exhaust.HALF_ORDER_PER_RPM[spec.voice]/Exhaust.REFERENCE_HZ[spec.voice]
	exhaust.volume_db = -11.0
	blend_exhaust(Vector2.ZERO)
	blocked_for = 0
	finish_time = -1
	touching = false
	contact_cooldown = 0.0
	order = Order.AHEAD
	show()
	highway_pose(track.point(s,x),track.heading_at(s),pace,0,0,false,0,NAN,0.0,Vector2.ZERO,track.road_basis(s,x).y)
	if audible and DisplayServer.get_name()!="headless":
		exhaust.play()

# Require a car length of daylight in each direction. A bumper swapping
# the lead repeatedly, reversing or being lapped cannot score a retake.
func update_duel(player_station: float, backing: bool) -> bool:
	var lead := player_station-race_station
	if absf(lead)>500.0 or backing or finish_time>=0.0:
		order = Order.BEHIND if lead>0.0 else Order.AHEAD
	elif lead< -body_gap and order==Order.BEHIND:
		order = Order.RECLAIMED
	elif order==Order.RECLAIMED and (touching or contact_cooldown>0.0):
		# Disqualify the whole manoeuvre even if the bump has cooled down
		# by the time the rear bumper clears the other car.
		order = Order.AHEAD
	elif lead>body_gap and order!=Order.BEHIND:
		var clean := order==Order.RECLAIMED
		order = Order.BEHIND
		return clean
	return false

# Score the space available at the end of the lane change. Reserve both
# the current and destination lane of a racer already pulling out.
func _passing_lane(track, traffic, peers: Array, player: Vector3) -> int:
	var chosen := target_lane
	var best := -INF
	var bend: float = track.curvature_at(s+1.6*pace)
	for lane in range(target_lane-1,target_lane+2,2):
		if absi(lane)>1: continue
		var across: float = lane*track.LANE_WIDTH
		var room := 155.0
		if absf(player.y-across)<2.05:
			room = minf(room,_passing_room(player.x,player.z,body_gap))
		if room<=0.0: continue
		for row in traffic.active:
			if absf(row.x-across)>2.05: continue
			room = minf(room,_passing_room(track.station_gap(s,row.s),row.speed,row.l+2.35))
			if room<=0.0: break
		if room<=0.0: continue
		for peer in peers:
			if peer==self or (absf(peer.x-across)>2.05 and peer.target_lane!=lane): continue
			room = minf(room,_passing_room(track.station_gap(s,peer.s),peer.pace,0.5*(spec.size.z+peer.spec.size.z)))
		if room<=0.0: continue
		# Prefer a short inside line in bends, and leave the centre free
		# for a faster car if both sides have the same headway.
		var score := room-clampf(bend*2500.0,-9,9)*lane
		if score>best:
			best = score
			chosen = lane
	return chosen

func _passing_room(gap: float, speed: float, length_sum: float) -> float:
	var closing := pace-speed
	if gap<0.0:
		# A fast car arriving from behind has right of way.
		return -INF if -gap<length_sum+6.0+1.35*maxf(0.0,-closing) else INF
	return gap-length_sum-7.5-1.30*maxf(0.0,closing)

func step(dt: float, track, traffic, player_s: float, player_x: float, player_speed: float, peers: Array = []) -> void:
	previous_s = s
	var old_x := x
	var old_pace := pace
	# Use race distance for pace, local distance for physical clearance.
	# A lapped driver can obstruct a pass but isn't in a fight for position.
	var advantage := race_station-player_s
	if track.is_circuit: player_s = fposmod(player_s,track.length)
	var player_lead: float = track.station_gap(s,player_s)
	var chase := smoothstep(6.0,63.0,-advantage)
	var ease := smoothstep(38.0,135.0,advantage)
	var cruise := minf(spec.top,straight_speed+chase*8.0-ease*(7.0-2.0*level))
	if s>=track.corner_start and s<=track.corner_end:
		cruise = minf(cruise,corner_speed+3.0*chase)
	if in_port:
		var reserve: float = 0.77+0.052*level+0.072*chase-0.045*ease
		var decel := 4.55+0.58*level+0.78*chase
		var horizon := maxf(290.0,pace*pace/(2.0*decel)+72.0)
		cruise = minf(cruise,track.approach_pace(s,spec,reserve,decel,x,horizon))
	var lead_speed := cruise
	var clearance := INF
	var destination: float = target_lane*track.LANE_WIDTH
	for row in traffic.active:
		if absf(row.x-x)>2.05 and absf(row.x-destination)>2.05: continue
		var ahead: float = track.station_gap(s,row.s)
		var gap: float = ahead-row.l-0.5*spec.size.z
		if ahead>0 and gap<clearance:
			lead_speed = row.speed
			clearance = gap
	for peer in peers:
		if peer==self: continue
		var distance: float = track.station_gap(s,peer.s)
		var gap: float = distance-0.5*(spec.size.z+peer.spec.size.z)
		if distance>0 and minf(absf(x-peer.x),absf(destination-peer.x))<2.05 and gap<clearance:
			clearance = gap
			lead_speed = peer.pace
	var player_gap := player_lead-body_gap
	var attack := player_lead>=0.0 and minf(absf(player_x-x),absf(player_x-destination))<1.95 and player_gap<clearance
	if attack:
		clearance = player_gap
		lead_speed = player_speed
	var delay: float = ATTACK_DELAY[level] if attack else PASS_DELAY[level]
	if not attack: delay *= 1.0-0.43*chase
	var closing := maxf(0.0,pace-lead_speed)
	# At 250 km/h waiting for a fixed 50 m gap leaves too little time
	# to pass a lorry. Look ahead by the driver's reaction and crossing time.
	if clearance<clampf(24.0+closing*(delay+1.7+0.75*chase),40.0,190.0) and lead_speed<cruise+0.3:
		blocked_for += dt
		if blocked_for>=delay and absf(x-destination)<0.40:
			target_lane = _passing_lane(track,traffic,peers,Vector3(player_lead,player_x,player_speed))
			blocked_for = 0.0 if target_lane*track.LANE_WIDTH!=destination else delay-0.12
	else:
		blocked_for = 0.0
	if clearance<180.0:
		# The standing grid has less than three metres between bumpers.
		# Build up following distance as the field gets up to speed.
		var margin := clearance-lerpf(1.6,3.5 if attack else 5.0,smoothstep(0.0,12.0,pace))
		var follow := sqrt(maxf(0.0,lead_speed*lead_speed+2.0*14.5*maxf(0.0,margin)))
		cruise = minf(cruise,maxf(0.0,minf(follow,lead_speed+margin*0.85)))
	x = move_toward(x,target_lane*track.LANE_WIDTH,dt*4.5)
	var braking := cruise<pace-1.0
	var drive := acceleration
	if in_port:
		# A standing start is limited by the driven axle. At speed the
		# torque curve flattens, leaving room to win back a place on exit.
		var film: float = track.weather.road_film(s,track,x)
		var grip: float = track.tyre_grip(spec,pace,0.0,track.bank_at(s),film)
		var driven_load := minf(spec.balance.y/maxf(0.001,1.0-spec.rear_drive),
			(1.0-spec.balance.y)/maxf(0.001,spec.rear_drive))
		var launch := minf(drive,grip*driven_load*POWER[level])
		var pull: float = minf(1.22,POWER[level]+0.14*chase-0.15*ease)
		var thrust: float = spec.accel*minf(0.55,30.0/maxf(1.0,pace))*pull-0.15-0.00020*pace*pace
		drive = lerpf(launch,thrust,smoothstep(18.0,37.0,pace))
	pace = move_toward(pace,cruise,dt*(17.0 if cruise<pace else drive))
	var metric: float = track.metres_per_station(s,x)
	var next := s + pace*dt/metric
	for row in traffic.active:
		var distance: float = track.station_gap(s,row.s)
		if distance >= 0 and absf(row.x-x)<1.97:
			next = minf(next, s+maxf(0.0,distance-row.l-2.3))
	if player_lead >= 0 and absf(x-player_x)<1.76:
		next = minf(next, s+maxf(0.0,player_lead-body_gap))
	for peer in peers:
		if peer==self: continue
		var distance: float = track.station_gap(s,peer.s)
		if distance>=0.0 and absf(x-peer.x)<1.97:
			next = minf(next,s+maxf(0.0,distance-0.5*(spec.size.z+peer.spec.size.z)-0.125))
	s = next if track.is_circuit else minf(track.length-3.0,next)
	pace = (s-previous_s)*metric/dt
	var load := clampf(0.57+(pace-old_pace)/(dt*17.0),0.05,1.0)
	gearbox.torque(dt,pace,spec.top,load)
	load = maxf(load*gearbox.coupling,gearbox.rev_match)
	var revs := Exhaust.crank_rpm(spec.voice,gearbox.rpm)
	var pitch := revs*Exhaust.HALF_ORDER_PER_RPM[spec.voice]/Exhaust.REFERENCE_HZ[spec.voice]
	if exhaust.stream is AudioStreamSynchronized:
		var blend := Vector2(Exhaust.high_mix(spec.voice,revs),Exhaust.coast_mix(load,revs))
		blend_exhaust(exhaust_blend.lerp(blend,1.0-exp(-dt*16.0)))
	exhaust.pitch_scale = lerpf(exhaust.pitch_scale,pitch,1.0-exp(-dt*18.0))
	exhaust.volume_db = lerpf(exhaust.volume_db,lerpf(-17.0,-4.5,load),1.0-exp(-dt*12.0))
	var covered := smoothstep(track.tunnel_start,track.tunnel_start+10,s)*(1.0-smoothstep(track.tunnel_end-10,track.tunnel_end,s))
	var listener_cover := smoothstep(track.tunnel_start,track.tunnel_start+10,player_s)*(1.0-smoothstep(track.tunnel_end-10,track.tunnel_end,player_s))
	exhaust.attenuation_filter_cutoff_hz = lerpf(6300.0,1800.0,absf(covered-listener_cover))
	var steering := (x-old_x)/dt
	var offset := atan2(steering,maxf(18,pace))
	if not track.deck_joints.is_empty() and s>previous_s:
		var before := wheel_stations(track,previous_s,old_x,angle_difference(yaw,track.heading_at(previous_s)))
		cross_struts(track,before,wheel_stations(track,s,x,offset))
	var bank: float = track.bank_at(s)
	var crest_load: float = track.vertical_profile(s).z*pace*pace*cos(bank)
	var side_load: float = angle_difference(yaw,track.heading_at(s)-offset)*pace/dt*cos(bank)-9.81*sin(bank)
	highway_pose(track.point(s,x),track.heading_at(s)-offset,pace,
		0.025*steering/4.5,steering/4.5,braking,dt,side_load,0.0,Vector2.ZERO,track.road_basis(s,x).y,Vector2(NAN,NAN),0.0,crest_load)

	if track.is_circuit and s>=track.length:
		s -= track.length
		circuit_base += track.length

func blend_exhaust(blend: Vector2) -> void:
	exhaust_blend = blend
	var layers := exhaust.stream as AudioStreamSynchronized
	if layers:
		var gains := Vector3((1.0-blend.x)*(1.0-blend.y),blend.x*(1.0-blend.y),blend.y)
		for i in 3:
			layers.set_sync_stream_volume(i,linear_to_db(maxf(0.00001,gains[i])))

func _mount_lamp_returns(track) -> void:
	for caster: MeshInstance3D in coachwork.get_parent().find_children("ShadowGeometry","MeshInstance3D",true,false):
		caster.add_to_group("port_lamp_occluder")
	if not sprung_z:
		fit_port_coupe(track,car_index==2)
		return
	fit_headlights(0,track.coat_material(preload("res://shaders/s30_lamp_bowl.gdshader")))
	driver.light_instruments()
	var visor: ShaderMaterial = track.coat_material(preload("res://shaders/s30_visor.gdshader"))
	driver.glaze_visor(visor)
	reflective_trim.append(visor)
	fit_tail()
	for surface in coachwork.mesh.get_surface_count():
		var base := coachwork.get_active_material(surface) as StandardMaterial3D
		if not base:
			continue
		var nameplate := base.resource_name=="Enamel number plate"
		var reflector := base.resource_name=="Ruby reflector"
		if not (nameplate or reflector or base.resource_name.ends_with(" enamel")):
			continue
		var coat := base.duplicate() as StandardMaterial3D
		var illuminated := ShaderMaterial.new()
		illuminated.shader = preload("res://shaders/headlamp_return.gdshader")
		if not nameplate and not reflector:
			port_paint = illuminated
			paint_sample = Vector4.ONE*-1.0
		illuminated.set_shader_parameter("finish_color",base.albedo_color)
		illuminated.set_shader_parameter("beads",0.76 if nameplate or reflector else 0.0)
		coat.next_pass = illuminated
		coachwork.set_surface_override_material(surface,coat)
