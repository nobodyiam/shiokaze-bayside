extends RefCounted
## Orthographic depth slices of the moored ship and the built quay.
## Each row describes the camera-facing plane and the near/far Z limits.
const SLABS := [
	Vector3(7.7,12.0,4.5),Vector3(2.4,4.5,0.0),Vector3(-2.2,0.0,-4.5),Vector3(-7.7,-4.5,-12.0),
	Vector3(-294.8,-287.0,-309.0),Vector3(-318.0,-309.0,-335.0),
	Vector3(-348.0,-335.0,-370.0),Vector3(-389.0,-370.0,-428.0)]
# Horizontal centre, vertical centre, width in metres. Tiles have a 4:1 aspect.
const SHIP := Vector3(-2.5,11.0,144.0)
const QUAY := Vector3(-10.0,29.0,368.0)

static func bind(water: ShaderMaterial, berth: Node3D, vessel: Node3D) -> void:
	water.set_shader_parameter("world_to_ship",vessel.global_transform.affine_inverse())
	water.set_shader_parameter("world_to_quay",berth.global_transform.affine_inverse())
	var planes := PackedVector4Array()
	for i in SLABS.size():
		var extent := SHIP if i<4 else QUAY
		planes.append(Vector4(SLABS[i].x,extent.x,extent.y,extent.z))
	water.set_shader_parameter("reflection_planes",planes)
