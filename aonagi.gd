extends RefCounted
const FILE="res://assets/aonagi-gt.glb"
static var packed:PackedScene
static var tried:=false

static func build(root:Node3D) -> Dictionary:
	if not tried:
		tried=true
		var loader:=GLTFDocument.new()
		var state:=GLTFState.new()
		if loader.append_from_file(FILE,state)==OK:
			var source:=loader.generate_scene(state,30,false,true) as Node3D
			if source!=null:
				packed=PackedScene.new()
				if packed.pack(source)!=OK:
					packed=null
				source.free()
	if packed==null:
		push_error("Could not load the Blender Aonagi GT model")
		return {}
	var source:=packed.instantiate() as Node3D
	source.name="AonagiBlender"
	root.add_child(source)
	var steering:Array[Node3D]=[]
	var spins:Array[Node3D]=[]
	for n in ["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]:
		var part:=source.find_child(n,true,false) as Node3D
		if part==null:
			push_error("Missing wheel pivot: "+n)
			continue
		var hub:=Node3D.new()
		hub.name=n+"Steer"
		root.add_child(hub)
		hub.position=root.to_local(part.global_position)
		var spin:=Node3D.new()
		hub.add_child(spin)
		part.reparent(spin,true)
		if n.begins_with("WheelFront"):
			steering.append(hub)
		spins.append(spin)
	var tail:StandardMaterial3D
	for node in source.find_children("*","MeshInstance3D",true,false):
		var lamp:=node as MeshInstance3D
		for i in lamp.mesh.get_surface_count():
			var material:=lamp.get_active_material(i) as StandardMaterial3D
			if material!=null and material.resource_name.contains("Warm red LED"):
				if tail==null:
					tail=material.duplicate() as StandardMaterial3D
					tail.emission_energy_multiplier=1.45
				lamp.set_surface_override_material(i,tail)
	return {"steering":steering,"spins":spins,"tail_material":tail}
