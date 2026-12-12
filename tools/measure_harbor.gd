extends SceneTree
## Compare the same scripted driver on two revisions of the circuit.
## Launch with --headless --path <revision> --script <absolute path to this file>.
const Pilot = preload("res://tests/pilot.gd")
const STEP := 1.0/60.0
const LIMIT := 360*60
var game

func _initialize() -> void:
	call_deferred("_measure")

func _measure() -> void:
	if DisplayServer.get_name()!="headless":
		push_error("Run the driving benchmark with --headless.")
		quit(2)
		return
	game = preload("res://game.tscn").instantiate()
	var path := "user://measure-harbor-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	game.display_settings_path = path+".cfg"
	root.add_child(game)
	game.set_physics_process(false)
	game._select(0)
	game._set_race_option("level",0)
	game._set_race_option("port_weather",0)
	game._set_race_option("laps",1)
	game._set_race_option("ghosts",false)
	print("Harbor ",ProjectSettings.get_setting("application/config/version")," · stock Z · dusk · 60 Hz")
	var completed := true
	for chase: bool in [false,true]:
		game._start_harbor(chase)
		if not _lap(chase): completed = false
		game._back_to_garage()
	game.free()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path+".cfg")
	quit(0 if completed else 1)

func _lap(chase: bool) -> bool:
	var pilot := Pilot.new()
	var last_pass := 0.0
	var longest := 0.0
	var close := 0.0
	if chase: game._run_step(game.StartingLights.SECONDS,1.0,0.0,0.0)
	for tick in LIMIT:
		var pedals: Vector2 = pilot.pedals(game)
		var steer: float = pilot.steer(game,STEP)
		var before: int = game.passed
		game._run_step(STEP,pedals.x,pedals.y,steer)
		for rival in game.rivals:
			if absf(game.race_station-rival.race_station)<25.0:
				close += STEP
				break
		var done: bool = game.finished if chase else game.free_lap>=2
		if game.passed!=before or done:
			longest = maxf(longest,game.elapsed-last_pass)
			last_pass = game.elapsed
		if done:
			var metrics := "lap %.1f s, clean passes %d, longest interval %.1f s, contacts %d"%[
				game.elapsed,game.passed,longest,game.hits]
			if chase: metrics += ", within 25 m of a rival %.1f s, P%d"%[close,game.standings.place]
			print("Chase    " if chase else "Free     ",metrics)
			return true
	push_error("The pilot did not complete a lap within six minutes.")
	return false
