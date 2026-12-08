extends RefCounted
## A seed bed is a pair of sections of the actual triangulated riprap.
## Keep each wing separate so the opposite portal can be culled.
const UP := Vector3.UP
const WIND := Vector3(0.785,0.0,0.619)
var material := ShaderMaterial.new()
var brush := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var trees: Array
var local_wind := WIND

func _init() -> void:
	material.shader = preload("res://shaders/shore_plants.gdshader")
	material.set_shader_parameter("foliage",preload("res://assets/harbor/shore-plants.png"))
	material.set_shader_parameter("bark",preload("res://assets/harbor/bank-rock.jpg"))

func begin(side: float, entry: bool) -> void:
	rng.seed = 32972+int(side)*437+int(entry)*745
	brush.begin(Mesh.PRIMITIVE_TRIANGLES)
	brush.set_material(material)
	# Distance out from the mouth, trunk height. Stagger the windbreaks
	# on the crest and leave gaps for the tower, gantries and dock cranes.
	if entry:
		trees = [Vector2(5.4,5.8),Vector2(12.5,3.1),Vector2(41.2,4.8),Vector2(53.1,3.5)] if side<0 else [Vector2(18.2,6.2),Vector2(28.6,4.4)]
	else:
		trees = [Vector2(7.3,4.1)] if side<0 else [Vector2(3.2,5.2),Vector2(19.7,3.6)]

func finish(track: Node3D) -> void:
	brush.index()
	var patch := MeshInstance3D.new()
	patch.mesh = brush.commit()
	patch.extra_cull_margin = 0.48
	patch.add_to_group("shore_planting")
	track.add_child(patch)

func grow_windbreak(rock: Node3D, seed_value: int) -> void:
	var roots := rock.find_children("WindPine*","Node3D",true,false)
	if roots.is_empty(): return
	rng.seed = seed_value
	brush.begin(Mesh.PRIMITIVE_TRIANGLES)
	brush.set_material(material)
	local_wind = rock.global_basis.inverse()*WIND
	for marker: Node3D in roots:
		var base := rock.to_local(marker.global_position)
		_pine(base,marker.scale.y)
		marker.free()
	finish(rock)

func _range(lo: float, hi: float) -> float:
	return rng.randf_range(lo,hi)

static func bed(a: PackedVector3Array, b: PackedVector3Array, u: float, v: float) -> Vector3:
	# Barycentric coordinates about the a[i] -> b[i+1] diagonal.
	var i := floori(u)
	u -= i
	return a[i]*(1.0-maxf(u,v))+b[i+1]*minf(u,v)+a[i+1]*maxf(u-v,0.0)+b[i]*maxf(v-u,0.0)

func grow(a: PackedVector3Array, b: PackedVector3Array, distance_m: float) -> void:
	var crest := (a[1]-a[0]).length()
	for tree: Vector2 in trees:
		var v := (tree.x-distance_m)*0.25
		if v>=0.0 and v<1.0:
			_pine(bed(a,b,_range(1.04,1.67),v)-UP*0.12,tree.y)
	for i in ceili(3.3*crest):
		var u := _range(0.06,1.37)
		var p := bed(a,b,u,rng.randf())
		# Bare, stony patches between irregular runs of grass and shrubs.
		var colony := sin(p.z*0.38-p.x*0.68)+0.64*sin(1.4*u+p.z*0.75)
		if colony< -0.67 and rng.randf()<0.82:
			continue
		if colony>0.41 or u>0.9:
			var h := _range(0.46,1.26)*(1.25 if u>0.73 else 0.92)
			_fan(p-UP*0.12,1,h*_range(1.21,2.1),h,0.0,0.07,3)
		else:
			var h := _range(0.45,1.2)
			_fan(p-UP*0.08,2,h*_range(0.81,1.33),h,0.0,0.22,3)
	if minf(a[0].y,b[0].y)>1.3 and rng.randf()<0.54:
		# Carry the vine across the concrete cap, then let it trail
		# down the traffic side. Roots stay on the rock side of the cap.
		var axis := (b[0]-a[0]).normalized()
		var inward := (a[0]-a[1]).slide(UP).normalized()
		var top := a[0].lerp(b[0],_range(0.29,0.71))+UP*0.032
		var rim := top+inward*0.55
		var wide := axis*_range(1.21,2.21)
		_fan(top-inward*0.14-UP*0.08,1,wide.length(),0.52,0.0,0.04,3)
		_card(top-inward*0.07,rim,wide,UP,3,0.0,0.0,0.0,0.33,0.96)
		_card(rim,rim-UP*_range(0.39,1.12)+inward*0.10,wide,inward,3,0.0,0.04,0.33,1.0,0.89)

