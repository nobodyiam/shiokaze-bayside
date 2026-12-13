extends Node3D
# Wheel radius and body dimensions are in metres. Top speeds are in m/s.
# Chassis tuning specifies sprung kg, unsprung kg per wheel and front/rear ride Hz.
# The Z keeps its individually specified strut and roll-bar rates.
const GARAGE = [
	{
		"name": "Devil Z", "model": preload("res://assets/garage/devil-z.glb"),
		"lens": Vector4(0.154,0.154,0.406,0.100), "head": Vector3(0.628,0.648,-1.876), "stop": Vector3(0.460,0.626,2.025),
		"chassis": Vector4(1000,36,0,0),
		"max_kmh": 380, "brake_bias": 0.72, "antilock": false, "voice": 0, "spokes": 8, "balance": Vector2(0.46,0.52), "shadow": 0, "rear_drive": 1.0,
		"top": 75.0, "accel": 16.8, "turn": 1.30, "grip": 4.3,
		"radius": 0.305, "size": Vector3(1.72, 1.26, 4.12), "designation": "Fairlady Z  /  S30", "hint": "Ease off the brakes before turning on wet roads"
	},
	{
		"name": "Blackbird", "model": preload("res://assets/garage/blackbird.glb"),
		"lens": Vector4(0.175,0.175,0.290,0.113), "head": Vector3(0.637,0.698,-1.687), "stop": Vector3(0.553,0.616,2.026),
		"chassis": Vector4(1250,39,1.77,1.86),
		"max_kmh": 420, "brake_bias": 0.62, "antilock": true, "voice": 1, "spokes": 12, "balance": Vector2(0.46,0.40), "shadow": 1, "rear_drive": 1.0,
		"top": 85.0, "accel": 18.8, "turn": 1.04, "grip": 2.7,
		"radius": 0.320, "size": Vector3(1.80, 1.30, 4.23), "designation": "911 Turbo 3.6  /  964", "hint": "Fastest on the straights. Brake early for corners"
	},
	{
		"name": "Reina’s R32", "model": preload("res://assets/garage/reina-r32.glb"),
		"lens": Vector4(0.35,0.128,0.368,0.176), "head": Vector3(0.640,0.556,-2.212), "stop": Vector3(0.490,0.688,2.291),
		"chassis": Vector4(1305,40,1.72,1.85),
		"max_kmh": 365, "brake_bias": 0.75, "antilock": true, "voice": 2, "spokes": 5, "balance": Vector2(0.49,0.58), "shadow": 2, "rear_drive": 0.55,
		"top": 69.0, "accel": 16.2, "turn": 1.54, "grip": 6.2,
		"radius": 0.316, "size": Vector3(1.76, 1.33, 4.55), "designation": "Skyline GT-R  /  BNR32", "hint": "AWD · ABS lets you steer under hard braking"
	},
	{
		"name": "Akashio MR", "model": preload("res://assets/garage/akashio-mr.glb"),
		"lens": Vector4(0.231,0.101,0.424,0.104), "head": Vector3(0.590,0.605,-1.810), "stop": Vector3(0.52,0.645,2.079),
		"chassis": Vector4(1070,34,2.00,2.10),
		"max_kmh": 405, "brake_bias": 0.65, "antilock": true, "voice": 3, "spokes": 5, "balance": Vector2(0.42,0.44), "shadow": 6, "rear_drive": 1.0,
		"top": 82.0, "accel": 18.5, "turn": 1.41, "grip": 5.2,
		"radius": 0.310, "size": Vector3(1.82,1.17,4.22), "designation": "Akashio MR  /  MR-24", "hint": "Mid-engine coupe with strong corner exits"
	},
	{
		"name": "Umitsubame R", "model": preload("res://assets/garage/umitsubame-r.glb"),
		"lens": Vector4(0.238,0.106,0.18,0.104), "head": Vector3(0.603,0.545,-1.868), "stop": Vector3(0.65,0.732,1.842),
		"chassis": Vector4(884,29,1.70,1.84),
		"max_kmh": 340, "brake_bias": 0.79, "antilock": false, "voice": 4, "spokes": 5, "balance": Vector2(0.47,0.62), "shadow": 7, "rear_drive": 0.0,
		"top": 67.0, "accel": 17.1, "turn": 1.58, "grip": 6.7,
		"radius": 0.295, "size": Vector3(1.64,1.42,3.8), "designation": "Umitsubame R  /  Club 16", "hint": "Light hatchback, agile in tight corners"
	}
]
var spec: Dictionary
var garage_index := 0
var visual: Node3D
var wheels: Array[Node3D] = []
var velocity := Vector3.ZERO
var yaw := 0.0
var steer_display := 0.0
var body_slip := 0.0
var previous_yaw_rate := NAN
var rear_lock := 0.0
var brake_slip := Vector4.ZERO
var wheelspin := Vector2.ZERO

