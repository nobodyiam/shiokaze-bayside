extends Node3D
const Track = preload("res://track.gd")
# 车辆数据与网格各自独立，速度单位为米/秒。
const GARAGE = [
	{"name":"鹭影 GT","color":Color("#457cc9"),"top":75.0,"accel":16.8,"turn":1.30,"grip":4.3,"size":Vector3(1.86,1.0,4.35),"hint":"均衡好开"},
	{"name":"赤刃 R","color":Color("#bb2835"),"top":85.0,"accel":18.8,"turn":1.04,"grip":2.7,"size":Vector3(2.0,0.82,4.65),"hint":"直线最快，弯前多减速"},
	{"name":"岩雀 RS","color":Color("#d19943"),"top":69.0,"accel":16.2,"turn":1.54,"grip":6.2,"size":Vector3(1.79,1.23,3.8),"hint":"转向灵活，适合试跑"}
]
var spec: Dictionary
var visual: Node3D
var wheels: Array[Node3D] = []
var velocity := Vector3.ZERO
var yaw := 0.0
var steer_display := 0.0

const Coupe = preload("res://coupe.gd")
const Concept = preload("res://concept.gd")
const Aonagi = preload("res://aonagi.gd")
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
	var built := Aonagi.build(visual) if index==0 else (Concept.build(visual,spec["color"],true) if index==1 else {})
	if built.is_empty():
		built=Coupe.build(visual,spec["color"],index)
	tail_material=built.get("tail_material") as StandardMaterial3D
	wheels.assign(built["steering"])
	spin_wheels.assign(built["spins"])
	var contact:=ShaderMaterial.new()
	contact.shader=preload("res://shaders/contact.gdshader")
	var soft:=PlaneMesh.new()
	soft.size=Vector2(2.42,4.52)
	var shadow:=Coupe.put(visual,soft,Vector3(0,0.015,0),contact)
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brake_light=OmniLight3D.new()
	brake_light.light_color=Color("#fb2636")
	brake_light.light_energy=0.48
	brake_light.omni_range=3.0
	visual.add_child(brake_light)
	brake_light.position=Vector3(0,0.62,2.14)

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
		wheel.rotate_x(-speed*dt/0.345)
	brake_light.light_energy=0.89 if brake else 0.41
	if tail_material!=null:
		tail_material.emission_energy_multiplier=3.2 if brake else 1.45
