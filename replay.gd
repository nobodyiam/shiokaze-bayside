extends Node3D
const Car = preload("res://car.gd")
var ghost: Car
var nameplate := Label3D.new()
var ghost_index := -1
var models: Dictionary[int,Car] = {}
var tint := StandardMaterial3D.new()
var trail := PackedVector3Array()
var opponent := PackedVector3Array()
var cursor := 0
var split_cursor := 0
var first_crossings := PackedInt32Array()
var delta_seconds := 0.0 # positive when the player reached the same station later
var interval := 0.1
var ghost_s := 0.0
var previous_wheels := Vector4.ZERO
var first_pose := true

func _ready() -> void:
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color = Color(0.24, 0.94, 0.88, 0.28)
	nameplate.font_size = 27
	nameplate.outline_size = 7
	nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nameplate.fixed_size = true
	nameplate.pixel_size = 0.0015
	nameplate.modulate = Color("#8df8ee")
	nameplate.position.y = 2.05
	nameplate.layers = 32
	add_child(nameplate)

func start(car_index: int, start_s: float, record: Dictionary, owner_name: String) -> void:
	cursor = 0
	split_cursor = 0
	delta_seconds = 0.0
	interval = 0.1
	trail = PackedVector3Array([Vector3(0, start_s, 0)])
	opponent = record.get("trace", PackedVector3Array())
	first_crossings.clear()
	for i in range(1,opponent.size()):
		# A chase ghost can reverse and cover a section twice. Index only
		# new ground, but retain the actual approach sample for interpolation.
		var high := 0 if first_crossings.is_empty() else first_crossings[-1]
		if opponent[i].y>opponent[high].y: first_crossings.append(i)
	ghost_s = start_s
	first_pose = true
	nameplate.text = tr("Ghost · %s") % owner_name
	visible = not opponent.is_empty()
	if not visible:
		return
	if ghost != null:
		ghost.hide()
	ghost_index = car_index
	if models.has(car_index):
		ghost = models[car_index]
	else:
		ghost = Car.new()
		models[car_index] = ghost
		add_child(ghost)
		ghost.pick(car_index)
		for mesh in ghost.visual.find_children("*", "MeshInstance3D", true, false):
			if mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				mesh.hide()
				continue
			mesh.material_override = tint
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.brake_light.hide()
	ghost.hide()
	if nameplate.get_parent() != ghost:
		nameplate.reparent(ghost,false)

func tick(time: float, s: float, x: float, track, dt: float, final: bool) -> void:
	# Thin extremely long runs while retaining their entire route on disk.
	if trail.size() >= 8192:
		var reduced := PackedVector3Array()
		for i in range(0, trail.size(), 2):
			reduced.append(trail[i])
		trail = reduced
		interval *= 2.0
	if final or time - trail[-1].x >= interval:
		trail.append(Vector3(time, s, x))
	if not visible:
		return
	delta_seconds = time-_time_at(s)
	while cursor < opponent.size()-2 and time >= opponent[cursor+1].x:
		cursor += 1
	var a := opponent[cursor]
	var b := opponent[cursor+1]
	var duration := maxf(0.001, b.x-a.x)
	var sample := a.lerp(b, clampf((time-a.x)/duration,0,1))
	ghost_s = sample.y
	var was_visible := ghost.visible
	ghost.visible = time < opponent[-1].x and (absf(track.station_gap(s,sample.y))>3.8 or absf(sample.z-x)>1.8)
	var offset := atan2((b.z-a.z)*signf(b.y-a.y), maxf(1.0,absf(b.y-a.y)))
	var station: float = fposmod(sample.y,track.length) if track.is_circuit else sample.y
	var angle: float = track.heading_at(station)-offset
	var speed := (b.y-a.y)/duration
	if not track.deck_joints.is_empty():
		var wheels := ghost.wheel_stations(track,station,sample.z,offset)
		if not first_pose:
			ghost.cross_struts(track,previous_wheels,wheels)
		previous_wheels = wheels
	ghost.highway_pose(track.point(station,sample.z,0.03),angle,speed,0,0,false,0.0 if first_pose else dt,NAN,0.0,Vector2.ZERO,track.road_basis(station,sample.z).y)
	first_pose = false
	if ghost.visible and not was_visible:
		ghost.reset_physics_interpolation()

func _time_at(station: float) -> float:
	# Record stations include completed laps. Compare first arrival times,
	# even when the ghost stopped here or has already crossed the finish.
	if first_crossings.is_empty() or station<=opponent[0].y: return opponent[0].x
	while split_cursor>0 and opponent[first_crossings[split_cursor-1]].y>=station:
		split_cursor -= 1
	while split_cursor<first_crossings.size()-1 and opponent[first_crossings[split_cursor]].y<station:
		split_cursor += 1
	var index := first_crossings[split_cursor]
	var a := opponent[index-1]
	var b := opponent[index]
	return lerpf(a.x,b.x,clampf((station-a.y)/(b.y-a.y),0.0,1.0))