const Coupe = preload("res://coupe.gd")
const VEHICLE_LAYER := 64
var spin_wheels: Array[Node3D] = []
var wheel_surfaces: Array[MeshInstance3D] = []
var wheel_rest: Array[Transform3D] = []
var roll_step := Vector4.ZERO
var tread_side_speed := Vector4.ZERO # ground velocity across each wheel plane, m/s
var uprights: Array[Node3D] = []
var air_pressure := Vector2.ONE
var footprint_width := Vector4.ZERO
var road_shadow: ShaderMaterial
const WheelExposure = preload("res://rolling_wheels.gd")
var wheel_exposure: WheelExposure
var brake_light: OmniLight3D
var coachwork: MeshInstance3D
var sprung_z := false
const Suspension = preload("res://s30_suspension.gd")
var suspension: Suspension
var heave_rate := 0.0
var heave := 0.0
var rack_angle := 0.0
var handwheel_stroke := 0.0
# Early S30 rack and pinion. Handwheel radians per mean road-wheel radian.
const STEERING_RATIO := preload("res://axle_slip.gd").STEERING_RATIO
const ROLL_CENTER := Vector3(0,0.31,0)
var front_station := 0.0
var rear_station := 0.0
var tail_material: StandardMaterial3D
var port_glazing: ShaderMaterial
var port_enamel: ShaderMaterial
var port_paint: ShaderMaterial
var paint_sample := Vector4.ONE*-1.0
var reflective_trim: Array[ShaderMaterial] = []
var lamp_receivers: Array[ShaderMaterial] = []
var cluster: ShaderMaterial
var lamp_bowl: ShaderMaterial
var head_glow: Node3D
var head_flare: ShaderMaterial
var head_cover: ShaderMaterial
const R32Instruments = preload("res://r32_instruments.gd")
var r32_instruments: R32Instruments
var main_filament := 0.0
var stop_glow: ShaderMaterial
var stop_lights: Array[SpotLight3D] = []
var filament := 0.0
var driver: Node3D
const Wipers = preload("res://s30_wipers.gd")
var wipers: Wipers
var gauges: ShaderMaterial
var club_rim: Node3D
var club_rest := Basis.IDENTITY
var club_pane: MeshInstance3D
const ClubMirror = preload("res://club_mirror.gd")
var club_mirrors: Array[ClubMirror] = []
var club_glasses: Array[MeshInstance3D] = []
const CLUB_SPEED_SCALES := [440.0,400.0,440.0,360.0]
# Engine positions in shell coordinates (rear is positive Z).
const CLUB_ENGINES := [Vector3(0,0.54,1.52),Vector3(0,0.59,-1.23),
	Vector3(0,0.53,0.99),Vector3(-0.15,0.57,-1.10)]
const Rearview = preload("res://s30_rearview.gd")
var mirror_finish: ShaderMaterial
var rearview: Rearview
var silvering := -1
static var hatch_glass: StandardMaterial3D
static var amber_lens: StandardMaterial3D
static var cooling_finishes: Dictionary[String, ShaderMaterial] = {}

