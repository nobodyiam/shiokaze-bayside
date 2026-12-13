extends MeshInstance3D
## Pivot, tangential offset and two radial limits in the glass tangent plane.
const DRIVER := Vector4(0.381,0.063,0.162,0.573)
const PASSENGER := Vector4(-0.078,0.063,0.132,0.515)
const Rain = preload("res://windscreen_rain.gd")
const WaterMap = preload("res://windscreen_map.gd")
const BLADES: Array[Vector4] = [DRIVER,PASSENGER]
var rain := Rain.new()
var water: WaterMap
var side_rain := preload("res://side_window_rain.gd").new()
var side_water: WaterMap
const Tapping = preload("res://windscreen_sound.gd")
var tapping: Tapping
var metal := ShaderMaterial.new()
var glass: ShaderMaterial
var inner := ShaderMaterial.new()
var pane := MeshInstance3D.new()
var stroke := Vector3.ZERO
var last := Vector3.ZERO
# Incident rain at the start and reversal of this stroke, then at
# the reversal and end of the preceding one. Holds the dry arc at rest.
var history := Vector4.ZERO
var half_period := 0.56
static var blades: ArrayMesh

const Shape = preload("res://windscreen_shape.gd")
var shape: Shape
var sweeps: Array[Vector4] = BLADES
var capture_centre := Rain.ORIGIN+0.29*Rain.RISE
var capture_half_width := 0.39

static func _assembly(dimensions: Array[Vector4]) -> ArrayMesh:
	var cut := SurfaceTool.new()
	cut.begin(Mesh.PRIMITIVE_TRIANGLES)
	for dims in dimensions:
		_build(cut,dims)
	cut.index()
	return cut.commit()

func _init() -> void:
	if blades==null: blades = _assembly(BLADES)
	metal.shader = preload("res://shaders/s30_wiper.gdshader")
	mesh = blades
	material_override = metal
	inner.shader = preload("res://shaders/s30_inner_glass.gdshader")
	pane.mesh = ArrayMesh.new()
	add_child(pane)
	pane.hide()
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.material_override = inner
	# Vertices are stored in blade coordinates, then bent by the vertex shader.
	custom_aabb = AABB(Vector3(-0.63,0.73,-0.54),Vector3(1.24,0.54,0.65))
	set_process(false)

func fit_coupe(glazing: Mesh, seat_x: float) -> void:
	shape = Shape.from_mesh(glazing,seat_x)
	sweeps = shape.blades
	mesh = _assembly(sweeps)
	rain.fit_shape(shape)
	capture_centre = shape.origin+shape.rise*0.48*shape.bounds.size.y
	capture_half_width = shape.bounds.size.x*0.25
	shape.bind(metal)
	metal.set_shader_parameter("measured_crown",shape.texture)
	metal.set_shader_parameter("crown_chart",Vector4(shape.bounds.position.x,shape.bounds.position.y,1.0/shape.bounds.size.x,1.0/shape.bounds.size.y))
	custom_aabb = glazing.get_aabb().grow(0.10)
	pane.mesh = glazing

