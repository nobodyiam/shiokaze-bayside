extends SceneTree
## Top and underside of each car's coachwork, in shell-local metres. Include
## the transparent panes so a falling drop stops at the glass as well as paint.
const TILE := Vector2i(256,512)
const SPAN := Vector2(2.4,5.2)
const HEIGHT := 1.65
const MODELS := ["devil-z","blackbird","reina-r32","akashio-mr","umitsubame-r"]

func _initialize() -> void:
	var atlas := Image.create_empty(TILE.x,TILE.y*MODELS.size(),false,Image.FORMAT_RGB8)
	for slot in MODELS.size():
		var model = load("res://assets/garage/"+MODELS[slot]+".glb").instantiate()
		var mesh: Mesh = model.find_child("Coachwork",true,false).mesh
		var high := PackedFloat32Array()
		var low := PackedFloat32Array()
		high.resize(TILE.x*TILE.y)
		low.resize(high.size())
		low.fill(HEIGHT)
		for i in mesh.get_surface_count():
			var data := mesh.surface_get_arrays(i)
			var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			for j in range(0,indices.size(),3):
				_triangle(points[indices[j]],points[indices[j+1]],points[indices[j+2]],high,low)
		for y in TILE.y:
			for x in TILE.x:
				var k := y*TILE.x+x
				var top := clampi(roundi(high[k]*65535.0/HEIGHT),0,65535)
				var bottom := clampi(roundi(low[k]*255.0/HEIGHT),0,255)
				atlas.set_pixel(x,slot*TILE.y+y,Color8(top>>8,top&255,bottom))
		model.free()
	var error := atlas.save_png("res://assets/garage/rain-shells.png")
	quit(0 if error==OK else 1)

func _pixel(p: Vector3) -> Vector2:
	return (Vector2(p.x,p.z)/SPAN+Vector2.ONE*0.5)*Vector2(TILE)-Vector2.ONE*0.5

func _triangle(a: Vector3, b: Vector3, c: Vector3, high: PackedFloat32Array, low: PackedFloat32Array) -> void:
	var p := _pixel(a)
	var q := _pixel(b)
	var r := _pixel(c)
	var u := q-p
	var v := r-p
	var det := u.cross(v)
	if absf(det)<0.000001: return
	var first := Vector2i(p.min(q).min(r).ceil()).max(Vector2i.ZERO)
	var last := Vector2i(p.max(q).max(r).floor()).min(TILE-Vector2i.ONE)
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var d := Vector2(x,y)-p
			var s := d.cross(v)/det
			var t := u.cross(d)/det
			if minf(s,t)<0.0 or s+t>1.0: continue
			var h := a.y+s*(b.y-a.y)+t*(c.y-a.y)
			var index := y*TILE.x+x
			high[index] = maxf(high[index],h)
			low[index] = minf(low[index],h)