func pick(index: int) -> void:
	if rearview:
		rearview.use(false)
	mirror_finish = null
	port_enamel = null
	port_paint = null
	paint_sample = Vector4.ONE*-1.0
	reflective_trim.clear()
	lamp_receivers.clear()
	cluster = null
	lamp_bowl = null
	head_glow = null
	head_flare = null
	head_cover = null
	main_filament = 0.0
	stop_glow = null
	stop_lights.clear()
	filament = 0.0
	port_glazing = null
	garage_index = index
	r32_instruments = R32Instruments.new() if index==2 else null
	spec = GARAGE[index]
	sprung_z = index == 0
	heave_rate = 0.0
	heave = 0.0
	rack_angle = 0.0
	handwheel_stroke = 0.0
	if is_instance_valid(visual):
		remove_child(visual)
		visual.queue_free()
	visual = Node3D.new()
	add_child(visual)
	var scene: PackedScene = spec["model"]
	var model := scene.instantiate() as Node3D
	visual.add_child(model)
	# The tunnel lining already contains lighting from the full row.
	# Only moving cars and the road need the two local specular sources.
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		part.layers |= VEHICLE_LAYER
	wheels.clear()
	spin_wheels.clear()
	wheel_surfaces.clear()
	wheel_rest.clear()
	uprights.clear()
	roll_step = Vector4.ZERO
	tread_side_speed = Vector4.ZERO
	for pivot_name in ["WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"]:
		var pivot := model.find_child(pivot_name, true, false) as Node3D
		var swivel := Node3D.new()
		pivot.get_parent().add_child(swivel)
		swivel.transform = pivot.transform
		pivot.reparent(swivel,false)
		pivot.transform = Transform3D.IDENTITY
		# Both caliper and spinning hub move with the upright. Only the hub rolls.
		var caliper := pivot.get_node(pivot_name+"Caliper") as MeshInstance3D
		caliper.reparent(swivel,false)
		uprights.append(swivel)
		if pivot_name.begins_with("WheelFront"):
			front_station = -swivel.position.z
			wheels.append(swivel)
		else:
			rear_station = -swivel.position.z
		spin_wheels.append(pivot)
		var assembly := pivot.get_node(pivot_name+"Assembly") as MeshInstance3D
		wheel_surfaces.append(assembly)
		wheel_rest.append(assembly.transform)
		# Inherit the rendered position from the chassis and steering upright.
		# Only the spin goes beyond half a turn in a single physics tick.
		pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	wheel_exposure = WheelExposure.new()
	wheel_exposure.mount(wheel_surfaces,spec.radius,spec.spokes,0.198 if sprung_z else 0.220)
	coachwork = model.find_child("Coachwork", true, false) as MeshInstance3D
	driver = null
	club_rim = null
	club_pane = null
	club_mirrors.clear()
	club_glasses.clear()
	wipers = null
	gauges = null
	rearview = null
	silvering = -1
	if sprung_z:
		wipers = Wipers.new()
		wipers.layers |= VEHICLE_LAYER
		coachwork.add_child(wipers)
		driver = preload("res://seated_driver.gd").new()
		coachwork.add_child(driver)
		driver.position.x = 0.353
		driver.bind_wheel(model.find_child("S30Rim",true,false))
		driver.hide()
	else:
		club_rim = model.find_child("ClubRim",true,false)
		club_rim.reparent(coachwork,false)
		club_rest = club_rim.basis
		club_rim.find_child("ClubGrip",true,false).hide()
		var cluster_root := model.find_child("ClubInstruments",true,false)
		cluster_root.reparent(coachwork,false)
		var faces := cluster_root.find_child("ClubInstrumentsAssembly",true,false) as MeshInstance3D
		gauges = ShaderMaterial.new()
		gauges.shader = preload("res://shaders/club_dials.gdshader")
		gauges.set_shader_parameter("faces",preload("res://assets/garage/club-dials.png"))
		gauges.set_shader_parameter("face_row",index-1)
		faces.set_surface_override_material(0,gauges)
		for mirror_name in ["ClubCentreMirror","ClubLeftMirror","ClubRightMirror"]:
			var mount := model.find_child(mirror_name,true,false)
			mount.reparent(coachwork,false)
			club_glasses.append(mount.get_child(0) as MeshInstance3D)
	tail_material = null
	for i in coachwork.mesh.get_surface_count():
		var material := coachwork.get_active_material(i) as StandardMaterial3D
		if material != null and material.resource_name == "BrakeLens":
			tail_material = material.duplicate() as StandardMaterial3D
			tail_material.emission_energy_multiplier = 1.45
			if sprung_z:
				# Two reflector bowls behind each red lens. Project in body metres;
				# both lamp centres are 0.46 m from the car's centreline.
				tail_material.uv1_triplanar = true
				tail_material.uv1_scale = Vector3(1.0/0.92,1.0/0.18,1.0)
				tail_material.emission_texture = preload("res://assets/garage/stop-lens.png")
				tail_material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				tail_material.albedo_texture = tail_material.emission_texture
			coachwork.set_surface_override_material(i, tail_material)
		elif sprung_z and material!=null and material.resource_name in ["S30 intercooler matrix","S30 radiator matrix"]:
			var metal := material.resource_name
			if not cooling_finishes.has(metal):
				var matrix := ShaderMaterial.new()
				matrix.shader = preload("res://shaders/s30_cooling.gdshader")
				matrix.set_shader_parameter("charge_air",metal=="S30 intercooler matrix")
				matrix.set_shader_parameter("metal_color",material.albedo_color)
				cooling_finishes[metal] = matrix
			coachwork.set_surface_override_material(i,cooling_finishes[metal])
		elif sprung_z and material!=null and material.resource_name=="Smoked laminated glass":
			if hatch_glass==null:
				hatch_glass = material.duplicate() as StandardMaterial3D
				hatch_glass.resource_name = material.resource_name
				hatch_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hatch_glass.albedo_color.a = 0.59
			_set_glazing(i,hatch_glass)
		elif sprung_z and material!=null and material.resource_name=="Amber fluted lens":
			if amber_lens==null:
				amber_lens = material.duplicate() as StandardMaterial3D
				amber_lens.emission_enabled = false
				amber_lens.roughness = 0.24
			coachwork.set_surface_override_material(i,amber_lens)
	var size: Vector3 = spec["size"]
	suspension = Suspension.new()
	suspension.configure(uprights,spec.radius,spec.balance,spec.chassis)
	road_shadow = ShaderMaterial.new()
	road_shadow.shader=preload("res://shaders/contact.gdshader")
	road_shadow.set_shader_parameter("front",Vector2(absf(wheels[0].position.x),-front_station))
	road_shadow.set_shader_parameter("rear",Vector2(absf(uprights[2].position.x),-rear_station))
	var soft:=PlaneMesh.new()
	soft.size = Vector2(size.x + 0.66, size.z + 0.32)
	var shadow:=Coupe.put(visual,soft,Vector3(0,0.015,0),road_shadow)
	shadow.layers = 2
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_roll_tyres(0.0,0.0,0.0,0.0,0.0)
	brake_light=OmniLight3D.new()
	brake_light.light_color=Color("#fb2636")
	brake_light.light_energy=0.48
	brake_light.light_specular=0.0
	brake_light.omni_range=3.0
	visual.add_child(brake_light)
	brake_light.position=Vector3(0, 0.60, size.z * 0.5)

