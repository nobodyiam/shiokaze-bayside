extends Node3D
# Wheel radius and body dimensions are in metres. Top speeds are in m/s.
const GARAGE = [
	{
		"name": "恶魔 Z", "model": preload("res://assets/garage/devil-z.glb"),
		"top": 75.0, "accel": 16.8, "turn": 1.30, "grip": 4.3,
		"radius": 0.305, "size": Vector3(1.72, 1.26, 4.12), "designation": "Fairlady Z  /  S30", "hint": "均衡好开"
	},
	{
		"name": "黑鸟", "model": preload("res://assets/garage/blackbird.glb"),
		"top": 85.0, "accel": 18.8, "turn": 1.04, "grip": 2.7,
		"radius": 0.320, "size": Vector3(1.80, 1.30, 4.23), "designation": "911 Turbo 3.6  /  964", "hint": "直线最快，弯前多减速"
	},
	{
		"name": "零奈的白色 R32", "model": preload("res://assets/garage/reina-r32.glb"),
		"top": 69.0, "accel": 16.2, "turn": 1.54, "grip": 6.2,
		"radius": 0.316, "size": Vector3(1.76, 1.33, 4.55), "designation": "Skyline GT-R  /  BNR32", "hint": "转向灵活，适合试跑"
	}
]
var spec: Dictionary
var visual: Node3D
var wheels: Array[Node3D] = []
var velocity := Vector3.ZERO
var yaw := 0.0
var steer_display := 0.0

const Coupe = preload("res://coupe.gd")
var spin_wheels: Array[Node3D] = []
var brake_light: OmniLight3D
var tilt := 0.0
var tail_material: StandardMaterial3D

func pick(index: int) -> void:
	spec = GARAGE[index]
	if is_instance_valid(visual):
		remove_child(visual)
		visual.queue_free()
	visual = Node3D.new()
	add_child(visual)
	var scene: PackedScene = spec["model"]
	var model := scene.instantiate() as Node3D
	visual.add_child(model)
	wheels.clear()
	spin_wheels.clear()
	for pivot_name in ["WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"]:
		var pivot := model.find_child(pivot_name, true, false) as Node3D
		# The GLBs store wheel geometry relative to its axle pivot. The parent
		# steers about vertical, leaving the child free to roll about its axle.
		if pivot_name.begins_with("WheelFront"):
			var swivel := Node3D.new()
			pivot.get_parent().add_child(swivel)
			swivel.transform = pivot.transform
			pivot.reparent(swivel, false)
			pivot.transform = Transform3D.IDENTITY
			wheels.append(swivel)
		spin_wheels.append(pivot)
	var body := model.find_child("Coachwork", true, false) as MeshInstance3D
	tail_material = null
	for i in body.mesh.get_surface_count():
		var material := body.get_active_material(i) as StandardMaterial3D
		if material != null and material.resource_name == "BrakeLens":
			tail_material = material.duplicate() as StandardMaterial3D
			tail_material.emission_energy_multiplier = 1.45
			body.set_surface_override_material(i, tail_material)
	var size: Vector3 = spec["size"]
	var contact:=ShaderMaterial.new()
	contact.shader=preload("res://shaders/contact.gdshader")
	var soft:=PlaneMesh.new()
	soft.size = Vector2(size.x + 0.40, size.z + 0.15)
	var shadow:=Coupe.put(visual,soft,Vector3(0,0.015,0),contact)
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brake_light=OmniLight3D.new()
	brake_light.light_color=Color("#fb2636")
	brake_light.light_energy=0.48
	brake_light.omni_range=3.0
	visual.add_child(brake_light)
	brake_light.position=Vector3(0, 0.60, size.z * 0.5)

func reset_at(p: Vector3, direction: Vector3) -> void:
	position = p
	yaw = atan2(-direction.x,-direction.z)
	rotation.y = yaw
	velocity = Vector3.ZERO
	steer_display = 0.0
	visual.rotation.z = 0.0

func highway_pose(p:Vector3, heading:float, speed:float, lean:float, steer:float, brake:bool, dt:float) -> void:
	position=p
	yaw=heading
	rotation.y=heading
	velocity=-transform.basis.z*speed
	steer_display=steer
	visual.rotation.z=lean
	for wheel in wheels:
		wheel.rotation.y=-steer*0.20
	for wheel in spin_wheels:
		wheel.rotate_x(-speed * dt / float(spec["radius"]))
	brake_light.light_energy=0.89 if brake else 0.41
	if tail_material!=null:
		tail_material.emission_energy_multiplier=3.2 if brake else 1.45

func apply_setup(values: Dictionary) -> void:
	# Keep each instance's tuning and finishes independent of the shared GLB.
	spec = spec.duplicate()
	var tune: int = values.tune
	var power := [1.0, 1.045, 0.97]
	var grip := [1.0, 0.86, 1.20]
	spec.top *= power[tune]
	spec.accel *= power[tune]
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
			finish.albedo_color = color
			mesh.set_surface_override_material(i, finish)

func _on_axle(mesh: Node) -> bool:
	for axle in spin_wheels:
		if axle.is_ancestor_of(mesh):
			return true
	return false
