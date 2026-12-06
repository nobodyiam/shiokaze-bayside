extends Node3D
const Car = preload("res://car.gd")
var ghost: Car
var ghost_index := -1
var models: Dictionary[int,Car] = {}
var tint := StandardMaterial3D.new()
var trail := PackedVector3Array()
var opponent := PackedVector3Array()
var cursor := 0
var interval := 0.1
var ghost_s := 0.0

func _ready() -> void:
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color = Color(0.24, 0.94, 0.88, 0.28)

func start(car_index: int, start_s: float, record: Dictionary) -> void:
	cursor = 0
	interval = 0.1
	trail = PackedVector3Array([Vector3(0, start_s, 0)])
	opponent = record.get("trace", PackedVector3Array())
	visible = not opponent.is_empty()
	if not visible:
		return
	if ghost != null:
		ghost.hide()
	ghost_index = car_index
	if models.has(car_index):
		ghost = models[car_index]
		return
	ghost = Car.new()
	models[car_index] = ghost
	add_child(ghost)
	ghost.hide()
	ghost.pick(car_index)
	for mesh in ghost.visual.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = tint
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.brake_light.hide()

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
	while cursor < opponent.size()-2 and time >= opponent[cursor+1].x:
		cursor += 1
	var a := opponent[cursor]
	var b := opponent[cursor+1]
	var duration := maxf(0.001, b.x-a.x)
	var sample := a.lerp(b, clampf((time-a.x)/duration,0,1))
	ghost_s = sample.y
	ghost.visible = time < opponent[-1].x and (absf(sample.y-s)>3.8 or absf(sample.z-x)>1.8)
	var angle: float = track.heading_at(sample.y) - atan2(b.z-a.z, maxf(1.0,b.y-a.y))
	ghost.highway_pose(track.point(sample.y,sample.z,0.03), angle, (b.y-a.y)/duration, 0, 0, false, dt)
