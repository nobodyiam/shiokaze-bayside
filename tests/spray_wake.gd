extends SceneTree
## Render the actual spray and its opaque depth clip, then intercept a single
## axle release at the windscreen. Run on a GPU with the compatibility renderer.
const Wake = preload("res://spray_wake.gd")
const Rain = preload("res://windscreen_rain.gd")
const Wipers = preload("res://s30_wipers.gd")
var wake := Wake.new()
var camera := Camera3D.new()
var stage := Node3D.new()
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ",description)
	else:
		failed = true
		push_error(description)

func photo() -> Image:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func moment(im: Image, region: Rect2i) -> Vector2:
	var mass := 0.0
	var weighted := 0.0
	for y in range(region.position.y,region.end.y,2):
		for x in range(region.position.x,region.end.x,2):
			var l := im.get_pixel(x,y).get_luminance()
			mass += l
			weighted += l*x
	return Vector2(mass,weighted/maxf(0.001,mass))

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,360)
	# Cameras and the opaque occluder are moved between static exposures.
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	stage.add_child(camera)
	camera.fov = 46.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	var emitter := MultiMeshInstance3D.new()
	stage.add_child(emitter)
	var parents: Array[MultiMeshInstance3D] = [emitter]
	var tar := ShaderMaterial.new()
	tar.shader = preload("res://shaders/dock_asphalt.gdshader")
	wake.setup(parents)
	await water_snapshots(tar)
	var m := wake.material
	m.set_shader_parameter("casters",preload("res://assets/harbor/air-shadows.png"))
	m.set_shader_parameter("extent_m",Vector3.ONE*500)
	m.set_shader_parameter("to_light",Transform3D.IDENTITY)
	m.set_shader_parameter("driver_slot",-1)
	var axle := Transform3D(Basis.IDENTITY,Vector3(0,0.3,0))
	var tires := Vector3(-0.74,0.74,830)
	wake.release(0,axle,tires,60.0,0.021,1.0)
	wake.release(0,axle,tires,4.0,0.92,1.1)
	check(wake.volumes[0].multimesh.visible_instance_count==0,"dry asphalt and a slow wheel generate no suspended water")
	wake.release(0,axle,tires,60.0,0.92,2.0)
	wake.commit(2.0)
	m.set_shader_parameter("clock_s",2.55)
	camera.position = Vector3(0,8,-3.9)
	camera.look_at(Vector3(0,0,-3.9),Vector3.FORWARD)
	var full := Rect2i(0,0,640,360)
	m.set_shader_parameter("wind_mps",Vector2.ZERO)
	var still := moment(await photo(),full)
	m.set_shader_parameter("wind_mps",Vector2(7,0))
	var blown := moment(await photo(),full)
	print("Overhead spray mass and centroid, calm ",still," blown ",blown)
	check(still.x>5.0 and blown.y-still.y>55.0,"crosswind moves the rendered wheel plume downwind in world space")
	m.set_shader_parameter("wind_mps",Vector2.ZERO)
	camera.position = Vector3(7,1.02,-4.0)
	camera.look_at(Vector3(0,1.02,-4.0))
	var region := Rect2i(242,122,156,116)
	var clear := moment(await photo(),region).x
	var cover := MeshInstance3D.new()
	cover.mesh = BoxMesh.new()
	cover.mesh.size = Vector3(0.05,4,10)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	cover.material_override = black
	stage.add_child(cover)
	cover.position = Vector3(3.9,1,-4)
	var blocked := moment(await photo(),region).x
	cover.position.x = 0.0
	var partial := moment(await photo(),region).x
	cover.position.x = -4.5
	var beyond := moment(await photo(),region).x
	print("Side view clear, opaque foreground, through half, behind ",[clear,blocked,partial,beyond])
	check(clear>8 and blocked<0.03*clear and partial>clear*0.15 and partial<clear*0.85 and absf(beyond-clear)<clear*0.05,
		"opaque depth truncates only the spray between the eye and the surface")
	await check_near_spray(cover,region,[blocked,partial,beyond])
	await check_lamps(region,beyond)
	glass_pass()
	wake.commit(3.4)
	check(wake.volumes[0].multimesh.visible_instance_count==0,"the airborne wake expires after the last wet contact")
	stage.queue_free()
	await process_frame
	quit(1 if failed else 0)

func check_near_spray(cover: MeshInstance3D, region: Rect2i, direct: Array) -> void:
	var weather := preload("res://port_weather.gd").new()
	stage.add_child(weather)
	weather.add_child(weather.mist)
	weather.airborne = wake
	var grid := preload("res://near_spray.gd").new()
	weather.add_child(grid)
	grid.setup(weather)
	grid.follow(camera,camera.get_camera_transform(),weather)
	var integrated: Array[float] = []
	for x: float in [3.9,0.0,-4.5]:
		cover.position.x = x
		integrated.append(moment(await photo(),region).x)
	print("Deep spray foreground, through half, behind ",integrated," direct ",direct)
	var tolerance: float = direct[2]*0.08
	check(integrated[0]<direct[2]*0.03 and absf(integrated[1]-direct[1])<tolerance and absf(integrated[2]-direct[2])<tolerance,
		"near-field spray follows native opaque depth in front of, inside and behind the wheel plume")
	grid.enable(false)
	weather.free()