func fit_tail(metal: ShaderMaterial = null) -> void:
	if not sprung_z:
		return
	# Without the port probes, retain the imported PBR chrome in the garage.
	if metal==null:
		cluster = ShaderMaterial.new()
		cluster.shader = preload("res://shaders/s30_trim.gdshader")
	else:
		cluster = metal.duplicate() as ShaderMaterial
	cluster.set_shader_parameter("finish",1)
	var plate := cluster.duplicate() as ShaderMaterial
	plate.set_shader_parameter("finish",2)
	if metal!=null:
		lamp_receivers = [metal,cluster,plate]
	for i in coachwork.mesh.get_surface_count():
		match coachwork.mesh.surface_get_material(i).resource_name:
			"Polished aluminium":
				coachwork.set_surface_override_material(i,metal)
			"S30 silvered glass":
				silvering = i
				coachwork.set_surface_override_material(i,metal)
			"Enamel number plate":
				coachwork.set_surface_override_material(i,plate)
			"BrakeLens","Amber fluted lens","Reverse lamp glass":
				coachwork.set_surface_override_material(i,cluster)
	brake_light.hide()
	if stop_lights.is_empty():
		_mount_stop_lights()
	_light_rear(false,0.0)

func driver_view(enabled: bool) -> void:
	if not sprung_z:
		if enabled and not driver:
			driver = preload("res://seated_driver.gd").new()
			coachwork.add_child(driver)
			driver.position = club_rim.position-Vector3(0,0.858,0.025)
			club_rim.basis = club_rest
			driver.bind_wheel(club_rim)
			driver.light_instruments()
			for i in club_glasses.size():
				var reflection := ClubMirror.new()
				visual.add_child(reflection)
				reflection.mount(club_glasses[i],get_viewport().get_camera_3d(),i==0)
				club_mirrors.append(reflection)
		if driver:
			if enabled and not driver.visible:
				driver.ride(0.0,0.0,0.0,0.0,coachwork.transform)
			driver.visible = enabled
			driver.grip.visible = enabled
			driver.neck.hide()
			driver.torso.hide()
			driver.steer_to(rack_angle*STEERING_RATIO,true,handwheel_stroke)
		if port_enamel:
			port_enamel.set_shader_parameter("driver_seated",enabled)
		if wipers:
			wipers.pane.visible = enabled
			if wipers.tapping: wipers.tapping.listen(enabled)
		for reflection in club_mirrors:
			reflection.use(enabled)
		return
	driver.neck.visible = not enabled
	driver.torso.visible = not enabled
	wipers.pane.visible = enabled
	if wipers.tapping: wipers.tapping.listen(enabled)
	if enabled and not rearview:
		rearview = Rearview.new()
		visual.add_child(rearview)
		rearview.mount(coachwork,silvering,mirror_finish)
	if rearview:
		rearview.use(enabled)

func apply_port_coat(coat: ShaderMaterial, metal: ShaderMaterial, visor: ShaderMaterial, glass: ShaderMaterial, inside: ShaderMaterial, bowl: ShaderMaterial) -> void:
	if not sprung_z:
		return
	fit_tail(metal)
	driver.light_instruments()
	driver.glaze_visor(visor)
	mirror_finish = glass
	port_enamel = coat
	lamp_receivers.append(coat)
	port_enamel.set_shader_parameter("bead_field",preload("res://assets/garage/water-beads.png"))
	port_glazing = port_enamel.duplicate() as ShaderMaterial
	port_glazing.set_shader_parameter("glazing",true)
	wipers.inner = inside
	wipers.pane.material_override = inside
	reflective_trim = [port_glazing,port_enamel,metal,cluster,visor,glass,inside]
	fit_headlights(0,bowl)
	for i in coachwork.mesh.get_surface_count():
		var mat := coachwork.mesh.surface_get_material(i) as StandardMaterial3D
		if mat==null:
			continue
		if mat.resource_name=="Smoked laminated glass":
			_set_glazing(i,port_glazing)
			wipers.install(port_glazing,coachwork.mesh,i)
		elif mat.resource_name=="S30 dial":
			gauges = ShaderMaterial.new()
			gauges.shader = preload("res://shaders/s30_dials.gdshader")
			gauges.set_shader_parameter("faces",preload("res://assets/garage/s30-dials.png"))
			coachwork.set_surface_override_material(i,gauges)
		elif mat.resource_name in ["Anthracite cabin","Moulded S30 dash","S30 luggage vinyl","Woven luggage webbing"]:
			var trim := ShaderMaterial.new()
			trim.shader = preload("res://shaders/s30_cabin.gdshader")
			trim.set_shader_parameter("trim_color",mat.albedo_color)
			trim.set_shader_parameter("moulded",mat.resource_name=="Moulded S30 dash")
			trim.set_shader_parameter("hide_grain",preload("res://assets/garage/hide-grain.png"))
			coachwork.set_surface_override_material(i,trim)
		elif mat.resource_name.ends_with(" enamel"):
			var current := coachwork.get_active_material(i)
			var pigment: Color = current.albedo_color if current is StandardMaterial3D else current.get_shader_parameter("pigment")
			var finish := ShaderMaterial.new()
			finish.shader = preload("res://shaders/s30_enamel.gdshader")
			port_paint = finish
			paint_sample = Vector4.ONE*-1.0
			finish.resource_name = mat.resource_name
			finish.set_shader_parameter("pigment",pigment)
			finish.set_shader_parameter("finish",Vector3(mat.metallic,mat.roughness,mat.metallic_specular))
			coat.set_shader_parameter("enamel",pigment)
			glass.set_shader_parameter("enamel",pigment)
			finish.next_pass = port_enamel
			coachwork.set_surface_override_material(i,finish)

