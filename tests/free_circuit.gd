extends SceneTree
const Pilot = preload("res://tests/pilot.gd")
const DT := 1.0/60
var failed := false
func _initialize(): call_deferred("_test")
func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func check_join(game) -> void:
	var road = game.track
	var map = game.map
	var segments: int = map.circuit.size()-1
	check(map.covered_road.size()>=2 and map.covered_road[0].is_equal_approx(map._point_at(segments*road.tunnel_start/road.length))
		and map.covered_road[-1].is_equal_approx(map._point_at(segments*road.tunnel_end/road.length)),
		"the circuit map shows the tunnel between its actual portals")
	check(map._direction_at(0.0).dot(map._direction_at(float(segments)))>0.999
		and (0.5*(map.start_mark[0]+map.start_mark[1])).distance_to(map._point_at(segments*game.START/road.length))<0.001,
		"the map arrow keeps its bearing across the join and the lap mark sits at the start line")
	road._light_street(road.length-0.1)
	var before := {}
	for lamp in road.street_lights:
		if lamp.visible: before[lamp.position] = lamp.light_energy
	road._light_street(0.1)
	var steady := 0
	for lamp in road.street_lights:
		if lamp.visible and before.has(lamp.position) and lamp.light_energy>0.1:
			if absf(lamp.light_energy-before[lamp.position])<0.03: steady += 1
	check(steady==before.size() and steady>=2,"nearby bridge lamps keep their light as the station counter wraps")

	var tracks = road.weather.paths
	for i in 5:
		var s := fposmod(road.length-2.2+i,road.length)
		tracks.record(4,5,Vector3(-0.74,0.74,s),0.02*i)
	var before_line: float = tracks.swept_fraction(0.74,-0.5,0.11,0.09,0.8)
	var after_line: float = tracks.swept_fraction(0.74,road.length+0.5,0.11,0.09,0.8)
	check(minf(before_line,after_line)>0.95,"a following tyre stays in the leader's displaced water on both sides of the join")
	tracks.clear()
	game.rail_marks.touch(road,road.length-0.45,1.0,0.37,0.75,0.05)
	game.rail_marks.touch(road,0.35,1.0,0.37,0.75,0.07)
	check(game.rail_marks.multimesh.visible_instance_count==1,"one continuous guardrail scrape crosses the join")
	game.rail_marks.reset()

func check_tide_bridge(road) -> void:
	const Tide = preload("res://tide_bridge.gd")
	var span := road.get_node("TideBridge") as Node3D
	var faces := (span.get_node("Ironwork") as MeshInstance3D).mesh.get_faces()
	var clear := true
	# Test actual visible steel against the full traffic width, including
	# floor beams near the abutments where the pavement meets the ties.
	for s in range(int(Tide.FIRST),int(Tide.LAST)+1,2):
		var centre := span.to_local(road.to_global(road.point(s)))
		for i in range(0,faces.size(),3):
			var a := faces[i]
			var b := faces[i+1]
			var c := faces[i+2]
			if centre.z<minf(a.z,minf(b.z,c.z))-0.12 or centre.z>maxf(a.z,maxf(b.z,c.z))+0.12: continue
			if centre.y+5.6<minf(a.y,minf(b.y,c.y)) or centre.y-0.1>maxf(a.y,maxf(b.y,c.y)): continue
			for x: float in [-6,-4,-2,0,2,4,6]:
				var low := span.to_local(road.to_global(road.point(s,x,0.015)))
				var top := low+Vector3.UP*5.5
				if Geometry3D.segment_intersects_triangle(low,top,a,b,c)!=null: clear = false
	check(clear,"the steel arch and its floor beams clear all three lanes through both abutments")
	var crest: float = road.point((Tide.FIRST+Tide.LAST)*0.5).y
	var painted: Vector2 = road.pavement.get_shader_parameter("tide_joints")
	check(absf(crest-Tide.DECK_RISE)<0.001 and road.vertical_profile(Tide.RAMP_START)==Vector3.ZERO and road.vertical_profile(Tide.RAMP_END)==Vector3.ZERO,
		"the physical deck climbs onto the span and meets both causeways level")
	check(painted==Vector2(Tide.FIRST,Tide.LAST) and road.crossed_joint(Tide.FIRST-0.2,Tide.FIRST+0.2)==Tide.FIRST and road.crossed_joint(Tide.LAST-0.2,Tide.LAST+0.2)==Tide.LAST,
		"both visible joints on the return span coincide with the wheel-contact events")

