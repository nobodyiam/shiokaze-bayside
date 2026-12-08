extends RefCounted

# The road gets direct light from the fixed apertures, even when both
# moving spotlights and the player are on another stretch of the course.
const ROAD_LAYER := 4096
const ACROSS := 5.72
const HEIGHT := 4.938
const LENS := Vector2(0.55,0.23)
const REACH := 48.0
const GRID := 8.0
const Form = preload("res://coupe.gd")

static func head(post: Node3D, side: float, metal: Material, lens: Material) -> void:
	var x := side*ACROSS
	Form.box(post,Vector3(x,5.015,0),Vector3(0.64,0.13,0.31),metal)
	Form.box(post,Vector3(x,HEIGHT+0.006,0),Vector3(LENS.x,0.012,LENS.y),lens)

static func bind(track, road: ShaderMaterial) -> void:
	var lamps: PackedFloat32Array = track.street_stations
	var stations := PackedFloat32Array()
	var prefix := lamps.bsearch(track.length-REACH-GRID)
	for i in range(prefix,lamps.size()): stations.append(lamps[i]-track.length)
	var leading := stations.size()
	stations.append_array(lamps)
	for i in lamps.bsearch(REACH+GRID): stations.append(lamps[i]+track.length)
	var width := ceili(track.length/GRID)+1
	var field := Image.create_empty(width,3,false,Image.FORMAT_RGBAF)
	# Find candidates at the receiver, including the closely spaced lamps at
	# the start. A reversed camera and a mirror use exactly the same lights.
	for i in width:
		var s := i*GRID
		var first := stations.bsearch(s-REACH)
		var end := stations.bsearch(s+GRID+REACH)
		field.set_pixel(i,0,Color(first,end,0,1))
	for i in stations.size():
		var s := stations[i]
		var side: float = track.street_sides[posmod(i-leading,lamps.size())]
		var p: Vector3 = track.point(s,side*ACROSS,HEIGHT)
		var across: Vector3 = (track.point(s,1.0)-track.point(s)).normalized()
		field.set_pixel(i,1,Color(p.x,p.z,across.x,across.z))
		field.set_pixel(i,2,Color(side,p.y,LENS.x,LENS.y))
	road.set_shader_parameter("mast_shapes",preload("res://assets/harbor/mast-silhouettes.png"))
	road.set_shader_parameter("mast_apertures",ImageTexture.create_from_image(field))
