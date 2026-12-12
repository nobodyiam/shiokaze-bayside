extends "res://rival.gd"
## Render a remote driver from host snapshots.
var first_pose := true

func present(track, pose: PackedFloat64Array, dt: float) -> void:
	s = fposmod(pose[0],track.length)
	circuit_base = pose[0]-s
	x = pose[1]
	pace = pose[9]
	highway_pose(track.point(s,x),track.heading_at(s)-pose[3],pose[2],
		0.0,pose[4],pose[5]>0.5,dt,pose[6],0.0,Vector2.ZERO,track.road_basis(s,x).y)
	exhaust.pitch_scale = Exhaust.crank_rpm(spec.voice,pose[7])*Exhaust.HALF_ORDER_PER_RPM[spec.voice]/Exhaust.REFERENCE_HZ[spec.voice]
	blend_exhaust(Vector2(pose[8],0))
	if not exhaust.playing and DisplayServer.get_name()!="headless": exhaust.play()
	if first_pose:
		reset_physics_interpolation()
		first_pose = false
