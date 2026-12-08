extends Node3D
## Fits the right-hand seat and wheel in the S30 cabin. The helmet pivots
## about the base of the neck, independently of the sprung shell.
const DRIVER_LAYER := 16
const NECK_REST := Vector3(0,1.001,0.426)
const EYES := Vector3(0,0.109,-0.042)
const CHEST := Vector3(0,0.918,0.390)
const UPPER_ARM := 0.263
const FOREARM := 0.226
const KIT := preload("res://assets/garage/s30-driver.glb")
var arms: Array[MeshInstance3D] = []
var elbow_angles := Vector2.ZERO
var previous_elbows := Vector2.ZERO
var helmet: MeshInstance3D
var visor: ShaderMaterial
var shoulder_belt := MeshInstance3D.new()
var seat_travel := Vector3.ZERO
var head_speed := Vector3.ZERO
var gaze_yaw := 0.0
var gaze_velocity := 0.0
var previous_slip := 0.0
var neck := Node3D.new()
var torso: MeshInstance3D
var instruments: SpotLight3D
var rim: Node3D
var rest: Basis
var grip: Node3D
var hands: Array[Node3D] = []
const FINISHES := ["Steering leather","Suede driving glove","Glove backstay"]
static var skins: Dictionary[String,ShaderMaterial] = {}

func bind_wheel(wheel: Node3D) -> void:
	rim = wheel
	rim.reparent(get_parent(),false)
	rest = rim.basis
	grip = rim.find_child("*Grip",true,false)
	for part: MeshInstance3D in rim.find_children("*","MeshInstance3D",true,false):
		part.layers |= DRIVER_LAYER
		for i in part.mesh.get_surface_count():
			var finish := part.get_active_material(i) as StandardMaterial3D
			if finish and finish.resource_name in FINISHES:
				if not skins.has(finish.resource_name):
					var grain := ShaderMaterial.new()
					grain.shader = preload("res://shaders/s30_grip.gdshader")
					grain.set_shader_parameter("finish",FINISHES.find(finish.resource_name))
					grain.set_shader_parameter("hide_grain",preload("res://assets/garage/hide-grain.png"))
					skins[finish.resource_name] = grain
				part.set_surface_override_material(i,skins[finish.resource_name])
	hands.assign([grip.get_node("LeftGlove"),grip.get_node("RightGlove")])
	grip.reparent(rim.get_parent(),false)
	grip.transform = rim.transform
	visibility_changed.connect(func(): grip.visible = visible)
	steer_to(0.0,true)

func _ready() -> void:
	var kit := KIT.instantiate()
	for node in kit.find_children("*","",true,false):
		node.owner = null
		if node is MeshInstance3D:
			node.layers |= DRIVER_LAYER
			_cloth(node,node.name==&"Sleeve")
	var legs := kit.get_node("Legs") as MeshInstance3D
	legs.reparent(self,false)
	var strap := BoxMesh.new()
	strap.size = Vector3(0.044,0.0025,1.0)
	shoulder_belt.mesh = strap
	shoulder_belt.layers |= DRIVER_LAYER
	var web := StandardMaterial3D.new()
	web.albedo_color = Color("#404844")
	web.roughness = 0.66
	shoulder_belt.material_override = web
	add_child(shoulder_belt)
	torso = kit.get_node("Jacket")
	torso.reparent(self,false)
	torso.position = CHEST
	add_child(neck)
	neck.position = NECK_REST
	helmet = kit.get_node("Helmet")
	helmet.reparent(neck,false)
	# Keep the original LODs, indices, normals and painted joint weights.
	# Two rigid joints can deform these vertices directly in every color and
	# shadow pass, without an intermediate skinned vertex buffer.
	var sleeve := kit.get_node("SleeveRig/Skeleton3D/Sleeve") as MeshInstance3D
	sleeve.skeleton = NodePath()
	sleeve.reparent(self,false)
	var other := sleeve.duplicate() as MeshInstance3D
	add_child(other)
	arms.assign([sleeve,other])
	# The cuff swings around the X axis at the elbow. Bound every pose,
	# including the shadow and reflected views as the driver turns.
	var bounds := sleeve.mesh.get_aabb()
	var reach := maxf(absf(bounds.position.z-UPPER_ARM),absf(bounds.end.z-UPPER_ARM))
	var radius := Vector2(reach,maxf(absf(bounds.position.y),absf(bounds.end.y))).length()
	for arm in arms:
		arm.custom_aabb = AABB(Vector3(bounds.position.x,-radius,UPPER_ARM-radius),
			Vector3(bounds.size.x,2.0*radius,2.0*radius))
	kit.free()

