extends Node3D
## Flat steel panels and fittings batched by finish in vessel-local coordinates.
const Form = preload("res://coupe.gd")
const Glow = preload("res://port_glow.gd")
enum { PAINT, PANE, LIT, SHELL }
var surfaces: Array[SurfaceTool] = []
var shell_map := Rect2(-62.0,-5.3,119.0,12.5)

func _begin_surfaces(count: int) -> void:
	for i in count:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces.append(surface)

func _face(a: Vector3,b: Vector3,c: Vector3,d: Vector3, outward: Vector3, tint: Color, finish := PAINT) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var corners := PackedVector3Array([a,c,b,a,d,c])
	if normal.dot(outward)<0.0:
		normal = -normal
		corners = PackedVector3Array([a,b,c,a,c,d])
	if c==d:
		corners.resize(3)
	var surface := surfaces[finish]
	for p in corners:
		surface.set_normal(normal)
		surface.set_color(tint)
		if finish==SHELL:
			var u := (p.x-shell_map.position.x)/shell_map.size.x
			surface.set_uv(Vector2(u if normal.z>=0 else 1.0-u,clampf((shell_map.end.y-p.y)/shell_map.size.y,0.0,1.0)))
		surface.add_vertex(p)

# Two rectangular sections. The top may taper, overhang or be offset.
func _section(low: Vector3, lower: Vector2, high: Vector3, upper: Vector2, tint: Color, finish := PAINT, axes := Basis.IDENTITY) -> void:
	var foot := PackedVector3Array()
	var cap := PackedVector3Array()
	for sign_xz: Vector2 in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
		var l := sign_xz*lower*0.5
		var h := sign_xz*upper*0.5
		foot.append(low+axes*Vector3(l.x,0,l.y))
		cap.append(high+axes*Vector3(h.x,0,h.y))
	for i in 4:
		var j := (i+1)%4
		var out := (foot[i]+foot[j])*0.5-low
		_face(foot[i],foot[j],cap[j],cap[i],out,tint,finish)
	_face(cap[0],cap[1],cap[2],cap[3],axes.y,tint,finish)
	_face(foot[0],foot[1],foot[2],foot[3],-axes.y,tint,finish)

func _box(p: Vector3, size_m: Vector3, tint: Color, finish := PAINT, axes := Basis.IDENTITY) -> void:
	var half_y := axes.y*size_m.y*0.5
	_section(p-half_y,Vector2(size_m.x,size_m.z),p+half_y,Vector2(size_m.x,size_m.z),tint,finish,axes)

func _bar(a: Vector3,b: Vector3,width: float,depth: float,tint: Color) -> void:
	var delta := b-a
	var up := Vector3.RIGHT if absf(delta.normalized().y)>0.98 else Vector3.UP
	_box((a+b)*0.5,Vector3(width,depth,delta.length()),tint,PAINT,Basis.looking_at(delta,up))

func _post(p: Vector3, height: float, base_r: float, top_r: float, tint: Color) -> void:
	for i in 12:
		var u := Vector3(cos(i*TAU/12),0,sin(i*TAU/12))
		var v := Vector3(cos((i+1)*TAU/12),0,sin((i+1)*TAU/12))
		var top := p+Vector3.UP*height
		_face(p+u*base_r,p+v*base_r,top+v*top_r,top+u*top_r,u+v,tint)
		# Close the end of the pipe with a triangle fan.
		_face(top+u*top_r,top+v*top_r,top,top,Vector3.UP,tint)