func _card(base: Vector3, tip: Vector3, span: Vector3, normal: Vector3, tile: int,
		f0: float, f1: float, v0: float, v1: float, shade: float) -> void:
	var corner := Vector2(tile&1,tile>>1)
	for k: int in [0,2,3,0,3,1]:
		var x := float(k&1)
		var high := k>1
		var v := v1 if high else v0
		var light := shade*(1.0-0.28*v)
		brush.set_color(Color(light,light,light))
		brush.set_normal((normal+span.normalized()*(x-0.5)).normalized())
		brush.set_uv((corner+Vector2(x,v)*0.998+Vector2.ONE*0.001)*0.5)
		brush.set_uv2(Vector2(f1 if high else f0,0.0))
		brush.add_vertex((tip if high else base)+span*(x-0.5))

func _fan(base: Vector3, tile: int, width: float, height: float, flex: float, sway: float, n: int) -> void:
	var angle := _range(0.0,TAU)
	var shade := _range(0.68,0.99)
	for j in n:
		var axis := Vector3.RIGHT.rotated(UP,angle+j*2.39)
		var out := axis.cross(UP)
		var reach := UP*height*_range(0.82,1.06)+out*width*_range(0.13,0.27)
		_card(base,base+reach,axis*width,UP+out*0.48,tile,flex,flex+height*sway,1,0,shade)

func _pine(root: Vector3, h: float) -> void:
	var heading := _range(0,TAU)
	var salt := _range(0,TAU)
	var lean := local_wind.rotated(UP,_range(-0.64,0.64))
	var prev := root
	for level in range(1,11):
		var t := level*0.1
		var bow := lean*(0.18*t+0.043*sin(8.2*t+heading)-0.043*sin(heading))
		bow += lean.cross(UP)*0.039*(sin(salt+t*10.0)-sin(salt))
		var tip := root + (UP*t+bow)*h
		var r := h*(0.031-0.027*t)
		_stem(prev,tip,r+0.003*h,r,root.y)
		prev = tip
		if level<3:
			continue
		if level==10:
			_fan(tip,0,h*0.42,h*0.22,_sway(tip,root.y),0.10,4)
			break
		for branch in (1 if level==3 else 2):
			var dir := Vector3.RIGHT.rotated(UP,heading+level*2.39+branch*2.57+_range(-0.32,0.32))
			var reach := h*(0.50-0.32*t)*_range(0.58,1.08)*(1.0+0.16*dir.dot(lean))
			var elbow := tip+dir*reach*0.54+UP*reach*_range(-0.22,0.12)
			_stem(tip,elbow,r*0.73,r*0.40,root.y)
			for split: float in [-1,1]:
				var axis := dir.rotated(UP,split*_range(0.33,0.95))
				var end := elbow+reach*(axis*0.51+UP*_range(0.04,0.42))
				_stem(elbow,end,r*0.35,r*0.10,root.y)
				var pad := h*_range(0.27,0.41)
				_fan(end-UP*pad*0.048,0,pad,pad*_range(0.54,0.74),_sway(end,root.y),0.10,3)

func _sway(p: Vector3, ground: float) -> float:
	return 0.004*pow(p.y-ground,2)

func _stem(a: Vector3, b: Vector3, start: float, end: float, ground: float) -> void:
	var axis := (b-a).normalized()
	var x := axis.cross(Vector3.FORWARD if absf(axis.y)>0.75 else UP).normalized()
	for seg in 6:
		for k: int in [0,2,3,0,3,1]:
			var t := (seg+(k&1))/6.0
			var normal := x.rotated(axis,t*TAU)
			var p := a if k<2 else b
			var size := start if k<2 else end
			brush.set_normal(normal)
			brush.set_uv(Vector2(t,p.y*0.25))
			brush.set_uv2(Vector2(_sway(p,ground),1))
			brush.set_color(Color.WHITE)
			# Bury both collars into the parent to hide the joint on a bend.
			brush.add_vertex(p+size*(normal+axis*(-0.41 if k<2 else 0.41)))