func fit_headlights(model_index: int, bowl: ShaderMaterial = null) -> void:
	if bowl and model_index==0:
		lamp_bowl = bowl
		lamp_bowl.set_shader_parameter("beads",preload("res://assets/garage/water-beads.png"))
		reflective_trim.append(bowl)
		for i in coachwork.mesh.get_surface_count():
			if coachwork.mesh.surface_get_material(i).resource_name=="S30 silvered lamp bowl":
				coachwork.set_surface_override_material(i,bowl)
	if head_glow:
		return
	var cover_index := -1
	for slot in coachwork.mesh.get_surface_count():
		var material := coachwork.get_active_material(slot)
		if material and material.resource_name=="Clear prismatic headlamp cover":
			cover_index = slot
			break
	var aperture := 0.050 if model_index==2 else 0.124
	if cover_index>=0:
		var cover := coachwork.get_active_material(cover_index).duplicate() as StandardMaterial3D
		head_cover = ShaderMaterial.new()
		head_cover.shader = preload("res://shaders/halogen_glass.gdshader")
		head_cover.set_shader_parameter("lamp_model",model_index)
		if model_index==0:
			cover.albedo_color.a = 0.13
			cover.roughness = 0.085
		cover.next_pass = head_cover
		coachwork.set_surface_override_material(cover_index,cover)
	else:
		# The MR and hatch have rectangular quartz lenses in the opaque
		# shell. Use an equal-area aperture for their distant halo.
		aperture = sqrt(spec.lens.x*spec.lens.y/PI)
	head_glow = Node3D.new()
	head_glow.name = "DippedLamps"
	coachwork.add_child(head_glow)
	var source := preload("res://port_glow.gd").new()
	var centre: Vector3 = spec.head
	centre.z -= 0.041 if model_index==1 else 0.012
	for side: float in [-1,1]:
		source.add(centre*Vector3(side,1,1),Color("#ffe6bd"),aperture)
	# Only the racers switch beams. Keep one fixed material for ordinary
	# traffic, without taking a GL instance uniform block for every lamp rig.
	var lens := source.mount(head_glow,2,true)
	head_flare = lens.material_override.duplicate()
	lens.material_override = head_flare
	if model_index==2:
		head_flare.set_shader_parameter(&"main_inset",0.156)

func show_main_beam(level: float) -> void:
	if main_filament==level: return
	main_filament = level
	if gauges: gauges.set_shader_parameter("main_beam",level)
	if head_cover: head_cover.set_shader_parameter("main_beam",level)
	if head_flare: head_flare.set_shader_parameter(&"main_beam",level)
	if port_enamel and not sprung_z: port_enamel.set_shader_parameter("main_beam",level)

func _set_glazing(surface: int, finish: Material) -> void:
	coachwork.set_surface_override_material(surface,finish)
	var caster := coachwork.get_node_or_null("ShadowGeometry") as MeshInstance3D
	if caster!=null:
		var depth := caster.mesh as ArrayMesh
		var slot := depth.surface_find_by_name(str(surface))
		if slot>=0:
			caster.set_surface_override_material(slot,finish)

func fit_port_coupe(track, skyline: bool) -> void:
	var shell: ArrayMesh = coachwork.get_meta(&"racing_shell")
	if coachwork.mesh==shell:
		return
	var paint := Color.WHITE
	for i in coachwork.mesh.get_surface_count():
		var mat := coachwork.get_active_material(i) as StandardMaterial3D
		if mat.resource_name.ends_with(" enamel"):
			paint = mat.albedo_color
		coachwork.set_surface_override_material(i,null)
	var drops := preload("res://assets/garage/water-beads.png")
	port_enamel = track.coat_material(preload("res://shaders/port_coupe.gdshader"))
	port_paint = port_enamel
	paint_sample = Vector4.ONE*-1.0
	port_enamel.set_shader_parameter("enamel",paint)
	port_enamel.set_shader_parameter("skyline",skyline)
	port_enamel.set_shader_parameter("hide_grain",preload("res://assets/garage/hide-grain.png"))
	port_enamel.set_shader_parameter("rim_pivot",coachwork.get_meta(&"rim_pivot",Vector3(0.353,0.957,-0.355) if skyline else Vector3(-0.353,0.957,-0.235)))
	port_enamel.set_shader_parameter("neck_pivot",coachwork.get_meta(&"neck_pivot",Vector3(0.353 if skyline else -0.353,1.001,0.29)))
	port_enamel.set_shader_parameter("stop_centre",Vector2(spec.stop.x,spec.stop.y))
	port_enamel.set_shader_parameter("drops",drops)
	port_glazing = track.coat_material()
	port_glazing.set_shader_parameter("bead_field",drops)
	port_glazing.set_shader_parameter("glazing",true)
	wipers = Wipers.new()
	wipers.layers |= VEHICLE_LAYER
	coachwork.add_child(wipers)
	var glazing: Mesh = coachwork.get_meta(&"club_glass")
	wipers.fit_coupe(glazing,club_rim.position.x)
	club_pane = wipers.pane
	wipers.inner = track.coat_material(preload("res://shaders/s30_inner_glass.gdshader"))
	club_pane.material_override = wipers.inner
	var driver_base := club_rim.position-Vector3(0,0.858,0.025)
	var ear := driver_base+preload("res://seated_driver.gd").NECK_REST+preload("res://seated_driver.gd").EYES
	wipers.install(port_glazing,glazing,0,ear)
	coachwork.mesh = shell
	fit_headlights(garage_index)
	coachwork.set_surface_override_material(0,port_enamel)
	coachwork.set_surface_override_material(shell.surface_find_by_name("Smoked laminated glass"),port_glazing)
	cluster = port_enamel
	reflective_trim = [port_glazing,port_enamel,wipers.inner]
	lamp_receivers = [port_enamel]
	brake_light.hide()
	_mount_stop_lights()
	_light_rear(false,0.0)

