extends Node3D

var rainfall := 0.0
var wetness := 0.70
var body_film := 0.0
var rival_film := PackedFloat32Array()
var local_film := 0.0
var wheel_sweep := Vector4.ZERO
var wheel_water_mm := Vector4.ZERO
const Weather = preload("res://profiles.gd").Weather
var mode := Weather.DUSK
var after_dark: bool:
	get: return mode==Weather.NIGHT
	set(value): mode = Weather.NIGHT if value else Weather.DUSK
var sunny: bool:
	get: return mode==Weather.SUNNY
var rain_material := ShaderMaterial.new()
var rain_mesh: MultiMeshInstance3D
const DROP_BATCH := 32
var rain_time := 0.0
var last_view_time := -1.0
var last_view := Transform3D.IDENTITY
var mist := MeshInstance3D.new()
const WAKE_PAIRS := 32
const WAKE_LIFE := 0.46
const GRID_SIZE := preload("res://wet_tracks.gd").MAX_RACERS
var vehicle_count := GRID_SIZE+preload("res://traffic.gd").HARBOR_SCHEDULE.size()
const Drainage = preload("res://road_water.gd")
var wakes: Array[MultiMeshInstance3D] = []
var wake_slot := PackedInt32Array()
var last_spray := PackedFloat64Array()
var spray_material := ShaderMaterial.new()
var spray_samples: Image
var spray_buffer := preload("res://water_history_texture.gd").new()
var new_spray := false
var airborne := preload("res://spray_wake.gd").new()
var paths := preload("res://wet_tracks.gd").new()
var pavement: ShaderMaterial
var sample_time := 0.0
var tick_span := 0.0
var lamps := PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
const Showers := preload("res://harbor_showers.gd")
var field_clock := Vector2.ZERO
const Sunlight = preload("res://port_sunlight.gd")
const WIND := Sunlight.WIND
var portal_pair := PackedVector3Array()
# Centre, image plane and depth extent of the light-space mist shadows.
const AIR_CENTRE := Vector3(105.0,0.0,-1330.0)
const AIR_EXTENT := Vector3(1280.0,560.0,2600.0)
const SUN := Sunlight.SUN
const MOON := Sunlight.MOON
var front := Vector4.ZERO
var cabin_air: SubViewport
var spray_grid: SubViewport

func weather_view(camera: Camera3D, pose: Transform3D, glass: MeshInstance3D, racing: bool) -> void:
	var enabled := glass!=null and glass.mesh.get_surface_count()>0
	if enabled and not cabin_air:
		cabin_air = preload("res://cabin_air_range.gd").new()
		add_child(cabin_air)
		for material: ShaderMaterial in [airborne.material,mist.material_override]:
			material.set_shader_parameter("glazing_depth",cabin_air.get_texture())
	if cabin_air and enabled!=(cabin_air.render_target_update_mode==SubViewport.UPDATE_ALWAYS):
		for material: ShaderMaterial in [airborne.material,mist.material_override]:
			material.set_shader_parameter("seated_eye",enabled)
	if enabled:
		cabin_air.follow(camera,pose,glass)
	elif cabin_air and cabin_air.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
		cabin_air.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var gate := preload("res://port_render_size.gd").pixels(camera.get_viewport())
	if racing and gate.x*gate.y>=4000000.0 and camera.projection==Camera3D.PROJECTION_PERSPECTIVE and airborne.near_view(pose,WIND,rain_time):
		if not spray_grid:
			spray_grid = preload("res://near_spray.gd").new()
			add_child(spray_grid)
			spray_grid.setup(self)
		if enabled:
			spray_grid.resolve.set_shader_parameter("glazing_depth",cabin_air.get_texture())
		spray_grid.resolve.set_shader_parameter("seated_eye",enabled)
		spray_grid.follow(camera,pose,self)
	elif spray_grid:
		spray_grid.enable(false)

static func light_space(moon: bool) -> Transform3D:
	var euler := (MOON if moon else SUN)*(PI/180.0)
	return Transform3D(Basis.from_euler(euler),AIR_CENTRE)

func light_rotation() -> Vector3:
	if sunny: return Vector3(-42.0,-156.5,0.0)
	return MOON if after_dark else SUN

