extends SceneTree
const Pilot=preload("res://tests/pilot.gd")
var game
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	game=load("res://game.tscn").instantiate()
	root.add_child(game)
	game._select(0)
	game._start()
	game.set_physics_process(false)
	var pilot:=Pilot.new()
	for i in 4000:
		game._run_step(1.0/60.0,true,false,pilot.steer(game,1.0/60.0))
		if game.finished:break
	print("GT_RESULT %.6f %d %d %d %.6f" % [game.elapsed,game.passed,game.near,game.hits,game.speed_value])
	quit(0 if game.finished and game.hits==0 and game.passed==28 else 1)
