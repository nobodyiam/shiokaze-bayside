extends RefCounted
## Perturbations about the static laden position, in metres and radians.
## Four unsprung masses share one rigid shell with heave, pitch and roll.
## Spring and damper rates are per wheel at the laden ride height.
const GEOMETRIC_ARM := 0.13
const MAX_STEP := 1.0/960.0
const TIRE_DAMPING := 145.0
var sprung_mass := 1000.0
var hub_mass := 36.0
var cg_height := 0.46
var spring := Vector4(31000,31000,28500,28500)
var damper := Vector4(2150,2150,1900,1900)
var anti_roll := Vector2(10300,7200)
var roll_damping := Vector2(510,380)

var body := Vector3.ZERO # vertical displacement, nose-up pitch, right-side-up roll
var body_speed := Vector3.ZERO
var hubs := Vector4.ZERO
var hub_speed := Vector4.ZERO
var fore := Vector4.ZERO
var across := Vector4.ZERO
var cg_forward := 0.0
var hub_height := 0.0
var static_load := Vector4.ZERO
var tire_rate := Vector4.ZERO
var inertia := Vector3.ONE
const Joint = preload("res://deck_joint_profile.gd")
var joint_wheels := 0
var road_from := Vector4.ZERO
var road_to := Vector4.ZERO
var half_patch := Vector4.ZERO
var road_height := Vector4.ZERO
var road_rate := Vector4.ZERO
var joint_response := Vector2.ZERO

func configure(axles: Array[Node3D], radius: float, balance: Vector2, chassis: Vector4) -> void:
	var wheelbase := axles[2].position.z-axles[0].position.z
	var front_share := balance.y
	cg_height = balance.x
	sprung_mass = chassis.x
	hub_mass = chassis.y
	hub_height = radius
	cg_forward = -axles[2].position.z+front_share*wheelbase
	for i in 4:
		fore[i] = -axles[i].position.z-cg_forward
		across[i] = axles[i].position.x
		var share := 0.5*(front_share if i<2 else 1.0-front_share)
		var supported := sprung_mass*share
		static_load[i] = (supported+hub_mass)*9.81
		var hz := chassis.z if i<2 else chassis.w
		if hz>0.0:
			spring[i] = supported*pow(TAU*hz,2)
			damper[i] = 2.0*0.39*sqrt(supported*spring[i])
	if chassis.z>0:
		anti_roll = Vector2(spring.x*0.33,spring.z*0.25)
		roll_damping = Vector2(damper.x*0.24,damper.z*0.20)
	tire_rate = static_load/(0.042*radius)
	# Radii of gyration for the long engine bay and the narrower cabin.
	var pitch_radius := wheelbase*0.47 if chassis.z>0 else 1.12
	var roll_radius := absf(across.y-across.x)*0.46 if chassis.z>0 else 0.68
	inertia = sprung_mass*Vector3(1,pitch_radius*pitch_radius,roll_radius*roll_radius)
	clear()

func clear() -> void:
	body = Vector3.ZERO
	body_speed = Vector3.ZERO
	hubs = Vector4.ZERO
	hub_speed = Vector4.ZERO
	joint_wheels = 0
	joint_response = Vector2.ZERO
	road_height = Vector4.ZERO
	road_rate = Vector4.ZERO
	road_to = Vector4.ZERO
	road_from = Vector4.ZERO

func contact_half(i: int) -> float:
	var free := hub_height*1.042
	var loaded := hub_height+hubs[i]-road_height[i]
	return sqrt(maxf(0.0,free*free-loaded*loaded))

func span_joint(corner: int, start_m: float, end_m: float) -> void:
	joint_wheels |= 1<<corner
	road_from[corner] = start_m
	road_to[corner] = end_m
	half_patch[corner] = clampf(contact_half(corner),0.012,0.20)

func advance(dt: float, longitudinal: float, left_accel: float, extra_load := 0.0) -> void:
	if dt<=0.0:
		clear()
		return
	joint_response = Vector2.ZERO
	var torque := sprung_mass*Vector3(-extra_load,cg_height*longitudinal,-(cg_height-GEOMETRIC_ARM)*left_accel)
	# The unsprung masses transfer load at hub height without twisting the
	# shell. Lateral link forces also act directly at the uprights.
	var unsprung_moment := 4.0*hub_mass*hub_height
	var jacking := across*(-(sprung_mass*GEOMETRIC_ARM+unsprung_moment)*left_accel/across.length_squared())
	jacking -= Vector4.ONE*hub_mass*extra_load
	var pitch_transfer := unsprung_moment*longitudinal/(2.0*(fore.x-fore.z))
	jacking += Vector4(pitch_transfer,pitch_transfer,-pitch_transfer,-pitch_transfer)
	# Resolve the leading and trailing edges even above 350 km/h. Only the
	# short segment under a wheel needs quarter-millisecond steps.
	var max_step := 0.00025 if joint_wheels!=0 else MAX_STEP
	var steps := maxi(1,ceili(dt/max_step-0.000001))
	var step := dt/steps
	if joint_wheels==0:
		road_height = Vector4.ZERO
		road_rate = Vector4.ZERO
	for index in steps:
		if joint_wheels!=0:
			var at := road_from.lerp(road_to,float(index+1)/steps)
			var next := Vector4.ZERO
			for i in 4:
				if joint_wheels & (1<<i):
					next[i] = Joint.height(at[i],half_patch[i])
			road_rate = (next-road_height)/step
			road_height = next
		_integrate(step,torque,jacking)
	road_from = road_to

func normal_forces() -> Vector4:
	return (static_load+tire_rate*(road_height-hubs)+TIRE_DAMPING*(road_rate-hub_speed)).max(Vector4.ZERO)

func _integrate(step: float, torque: Vector3, jacking: Vector4) -> void:
	var stroke := hubs-(Vector4.ONE*body.x+fore*body.y+across*body.z)
	var velocity := hub_speed-(Vector4.ONE*body_speed.x+fore*body_speed.y+across*body_speed.z)
	var strut := spring*stroke+damper*velocity
	var front_bar := (stroke.x-stroke.y)*anti_roll.x+(velocity.x-velocity.y)*roll_damping.x
	var rear_bar := (stroke.z-stroke.w)*anti_roll.y+(velocity.z-velocity.w)*roll_damping.y
	strut += Vector4(front_bar,-front_bar,rear_bar,-rear_bar)
	var normal := normal_forces()
	if road_rate!=Vector4.ZERO:
		# Peak vertical road velocity under a loaded tread, in each physics
		# frame. A stationary tyre on the raised steel gives no motor pulse.
		var impact := road_rate.abs()*(normal/static_load)
		joint_response = joint_response.max(0.5*Vector2(impact.x+impact.y,impact.z+impact.w))
	var tire := normal-static_load
	var shell_force := Vector3(strut.dot(Vector4.ONE),strut.dot(fore),strut.dot(across))
	hub_speed += (tire+jacking-strut)*(step/hub_mass)
	body_speed += (shell_force+torque)/inertia*step
	hubs += hub_speed*step
	body += body_speed*step