func direct_light(point: Vector3, seconds: float) -> float:
	if sunny: return 1.0
	return Sunlight.direct_fraction(Sunlight.transmission(point,seconds,after_dark))

func key_color(rain: float) -> Color:
	if sunny: return Color("#fff4dd")
	return Color("#c1cee4") if after_dark else Color("#ffddb9").lerp(Color("#e1d9d3"),rain)

func key_energy() -> float:
	if sunny: return 1.90
	return 0.205 if after_dark else 1.64

func regional_rain(t: float) -> float:
	if sunny: return 0.0
	return 0.16*(1.0-smoothstep(0.0,22.0,t)) if after_dark else 0.05+0.84*smoothstep(1,10,t)*(1.0-smoothstep(17,43,t))

func local_rain(xz: Vector2, t: float) -> float:
	if sunny: return 0.0
	# Two slanting bands blown across the bridge and the container apron.
	var phase := Showers.clock(t)
	var local := 0.0
	if phase.y>0.0:
		local = Showers.sample(xz,phase.x).r
		if phase.y>=1.0: return local
	var p := xz-WIND*t
	var bridge := (p.y+0.28*p.x+824.0)/239.0
	var apron := (p.y-0.53*p.x+1890.0)/174.0
	var opening := regional_rain(t)*minf(1.10,0.18+0.94*exp(-bridge*bridge)+0.88*exp(-apron*apron))
	return lerpf(opening,local,phase.y)

func setup(portal: Vector3, road_forward: Vector3, length_m: float, surface: ShaderMaterial) -> void:
	portal_pair = PackedVector3Array([portal,portal+road_forward*length_m])
	pavement = surface
	paths.texture.bind(pavement,&"tire_paths",paths.stations)
	rain_material.shader = preload("res://shaders/road_rain.gdshader")
	rain_material.set_shader_parameter("shells",preload("res://assets/garage/rain-shells.png"))
	rain_material.set_shader_parameter("exposure",preload("res://rolling_wheels.gd").EXPOSURE)
	rain_material.set_shader_parameter("portal",portal)
	rain_material.set_shader_parameter("forward",Vector2(road_forward.x,road_forward.z))
	rain_material.set_shader_parameter("tunnel_length",length_m)
	var drops := MultiMesh.new()
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.use_custom_data = true
	drops.mesh = QuadMesh.new()
	const RAIN_SEEDS := 960
	const OFFSETS := 4
	drops.instance_count = RAIN_SEEDS*OFFSETS
	drops.visible_instance_count = 0
	var random := RandomNumberGenerator.new()
	random.seed = 6709
	for i in RAIN_SEEDS:
		var seed_point := Vector3(random.randf(),random.randf(),random.randf())
		for j in OFFSETS:
			var p := (seed_point+j*Vector3(0.618034,0.414214,0.732051)).posmod(1.0)
			var index := j*RAIN_SEEDS+i
			drops.set_instance_transform(index,Transform3D.IDENTITY)
			drops.set_instance_custom_data(index,Color(p.x,p.y,p.z,1.0))
	rain_mesh = MultiMeshInstance3D.new()
	rain_mesh.multimesh = drops
	rain_mesh.material_override = rain_material
	rain_mesh.custom_aabb = AABB(Vector3.ONE*-14.0,Vector3.ONE*28.0)
	rain_mesh.layers = 2
	rain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain_mesh)
	spray_material.shader = preload("res://shaders/tire_spray.gdshader")
	# A filtered noise field keeps the fine spray from sparkling at distance.
	var turbulence := Image.create_empty(64,64,false,Image.FORMAT_RG8)
	for y in 64:
		for x in 64:
			turbulence.set_pixel(x,y,Color(random.randf(),random.randf(),0.0))
	turbulence.generate_mipmaps()
	var noise := ImageTexture.create_from_image(turbulence)
	spray_material.set_shader_parameter("turbulence",noise)
	var veil := ShaderMaterial.new()
	veil.shader = preload("res://shaders/sea_mist.gdshader")
	veil.set_shader_parameter("turbulence",noise)
	for material: ShaderMaterial in [veil,rain_material,spray_material]:
		material.set_shader_parameter("casters",preload("res://assets/harbor/air-shadows.png"))
		material.set_shader_parameter("extent_m",AIR_EXTENT)
	veil.set_shader_parameter("portal",portal)
	veil.set_shader_parameter("forward",Vector2(road_forward.x,road_forward.z))
	veil.set_shader_parameter("tunnel_length",length_m)
	veil.render_priority = -124
	var frame := QuadMesh.new()
	frame.size = Vector2(2,2)
	mist.mesh = frame
	mist.material_override = veil
	mist.layers = 1
	mist.custom_aabb = AABB(Vector3.ONE*-4500,Vector3.ONE*9000)
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist)
	var sheet := _spray_sheet()
	var drops_mesh := _bow_drops(random)
	for axle_index in 2*vehicle_count:
		var drops_by_axle := MultiMesh.new()
		drops_by_axle.transform_format = MultiMesh.TRANSFORM_3D
		drops_by_axle.use_custom_data = true
		drops_by_axle.mesh = drops_mesh if axle_index>=vehicle_count else sheet
		drops_by_axle.instance_count = 2*WAKE_PAIRS
		for i in drops_by_axle.instance_count:
			drops_by_axle.set_instance_transform(i,Transform3D.IDENTITY)
			drops_by_axle.set_instance_custom_data(i,Color(axle_index,float(axle_index>=vehicle_count),0))
		drops_by_axle.visible_instance_count = 0
		var wake := MultiMeshInstance3D.new()
		wake.multimesh = drops_by_axle
		wake.material_override = spray_material
		wake.layers = 2
		wake.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wake)
		wakes.append(wake)
	airborne.setup(wakes.slice(0,vehicle_count))
	airborne.material.set_shader_parameter("casters",preload("res://assets/harbor/air-shadows.png"))
	airborne.material.set_shader_parameter("extent_m",AIR_EXTENT)
	airborne.material.set_shader_parameter("wind_mps",WIND)
	wake_slot.resize(wakes.size())
	last_spray.resize(wakes.size())
	spray_samples = Image.create_empty(WAKE_PAIRS,5*wakes.size(),false,Image.FORMAT_RGBAF)
	spray_buffer.bind(spray_material,&"axle_samples",spray_samples)

