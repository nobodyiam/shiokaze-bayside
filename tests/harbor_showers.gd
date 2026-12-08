extends SceneTree
## Compare the travelling field with a time integration at fixed pavement
## points, then measure an actual opaque object through the production mist.
const Storm := preload("res://harbor_showers.gd")
const Sun := preload("res://port_sunlight.gd")
const ROAD := preload("res://harbor.gd")
const T := 298.0
const SIGHT := Vector3(0.6,0.0,-0.8)
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if ok: print("PASS: ",detail)
	else:
		failed = true
		push_error(detail)

func history_error(at: Vector2, seconds: float) -> float:
	var water := 0.0
	for tick in 2200:
		var past := seconds-0.5*(2199.5-tick)
		var rate := Storm.sample(at,Storm.clock(past).x).r
		var fill := rate/23.0
		var drain := (1.0-rate)/118.0
		var target := fill/(fill+drain)
		water = lerpf(target,water,exp(-0.5*(fill+drain)))
	return absf(0.08+0.86*water-Storm.sample(at,Storm.clock(seconds).x).g)

func reference_shadow(atlas: Image, point: Vector3, key: Vector3, phase: float) -> float:
	var depth := 0.0
	for layer in 16:
		var altitude := Storm.BASE+(layer+0.5)*40.0
		var distance_m := (altitude-point.y)/key.y
		var at := point+key*distance_m
		var xz := Vector2(at.x,at.z)+Storm.WIND_AXIS*(altitude*Storm.SHEAR)
		var uv := Vector2(xz.dot(Storm.WIND_AXIS)/Storm.LENGTH-phase,xz.dot(Storm.ACROSS)/Storm.WIDTH)
		var texel := (uv-uv.floor())*Vector2(256,192)+Vector2(15.5,15.5)
		texel += Vector2(layer%8*288,floori(layer/8.0)*224)
		var cell := Vector2i(texel.floor())
		var span := texel-Vector2(cell)
		var first := atlas.get_pixelv(cell).lerp(atlas.get_pixelv(cell+Vector2i.RIGHT),span.x).r
		var last := atlas.get_pixelv(cell+Vector2i.DOWN).lerp(atlas.get_pixelv(cell+Vector2i.ONE),span.x).r
		depth += lerpf(first,last,span.y)*40.0/key.y
	return exp(-0.0039*depth)

func _test() -> void:
	var road := ROAD.new()
	root.add_child(road)
	road.process_mode = Node.PROCESS_MODE_DISABLED
	var weather = road.weather
	var largest := 0.0
	var wet_after := 0
	var peak := 0.0
	for i in 28:
		var station := 113.0+317*i
		var point := road.point(station)
		var at := Vector2(point.x,point.z)
		var seconds := T+31*i
		var value := Storm.sample(at,Storm.clock(seconds).x)
		largest = maxf(largest,history_error(at,seconds))
		weather.field_clock = Storm.clock(seconds)
		if value.r<0.015 and weather.road_film(station,road)>0.42: wet_after+=1
		peak = maxf(peak,weather.local_rain(at,seconds))
	print("history max error ",largest," dry skies over wet ground ",wet_after," peak rain ",peak)
	check(largest<0.016 and wet_after>0 and peak>0.85,"moving showers leave the amount of water independently integrated at each road location")
	var difference := 0.0
	var optical_error := 0.0
	var atlas := preload("res://assets/harbor/shower-cloud.png").get_image()
	if atlas.is_compressed(): atlas.decompress()
	for night: bool in [true,false]:
		weather.after_dark = night
		var key := Basis.from_euler((Sun.MOON if night else Sun.SUN)*(PI/180.0)).z
		for i in 41:
			var p := road.point(i*215)
			var delta := Vector3(Storm.WIND_AXIS.x,0,Storm.WIND_AXIS.y)*(Storm.SPEED*23.0)
			var moved := p+delta+key*158.0
			var beam := Storm.transmission(p,key,Storm.clock(T).x,night)
			optical_error = maxf(optical_error,absf(beam-reference_shadow(atlas,p,key,Storm.clock(T).x)))
			difference = maxf(difference,absf(Storm.transmission(p,key,Storm.clock(T).x,night)-Storm.transmission(moved,key,Storm.clock(T+23.0).x,night)))
	print("directional shadow max error ",optical_error)
	check(optical_error<0.035,"both shadow maps agree with extinction integrated through the rendered cloud slabs")
	check(difference<0.0002,"near-cloud sun and moon shadows travel with the cloud and stay constant along their incident ray")
	var period := Storm.LENGTH/Storm.SPEED
	var repeated := Vector2(649,-1810)
	var a := Storm.sample(repeated,Storm.clock(2048*period-0.001).x)
	var b := Storm.sample(repeated,Storm.clock(2048*period+0.001).x)
	check(absf(a.r-b.r)+absf(a.g-b.g)<0.001,"rain and storage stay continuous through the wind-coordinate wrap after many hours")
	weather.field_clock = Storm.clock(T)
	check(weather.road_film(1450,road)<0.020 and absf(weather.road_film(-0.1,road)-weather.road_film(0.1,road))<0.003,"the covered bore stays dry and water is continuous at the lap join")
	if DisplayServer.get_name()!="headless":
		await view_through_rain(road)
	road.free()
	await process_frame
	quit(1 if failed else 0)

