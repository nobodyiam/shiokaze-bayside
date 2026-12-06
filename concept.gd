extends RefCounted
const FILE="res://assets/car-concept.glb"
const Form=preload("res://coupe.gd")
static var packed:PackedScene
static var tried:=false

static func build(root:Node3D,paint:Color,sport:bool) -> Dictionary:
	if not tried:
		tried=true
		var d:=GLTFDocument.new()
		var s:=GLTFState.new()
		if d.append_from_file(FILE,s)==OK:
			var converted:=d.generate_scene(s,30,false,true) as Node3D
			if converted!=null:
				packed=PackedScene.new()
				if packed.pack(converted)!=OK:
					packed=null
				converted.free()
	if packed==null:
		return {}
	var src:=packed.instantiate() as Node3D
	var mount:=Node3D.new()
	root.add_child(mount)
	mount.rotation.y=PI
	mount.scale=Vector3.ONE*(0.94 if sport else 0.91)
	mount.add_child(src)
	var pat:=Form.material(paint,0.42,0.25)
	var brake:=Form.material(Color("#ff293a"),0,0.40,1.4)
	var tinted:=Form.material(Color("#16263b"),0.36,0.29)
	var lower:=Form.material(Color("#171a24"),0.29,0.47)
	var white:=Form.material(Color("#cfeaff"),0,0.21,1.6)
	var steering:Array[Node3D]=[]
	var spins:Array[Node3D]=[]
	for n in src.find_children("*","MeshInstance3D",true,false):
		var mesh:=n as MeshInstance3D
		if String(n.name).to_lower().contains("license"):
			n.hide()
		for i in mesh.mesh.get_surface_count():
			var m:=mesh.get_active_material(i)
			if not is_instance_valid(m):
				continue
			var matname:=String(m.resource_name)
			if matname.begins_with("Paint"):
				mesh.set_surface_override_material(i,lower if sport and matname.begins_with("Paint 2") else pat)
			elif matname=="Glass":
				mesh.set_surface_override_material(i,tinted)
			elif matname.contains("Brakelight"):
				mesh.set_surface_override_material(i,brake)
			elif matname=="Headlight":
				mesh.set_surface_override_material(i,white)
	for name_ in ["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]:
		var wheel:=src.find_child(name_,true,false) as Node3D
		if wheel==null:
			continue
		var hub:=Node3D.new()
		root.add_child(hub)
		hub.global_position=wheel.global_position
		var spin:=Node3D.new()
		hub.add_child(spin)
		wheel.reparent(spin,true)
		if name_.contains("Front"):
			steering.append(hub)
		spins.append(spin)
	var dark:=Form.material(Color("#18202e"),0.56,0.29)
	var back:=1.80 if sport else 1.74
	for side in [-1,1]:
		var bar:=Form.box(root,Vector3(side*0.49,0.665,back),Vector3(0.52,0.031,0.027),brake)
		bar.rotation.y=-side*0.11
		if sport:
			Form.box(root,Vector3(side*0.62,0.973,1.40),Vector3(0.070,0.185,0.12),dark).rotation.x=-0.16
	if sport:
		Form.box(root,Vector3(0,1.065,1.43),Vector3(1.75,0.042,0.255),dark).rotation.x=0.11
		for side in [-1,1]:
			Form.box(root,Vector3(side*0.865,1.074,1.43),Vector3(0.037,0.102,0.235),dark).rotation.x=0.11
	return {"steering":steering,"spins":spins}