func _spray_sheet() -> ArrayMesh:
	# The low fan and two tilted slices share the axle sample along each join.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 3:
		for section in 4:
			for corner: int in [0,1,2,1,3,2]:
				var u := (section+(corner&1))*0.25
				var v := float(corner>>1)
				surface.set_uv(Vector2(u,v))
				surface.add_vertex(Vector3(u,v,layer))
	surface.index()
	return surface.commit()

func _bow_drops(random: RandomNumberGenerator) -> ArrayMesh:
	# Each contact emits one packet per physics tick. The vertices of a
	# drop share its launch seed and take their projected shape on the GPU.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for drop in 64:
		var spray := Color(random.randf(),random.randf(),random.randf(),random.randf())
		var offset := Vector2(random.randf(),random.randf())
		for corner: Vector2 in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(1,0)]:
			mesh.set_color(spray)
			mesh.set_uv(corner)
			mesh.set_uv2(offset)
			mesh.add_vertex(Vector3(corner.x,corner.y,0))
	mesh.index()
	return mesh.commit()

func reset() -> void:
	last_view_time = -1.0
	field_clock = Vector2.ZERO
	wetness = 0.0 if sunny else (0.87 if after_dark else 0.70)
	pavement.set_shader_parameter("retained_water",wetness)
	mist.visible = not sunny
	rainfall = 0.0
	rain_mesh.hide()
	_set_drop_count(0.0)
	body_film = 0.0 if sunny else (0.17 if after_dark else 0.38)
	rival_film.resize(GRID_SIZE-1)
	rival_film.fill(body_film)
	local_film = 0.0
	wheel_sweep = Vector4.ZERO
	wheel_water_mm = Vector4.ZERO
	sample_time = 0.0
	tick_span = 0.0
	_clock(0.0)
	paths.clear()
	spray_material.set_shader_parameter("after_dark",after_dark)
	rain_material.set_shader_parameter("after_dark",after_dark)
	rain_material.set_shader_parameter("pupil_diameter",0.0045 if after_dark else 0.0033)
	var veil := mist.material_override as ShaderMaterial
	for material: ShaderMaterial in [veil,rain_material,spray_material,airborne.material]:
		material.set_shader_parameter("to_light",light_space(after_dark).affine_inverse())
	airborne.clear()
	airborne.material.set_shader_parameter("after_dark",after_dark)
	wake_slot.fill(0)
	last_spray.fill(-1.0)
	for wake in wakes:
		wake.multimesh.visible_instance_count = 0