func install(outer: ShaderMaterial, shell: Mesh, surface: int, ear := Vector3(0.353,1.11,0.384)) -> void:
	glass = outer
	# The rain volume is sorted at the eye, even when its drops are metres
	# beyond the windscreen. Composite the water on the glass in front of it.
	# On 16-unit GL hardware the exterior clear coat (priority 0) binds
	# its two runoff maps over the scene colour and depth units. Read both
	# while they are still valid, after mist and wheel spray (-124 to -111).
	inner.render_priority = -2 if RenderingServer.get_current_rendering_method()=="gl_compatibility" else 4
	var reflection := ShaderMaterial.new()
	reflection.shader = preload("res://shaders/cabin_glass_return.gdshader")
	reflection.render_priority = inner.render_priority+1
	if shape:
		shape.bind(reflection)
		# The sill and driver's eye anchor the dash volume in each cabin.
		reflection.set_shader_parameter("pad_low",Vector3(-0.77,ear.y-0.40,shape.origin.z-0.025))
		reflection.set_shader_parameter("pad_high",Vector3(0.77,ear.y-0.06,ear.z-0.48))
	inner.next_pass = reflection
	if not water:
		tapping = Tapping.new()
		tapping.shape = shape
		tapping.ear = ear
		add_child(tapping)
		water = WaterMap.new()
		water.fit_chart(rain.domain)
		add_child(water)
	if pane.mesh.get_surface_count()==0:
		var arrays := shell.surface_get_arrays(surface)
		rain.fit_glass(arrays)
		(pane.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if not side_water:
		side_rain.fit(pane.mesh)
		side_water = WaterMap.new()
		side_water.fit_chart(side_rain.domain)
		add_child(side_water)
		tapping.fit_doors(side_rain)
	for side: ShaderMaterial in [glass,inner]:
		if shape: shape.bind(side)
		side.set_shader_parameter("screen_drops",water.get_texture())
		side.set_shader_parameter("pinned_beads",preload("res://assets/garage/windscreen-beads.png"))
		side.set_shader_parameter("drop_chart",Vector4(rain.domain.position.x,rain.domain.position.y,1.0/rain.domain.size.x,1.0/rain.domain.size.y))
		side.set_shader_parameter("side_drops",side_water.get_texture())
		var chart := side_rain.domain
		side.set_shader_parameter("side_chart",Vector4(chart.position.x,chart.position.y,1.0/chart.size.x,1.0/chart.size.y))
		side.set_shader_parameter("driver_wipe",sweeps[0])
		side.set_shader_parameter("passenger_wipe",sweeps[1])
	park()

func park() -> void:
	rain.reset()
	side_rain.reset()
	if side_water:
		side_water.upload(side_rain)
		for material: ShaderMaterial in [glass,inner]:
			material.set_shader_parameter("side_film",Vector2.ZERO)
	if tapping: tapping.listen(false)
	if water:
		water.upload(rain)
	stroke = Vector3.ZERO
	last = stroke
	history = Vector4(0,0,-8,-8)
	_display(stroke)
	set_process(false)

func advance(dt: float, precipitation: float, speed: float, film := 0.0, spray := Vector2.ZERO, pressure := Vector2.ONE,
		side_spray := Vector2.ZERO, local_air := Vector3.INF) -> void:
	var previous_pass := history
	last = stroke
	# Incoming drops collect faster in a headwind. Above 75 km/h air
	# drag wins over gravity and sends the large drops towards the roof.
	var rain_rate := precipitation*(0.69+0.018*speed)
	if side_water:
		side_rain.flow(dt,precipitation,film,local_air if local_air.is_finite() else Vector3.BACK*speed,side_spray,pressure)
		side_water.upload(side_rain)
		for material: ShaderMaterial in [glass,inner]:
			material.set_shader_parameter("side_film",side_rain.retained)
	if shape and shape.hand<0.0:
		spray = Vector2(spray.y,spray.x)
		pressure = Vector2(pressure.y,pressure.x)
	var intercept := spray*(0.12+0.030*speed)
	var rate := rain_rate+0.5*(intercept.x+intercept.y)
	stroke.y += rate*dt
	stroke.z += dt*(minf(0.51,0.00012*speed*speed*0.5*(pressure.x+pressure.y))-0.052)
	if stroke.x>=2.0:
		history.z = history.y
		history.w = last.y
		last.x = 0.0
		stroke.x = 0.0
	var restart := rate>0.012 and stroke.y-maxf(0.0,history.w)>=0.22
	if stroke.x>0.0 or restart:
		if stroke.x==0.0:
			history.x = last.y
			half_period = lerpf(0.66,0.44,smoothstep(0.24,1.28,rate))
		stroke.x = minf(stroke.x+dt/half_period,2.0)
		if last.x<1.0 and stroke.x>=1.0:
			history.y = lerpf(last.y,stroke.y,(1.0-last.x)/(stroke.x-last.x))
	if water:
		rain.advance(dt,rain_rate,speed,film,last.x,stroke.x,sweeps,last.y,previous_pass,intercept,pressure)
		water.upload(rain)
		inner.set_shader_parameter("moving_drops",not water.clean)
		tapping.listen(pane.is_visible_in_tree())
		tapping.impacts(rain.impacts,speed)
		tapping.door_impacts(side_rain.impacts,side_rain.impact_speed)
	var interpolate := dt>0.0 and is_physics_interpolated_and_enabled()
	set_process(interpolate)
	if not interpolate:
		_display(stroke)
		if water: water.expose(1.0)
		if side_water: side_water.expose(1.0)

func _process(_dt: float) -> void:
	if is_visible_in_tree():
		var fraction := Engine.get_physics_interpolation_fraction()
		_display(last.lerp(stroke,fraction))
		if water: water.expose(fraction)
		if side_water: side_water.expose(fraction)

func _display(value: Vector3) -> void:
	metal.set_shader_parameter("wipe",value)
	if glass!=null:
		glass.set_shader_parameter("wipe",value)
		glass.set_shader_parameter("stroke_rain",history)
	if pane.visible:
		inner.set_shader_parameter("wipe",value)
		inner.set_shader_parameter("stroke_rain",history)

static func _build(cut: SurfaceTool, shape: Vector4) -> void:
	var x := shape.x
	var t := shape.y
	var a := shape.z
	var b := shape.w
	var mid := 0.5*(a+b)
	var pivot := Vector3.ZERO
	_bar(cut,x,pivot-Vector3.BACK*0.023,Vector3.BACK*0.029,0.019,0.019,1)
	_bar(cut,x,Vector3(0,0,0.028),Vector3(0.081,0.002,0.039),0.012,0.009,1)
	_bar(cut,x,Vector3(0.074,0.002,0.039),Vector3(mid,t,0.037),0.006,0.003,1)
	_bar(cut,x,Vector3(mid-0.018,t,0.031),Vector3(mid+0.018,t,0.031),0.011,0.009,2)
	for arm: float in [-1,1]:
		var quarter := mid+arm*0.25*(b-a)
		var at := Vector3(quarter,t,0.021)
		_bar(cut,x,Vector3(mid,t,0.032),at,0.0065,0.0035,1)
		for claw: float in [-1,1]:
			_bar(cut,x,at,Vector3(quarter+claw*0.078,t,0.010),0.005,0.0025,2)
	# Section breaks let the rubber and spring backing track the crown.
	for part in 12:
		var lo := lerpf(a,b,part/12.0)
		var hi := lerpf(a,b,(part+1)/12.0)
		_bar(cut,x,Vector3(lo,t,0.004),Vector3(hi,t,0.004),0.003,0.005,0,false)
		_bar(cut,x,Vector3(lo,t,0.010),Vector3(hi,t,0.010),0.005,0.0017,1,false)

static func _bar(cut: SurfaceTool, pivot: float, a: Vector3, b: Vector3,
		w: float, h: float, finish: int, capped := true) -> void:
	var axis := (b-a).normalized()
	var x := Vector3.BACK.cross(axis).normalized() if absf(axis.z)<0.9 else Vector3.RIGHT
	var y := axis.cross(x)
	cut.set_uv(Vector2(pivot,finish))
	for j in 6:
		var edges: Array[Vector3] = []
		for k in 2:
			var angle := TAU*(j+k)/6.0
			edges.append(x*w*cos(angle)+y*h*sin(angle))
		cut.set_normal((edges[1]-edges[0]).cross(axis).normalized())
		for k: int in [0,2,3,0,3,1]:
			cut.add_vertex((a if k<2 else b)+edges[k&1])
		if capped:
			for end in 2:
				var tip := a if end==0 else b
				cut.set_normal(axis*(-1.0 if end==0 else 1.0))
				cut.add_vertex(tip)
				cut.add_vertex(tip+edges[end])
				cut.add_vertex(tip+edges[1-end])
