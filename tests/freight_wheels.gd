extends "res://tests/fleet_optics.gd"
## Compare a moving freight wheel to the same disc sampled across the shutter.
const AXLE := -2.64
const HUB_Y := 0.36

func inspect_mesh(mesh: Mesh) -> void:
	var a:=mesh.surface_get_arrays(0)
	var xyz:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var regions:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var patches:={}
	var reach:=0.0
	var front_plate:=-INF
	var rear_plate:=-INF
	var lowest:=INF
	for i in xyz.size():
		var p:=xyz[i]
		var region:=int(regions[i].x)
		if region==20:
			if p.z<0:front_plate=maxf(front_plate,absf(p.x))
			else:rear_plate=maxf(rear_plate,absf(p.x))
		if region!=6:continue
		lowest=minf(lowest,p.y)
		if p.y> -0.0194:continue
		var axle:=AXLE if p.z<0 else (0.76 if p.z<1.7 else 2.56)
		var pair:=int(absf(p.x)<0.74)
		patches[Vector3i(signi(roundi(3*p.x)),roundi(10*axle),pair)]=true
		reach=maxf(reach,absf(p.z-axle))
	check(absf(lowest+0.02)<0.0007 and patches.size()==10 and reach>0.08,
		"ten loaded tyres land on the road with finite contact length")
	check(front_plate-rear_plate>0.13,"the steer and dual rims have opposite offsets")
	print("Contact patches ",patches.size()," half-length ",reach," disc offset difference ",front_plate-rear_plate)

func read_ring(photo: Image) -> PackedFloat32Array:
	var ring:=PackedFloat32Array()
	for i in 96:
		var theta:=TAU*i/96.0
		var target:=Vector3(1,HUB_Y+0.195*cos(theta),AXLE+0.195*sin(theta))
		var c:=photo.get_pixelv(Vector2i(camera.unproject_position(target)))
		ring.append(c.srgb_to_linear().get_luminance())
	return ring

func _run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(700,500)
	var bay:=Bay.new()
	bay.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(bay)
	var traffic:=Fleet.new()
	traffic.track=bay
	bay.add_child(traffic)
	traffic.reset(5000)
	inspect_mesh(traffic.coachwork[2])
	if DisplayServer.get_name()=="headless":
		quit(int(failed))
		return
	bay.add_child(vehicle)
	var body:=traffic._build(vehicle,2,2)
	bay.add_child(camera)
	camera.position=Vector3(3.0,HUB_Y,AXLE)
	camera.look_at(Vector3(0,HUB_Y,AXLE))
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=0.86
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color(0.8,0.82,0.84)
	camera.environment.ambient_light_energy=0.8
	var light:=DirectionalLight3D.new()
	bay.add_child(light)
	light.rotation_degrees=Vector3(-42,66,0)
	var parked:=read_ring(await frame())
	var average:=PackedFloat32Array()
	average.resize(parked.size())
	const SPEED:=31.0
	const SAMPLES:=24
	for i in SAMPLES:
		var travel:=SPEED*((i+0.5)/SAMPLES-0.5)/120.0
		body.set_instance_shader_parameter("odometer",Vector4(travel,0,0,0))
		var ring:=read_ring(await frame())
		for j in ring.size():average[j]+=ring[j]/SAMPLES
	body.set_instance_shader_parameter("odometer",Vector4(0,SPEED,0,0))
	var rolling:=read_ring(await frame())
	var error:=0.0
	for j in average.size():error+=absf(rolling[j]-average[j])/average.size()
	parked.sort()
	rolling.sort()
	var contrast:=parked[88]-parked[8]
	print("Vent ring linear luminance, parked span ",contrast," shutter reconstruction error ",error," rolling span ",rolling[88]-rolling[8])
	check(contrast>0.10 and rolling[88]-rolling[8]<0.65*contrast,"eight open vents resolve at rest and sweep out a band at 112 km/h")
	check(error<0.18*contrast,"the rolling ring agrees with 24 parked phases integrated in linear light")
	quit(int(failed))