func advance(dt: float, time_s: float, s: float, track, car, rivals: Array, camera: Camera3D, traffic: Array = []) -> void:
	# The scalar is the opening shower's reservoir. Later each section takes
	# its stored water from the passing field at its own world position.
	field_clock = Vector2.ZERO if sunny else Showers.clock(time_s)
	var mean_rain := regional_rain(time_s)
	var point: Vector3 = car.global_position
	rainfall = local_rain(Vector2(point.x,point.z),time_s)
	if not sunny:
		wetness = clampf(wetness+dt*(mean_rain*0.015-(1.0-mean_rain)*0.004),0.08,0.94)
	pavement.set_shader_parameter("retained_water",wetness)
	local_film = stored_water(point)*_exposure(s,track.tunnel_start,track.tunnel_end,30.0)
	var outside := _exposure(s,track.tunnel_start,track.tunnel_end,3.0)
	# New rain collects only under open sky. Airflow strips existing beads
	# gradually, so their highlights survive the first few rows of tunnel lights.
	body_film = _wet_panels(0,car,body_film,rainfall*outside,dt,time_s,outside)
	for i in rivals.size():
		var rival = rivals[i]
		var lead: Vector3 = rival.global_position
		var exposure := _exposure(rival.s,track.tunnel_start,track.tunnel_end,3.0)
		var incident := local_rain(Vector2(lead.x,lead.z),time_s)*exposure
		rival_film[i] = _wet_panels(i+1,rival,rival_film[i],incident,dt,time_s,exposure)
	rain_mesh.global_position = camera.global_position
	# The camera follows the car across the threshold. Clip individual drops
	# at the roof until the entire rain volume has passed through the portal.
	rain_mesh.visible = rainfall>0.001 and (s<track.tunnel_start+19.0 or s>track.tunnel_end-15.0)
	_set_drop_count(rainfall)
	rain_material.set_shader_parameter("near_tunnel",s>track.tunnel_start-30 and s<track.tunnel_end+30)
	sample_time = time_s
	tick_span = dt
	for i in lamps.size():
		var lamp: SpotLight3D = track.street_lights[i]
		var pos := lamp.global_position
		var power := lamp.light_energy if lamp.visible else 0.0
		lamps[i] = Vector4(pos.x,pos.y,pos.z,power if lamp.light_color.r>lamp.light_color.b else -power)
	spray_material.set_shader_parameter("street_lamps",lamps)
	rain_material.set_shader_parameter("street_lamps",lamps)
	airborne.material.set_shader_parameter("street_lamps",lamps)
	if tick_span<=0.0 or not is_physics_interpolated_and_enabled():
		_clock(time_s)
	for i in wakes.size():
		if time_s-last_spray[i]>WAKE_LIFE and wakes[i].multimesh.visible_instance_count>0:
			wakes[i].multimesh.visible_instance_count = 0
			wake_slot[i] = 0
	_racer(0,car,track,s)
	for i in rivals.size():
		_racer(i+1,rivals[i],track,rivals[i].s)
	for row: Dictionary in traffic:
		if absf(row.s-s)>168.0:
			continue
		var vehicle: Node3D = row.node
		for pair in 2:
			var z: float = row.front_z if pair==0 else row.rear.y
			var contact := traffic_contact(row,z)
			var water := traffic_water(track,row,z,contact)
			var film := 0.5*(water.x+water.y)
			if film<0.03: continue
			var depth := Vector2(water.z,water.w)
			var channel: int = GRID_SIZE+row.slot
			if pair==0:
				channel += vehicle_count
			else:
				var lane := roundi(row.x/track.LANE_WIDTH)+1
				paths.record(paths.RACER_AXLES+row.slot,paths.RACER_AXLES+lane,contact,time_s)
			var axle := vehicle.transform.translated_local(Vector3(0,0,z))
			_wake(track,channel,axle,contact,row.speed,film,0.12,depth,0.0,row.height)
	airborne.commit(time_s)
	paths.commit()
	if new_spray:
		spray_buffer.publish(spray_samples)
		new_spray = false

