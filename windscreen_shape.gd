extends RefCounted
## Metric chart and blade support sampled from an imported coupe's front glazing.
const RES := Vector2i(81,49)
var origin := Vector3.ZERO
var rise := Vector3.ZERO
var outward := Vector3.ZERO
var hand := 1.0
var bounds := Rect2()
var aperture := PackedVector2Array()
var blades: Array[Vector4] = []
var heights: Image
var texture: ImageTexture

func chart(at: Vector3) -> Vector2:
	return Vector2(at.x*hand,(at-origin).dot(rise))

static func front(at: Vector3, normal: Vector3) -> bool:
	return at.z<0.24 and absf(normal.x)<0.40 and normal.y>0.45

static func from_mesh(mesh: Mesh, seat_x: float):
	if mesh.has_meta(&"wipe_shape"): return mesh.get_meta(&"wipe_shape")
	var fit := new()
	fit.hand = signf(seat_x)
	fit._fit(mesh.surface_get_arrays(0))
	mesh.set_meta(&"wipe_shape",fit)
	return fit

func _fit(arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indexes: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sill := Vector3(0,0,INF)
	var header := Vector3(0,0,-INF)
	var face := PackedByteArray()
	face.resize(vertices.size())
	for i in vertices.size():
		if not front(vertices[i],normals[i]): continue
		face[i] = 1
		if absf(vertices[i].x)>0.012: continue
		if vertices[i].z<sill.z: sill = vertices[i]
		if vertices[i].z>header.z: header = vertices[i]
	origin = Vector3(0,sill.y,sill.z)
	rise = Vector3(0,header.y-sill.y,header.z-sill.z).normalized()
	outward = Vector3(0,rise.z,-rise.y)
	var points := PackedVector2Array()
	for i in vertices.size():
		if face[i]: points.append(chart(vertices[i]))
	aperture = Geometry2D.convex_hull(points)
	bounds = Rect2(aperture[0],Vector2.ZERO)
	for point in aperture: bounds = bounds.expand(point)
	var half_width := bounds.size.x*0.5
	var height := bounds.size.y
	blades.assign([Vector4(0.57*half_width,0.060,0.146,minf(1.05*half_width,0.92*height)),
			Vector4(-0.035*half_width,0.059,0.123,minf(0.91*half_width,0.87*height))])
	bounds = bounds.grow(0.045)
	# Rasterize normal distance to the actual triangles, including their crown.
	# Pad the field outside the perimeter for the parked arms below the seal.
	heights = Image.create_empty(RES.x,RES.y,false,Image.FORMAT_RH)
	var occupied := PackedByteArray()
	occupied.resize(RES.x*RES.y)
	var gradients := PackedVector2Array()
	gradients.resize(occupied.size())
	var pixels := Vector2(RES-Vector2i.ONE)/bounds.size
	for i in range(0,indexes.size(),3):
		var ia := indexes[i]
		var ib := indexes[i+1]
		var ic := indexes[i+2]
		if not (face[ia] and face[ib] and face[ic]): continue
		var a := (chart(vertices[ia])-bounds.position)*pixels
		var b := (chart(vertices[ib])-bounds.position)*pixels
		var c := (chart(vertices[ic])-bounds.position)*pixels
		var ab := b-a
		var ac := c-a
		var area := ab.cross(ac)
		if absf(area)<0.00001: continue
		var h := (vertices[ia]-origin).dot(outward)
		var dhb := (vertices[ib]-vertices[ia]).dot(outward)
		var dhc := (vertices[ic]-vertices[ia]).dot(outward)
		var slope := Vector2(dhb*ac.y-dhc*ab.y,dhc*ab.x-dhb*ac.x)/area
		var lo := Vector2i(a.min(b).min(c).ceil())
		var hi := Vector2i(a.max(b).max(c).floor())
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var v := Vector2(x,y)-a
				var u := v.cross(ac)/area
				var t := ab.cross(v)/area
				if u>=-0.00001 and t>=-0.00001 and u+t<=1.00001:
					heights.set_pixel(x,y,Color(h+dhb*u+dhc*t,0,0))
					occupied[y*RES.x+x] = 1
					gradients[y*RES.x+x] = slope
	# Continue the nearest edge tangent into the seal and cowl. This also
	# keeps filtered heights continuous where a texel straddles the glass.
	var queue := PackedInt32Array()
	for i in occupied.size():
		if occupied[i]: queue.append(i)
	var cursor := 0
	while cursor<queue.size():
		var i := queue[cursor]
		var p := Vector2i(i%RES.x,i/RES.x)
		cursor += 1
		for delta: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var q := p+delta
			if not Rect2i(Vector2i.ZERO,RES).has_point(q): continue
			var index := q.y*RES.x+q.x
			if not occupied[index]:
				occupied[index] = 1
				queue.append(index)
				gradients[index] = gradients[i]
				heights.set_pixelv(q,Color(heights.get_pixelv(p).r+gradients[i].dot(Vector2(delta)),0,0))
	texture = ImageTexture.create_from_image(heights)

func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("screen_origin",origin)
	material.set_shader_parameter("screen_rise",rise)
	material.set_shader_parameter("screen_hand",hand)
	material.set_shader_parameter("club_screen",true)