func _cloth(part: MeshInstance3D, sleeve := false) -> void:
	for i in part.mesh.get_surface_count():
		var mat := part.mesh.surface_get_material(i) as StandardMaterial3D
		if not sleeve and mat.resource_name not in ["Driver twill","Suit reinforcement","Belt webbing"]:
			continue
		var key := "Sleeve/"+mat.resource_name if sleeve else mat.resource_name
		if not skins.has(key):
			var finish := ShaderMaterial.new()
			if sleeve:
				finish.shader = preload("res://shaders/s30_sleeve.gdshader")
				finish.set_shader_parameter("seam",mat.resource_name=="Slate thread")
				finish.set_shader_parameter("seam_roughness",mat.roughness)
				finish.set_shader_parameter("seam_specular",mat.metallic_specular)
				finish.set_shader_parameter("elbow_z",UPPER_ARM)
			else:
				finish.shader = preload("res://shaders/s30_suit.gdshader")
			finish.set_shader_parameter("twill",preload("res://assets/garage/suit-twill.png"))
			finish.set_shader_parameter("dye",mat.albedo_color)
			finish.set_shader_parameter("webbing",mat.resource_name=="Belt webbing")
			skins[key] = finish
		part.set_surface_override_material(i,skins[key])

func glaze_visor(material: ShaderMaterial) -> void:
	visor = material
	for i in helmet.mesh.get_surface_count():
		if helmet.mesh.surface_get_material(i).resource_name=="Driver visor":
			helmet.set_surface_override_material(i,material)
			break

func ride(dt: float, left_accel: float, forward_accel: float, ahead: float, shell: Transform3D,
		vibration := Vector2.ZERO, body_slip := 0.0, follow_line := 0.0) -> void:
	# Solve head height in the unsprung frame. At a joint the seat moves
	# first, then the head. X and Z describe motion against the belts.
	var rest_eye := position+NECK_REST+EYES
	var rigid_height := (shell*rest_eye).y-rest_eye.y
	var fore := (0.023 if forward_accel>0.0 else 0.047)*tanh(forward_accel/9.81)
	var target := Vector3(0.044*tanh(left_accel/10.8),rigid_height,fore)
	if dt<=0:
		seat_travel = Vector3(0,rigid_height,0)
		head_speed = Vector3.ZERO
		gaze_yaw = ahead
		gaze_velocity = 0.0
	else:
		# Exact solution of a critically damped spring with a target held for one tick.
		var omega := Vector3(11.0,16.0,12.5)
		var residual := seat_travel-target
		var decay := Vector3(exp(-omega.x*dt),exp(-omega.y*dt),exp(-omega.z*dt))
		var transient := head_speed+omega*residual
		seat_travel = target+(residual+transient*dt)*decay
		head_speed = (head_speed-omega*transient*dt)*decay
		# A held glance turns about the neck. Releasing or reversing the
		# control preserves angular velocity and settles without overshoot.
		# The body can rotate beneath the driver's gaze during countersteer.
		# Follow changes of the sightline with the neck spring in the travel
		# frame. A manual glance stays referenced to the side window.
		var compensated := gaze_yaw+angle_difference(previous_slip,body_slip)*follow_line
		var yaw_error := compensated-ahead
		var yaw_rate := gaze_velocity+12.0*yaw_error
		var yaw_decay := exp(-12.0*dt)
		const MAX_YAW_RATE := TAU
		var next_yaw := ahead+(yaw_error+yaw_rate*dt)*yaw_decay
		gaze_yaw = move_toward(gaze_yaw,next_yaw,MAX_YAW_RATE*dt)
		gaze_velocity = clampf((gaze_velocity-12.0*yaw_rate*dt)*yaw_decay,-MAX_YAW_RATE,MAX_YAW_RATE)
	previous_slip = body_slip
	var travel := seat_travel-Vector3.UP*rigid_height
	var shell_angles := shell.basis.get_euler()
	var head_pitch := shell_angles.x*0.23+travel.z*0.22
	var head_roll := shell_angles.z*0.27+travel.x*0.16
	neck.basis = shell.basis.inverse()*Basis.from_euler(Vector3(head_pitch,gaze_yaw,head_roll))
	neck.position = NECK_REST+travel+neck.basis*Vector3(vibration.x,vibration.y,0.0)
	torso.position = CHEST+travel*Vector3(0.42,0.32,0.40)
	torso.rotation = Vector3(travel.z*0.68,gaze_yaw*0.11,-travel.x*0.92)
	var anchor := Vector3(0.317,1.096,0.622)
	var shoulder := torso.transform*Vector3(0.130,0.052,0.071)
	var lengthwise := shoulder-anchor
	var z := lengthwise.normalized()
	var x := Vector3(0.89,0.34,0).slide(z).normalized()
	shoulder_belt.transform = Transform3D(Basis(x,z.cross(x),lengthwise),(anchor+shoulder)*0.5)