func _set_drop_count(rate: float) -> void:
	# Populated batches keep their physical diameter, shutter and brightness.
	# Fade in just one batch so a passing shower can change continuously.
	var drops := rain_mesh.multimesh
	var desired := clampf(rate,0.0,1.0)*drops.instance_count
	var full := floori(desired/DROP_BATCH)*DROP_BATCH
	var count := mini(ceili(desired/DROP_BATCH)*DROP_BATCH,drops.instance_count)
	if drops.visible_instance_count!=count:
		drops.visible_instance_count = count
	rain_material.set_shader_parameter("rain_band",Vector2(full,(desired-full)/DROP_BATCH))

func _process(_dt: float) -> void:
	if tick_span>0.0 and is_visible_in_tree() and is_physics_interpolated_and_enabled():
		_clock(sample_time-tick_span*(1.0-Engine.get_physics_interpolation_fraction()))

func _clock(seconds: float) -> void:
	rain_time = seconds
	RenderingServer.global_shader_parameter_set("shower_clock",Vector2.ZERO if sunny else Showers.clock(seconds))
	RenderingServer.global_shader_parameter_set("west_optic",preload("res://west_light.gd").direction(seconds))
	var drift := WIND*seconds
	front = Vector4(drift.x,drift.y,float(not sunny),regional_rain(seconds))
	RenderingServer.global_shader_parameter_set("port_front",front)
	if portal_pair.size()==2:
		var near_beam := direct_light(portal_pair[0],seconds)
		var far_beam := direct_light(portal_pair[1],seconds)
		RenderingServer.global_shader_parameter_set("portal_beam",Vector2(near_beam,far_beam))
	pavement.set_shader_parameter("contact_clock",seconds)
	rain_material.set_shader_parameter("clock_s",seconds)
	spray_material.set_shader_parameter("clock_s",seconds)
	airborne.material.set_shader_parameter("clock_s",seconds)

func expose_rain(pose: Transform3D, car, rivals: Array) -> void:
	if not rain_mesh or not rain_mesh.is_visible_in_tree():
		last_view_time = -1.0
		return
	var dt := rain_time-last_view_time
	if last_view_time<0.0 or absf(dt)>0.00001 or not last_view.is_equal_approx(pose):
		var translation: Vector3 = car.velocity
		var spin := Vector3.ZERO
		# A cut or a restart has no shutter interval connecting the two eyes.
		# Fall back to the carrier speed for that first exposure.
		if last_view_time>=0.0 and dt>0.0001 and dt<0.12:
			var displacement := pose.origin-last_view.origin
			var turn := (pose.basis*last_view.basis.inverse()).get_rotation_quaternion()
			if turn.w<0.0: turn = -turn
			var angle := turn.get_angle()
			if displacement.length()<0.07+(car.velocity.length()+25.0)*dt and angle<0.012+8.0*dt:
				translation = displacement/dt
				if angle>0.0001: spin = turn.get_axis()*angle/dt
		rain_material.set_shader_parameter("motion",translation)
		rain_material.set_shader_parameter("eye_spin",spin)
		last_view = pose
		last_view_time = rain_time
	_shelter(car,pose.origin,&"player",&"world_to_player")
	var closest: Node3D
	var distance := 225.0
	for other in rivals:
		var gap := pose.origin.distance_squared_to(other.global_position)
		if gap<distance:
			closest = other
			distance = gap
	_shelter(closest,pose.origin,&"rival",&"world_to_rival")

