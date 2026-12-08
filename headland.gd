extends RefCounted
## Both scans and their waterline use this level frame on the outer breakwater.
const STATION := 7150.0
const STONE = preload("res://shaders/headland.gdshader")

static func build(road) -> void:
	var land := Node3D.new()
	land.name = "OuterHeadland"
	road.add_child(land)
	land.position = road.point(STATION)
	land.rotation.y = road.heading_at(STATION)
	_install(land,preload("res://assets/harbor/headland/seaward-cape.glb"),
		preload("res://assets/harbor/headland/seaward-cape-color.jpg"),
		preload("res://assets/harbor/headland/seaward-cape-normal.jpg"),413)
	_install(land,preload("res://assets/harbor/headland/inshore-spur.glb"),
		preload("res://assets/harbor/headland/inshore-spur-color.jpg"),
		preload("res://assets/harbor/headland/inshore-spur-normal.jpg"),109)
	road.harbor_water.set_shader_parameter("world_to_cape",land.global_transform.affine_inverse())
	road.harbor_water.set_shader_parameter("cape_shoal",preload("res://assets/harbor/headland/headland-shoal.png"))

static func _install(land: Node3D, scene: PackedScene, photo: Texture2D, normals: Texture2D, planting_seed: int) -> void:
	var rock := scene.instantiate()
	var finish := ShaderMaterial.new()
	finish.shader = STONE
	finish.set_shader_parameter("cliff_color",photo)
	finish.set_shader_parameter("cliff_normal",normals)
	land.add_child(rock)
	for surface: MeshInstance3D in rock.find_children("*","MeshInstance3D",true,false):
		surface.material_override = finish
		surface.layers = 3 # main lighting and the planar wet-asphalt view
	preload("res://shore_plants.gd").new().grow_windbreak(rock,planting_seed)
