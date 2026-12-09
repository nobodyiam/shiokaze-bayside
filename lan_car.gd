extends "res://rival.gd"
## A family car uses the existing exterior and engine voice, with a translucent
## silhouette when two drivers share the same patch of road.
var silhouette := StandardMaterial3D.new()
const DriverCar = preload("res://car.gd")
var shell: Node3D
var shell_parts: Array[MeshInstance3D] = []
var sources: Array[MeshInstance3D] = []
var first_pose := true

func set_driver_color(color: Color) -> void:
	if DisplayServer.get_name()=="headless": return
	silhouette.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	silhouette.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	silhouette.albedo_color = Color(color,0.28)
	shell = Node3D.new()
	add_child(shell)
	shell.hide()
	sources.append(coachwork)
	sources.append_array(wheel_surfaces)
	for source in sources:
		var part := MeshInstance3D.new()
		part.mesh = source.mesh
		part.layers = source.layers
		part.material_override = silhouette
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(part)
		shell_parts.append(part)

func present(track, pose: PackedFloat64Array, dt: float, local_car: DriverCar) -> void:
	s = fposmod(pose[0],track.length)
	circuit_base = pose[0]-s
	x = pose[1]
	pace = pose[2]
	highway_pose(track.point(s,x),track.heading_at(s)-pose[3],pace,
		0.0,pose[4],pose[5]>0.5,dt,pose[6],0.0,Vector2.ZERO,track.road_basis(s,x).y)
	exhaust.pitch_scale = Exhaust.crank_rpm(spec.voice,pose[7])*Exhaust.HALF_ORDER_PER_RPM[spec.voice]/Exhaust.REFERENCE_HZ[spec.voice]
	blend_exhaust(Vector2(pose[8],0))
	if not exhaust.playing and DisplayServer.get_name()!="headless": exhaust.play()
	if first_pose:
		reset_physics_interpolation()
		first_pose = false
	if not shell: return
	var delta := local_car.to_local(global_position)
	var across: float = (spec.size.x+local_car.spec.size.x)*0.5
	var along: float = (spec.size.z+local_car.spec.size.z)*0.5
	var overlap := maxf(absf(delta.x)/across,absf(delta.z)/along)
	var close := overlap<1.1 and absf(delta.y)<2.0
	if close:
		silhouette.albedo_color.a = 0.06+0.38*smoothstep(0.10,1.10,overlap)
		for i in sources.size(): shell_parts[i].global_transform = sources[i].global_transform
		if not shell.visible: shell.reset_physics_interpolation()
	shell.visible = close
	visual.visible = not close
	tag.visible = delta.length_squared()<160.0*160.0 and overlap>0.6
