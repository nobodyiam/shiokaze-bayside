extends SceneTree
## Exercise the same physical field, HUD and score used during a live chase.
const DT := 1.0/60
var game
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		push_error(label)
		failed = true

func check_course() -> void:
	var track = game.track
	check(track.curvature_at(5016)>0.003 and track.curvature_at(5464)< -0.003 and track.curvature_at(5868)>0.001
		and track.vertical_profile(5016).x>track.vertical_profile(4688).x+6.0,
		"the crest changes direction twice before the gallery")
	check(absf(track.curvature_at(6200))<0.00001 and track.gallery.rotors.size()==8,
		"the gallery opens onto a straight alongside the wind farm")
	check(track.curvature_at(8350)< -0.003 and absf(track.curvature_at(8470))<0.00001 and track.curvature_at(8700)< -0.003,
		"a change of line fits between the two final right turns")
	var fleet = game.traffic
	const Board = preload("res://bend_chevron.gd")
	check(Board.mesh(1.0)==Board.mesh() and Board.mesh(-1.0)!=Board.mesh()
		and fleet.glazing.size()==fleet.MODELS.size() and fleet.glazing[2].get_shader_parameter("kind")==2,
		"fixed arrow directions and glazing use shared materials for the full fleet")
	for row in fleet.active:
		row.node.global_position = game.camera.global_position+Vector3.FORWARD*(55.0-row.slot)
	fleet._process(DT)
	check(fleet.frames.size()==17 and fleet.active.size()>fleet.frames.size()
		and absf(fleet.frames[0].y-fleet.active.back().node.global_position.z)<0.001,
		"the nearest lamps retain priority even when every car is in range")

func check_duel() -> void:
	var racer = game.rivals[0]
	racer.s = 100.0
	check(not racer.update_duel(110,false) and not racer.update_duel(99,false)
		and not racer.update_duel(109,false),"a first pass and small bumper movements do not score a retake")
	racer.update_duel(90,false)
	check(racer.update_duel(110,false) and not racer.update_duel(111,false),"one clean counterpass counts exactly once")
	racer.update_duel(90,false)
	racer.touching = true
	racer.update_duel(100,false)
	racer.touching = false
	check(not racer.update_duel(110,false),"pulling clear after a contact cannot earn a clean counterpass")
	racer.update_duel(90,false)
	check(racer.update_duel(110,false),"a later clean exchange with the same car still counts")
	racer.s = game.track.length-10.0
	racer.pace = 72.0
	racer.x = -game.track.LANE_WIDTH
	game.radar.follow(game.track,[racer],3.0,0.0,60.0,0,Vector2.ZERO,3.0)
	check(game.radar.visible and game.radar.sides[0].x== -13.0 and game.radar.sides[1]==Vector2.INF,
		"a faster car behind the left door is visible through the lap seam")
	racer.pace = 45.0
	game.radar.follow(game.track,[racer],3.0,0.0,60.0,0,Vector2.ZERO,3.1)
	check(not game.radar.visible,"a falling-back car leaves the blind spot")
	racer.target_lane = 1
	var traffic := {"active":[]}
	var rear := Vector3(-16.0,0.0,64.0)
	check(racer._passing_lane(game.track,traffic,[],rear)==1,"a closing player owns the passing lane")
	rear.z = 38.0
	check(racer._passing_lane(game.track,traffic,[],rear)==0,"a safe passing lane opens as the player falls back")

func check_slipstream() -> void:
	var track = game.track
	var traffic := {"track":track,"active":[]}
	var rival = game.rivals[0]
	var wake = game.vehicle_wake
	rival.pace = 60.0
	wake.clear()
	for tick in 180:
		var s := 1250.0+tick
		var x: float = 0.0 if tick<90 else track.LANE_WIDTH
		game.car.global_transform = Transform3D(track.road_basis(s,x),track.point(s,x))
		rival.s = s+10.0
		rival.global_transform = Transform3D(track.road_basis(rival.s),track.point(rival.s))
		wake.advance(DT,tick*DT,game.car,traffic,[rival],s,rival.pace)
		if tick==89:
			check(wake.tow>0.10 and wake.pressure.x<1.0,"following a moving rival activates the slipstream cue")
	check(wake.tow<0.10,"a driver alongside the slipstream loses the cue")

func check_score() -> void:
	game._restart(game.START)
	var music := game.music.stream as AudioStreamSynchronized
	game._mix_drive(2.0)
	check(music.get_sync_stream_volume(1)< -60.0,"the grid plays the main arrangement")
	game.speed_value = 75.0
	game._mix_drive(0.1)
	var onset: float = game.drive_mix
	game._mix_drive(2.3)
	check(onset>0.0 and onset<0.25 and game.drive_mix>0.98,"the extra part fades in beside a high-speed rival")
	game.speed_value = 0.0
	game._mix_drive(0.1)
	check(game.drive_mix>0.85,"a brief lift does not cut off the arrangement")
	game._mix_drive(9.0)
	game._set_final_lap_mix(true)
	game._mix_drive(3.0)
	check(game.drive_mix>0.85 and game.music.stream==music,"the final lap lifts the score without seeking")
	game._restart(game.START)
	game._mix_drive(10.0)
	check(game.drive_mix<0.01 and game.retakes==0,"a restart clears the last-lap arrangement and score")

func _test() -> void:
	game = preload("res://game.tscn").instantiate()
	var path := "user://race-flow-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	var old := "harbor_grid_2lap/0/0"
	game.profiles.current().records[old] = {
		"time":300.0,"trace":PackedVector3Array([Vector3(0,24,0),Vector3(300,18296,0)])}
	game._start_harbor(true)
	check(game.ghost_owner<0 and game.profiles.best(0,old).time==300.0,
		"a pre-gallery chase stays in the profile without racing on a changed road")
	check_course()
	check_duel()
	check_slipstream()
	check_score()
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))
