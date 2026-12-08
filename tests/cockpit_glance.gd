extends SceneTree

const Mix = preload("res://engine_mix.gd")
const DT := 1.0/60
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		push_error(detail)
	else:
		print("PASS: ",detail)

func motor_level(slot: int, motor: Vector3, yaw: float) -> Vector2:
	var mix := Mix.new()
	mix.prepare()
	mix.voice = slot
	mix.noise.seed = 612
	mix.cabin = true
	mix.rpm = 0.75
	mix.throttle = 0.88
	mix.on = true
	var ear := Vector3(0,1.10,0.38)
	mix.fit_cabin(ear,motor,0.76)
	mix.aim_cabin(Transform3D(Basis(Vector3.UP,yaw),ear))
	var energy := Vector2.ZERO
	var low := Vector2.ZERO
	for block in 54:
		for pair in mix.render(384/Mix.RATE,384):
			low += 0.20*(pair-low)
			if block>24: energy += (pair-low)*(pair-low)
	return energy

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = JOY_AXIS_RIGHT_X
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func lining_hit(mesh: ArrayMesh, surface_id: int, eye: Vector3, aim: Vector3) -> Vector3:
	var arrays := mesh.surface_get_arrays(surface_id)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0,indices.size(),3):
		var hit = Geometry3D.ray_intersects_triangle(eye,aim,vertices[indices[i]],vertices[indices[i+1]],vertices[indices[i+2]])
		if hit!=null: return hit
	return Vector3.INF

func roof_visible(car) -> bool:
	var original: ArrayMesh = car.coachwork.mesh
	var compact: ArrayMesh = car.rearview.seated.mesh
	var eye := Vector3(0.353,1.11,0.384)
	for i in original.get_surface_count():
		if original.surface_get_material(i).resource_name!="S30 charcoal headlining": continue
		var copy := compact.surface_find_by_name(str(i))
		if copy<0: return false
		for side in [-1,1]:
			for z in [0.26,0.41,0.59,0.68]:
				var aim := (Vector3(side*0.52,1.248,z)-eye).normalized()
				var full_hit := lining_hit(original,i,eye,aim)
				var seat_hit := lining_hit(compact,copy,eye,aim)
				if not full_hit.is_finite() or not seat_hit.is_finite() or full_hit.distance_to(seat_hit)>0.001: return false
		return true
	return false

func footwells_clear(shell: ArrayMesh) -> bool:
	for i in shell.get_surface_count():
		if shell.surface_get_material(i).resource_name!="Anthracite cabin": continue
		for side in [-1,1]:
			var floor := lining_hit(shell,i,Vector3(side*0.32,0.93,-0.12),Vector3.DOWN)
			if not floor.is_finite() or floor.y<0.20 or floor.y>0.38: return false
		return true
	return false

func _test() -> void:
	var game = preload("res://game.tscn").instantiate()
	var path := "user://side-window-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".unused"
	root.add_child(game)
	game.set_physics_process(false)
	for slot in 5:
		game.buttons[slot].pressed.emit()
		if slot>0:
			check(footwells_clear(game.car.coachwork.mesh),"both footwells sit below the seat runners in "+str(game.car.spec.name))
		game._start()
		game._cycle_camera()
		game._cycle_camera()
		if slot==0:
			check(roof_visible(game.car),"the compact seat mesh covers the same roof behind both side windows as the full shell")
		var result := Vector3.ZERO
		for drive in 2:
			game._restart(760.0)
			Input.action_press("pad_gas",0.58)
			for tick in 240:
				if drive==1:
					match tick:
						0: key(KEY_Q,true)
						65:
							key(KEY_Q,false)
							key(KEY_E,true)
						130:
							key(KEY_E,false)
							stick(0.63)
						185: stick(0.0)
				game._physics_process(DT)
				if drive==1:
					var yaw := rad_to_deg(float(game.car.driver.gaze_yaw))
					match tick:
						62: check(yaw>67.0,"Q reaches the left window in "+str(game.car.spec.name))
						128: check(yaw< -67.0,"E reaches the right window in "+str(game.car.spec.name))
						183: check(yaw< -28.0 and yaw> -52.0,"right stick holds an intermediate bearing")
						239: check(absf(yaw)<5.0,"releasing the stick recovers the open bridge sightline")
			Input.action_release("pad_gas")
			var position := Vector3(game.route_s,game.lateral,game.speed_value)
			if drive==0:
				result = position
			else:
				check(position.distance_to(result)<0.001,"looking around preserves speed and lane through identical driving inputs")
		game._back_to_garage()
	for slot in [1,2]:
		var motor: Vector3 = game.car.CLUB_ENGINES[slot-1]
		var left := motor_level(slot,motor,deg_to_rad(68))
		var right := motor_level(slot,motor,deg_to_rad(-68))
		var balance_db := 10.0*log(left.x/left.y)/log(10.0)
		print("Motor ",slot," left glance L/R dB ",balance_db)
		check(left.distance_to(Vector2(right.y,right.x))<0.0003*left.length(),"turning the head through equal angles exchanges the engine's ear cues")
		check(balance_db>1.0 if slot==1 else balance_db< -1.0,"the nearer ear follows this car's rear or front engine in the rendered stereo signal")
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))