## One glove carries the turning rim while the other returns along its side.
## Reversing the stroke retraces the handoff without crossing the forearms.
static func grip_pose(stroke: float, side: float) -> Vector2:
	var travel := absf(stroke)
	var first := deg_to_rad(83.0 if side*stroke>0.0 else 37.0)
	var cycle := deg_to_rad(92.0)
	var change := maxf(0.0,travel-first)/cycle
	var release := clampf((change-floorf(change))*cycle/deg_to_rad(39.0),0.0,1.0)
	var held := travel-cycle*(floorf(change)+smoothstep(0.0,1.0,release))
	return Vector2(signf(stroke)*held,0.045*pow(sin(PI*release),2))

func steer_to(handwheel: float, snap := false, stroke := NAN) -> void:
	previous_elbows = elbow_angles
	rim.basis = rest*Basis(Vector3.BACK,handwheel)
	for i in arms.size():
		var side := -1.0 if i==0 else 1.0
		var pose := grip_pose(stroke if is_finite(stroke) else handwheel,side)
		var hand := hands[i]
		hand.rotation.z = pose.x
		hand.position.z = pose.y
		var shoulder := torso.transform*Vector3(side*0.164,0.058,-0.010)
		var cuff := grip.transform*(hand.transform*Vector3(side*0.186,-0.059,0.070))-position
		var reach := cuff-shoulder
		var distance := maxf(reach.length(),0.001)
		var along := reach/distance
		var elbow_plane := Vector3(side*0.34,-1.0,0.18).slide(along).normalized()
		var projection := (UPPER_ARM*UPPER_ARM-FOREARM*FOREARM+distance*distance)/(2.0*distance)
		var elbow := shoulder+along*projection+elbow_plane*sqrt(maxf(0.0,UPPER_ARM*UPPER_ARM-projection*projection))
		var bicep := (elbow-shoulder).normalized()
		var forearm := (cuff-elbow).normalized()
		var hinge := bicep.cross(forearm).normalized()
		if hinge.dot(Vector3.RIGHT)<0.0:
			hinge = -hinge
		arms[i].transform = Transform3D(Basis(hinge,bicep.cross(hinge),bicep),shoulder)
		elbow_angles[i] = bicep.signed_angle_to(forearm,hinge)
	if snap:
		previous_elbows = elbow_angles
	_expose_elbows(elbow_angles)

func _expose_elbows(angles: Vector2) -> void:
	for i in arms.size():
		arms[i].set_instance_shader_parameter(&"elbow_turn",Vector2(cos(angles[i]),sin(angles[i])))

func _process(_dt: float) -> void:
	if is_visible_in_tree() and is_physics_interpolated_and_enabled():
		_expose_elbows(previous_elbows.lerp(elbow_angles,Engine.get_physics_interpolation_fraction()))
	if visor and neck.is_visible_in_tree():
		var body := get_parent_node_3d()
		var shell := body.get_global_transform_interpolated() if body.is_physics_interpolated_and_enabled() else body.global_transform
		visor.set_shader_parameter("world_to_shell",shell.affine_inverse())

func light_instruments() -> void:
	if instruments:
		return
	# Amber instruments spill upward onto the gloves and lower visor. The
	# binnacle faces the seat and its light stays inside the cabin.
	instruments = SpotLight3D.new()
	instruments.position = Vector3(0,0.86,-0.45)
	instruments.spot_angle = 61.0
	instruments.spot_range = 1.65
	instruments.spot_attenuation = 0.9
	instruments.light_energy = 0.13
	instruments.light_color = Color("#ffc18c")
	instruments.light_specular = 0.26
	instruments.light_cull_mask = DRIVER_LAYER
	add_child(instruments)
	instruments.look_at(to_global(Vector3(0,1.02,0.31)))
