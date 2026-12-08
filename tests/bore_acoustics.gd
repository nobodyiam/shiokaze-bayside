extends SceneTree
## Measure the first arrival at both ears against the reflected source,
## using the actual portal mesh, then exercise the taps with an impulse.
const Paths = preload("res://port_sound_paths.gd")
const Taps = preload("res://port_echo_taps.gd")
const Outlet = preload("res://s30_outlet.gd")
var failed := false

func _initialize() -> void: call_deferred("_test")
func check(ok: bool, detail: String) -> void:
	if ok: print("PASS: ",detail)
	else:
		failed = true
		push_error(detail)

func _test() -> void:
	var game = preload("res://game.tscn").instantiate()
	var path := "user://bore-acoustics-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game._start_harbor(false)
	var field: Paths = game.harbor_track.sound_field
	var frame := field.portal.affine_inverse()
	var ear_point := Vector3(0.35,1.12,0.38)
	var pose := frame*Transform3D(Basis.IDENTITY,Vector3(-3.7,0,-184))
	var src := pose*Outlet.TIP
	var ear := pose*Transform3D(Basis.IDENTITY,ear_point)
	field.locate(src,Vector3.ZERO,pose.basis.z,ear)
	var local := field.portal*src
	var image := frame*Vector3(-2.0*7.08-local.x,local.y,local.z)
	var left_ear := ear.origin-ear.basis.x*0.088
	var right_ear := ear.origin+ear.basis.x*0.088
	var direct := src.distance_to(ear.origin)
	var arrival := (Vector2(image.distance_to(left_ear),image.distance_to(right_ear))-Vector2.ONE*direct)*Paths.RATE/Paths.C
	check(game.sound.field==field and arrival.distance_to(field.delays[Paths.LEFT_WALL])<0.08,
		"both stationary ear delays match the independent mirror-source path measured in the built tunnel")
	check(field.lows[Paths.LEFT_WALL].y>0.85*field.lows[Paths.LEFT_WALL].x and field.highs[Paths.LEFT_WALL].y<0.48*field.highs[Paths.LEFT_WALL].x,
		"the far ear retains bass while head shadow reduces the near wall's upper harmonics")
	var taps := Taps.new()
	taps.set_paths(field)
	taps.begin(384)
	for i in 384: taps.sample(0.0)
	var first := Vector2i(-1,-1)
	taps.begin(3456)
	for i in 3456:
		var pair := taps.sample(1.0 if i==0 else 0.0)
		for side in 2:
			if first[side]<0 and absf(pair[side])>0.0001: first[side] = i
	print("NEAR WALL arrival samples ",first," expected ",arrival)
	check(Vector2(first).distance_to(arrival)<1.5 and first.y-first.x>7,
		"an impulse through the actual stereo tap bank reaches the near ear before the far ear")
	var roof := field.delays[Paths.CROWN]
	var moving := pose.basis*Vector3.FORWARD*65.0
	field.locate(src,moving,pose.basis.z,ear)
	var t := Paths.travel_time(image-left_ear,moving)
	check(absf((image-moving*t).distance_to(left_ear)-Paths.C*t)<0.0002 and (field.delays[Paths.CROWN]-roof).length()>1.0,
		"propagation accounts for exhaust travel while the wave is in flight")
	var delays := field.delays[Paths.LEFT_WALL]
	var gains := field.highs[Paths.LEFT_WALL]
	var reversed := Transform3D(ear.basis.rotated(ear.basis.y,PI),ear.origin)
	field.locate(src,moving,pose.basis.z,reversed)
	check(Vector2(delays.y,delays.x).distance_to(field.delays[Paths.LEFT_WALL])<0.07 and Vector2(gains.y,gains.x).distance_to(field.highs[Paths.LEFT_WALL])<0.0001,
		"turning the listener around exchanges the physical ears")
	taps.set_paths(field)
	taps.begin(384)
	for i in 384: taps.sample(0.0)
	var chase := pose*Transform3D(Basis.IDENTITY,Vector3(0,1.65,5.4))
	field.locate(src,moving,pose.basis.z,chase)
	check(field.delays[Paths.LEFT_WALL].distance_to(delays)>12.0,"the chase microphone hears a different first arrival from the driver's seat")
	taps.set_paths(field)
	taps.begin(384)
	var wall := taps.taps[Paths.LEFT_WALL]
	check(wall.blend==0.0 and wall.old_delay.distance_to(wall.delay)>1.0,
		"switching to chase crossfades the previous and current arrivals at their own pitch")
	for i in 384: taps.sample(0.0)
	check(wall.blend==1.0,"the camera transition releases the old read position")
	var exit_station: float = game.harbor_track.tunnel_end+39.0
	pose = Transform3D(game.harbor_track.road_basis(exit_station),game.harbor_track.point(exit_station))
	field.locate(pose*Outlet.TIP,pose.basis*Vector3.FORWARD*45.0,pose.basis.z,pose*Transform3D(Basis.IDENTITY,ear_point))
	check(field.lows[Paths.CROWN].is_zero_approx() and field.lows[Paths.RIGHT_WALL].length()>3.0*field.lows[Paths.LEFT_WALL].length(),
		"the roof ends at the mouth and the longer outside wing remains audible")
	pose = frame*Transform3D(Basis.IDENTITY,Vector3(950,0,-184))
	field.locate(pose*Outlet.TIP,Vector3.ZERO,pose.basis.z,pose*Transform3D(Basis.IDENTITY,ear_point))
	taps.set_paths(field)
	taps.begin(384)
	for i in 384: taps.sample(0.0)
	check(not field.in_range and field.enclosure.is_zero_approx() and not taps.begin(384),
		"open water on the far side of the loop cannot excite the bore and releases the early delay bank")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