func sight_density(at: Vector2) -> float:
	var rate := 0.0
	for j in 17:
		var xz := at+Vector2(SIGHT.x,SIGHT.z)*(1500.0*j/16)
		rate += Storm.sample(xz,Storm.clock(T).x).r
	return rate/17.0

func read_luminance(eye: Camera3D, backdrop: MeshInstance3D, where: Vector2, distance_m: float) -> float:
	eye.position = Vector3(where.x,4.0,where.y)
	eye.look_at(eye.position+SIGHT)
	backdrop.position = eye.position+SIGHT*distance_m
	backdrop.basis = eye.basis
	for i in 6: await RenderingServer.frame_post_draw
	var field := root.get_texture().get_image()
	var total := 0.0
	for x in range(-3,4):
		for y in range(-3,4):
			total += field.get_pixelv(field.get_size()/2+Vector2i(x,y)).get_luminance()
	return total/49.0

func view_through_rain(road) -> void:
	var wet := Vector2.ZERO
	var dry := Vector2.ZERO
	var strongest := 0.0
	var lightest := 1.0
	for x in range(-5500,5500,300):
		for z in range(-1100,3200,410):
			var at := Vector2(x,z)
			var rain := sight_density(at)
			if rain>strongest:
				strongest = rain
				wet = at
			if rain<lightest:
				lightest = rain
				dry = at
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,360)
	road.hide()
	road.weather.after_dark = true
	road.weather.reset()
	road.weather._clock(T)
	RenderingServer.global_shader_parameter_set("port_night",true)
	var stage := Node3D.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	var mist := road.weather.mist.duplicate() as MeshInstance3D
	mist.custom_aabb = AABB(Vector3.ONE*-20000,Vector3.ONE*40000)
	stage.add_child(mist)
	var eye := Camera3D.new()
	eye.far = 6000.0
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.BLACK
	stage.add_child(eye)
	var backdrop := MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(150,150)
	backdrop.mesh = card
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	white.albedo_color = Color(0.78,0.78,0.78)
	backdrop.material_override = white
	stage.add_child(backdrop)
	var clear := await read_luminance(eye,backdrop,dry,1500.0)
	var curtain := await read_luminance(eye,backdrop,wet,1500.0)
	var clear_near := await read_luminance(eye,backdrop,dry,15.0)
	var rain_near := await read_luminance(eye,backdrop,wet,15.0)
	print("1500 m dry/wet ",clear," ",curtain,"; 15 m dry/wet ",clear_near," ",rain_near)
	check(strongest>0.72 and lightest<0.02 and clear-curtain>0.16 and absf(clear_near-rain_near)<0.04,"a localised night shower hides distant objects while the same nearby object stays clear")
	stage.free()
