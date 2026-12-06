extends SceneTree
const Pilot=preload("res://tests/pilot.gd")
const DT=1.0/60.0
var frames:=0
var game
var pilot:=Pilot.new()
var still:=false
func _initialize()->void:
	call_deferred("_go")
func _go()->void:
	game=load("res://game.tscn").instantiate()
	root.add_child(game)
	game._select(0)
	game.set_physics_process(false)
	still=OS.get_cmdline_user_args().has("still")
	process_frame.connect(_next)
func _step()->void:
	if not game.finished:
		game._run_step(DT,true,false,pilot.steer(game,DT))
func _seek(s:float)->void:
	for i in 4000:
		if game.route_s>=s or game.finished: break
		_step()
	game._update_camera(1.0,true)
func _next()->void:
	frames+=1
	if still:
		if OS.get_cmdline_user_args().has("rear") and frames==1:
			game.set("garage_rear",true)
			game._update_camera(1.0,true)
		if frames==5: quit()
		return
	if frames<=39:
		var b:Basis=game.car.transform.basis
		var j:=float(frames)/39.0
		game.camera.position=game.car.position+b.x*lerpf(4.64,4.9,j)-b.z*lerpf(4.4,3.5,j)+Vector3.UP*lerpf(1.63,1.88,j)
		game.camera.look_at(game.car.position+Vector3.UP*.70)
		return
	if frames==40:
		game._start()
		game.set_physics_process(false)
		_seek(305)
	if frames==89:
		_seek(1426)
	if frames==136:
		_seek(2180)
	_step()
	_step()
	if frames==180:
		print("SHOWCASE | %.2fs %d pass %d near %d hit" % [game.elapsed,game.passed,game.near,game.hits])
		quit()
