extends RefCounted
## Fine spray retains its release position when the vehicle turns or the road dries.
## Each pair represents the water picked up over one short stretch of road.
const COUNT := 28
const STEP := 0.05
const LIFE := 1.26
var material := ShaderMaterial.new()
var volumes: Array[MultiMeshInstance3D] = []
var next := PackedInt32Array()
var emitted := PackedFloat64Array()
var samples: Image
var history := preload("res://water_history_texture.gd").new()
var dirty := false
const STAGES := 65
var trajectory := Image.create_empty(STAGES,3,false,Image.FORMAT_RGBAF)

func _init() -> void:
	# The optical volume and the glass interception query sample the same
	# trajectory in metres. Only the release speed and tyre gauge vary.
	for i in STAGES:
		var t := LIFE*i/(STAGES-1)
		var lift := 1.0-exp(-7.3*t)
		var capture := 1.0-exp(-6.0*t)
		var slide := lift*(0.62*t-0.32*exp(-1.6*t))
		trajectory.set_pixel(i,0,Color(t-0.32*(1.0-exp(-t/0.32)),0.075*capture,slide,
			smoothstep(0.0,0.077,t)*(1.0-smoothstep(0.32,LIFE,t))/(1.0+2.3*t)))
		trajectory.set_pixel(i,1,Color(0.13+0.38*lift-0.12*t*t,0.66*lift,
			0.15+lift*(0.37+0.29*t),0.66*lift))
		trajectory.set_pixel(i,2,Color(0.21+lift*(0.50+1.01*t),
			1.13+0.36*lift,0.19+0.73*t,lift*smoothstep(0.035,0.39,t)))

func setup(parents: Array[MultiMeshInstance3D]) -> void:
	material.shader = preload("res://shaders/airborne_spray.gdshader")
	material.render_priority = -112
	material.set_shader_parameter("billows",preload("res://shaders/port_turbulence.tres"))
	material.set_shader_parameter("lifetime",LIFE)
	material.set_shader_parameter("trajectory",ImageTexture.create_from_image(trajectory))
	samples = Image.create_empty(COUNT,5*parents.size(),false,Image.FORMAT_RGBAF)
	history.bind(material,&"release_points",samples)
	var bounds := QuadMesh.new()
	bounds.size = Vector2.ONE*2.0
	for i in parents.size():
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_custom_data = true
		mesh.mesh = bounds
		mesh.instance_count = 2*COUNT
		for j in mesh.instance_count:
			mesh.set_instance_transform(j,Transform3D.IDENTITY)
			mesh.set_instance_custom_data(j,Color(i,0,0))
		mesh.visible_instance_count = 0
		var cloud := MultiMeshInstance3D.new()
		cloud.multimesh = mesh
		cloud.material_override = material
		cloud.layers = 1
		cloud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parents[i].add_child(cloud)
		volumes.append(cloud)
	next.resize(parents.size())
	emitted.resize(parents.size())
	clear()

func clear() -> void:
	next.fill(0)
	emitted.fill(-10.0)
	for cloud in volumes:
		cloud.multimesh.visible_instance_count = 0

func release(i: int, axle: Transform3D, contacts: Vector3, speed: float, film: float, seconds: float, exposed := 1.0, floor_edges := Vector2.ZERO, depth_mm := Vector2.ZERO, roof := 1.35) -> void:
	var interval := seconds-emitted[i]
	if speed<12.0 or film<0.11 or interval<STEP-0.0001:
		return
	var slot := next[i]
	var across := Vector2(axle.basis.x.x,axle.basis.x.z).normalized()
	samples.set_pixel(slot,5*i,Color(axle.origin.x,axle.origin.z,across.x,across.y))
	samples.set_pixel(slot,5*i+1,Color(seconds,speed,film,(contacts.y-contacts.x)*0.5))
	samples.set_pixel(slot,5*i+2,Color((contacts.x+contacts.y)*0.5,contacts.z,clampf(interval,STEP,0.09),exposed))
	samples.set_pixel(slot,5*i+3,Color(floor_edges.x,floor_edges.y,depth_mm.x,depth_mm.y))
	samples.set_pixel(slot,5*i+4,Color(clampf(roof-1.35,0,2.0),0,0))
	emitted[i] = seconds
	next[i] = (slot+1)%COUNT
	var cloud := volumes[i]
	cloud.multimesh.visible_instance_count = mini(2*COUNT,cloud.multimesh.visible_instance_count+2)
	# The road bends, so bound the occupied strip from its actual releases.
	# A speed-radius cube also touches lamps in unrelated bays of the tunnel.
	var low := axle.origin
	var high := axle.origin
	var margin := 5.0
	for j in cloud.multimesh.visible_instance_count/2:
		var state := samples.get_pixel(j,5*i+1)
		if seconds-state.r>LIFE: continue
		var point := samples.get_pixel(j,5*i)
		var floor_y := samples.get_pixel(j,5*i+3)
		var at := Vector3(point.r,minf(floor_y.r,floor_y.g),point.g)
		high.y = maxf(high.y,maxf(floor_y.r,floor_y.g))
		low = low.min(at)
		high = high.max(at)
		margin = maxf(margin,5.3+0.20*state.g)
	var pad := Vector3(margin,0,margin)
	cloud.custom_aabb = AABB(low-Vector3.UP*0.5-pad,high-low+Vector3.UP*6.8+2.0*pad)
	dirty = true

func prime(vehicle: Transform3D, station: float, lane: float) -> void:
	# The port preparation draws while the simulation clock is stopped.
	# Submit an already airborne strip to the main eye and the wet-road eye.
	clear()
	for j in 3:
		var metres := 4.0*j+3.0
		var axle := vehicle.translated_local(Vector3(0,0.3,metres))
		release(0,axle,Vector3(lane-0.74,lane+0.74,station-metres),65.0,0.85,-0.30+STEP*j)
	commit(0.0)