func check_lamps(region: Rect2i, ambient: float) -> void:
	var frames := PackedVector4Array()
	var optics := PackedVector4Array()
	var hulls := PackedVector4Array()
	frames.resize(17)
	optics.resize(17)
	hulls.resize(17)
	frames[0] = Vector4(0,6,1,0)
	optics[0] = Vector4(1.7,0.64,1.32,0)
	hulls[0] = Vector4(0.90,1.85,0,0)
	wake.material.set_shader_parameter("fleet_size",1)
	wake.material.set_shader_parameter("fleet_frame",frames)
	wake.material.set_shader_parameter("fleet_optics",optics)
	wake.material.set_shader_parameter("fleet_hull",hulls)
	var lit := moment(await photo(),region).x
	frames[1] = Vector4(0,0,1,0)
	hulls[0].w = 2.0
	hulls[1] = Vector4(1.22,2.1,0,0)
	wake.material.set_shader_parameter("fleet_frame",frames)
	wake.material.set_shader_parameter("fleet_hull",hulls)
	var masked := moment(await photo(),region).x
	print("Water return ambient, following headlamps, blocked ",[ambient,lit,masked])
	check(lit>ambient*1.12 and absf(masked-ambient)<0.18*(lit-ambient),
		"a car lights suspended water with its two headlamps and an intervening vehicle blocks the return")

func glass_pass() -> void:
	var shell := Transform3D(Basis.IDENTITY,Vector3(1.52,0,-3.75))
	var skew := wake.intercepted(1,shell,Vector2.ZERO,2.55)
	print("Intercepted water on left and right halves ",skew)
	check(skew.x>2.0*skew.y and skew.x>0.09,"the nearer half of a following windscreen intercepts more water")
	check(wake.intercepted(0,shell,Vector2.ZERO,2.55)==Vector2.ZERO and
		wake.intercepted(1,shell.translated(Vector3(5,0,0)),Vector2.ZERO,2.55)==Vector2.ZERO,
		"the emitting car and a clear neighbouring lane receive no glass spray")
	var rain := Rain.new()
	var taps := 0
	for tick in 60:
		rain.advance(1.0/60,0,55,0,0,0,Wipers.BLADES,0,Vector4.ZERO,Vector2(1.5,0))
		taps += rain.impacts.size()
	var across := 0
	var far_edge := 0
	for bead in rain.beads:
		if bead.p.x>0.0: across += 1
		if bead.p.x>0.40: far_edge += 1
	check(rain.beads.size()>40 and across>0 and across<0.23*rain.beads.size() and far_edge==0 and taps==0,"fine spray collects on the exposed glass without adding large raindrop impacts")

func water_snapshots(tar: ShaderMaterial) -> void:
	await process_frame
	var paths := preload("res://wet_tracks.gd").new()
	paths.texture.bind(tar,&"tire_paths",paths.stations)
	paths.clear()
	var previous := []
	var valid := true
	for metre in 9:
		paths.record(0,0,Vector3(-0.74,0.74,metre),metre/60.0,Vector2(0.081,0.093))
		paths.commit()
		var current := tar.get_shader_parameter("tire_paths") as ImageTexture
		if metre>0:
			var data := current.get_image()
			valid = valid and data.get_pixel(metre,0).a==metre and is_equal_approx(data.get_pixel(metre,paths.ROWS).r,0.081)
			for snapshot: ImageTexture in previous:
				valid = valid and snapshot.get_image().get_pixel(metre,0).a<0.0
		previous.append(current)
		if previous.size()>2: previous.pop_front()
	check(valid,"each published road snapshot contains the new footprint and preserves the two preceding views")
	paths.clear()
	var latest := tar.get_shader_parameter("tire_paths") as ImageTexture
	check(latest.get_image().get_pixel(7,0).a<0.0,"restarting removes old wheel marks from the bound pavement texture")
	await physics_frame
	for metre in range(9,14):
		paths.record(0,0,Vector3(-0.74,0.74,metre),metre/60.0)
		paths.commit()
	var held: bool = tar.get_shader_parameter("tire_paths")==latest
	await RenderingServer.frame_post_draw
	var shown := tar.get_shader_parameter("tire_paths") as ImageTexture
	var marks := shown.get_image()
	for metre in range(10,14):
		held = held and marks.get_pixel(metre,0).a==metre
	check(held and shown!=latest and latest.get_image().get_pixel(10,0).a<0.0,
		"contacts accumulated before a draw reach the next road snapshot together")
