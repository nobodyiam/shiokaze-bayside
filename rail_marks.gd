extends MultiMeshInstance3D
## Short strips on the collision face store only metal/rubber transfer.
## The birth clock keeps a later contact out of an earlier replay frame.
const Track = preload("res://track.gd")
const CAPACITY := 768
var finish := ShaderMaterial.new()
var next := 0
var previous_side := 0.0
var previous_station := 0.0
var previous_height := 0.0

func _ready() -> void:
	# Each instance is a stationary stain. Reusing its slot must never
	# interpolate from the old stretch of road.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	finish.shader = preload("res://shaders/rail_abrasion.gdshader")
	var strip := QuadMesh.new()
	strip.size = Vector2.ONE
	strip.material = finish
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = strip
	multimesh.instance_count = CAPACITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reset()

func reset() -> void:
	next = 0
	previous_side = 0.0
	if multimesh: multimesh.visible_instance_count = 0

func expose(seconds: float) -> void:
	if multimesh.visible_instance_count>0: finish.set_shader_parameter("race_clock",seconds)

func touch(track: Track, station: float, side: float, height: float, force: float, seconds: float) -> void:
	expose(seconds)
	if force<0.035 or side==0:
		previous_side = 0.0
		return
	var span := station-previous_station
	if track.is_circuit and span < -0.5*track.length:
		span += track.length
	if side==previous_side and span>0.0 and span<0.15: return
	if side==previous_side and span>=0.15 and span<3.0:
		var a := track.barrier_surface(previous_station,side,previous_height)
		var b := track.barrier_surface(station,side,height)
		var along := b-a
		var forward := along.normalized()
		var inward := -side*forward.cross(Vector3.UP).normalized()
		var size_y := 0.026+0.060*sqrt(force)
		var axes := Basis(along,Vector3.UP*size_y,forward.cross(Vector3.UP))
		var pose := Transform3D(axes,(a+b)*0.5+inward*0.0035)
		multimesh.set_instance_transform(next,pose)
		# Compatibility stores instance channels as half floats. Preserve the
		# birth frame and grain phase even kilometres into a long run.
		var ink := clampf(0.33+0.50*force,0,1)
		multimesh.set_instance_custom_data(next,Color(floorf(seconds),ink,fmod(seconds,1.0),fposmod(previous_station,32.0)))
		next = (next+1)%CAPACITY
		multimesh.visible_instance_count = mini(CAPACITY,multimesh.visible_instance_count+1)
		finish.set_shader_parameter("race_clock",seconds)
	previous_side = side
	previous_station = station
	previous_height = height
