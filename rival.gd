extends "res://car.gd"
## The rival drives through the same traffic as the player. Position is never set
## from the player's progress; a modest bridge pace adjustment keeps it in sight.
const DIFFICULTIES := ["初级","中级","高级"]
const START_LEADS := [20.0,36.0,38.0]
const POWER := [0.84,1.0,1.12]
const STRAIGHT_ADJUST := [-4.0,0.0,0.50]
const CORNER_ADJUST := [-6.0,0.0,1.15]
const PASS_DELAY := [2.6,1.95,1.55]
const ATTACK_DELAY := [1.20,0.70,0.32]
var tag := Label3D.new()
var car_index := -1
var level := 0
var straight_speed := 0.0
var corner_speed := 0.0
var acceleration := 0.0
var body_gap := 4.3
var s := 0.0
var x := 0.0
var pace := 0.0
var target_lane := 1
var blocked_for := 0.0
var finish_time := -1.0
var previous_s := 0.0
var touching := false

func _ready() -> void:
	tag.font_size = 30
	tag.outline_size = 6
	tag.fixed_size = true
	tag.pixel_size = 0.0015
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color("#ffbd79")
	tag.position.y = 2.5
	add_child(tag)

func start(track, start_s: float, model_index: int, difficulty: int, player_spec: Dictionary) -> void:
	if model_index != car_index:
		pick(model_index)
		car_index = model_index
	level = difficulty
	tag.text = "%s ▾" % spec.name
	body_gap = 0.5*(spec.size.z+player_spec.size.z)+0.125
	# Pace the duel to the player's class. The rival retains its stock top
	# speed, acceleration and cornering traits at all three difficulty levels.
	straight_speed = minf(spec.top,player_spec.top+(spec.top-75.0)*0.15+STRAIGHT_ADJUST[level])
	corner_speed = minf(straight_speed,player_spec.top*0.86+(spec.grip-2.7)*0.75+CORNER_ADJUST[level])
	acceleration = 12.5*(spec.accel/18.8)*POWER[level]
	s = start_s + START_LEADS[level]
	previous_s = s
	x = track.LANE_WIDTH
	pace = 27
	target_lane = 1
	blocked_for = 0
	finish_time = -1
	touching = false
	show()
	highway_pose(track.point(s,x,0.025), track.heading_at(s), pace, 0, 0, false, 0)

func step(dt: float, track, traffic, player_s: float, player_x: float, player_speed: float) -> void:
	previous_s = s
	var old_x := x
	var cruise := straight_speed
	var traffic_delay: float = PASS_DELAY[level]
	if s < track.tunnel_start:
		cruise -= clampf((s-player_s-60.0)*0.09, 0.0, 13.0)
	if s >= track.corner_start and s <= track.corner_end:
		cruise = corner_speed
	if track.course_id == "harbor":
		var bend := maxf(absf(track.curvature_at(s)),absf(track.curvature_at(s+42.0)))
		var grip_budget: float = 10.8+spec.grip+level*2.0
		cruise = minf(cruise,sqrt(grip_budget/maxf(0.0001,bend)))
		traffic_delay *= 0.72
	var lead_speed := cruise
	var clearance := INF
	for row in traffic.active:
		var ahead: float = row.s - s
		if ahead > 0 and absf(row.x-x)<2.05 and ahead-row.l < clearance:
			lead_speed = row.speed
			clearance = ahead-row.l
	var player_gap := player_s-s-body_gap
	var attack := player_s>=s and absf(player_x-x)<1.95 and player_gap<minf(clearance,42.0) and cruise>player_speed+0.8
	if attack:
		clearance = maxf(0.0,player_gap)
		lead_speed = player_speed
	if clearance < 51.0:
		blocked_for += dt
		var delay: float = ATTACK_DELAY[level] if attack else traffic_delay
		if blocked_for > delay and absf(x - target_lane*track.LANE_WIDTH)<0.45:
			# Wait for a gap on the neighbouring lane before moving out.
			for lane in [0, 1, -1]:
				if absi(lane-target_lane)!=1:
					continue
				var lane_x: float = lane*track.LANE_WIDTH
				var clear := absf(player_x-lane_x)>1.85 or absf(player_s-s)>9.0
				for row in traffic.active:
					var gap: float = row.s-s
					var closing: float = row.speed-pace
					if absf(row.x-lane_x)<1.9 and gap > -12.0-maxf(0.0,closing) and gap < 32.0+maxf(0.0,-closing):
						clear = false
				if clear:
					target_lane = lane
					blocked_for = 0.0
					break
		cruise = minf(cruise, lead_speed + maxf(0,clearance-6)*0.55)
	else:
		blocked_for = 0.0
	x = move_toward(x, target_lane*track.LANE_WIDTH, dt*4.5)
	var braking := cruise < pace - 1.0
	pace = move_toward(pace, cruise, dt*(32.0 if braking else acceleration))
	var next := s + pace*dt
	for row in traffic.active:
		if row.s >= s and absf(row.x-x)<1.97:
			next = minf(next, maxf(s, row.s-row.l-2.3))
	if player_s >= s and absf(x-player_x)<1.76:
		next = minf(next, maxf(s, player_s-body_gap))
	s = minf(track.length-3.0, next)
	pace = (s-previous_s)/dt
	var steering := (x-old_x)/dt
	highway_pose(track.point(s,x,0.025),track.heading_at(s)-atan2(steering,maxf(18,pace)),pace,
		0.025*steering/4.5, steering/4.5, braking, dt)