func _shelter(car, eye: Vector3, slot: StringName, matrix: StringName) -> void:
	var carrier := Vector4(0,0,0,-1)
	if car and car.coachwork and car.is_visible_in_tree() and eye.distance_squared_to(car.global_position)<225.0:
		var body: Node3D = car.coachwork
		var pose := body.get_global_transform_interpolated() if body.is_physics_interpolated_and_enabled() else body.global_transform
		rain_material.set_shader_parameter(matrix,pose.affine_inverse())
		carrier = Vector4(car.velocity.x,car.velocity.y,car.velocity.z,car.garage_index)
	rain_material.set_shader_parameter(slot,carrier)

func _exposure(s: float, start: float, end: float, depth: float) -> float:
	return 1.0-smoothstep(start,start+depth,s)*(1.0-smoothstep(end-depth,end,s))

func stored_water(point: Vector3) -> float:
	if field_clock.y<=0.0: return wetness
	var field := Showers.sample(Vector2(point.x,point.z),field_clock.x)
	return lerpf(wetness,field.g,field_clock.y)

func road_film(s: float, track, across := 0.0) -> float:
	var stored := stored_water(track.point(s,across)) if field_clock.y>0.0 else wetness
	if s<0.0 or s>=track.length: s = fposmod(s,track.length)
	return stored*(1.0-0.98*smoothstep(track.tunnel_start,track.tunnel_start+36.0,s)*
		(1.0-smoothstep(track.tunnel_end-23.0,track.tunnel_end,s)))

static func traffic_contact(row: Dictionary, z: float) -> Vector3:
	var centre:float = row.x-z*sin(row.yaw)
	var half_span:float = row.rear.x*cos(row.yaw)
	return Vector3(centre-half_span,centre+half_span,row.s-z*cos(row.yaw))

func traffic_water(track, row: Dictionary, z: float, contact: Vector3) -> Vector4:
	var water := Vector4.ZERO # left/right film, then left/right depth in mm
	var skew:float = row.rear.x*sin(row.yaw)
	# A following tyre sees the swept strip until the body yaws across it.
	var offset:float = absf((z-row.front_z)*sin(row.yaw))
	var retained := 1.0 if z==row.front_z else lerpf(0.24,1.0,smoothstep(0.0,0.24,offset))
	for side in 2:
		var station := contact.z+(skew if side==0 else -skew)
		water[side] = road_film(station,track,contact[side])
		water[side+2] = retained*Drainage.depth_mm(contact[side],station,water[side])
	return water

func _racer(index: int, vehicle, track, s: float) -> void:
	if not vehicle.visible:
		return
	var film := road_film(s,track)
	var speed: float = vehicle.velocity.length()
	vehicle.wheel_exposure.wet(film,speed,tick_span)
	var bed: Basis = track.road_basis(s)
	var across := bed.x
	var along := -bed.z
	var centre: Vector3 = track.point(s)
	for pair in 2:
		var left := to_local(vehicle.spin_wheels[2*pair].global_position)
		var right := to_local(vehicle.spin_wheels[2*pair+1].global_position)
		var axle := Transform3D(vehicle.basis,(left+right)*0.5)
		var station := s+(axle.origin-centre).dot(along)
		var contact := Vector3((left-centre).dot(across),(right-centre).dot(across),station)
		var row := 2*index+pair
		var breadth := Vector2(vehicle.footprint_width[2*pair],vehicle.footprint_width[2*pair+1])
		var slip: float = vehicle.wheelspin[pair]/maxf(5.0,speed)
		var axle_film := road_film(station,track,(contact.x+contact.y)*0.5)
		var depth := Vector2.ZERO
		var rubber := Vector2.ZERO
		for side in 2:
			var patch := left if side==0 else right
			var wheel_station := s+(patch-centre).dot(along)
			var tire_film := road_film(wheel_station,track,contact[side])
			var sliding := maxf(slip,vehicle.brake_slip[2*pair+side])
			rubber[side] = smoothstep(0.20,0.82,sliding)*smoothstep(3.0,12.0,speed)*(1.0-0.91*tire_film)
			depth[side] = Drainage.depth_mm(contact[side],wheel_station,tire_film)
			if index==0:
				wheel_sweep[2*pair+side] = paths.swept_fraction(contact[side],wheel_station,breadth[side],
					sample_time,axle_film)
				depth[side] *= 1.0-0.90*wheel_sweep[2*pair+side]
			if pair==1 and depth[side]>0.0:
				var cleared := paths.swept_fraction(contact[side],wheel_station,breadth[side],sample_time,axle_film,2*index)
				depth[side] *= 1.0-0.90*cleared
			if index==0: wheel_water_mm[2*pair+side] = depth[side]
		if index==0:
			var cleared := (wheel_sweep[2*pair]+wheel_sweep[2*pair+1])*0.5
			axle_film *= 1.0-0.27*cleared
		paths.record(row,row,contact,sample_time,breadth,rubber)
		if axle_film>=0.03:
			var steer: float = 0.5*(vehicle.wheels[0].rotation.y+vehicle.wheels[1].rotation.y) if pair==0 else 0.0
			_wake(track,index+(vehicle_count if pair==0 else 0),axle,contact,speed,axle_film,vehicle.brake_light.light_energy/2.8,depth,steer,vehicle.spec.size.y)

	# Water remaining under the four contact patches feeds the next physics
	# tick and the wet-tyre mix. Weight each tyre by its actual normal force.
	if index==0:
		var load_n: Vector4 = vehicle.suspension.normal_forces()
		var weight := load_n.dot(Vector4.ONE)
		if weight>0.0:
			local_film *= 1.0-0.27*wheel_sweep.dot(load_n)/weight