func wet_body(film: float, dt: float, incident: float, spray := Vector2.ZERO,
		side_spray := Vector2.ZERO, wind := Vector3.ZERO) -> void:
	if lamp_bowl:
		lamp_bowl.set_shader_parameter("water_film",film)
	if port_glazing!=null:
		port_glazing.set_shader_parameter("water_film",film)
		port_enamel.set_shader_parameter("water_film",film)
		if rearview:
			rearview.silver.set_shader_parameter("film",film)
		if wipers:
			wipers.inner.set_shader_parameter("water_film",film)
			var air := coachwork.global_basis.inverse()*(wind-velocity)
			wipers.advance(dt,incident,velocity.length(),film,spray,air_pressure,side_spray,air)

func reset_at(p: Vector3, direction: Vector3) -> void:
	position = p
	yaw = atan2(-direction.x,-direction.z)
	previous_yaw_rate = NAN
	basis = Basis(Vector3.UP,yaw)
	velocity = Vector3.ZERO
	steer_display = 0.0
	body_slip = 0.0
	tread_side_speed = Vector4.ZERO
	rear_lock = 0.0
	brake_slip = Vector4.ZERO
	wheelspin = Vector2.ZERO
	coachwork.rotation = Vector3.ZERO
	coachwork.position = Vector3.ZERO
	rack_angle = 0.0
	handwheel_stroke = 0.0
	heave = 0.0
	for swivel in wheels:
		swivel.rotation.y = 0.0
	if wipers:
		wipers.park()
	wheel_exposure.set_water(0.0)
	_roll_tyres(0.0,0.0,0.0,0.0,0.0)
	if cluster!=null:
		_light_rear(false,0.0)
	for i in wheel_surfaces.size():
		wheel_surfaces[i].transform = wheel_rest[i]
	if driver!=null:
		driver.ride(0.0,0.0,0.0,0.0,Transform3D.IDENTITY)
		driver.steer_to(0.0,true)
		driver.hide()
	heave_rate = 0.0

func wheel_stations(track, s: float, lane: float, slip_angle: float) -> Vector4:
	var projected := Vector4.ZERO
	var radius_scale: float = track.metres_per_station(s,lane)
	var along := Vector2(-sin(slip_angle),-cos(slip_angle))/radius_scale
	for i in 4:
		var hub := uprights[i].position
		projected[i] = s+along.dot(Vector2(hub.x,hub.z))
	return projected

func cross_struts(track, before: Vector4, after: Vector4) -> void:
	suspension.joint_wheels = 0
	var reach := Suspension.Joint.SEARCH
	for i in 4:
		var joint: float = track.crossed_joint(minf(before[i],after[i])-reach,maxf(before[i],after[i])+reach)
		if joint>=0.0:
			suspension.span_joint(i,before[i]-joint,after[i]-joint)

