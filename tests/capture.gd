extends SceneTree
# Generates a short video from the actual game. Cuts between sections of one continuous run.
const Pilot=preload("res://tests/pilot.gd")
const DT:=1.0/60.0
const FRAMES:=232
var game
var pilot:=Pilot.new()
var frame:=0
func _initialize()->void:
	call_deferred("_begin")
func _begin()->void:
	game=load("res://game.tscn").instantiate()
	root.add_child(game)
	game._select(1)
	game._start()
	game.set_physics_process(false)
	_seek(57.0)
	process_frame.connect(_frame)
func _step()->void:
	if not game.finished:
		game._run_step(DT,true,false,pilot.steer(game,DT))
func _seek(s:float)->void:
	for i in 4000:
		if game.route_s>=s or game.finished:
			break
		_step()
	game._update_camera(1.0,true)
func _frame()->void:
	frame+=1
	if frame==83:
		_seek(1373.0)
	if frame==180:
		_seek(2220.0)
	_step()
	_step()
	if frame==FRAMES:
		print("RECORD COMPLETE | %.2fs %d near %d hit | music %s" % [game.elapsed,game.near,game.hits,str(game.music.playing)])
		process_frame.disconnect(_frame)
		game.queue_free()
		quit()