func _test() -> void:
	var game = preload("res://game.tscn").instantiate()
	var path := "user://free-circuit-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game._start()
	var road = game.track
	var closure: float = road.points[-1].distance_to(road.points[0])
	print("CLOSURE ",closure," m")
	check(road.free_drive and closure<0.001 and road.road_basis(road.length-0.1).is_equal_approx(road.road_basis(0.1)),
		"the physical return joins the bridge at the same position, grade and heading")
	check_join(game)
	check_tide_bridge(road)
	var fleet: Array = game.traffic.active.map(func(row): return row.node.get_instance_id())
	var pilot := Pilot.new()
	var jumps := 0.0
	var seams := 0
	var splits := 0
	var wheel_error := 0.0
	var truck: Dictionary = game.traffic.active[2]
	var rolling_radius: float = game.traffic.ROLL_RADIUS[2]
	for tick in 25000:
		var before: Vector3 = game.car.position
		var station: float = game.route_s
		var speed: float = game.speed_value
		var phase: float = truck.wheel_travel/rolling_radius
		var pedals := pilot.pedals(game)
		game._run_step(DT,pedals.x,pedals.y,pilot.steer(game,DT))
		var expected: float = phase+truck.speed*DT/rolling_radius
		wheel_error = maxf(wheel_error,absf(angle_difference(expected,truck.wheel_travel/rolling_radius)))
		if station<road.finish_line and game.route_s>=road.finish_line:
			splits+=1
		if game.route_s<station-500:
			seams+=1
			jumps = maxf(jumps,absf(game.car.position.distance_to(before)-speed*DT))
			check(game.speed_value>12.0 and game.transmission.gear>=3 and game.free_lap==seams and not game.result.visible and game.sound.on,
				"crossing the seam keeps momentum, gear, engine and HUD")
		if game.free_lap==3 and game.route_s>game.START+50.0: break
	print("CIRCUIT laps=",seams," splits=",splits," metres=",game.free_distance," join_error_m=",jumps," hits=",game.hits)
	check(seams==2 and splits==2 and not game.finished and game.free_distance>2*road.length and jumps<0.07,
		"two full laps continue through the timing line and back into the bridge")
	check(game.traffic.active.map(func(row): return row.node.get_instance_id())==fleet and fleet.size()==12,
		"the same twelve moving vehicles circulate across laps")
	check(wheel_error<0.0001,"the lorry wheels keep their rolling phase through lane curvature and both station wraps")
	check(game.profiles.best(game.profiles.driver,game.run_key).get("time",0.0)>0.0,
		"the original timed sector retains the driver's solo record")
	game._back_to_garage()
	game.buttons[2].pressed.emit()
	game._start()
	game._restart(road.length-28.0)
	var senders = game.car.r32_instruments
	senders.oil_c = 97.0
	for tick in 180:
		game._run_step(DT,0.7,0.0,0.0)
		if game.free_lap==2: break
	check(game.free_lap==2 and game.car.r32_instruments==senders and absf(senders.oil_c-97.0)<0.6,
		"the R32 carries its hot engine across the bridge into the next lap")
	game._back_to_garage()
	game.harbor_button.pressed.emit()
	game._restart(road.finish_line-12.0)
	for tick in 120:
		game._run_step(DT,0.8,0.0,0.0)
		if game.finished: break
	check(game.finished and game.result.visible and not game.track.free_drive and absf(game.route_s-road.finish_line)<0.002,
		"the short race still stops at its original finish and offers its result")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