func _response(stage: float, row: int) -> Color:
	var i := mini(floori(stage),STAGES-2)
	return trajectory.get_pixel(i,row).lerp(trajectory.get_pixel(i+1,row),stage-i)

func near_view(pose: Transform3D, wind: Vector2, seconds: float) -> bool:
	# Estimate overdraw only. When the estimate is small the original renderer
	# draws every release at native resolution, including very distant ones.
	var to_eye := pose.affine_inverse()
	var load_area := 0.0
	for i in volumes.size():
		var cloud := volumes[i]
		if seconds-emitted[i]>LIFE or not cloud.custom_aabb.grow(24.0).has_point(pose.origin):
			continue
		for j in range(0,cloud.multimesh.visible_instance_count/2,2):
			var state := samples.get_pixel(j,5*i+1)
			var age := seconds-state.r
			if age<0.015 or age>=LIFE: continue
			var axle := samples.get_pixel(j,5*i)
			var road := samples.get_pixel(j,5*i+2)
			var stage := age/LIFE*(STAGES-1)
			var flight := _response(stage,0)
			var size_m := _response(stage,2)
			var base_lift := samples.get_pixel(j,5*i+4).r*size_m.a*smoothstep(12,40,state.g)
			var back := Vector2(-axle.a,axle.b)
			var xz := Vector2(axle.r,axle.g)+back*(0.25-state.g*flight.g)+wind*(flight.r*road.a)
			var ground := samples.get_pixel(j,5*i+3)
			var at := to_eye*Vector3(xz.x,(ground.r+ground.g)*0.5+0.8+0.60*base_lift,xz.y)
			var radius := size_m.g*state.g*road.b+size_m.b+1.0
			if -at.z+radius<0.2 or -at.z-radius>15.0 or absf(at.x)>maxf(0.0,-at.z)*1.5+radius:
				continue
			var depth := maxf(0.5,-at.z-0.7*radius)
			load_area += minf(1.0,(size_m.r+0.9)*(1.0+0.22*base_lift)/(depth*depth))
			if load_area>0.38: return true
	return false

func intercepted(receiver: int, shell: Transform3D, wind: Vector2, seconds: float,
		centre_local := preload("res://windscreen_rain.gd").ORIGIN+0.29*preload("res://windscreen_rain.gd").RISE, half_width := 0.39) -> Vector2:
	# Two areas of the actual raked pane can enter a neighbour's trail at
	# different times. Exclude our own spray when turning back across it.
	var centre := shell*centre_local
	var pane := Vector2(centre.x,centre.z)
	var half_pane := shell.basis.x*half_width
	var result := Vector2.ZERO
	for i in volumes.size():
		var cloud := volumes[i]
		if i==receiver or seconds-emitted[i]>LIFE or not cloud.custom_aabb.grow(24.0+half_width).has_point(centre):
			continue
		var count := cloud.multimesh.visible_instance_count/2
		for j in count:
			var axle := samples.get_pixel(j,5*i)
			var relative := pane-Vector2(axle.r,axle.g)
			if relative.length_squared()>24.0*24.0:
				continue
			var state := samples.get_pixel(j,5*i+1)
			var age := seconds-state.r
			if age<=0.0 or age>=LIFE:
				continue
			var road := samples.get_pixel(j,5*i+2)
			var stage := age/LIFE*(STAGES-1)
			var flight := _response(stage,0)
			var loft := _response(stage,1)
			var spread := _response(stage,2)
			var fast := smoothstep(12.0,59.0,state.g)
			var base_lift := samples.get_pixel(j,5*i+4).r*spread.a*smoothstep(12,40,state.g)
			var widening := 1.0+0.22*base_lift
			var deepening := 1.0+0.31*base_lift
			var gauge := clampf(state.a/0.745,0.84,1.40)
			var right := Vector2(axle.b,axle.a)
			var back := Vector2(-right.y,right.x)
			relative -= back*(0.25-state.g*flight.g)+wind*(flight.r*road.a)
			var local := Vector3(relative.dot(right),centre.y-gauge*(loft.r+fast*loft.g)-0.60*base_lift,relative.dot(back))
			var radii := Vector3(spread.r*gauge*widening,gauge*(loft.b+fast*loft.a)*deepening,spread.g*state.g*road.b+spread.b)
			var ground := samples.get_pixel(j,5*i+3)
			var lateral := Vector2(half_pane.x,half_pane.z)
			var half_local := Vector3(lateral.dot(right),half_pane.y,lateral.dot(back))
			for half in 2:
				var at := local+half_local*(-1.0 if half==0 else 1.0)
				var along := at.z/radii.z
				for sign_x: float in [-1,1]:
					var height := (at.y-(ground.r if sign_x<0.0 else ground.g))/radii.y
					var cross_section := 1.0-height*height-along*along
					var across := (at.x-sign_x*(state.a+flight.b*gauge-0.34*base_lift))/radii.x
					var kernel := maxf(0.0,cross_section-across*across)
					var depth := ground.b if sign_x<0.0 else ground.a
					result[half] += state.b*(1.0+1.6*smoothstep(0.35,6.0,depth))*fast*flight.a*kernel*kernel/(widening*deepening)
	return result.clamp(Vector2.ZERO,Vector2.ONE*1.6)

func commit(seconds: float) -> void:
	for i in volumes.size():
		if seconds-emitted[i]>LIFE and volumes[i].multimesh.visible_instance_count>0:
			volumes[i].multimesh.visible_instance_count = 0
			next[i] = 0
	if dirty:
		history.publish(samples)
		dirty = false