func _wake(track, index: int, axle: Transform3D, contact: Vector3, speed: float, film: float, stop_light: float, depth: Vector2, steer := 0.0, roof := 1.35) -> void:
	var front := index>=vehicle_count
	if front and (speed<7.0 or maxf(depth.x,depth.y)<0.12): return
	var floor_edges := Vector2(track.point(contact.z,contact.x).y,track.point(contact.z,contact.y).y)
	if not front:
		airborne.release(index,axle,contact,speed,film,sample_time,_exposure(contact.z,track.tunnel_start,track.tunnel_end,4.0),floor_edges,depth,roof)
	var wake := wakes[index]
	var drops := wake.multimesh
	if film<=0.10 or speed<=7.0:
		return
	var slot := wake_slot[index]
	var previous := posmod(slot-1,WAKE_PAIRS)
	if drops.visible_instance_count==0 or sample_time-last_spray[index]>0.04:
		previous = slot
	last_spray[index] = sample_time
	# Adjacent slices read the same full-precision contact at their common
	# edge. Extrapolating it from speed opens cracks on a turn.
	var row := 5*index
	spray_samples.set_pixel(slot,row,Color(sample_time,speed,film,previous))
	spray_samples.set_pixel(slot,row+1,Color(contact.x,contact.y,contact.z,stop_light))
	spray_samples.set_pixel(slot,row+2,Color(axle.origin.x,axle.origin.z,axle.basis.x.x,axle.basis.x.z))
	spray_samples.set_pixel(slot,row+3,Color(floor_edges.x,floor_edges.y,axle.basis.z.y,0))
	spray_samples.set_pixel(slot,row+4,Color(depth.x,depth.y,steer,0))
	new_spray = true
	drops.visible_instance_count = mini(drops.visible_instance_count+2,2*WAKE_PAIRS)
	wake_slot[index] = (slot+1)%WAKE_PAIRS
	wake.custom_aabb = AABB(axle.origin-Vector3(48,4,48),Vector3(96,10,96))


func _wet_panels(index: int, car, film: float, incident: float, dt: float, seconds: float, exposure: float) -> float:
	var deposition := 0.72*incident
	var rate: float = deposition+0.017+car.velocity.length()*0.00125
	var wet := lerpf(film,deposition/rate,1.0-exp(-rate*dt))
	var spray := Vector2.ZERO
	var sides := Vector2.ZERO
	if car.wipers:
		var pose: Transform3D = car.coachwork.global_transform
		spray = airborne.intercepted(index,pose,WIND,seconds,car.wipers.capture_centre,car.wipers.capture_half_width)
		if car.wipers.side_water:
			var doors = car.wipers.side_rain
			sides = airborne.intercepted(index,pose,WIND,seconds,doors.pickup,doors.half_width)
	car.wet_body(wet,dt,incident,spray,sides,Vector3(WIND.x,0,WIND.y)*exposure)
	return wet