func highway_pose(p: Vector3, heading: float, speed: float, lean: float, steer: float, brake: bool, dt: float,
		left_accel := NAN, ahead := 0.0, seat_vibration := Vector2.ZERO, road_up := Vector3.UP, steering_pose := Vector2(NAN,NAN), contact_accel := 0.0, crest_load := 0.0, follow_line := 0.0) -> void:
	var yaw_rate := angle_difference(yaw,heading)/dt if dt>0.0 else 0.0
	var yaw_accel := (yaw_rate-previous_yaw_rate)/dt if dt>0.0 and is_finite(previous_yaw_rate) else 0.0
	previous_yaw_rate = yaw_rate if dt>0.0 else NAN
	var last_speed := -velocity.length() if velocity.dot(basis.z)>0.0 else velocity.length()
	var acceleration := clampf((speed-last_speed)/dt,-32.0,20.0) if dt>0.0 else 0.0
	if absf(contact_accel)>absf(acceleration): acceleration = clampf(contact_accel,-42.0,28.0)
	position = p
	yaw = heading
	var forward := Vector3.FORWARD.rotated(Vector3.UP,heading)
	basis = Basis.looking_at(forward.slide(road_up),road_up)
	# Specific longitudinal force includes the component which holds the car uphill.
	acceleration -= 9.81*basis.z.y
	if sprung_z:
		driver.show()
	var old_rack := rack_angle
	_steer_rack(steer,speed,yaw_rate,left_accel,dt,steering_pose.x)
	var handwheel := rack_angle*STEERING_RATIO
	if is_finite(steering_pose.y):
		handwheel_stroke = steering_pose.y
	elif dt>0.0:
		# Let a rapidly self-aligning rim slide through the palms. Once
		# the column settles straight the driver returns to nine and three.
		var travel := (rack_angle-old_rack)*STEERING_RATIO
		var rate := absf(travel)/dt
		handwheel_stroke += travel*(1.0-0.77*smoothstep(deg_to_rad(230.0),deg_to_rad(560.0),rate))
		if absf(handwheel)<0.12 and rate<2.8:
			handwheel_stroke = move_toward(handwheel_stroke,handwheel,dt*1.9)
	else:
		handwheel_stroke = handwheel
	velocity = -transform.basis.z*speed
	steer_display = steer
	var lateral := left_accel if is_finite(left_accel) else yaw_rate*speed
	var rise := -road_up.dot(Vector3.RIGHT.rotated(Vector3.UP,heading))
	# Rotate the apparent gravity vector from the tyre plane back to vertical.
	# Its normal component loads the shell and each unsprung mass.
	var extra_load := (9.81*(1.0-basis.z.y*basis.z.y)+lateral*rise)/maxf(0.1,road_up.y)-9.81+crest_load
	_roll_tyres(speed,yaw_rate,acceleration,lateral,dt,extra_load)
	var sprung := suspension.body
	heave = sprung.x
	heave_rate = suspension.body_speed.x
	coachwork.rotation = Vector3(sprung.y,0,sprung.z)
	var pivot := ROLL_CENTER+Vector3.FORWARD*suspension.cg_forward
	coachwork.position = Vector3.UP*heave+pivot-coachwork.basis*pivot
	if driver and driver.visible:
		if not is_finite(left_accel):
			left_accel = -lean/0.0058
			ahead = -steer*0.075
		# The seat is bolted to the shell. During a drift its belts and
		# bolsters see acceleration in chassis axes, across the tyre path.
		var seat_load := Vector2(left_accel,acceleration).rotated(-body_slip)
		# Tangential and centripetal acceleration at this seat, relative
		# to the centre of mass. Right and left seating differ during a catch.
		var seat_arm: Vector3 = driver.position+driver.CHEST+Vector3.BACK*suspension.cg_forward
		seat_load += Vector2(-seat_arm.z,seat_arm.x)*yaw_accel+Vector2(seat_arm.x,seat_arm.z)*yaw_rate*yaw_rate
		driver.ride(dt,seat_load.x,seat_load.y,ahead,coachwork.transform,seat_vibration,body_slip,follow_line)
		driver.steer_to(handwheel,false,handwheel_stroke)
	elif club_rim:
		club_rim.basis = club_rest*Basis(Vector3.BACK,handwheel)
	if cluster!=null:
		_light_rear(brake,dt)
		if not sprung_z:
			var left := preload("res://seated_driver.gd").grip_pose(handwheel_stroke,-1.0)
			var right := preload("res://seated_driver.gd").grip_pose(handwheel_stroke,1.0)
			cluster.set_shader_parameter("pilot_hands",Vector4(left.x,left.y,right.x,right.y))
			cluster.set_shader_parameter("pilot_roll",-lean*0.56)
		var shutter := absf(speed)*WheelExposure.EXPOSURE
		for material in reflective_trim:
			material.set_shader_parameter("travel_m",shutter)
	else:
		brake_light.light_energy = (2.8 if brake else 0.22) if sprung_z else (0.89 if brake else 0.41)
		if tail_material!=null:
			tail_material.emission_energy_multiplier=3.2 if brake else 1.45

func _roll_tyres(speed: float, yaw_rate: float, longitudinal: float, lateral: float, dt: float, extra_load := 0.0) -> void:
	var accel := Vector2(longitudinal,lateral).limit_length(16.0)
	suspension.advance(dt,accel.x,accel.y,extra_load)
	var forward_speed := speed*cos(body_slip)
	var side_speed := -speed*sin(body_slip)
	var radius: float = spec.radius
	var free_radius := radius*1.042
	var patch := Vector4.ZERO
	for i in uprights.size():
		var upright := uprights[i]
		var height := radius+suspension.hubs[i]
		if dt==0.0 or absf(height-upright.position.y)>0.00005 or (suspension.joint_wheels & (1<<i)):
			upright.position.y = height
			wheel_exposure.ride(i,height-suspension.road_height[i])
		# Circle/road intersection gives the longitudinal footprint on level pavement.
		patch[i] = suspension.contact_half(i)
		# Width where the GLB's rounded shoulders meet the road plane.
		var squeeze := maxf(0.0,1.0-(height-suspension.road_height[i])/free_radius)
		var breadth := 0.48+0.17*clampf(squeeze/0.006,0,1)+0.18*clampf((squeeze-0.006)/0.022,0,1)
		breadth += 0.16*clampf((squeeze-0.028)/0.072,0,1)
		footprint_width[i] = wheel_exposure.section_half[i]*breadth if patch[i]>0.0 else 0.0
		# The outside wheel covers more ground. Elastic rolling radius moves
		# only partway with the loaded sidewall as the tread belt retains its length.
		# Translate the body velocity to the hub, then project it into the
		# same steered plane the player sees. Yaw is positive to the left.
		var along := forward_speed+yaw_rate*upright.position.x
		var across := side_speed+yaw_rate*upright.position.z
		var cs := cos(upright.rotation.y)
		var sn := sin(upright.rotation.y)
		var travel := along*cs-across*sn
		tread_side_speed[i] = across*cs+along*sn
		var axle := 0 if i<2 else 1
		travel = (travel+wheelspin[axle])*(1.0-brake_slip[i])
		var angular := -travel/(radius+0.32*(height-radius))
		roll_step[i] = angular*dt
		spin_wheels[i].rotate_x(roll_step[i])
		wheel_exposure.expose(i,angular)
		if roll_step[i]==0.0:
			wheel_surfaces[i].transform = wheel_rest[i]
	road_shadow.set_shader_parameter("footprint",patch)

func _steer_rack(steer: float, speed: float, yaw_rate: float, left_accel: float, dt: float, solved: float) -> void:
	var wheelbase := front_station-rear_station
	var target := -steer*0.087
	if is_finite(solved):
		rack_angle = solved
	elif is_finite(left_accel):
		# Single-track steering demand plus the difference in front and rear tyre slip.
		var kinematic := atan2(wheelbase*yaw_rate,maxf(3.0,speed))
		var tire_slip := 0.023*tanh(left_accel/9.81)
		target = lerpf(target,kinematic+tire_slip,smoothstep(3.0,13.0,speed))
		var sliding := smoothstep(0.04,0.23,absf(body_slip))
		target = clampf(target,-0.24,0.24)*(1.0-sliding)
		var damped := lerpf(rack_angle,target,1.0-exp(-dt*32.0))
		rack_angle = move_toward(rack_angle,damped,preload("res://axle_slip.gd").RACK_RATE*dt) if dt>0.0 else 0.0
	else:
		# Free driving and replay poses supply steering directly.
		rack_angle = target
	var curvature := tan(rack_angle)/wheelbase
	for swivel in wheels:
		# The inside upright travels on the smaller Ackermann radius.
		swivel.rotation.y = atan2(wheelbase*curvature,1.0+swivel.position.x*curvature)

func _light_rear(brake: bool, dt: float) -> void:
	# Heat and cool the incandescent filaments together with their road wash.
	var target := 1.0 if brake else 0.0
	if filament==target and dt>0.0:
		return
	var tau := 0.040 if brake else 0.079
	filament = target if dt<=0 or absf(filament-target)<0.001 else lerpf(filament,target,1.0-exp(-dt/tau))
	cluster.set_shader_parameter("filament",filament)
	stop_glow.set_shader_parameter("filament",filament)
	brake_light.light_energy = lerpf(0.22,2.8,filament) # Spray reads the combined output.
	for lamp in stop_lights:
		lamp.light_energy = brake_light.light_energy*0.58

func _mount_stop_lights() -> void:
	stop_glow = ShaderMaterial.new()
	stop_glow.shader = preload("res://shaders/s30_stop_glow.gdshader")
	var aperture := QuadMesh.new()
	aperture.size = Vector2(0.88,0.64)
	for side: int in [-1,1]:
		var light := SpotLight3D.new()
		light.light_color = brake_light.light_color
		light.light_specular = 0.29
		light.spot_range = 4.0
		light.spot_angle = 67.0
		coachwork.add_child(light)
		light.position = spec.stop*Vector3(side,1,1)
		light.rotation_degrees = Vector3(-12,180+side*8,0)
		stop_lights.append(light)
		var fringe := Coupe.put(coachwork,aperture,light.position,stop_glow)
		fringe.rotation_degrees.y = side*(17.5 if sprung_z else (6.8 if spec.stop.z>2.2 else 24.5))
		fringe.layers = 2
		fringe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(_dt: float) -> void:
	if not is_visible_in_tree() or not is_physics_interpolated_and_enabled() or roll_step==Vector4.ZERO:
		return
	var back := roll_step*(Engine.get_physics_interpolation_fraction()-1.0)
	for i in wheel_surfaces.size():
		# Keep translation local. A world-space correction here would be
		# rotated with the parent, lifting the tyre off its axle.
		wheel_surfaces[i].transform = Transform3D(Basis(Vector3.RIGHT,back[i]),Vector3.ZERO)*wheel_rest[i]

func apply_setup(values: Dictionary) -> void:
	# Keep each instance's tuning and finishes independent of the shared GLB.
	spec = GARAGE[garage_index].duplicate()
	var tune: int = values.tune
	var power := [1.0, 1.045, 0.97, 1.30]
	var grip := [1.0, 0.86, 1.20, 1.0]
	spec.top = spec.max_kmh / 3.6 if tune == 3 else spec.top * power[tune]
	spec.accel *= power[tune]
	# Aero load per unit mass, in m/s² per squared m/s of road speed.
	spec.aero_grip = [0.0,0.0,0.00013,0.00022][tune]
	spec.turn *= grip[tune]
	spec.grip *= grip[tune]
	var paint := [Color.WHITE, Color("#158e92"), Color("#bf4045"), Color("#673984")]
	var rims := [Color.WHITE, Color("#d7dce2"), Color("#ad7142")]
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat = mesh.get_active_material(i)
			if not mat is StandardMaterial3D:
				continue
			var color: Color
			if mat.resource_name.ends_with(" enamel") and values.paint > 0:
				color = paint[values.paint]
			elif values.rim > 0 and _on_axle(mesh) and mat.resource_name in ["Cast magnesium","Forged champagne alloy","Polished aluminium"]:
				color = rims[values.rim]
			else:
				continue
			var finish: StandardMaterial3D = mat.duplicate()
			finish.resource_name = mat.resource_name
			finish.albedo_color = color
			mesh.set_surface_override_material(i, finish)
	wheel_exposure.match_paint(wheel_surfaces[0])

func _on_axle(mesh: Node) -> bool:
	for axle in spin_wheels:
		if axle.is_ancestor_of(mesh):
			return true
	return false
