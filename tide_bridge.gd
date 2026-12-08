extends "res://vessel_mesh.gd"
## Basket-handle tied arch on the return to the west breakwater. The ribs
## and ties span a straight chord; the three traffic lanes curve between them.
const FIRST := 7840.0
const LAST := 8096.0
const RAMP_START := 7584.0
const RAMP_END := 8352.0
const DECK_RISE := 9.2
const PANELS := 24
const RISE := 36.0
const FOOT := 11.6
const OXIDE := Color("#b7583c")
const SEAM := Color("#914633")
const SOFFIT := Color("#585b58")
const GALV := Color("#a5a9a4")
const WEB := Color("#784338")
const BEARING := Color("#3d403e")
const CONCRETE := Color("#92908a")
const WHITE := Color("#ffe4b9")
var span: float
var lamp_heights := Vector4()

func build(road) -> void:
	name = "TideBridge"
	road.add_child(self)
	var a: Vector3 = road.point(FIRST)
	var b: Vector3 = road.point(LAST)
	position = (a+b)*0.5
	var chord := (b-a).slide(Vector3.UP)
	span = chord.length()
	basis = Basis.looking_at(chord,Vector3.UP)
	_begin_surfaces(3)
	for side: float in [-1,1]:
		_rib(side)
		_hangers(side)
		# Navigable water passes below the ties. At either end each
		# springing bears on a steel sole plate over the abutment.
		for t: float in [0,1]:
			var foot := _arch(t,side)
			_box(foot-Vector3.UP*0.90,Vector3(2.42,0.22,2.50),BEARING)
			_box(foot-Vector3.UP*1.14,Vector3(1.76,0.32,1.98),GALV)
		_bar(_arch(0,side),_arch(1,side),1.14,1.60,WEB)
	for t: float in [0,1]:
		var station := lerpf(FIRST,LAST,t)
		var deck := to_local(road.to_global(road.point(station)))
		var bottom := -5.95-position.y
		var top := -1.32
		_box(Vector3(0,0.5*(bottom+top),deck.z),Vector3(26.0,top-bottom,3.30),CONCRETE)
		_box(Vector3(0,top-0.29,deck.z),Vector3(26.6,0.58,3.76),CONCRETE)
	_deck(road)
	_bracing()
	var steel := ShaderMaterial.new()
	steel.shader = preload("res://shaders/tide_bridge.gdshader")
	steel.set_shader_parameter("patina",preload("res://assets/harbor/quay-steel.jpg"))
	steel.set_shader_parameter("span",span)
	steel.set_shader_parameter("lamp_heights",lamp_heights)
	for group in [PAINT,LIT]:
		surfaces[group].index()
		var mat := steel if group==PAINT else steel.duplicate() as ShaderMaterial
		mat.set_shader_parameter("lens",group==LIT)
		var draw := Form.put(self,surfaces[group].commit(),Vector3.ZERO,mat)
		draw.name = "Ironwork" if group==PAINT else "Floodlights"
		draw.layers = 5 # Visible directly and in the wet-road reflection.
	surfaces.clear()

func _arch(t: float, side: float) -> Vector3:
	var curve := 4.0*t*(1.0-t)
	return Vector3(side*(FOOT-3.85*curve),RISE*curve-0.05,span*(0.5-t))

# Octagonal box sections leave four narrow arrises to catch grazing light.
func _ring(t: float, side: float, extra := 0.0) -> PackedVector3Array:
	var p := _arch(t,side)
	var tangent := (_arch(t+0.001,side)-_arch(t-0.001,side)).normalized()
	var across := tangent.cross(Vector3.UP).normalized()
	var up := across.cross(tangent)
	var mid := 4.0*t*(1.0-t)
	var w := lerpf(0.95,0.69,mid)+extra
	var h := lerpf(1.18,0.94,mid)+extra
	var c := 0.16
	var section := PackedVector3Array()
	for xy: Vector2 in [Vector2(-w+c,-h),Vector2(w-c,-h),Vector2(w,-h+c),Vector2(w,h-c),
			Vector2(w-c,h),Vector2(-w+c,h),Vector2(-w,h-c),Vector2(-w,-h+c)]:
		section.append(p+across*xy.x+up*xy.y)
	return section

func _skin(a: PackedVector3Array,b: PackedVector3Array,centre: Vector3,tint: Color) -> void:
	for i in a.size():
		var j := (i+1)%a.size()
		_face(a[i],a[j],b[j],b[i],0.25*(a[i]+a[j]+b[i]+b[j])-centre,tint)

func _rib(side: float) -> void:
	var start := _ring(0,side)
	for i in range(1,2*PANELS+1):
		var t := float(i)/(2*PANELS)
		var end := _ring(t,side)
		_skin(start,end,_arch(t-0.25/PANELS,side),OXIDE)
		start = end
		if i%4==0 and i<2*PANELS:
			var half_band := 0.17/span
			_skin(_ring(t-half_band,side,0.046),_ring(t+half_band,side,0.046),_arch(t,side),SEAM)

func _hangers(side: float) -> void:
	for i in range(1,PANELS):
		var t := float(i)/PANELS
		var foot := Vector3(side*FOOT,0.65,span*(0.5-t))
		# Alternating inclined hangers cross in elevation but terminate on
		# opposing faces of their gussets and never hang over a traffic lane.
		for direction: float in [-1,1]:
			var top_t := t+direction*2.0/PANELS
			if top_t<=0.0 or top_t>=1.0: continue
			var offset := Vector3.RIGHT*direction*0.24
			var lower := foot+offset
			var upper := _arch(top_t,side)+offset-Vector3.UP*0.64
			var line := (upper-lower).normalized()
			_bar(lower,upper,0.17,0.17,GALV)
			_bar(lower,lower+line*1.54,0.34,0.35,SEAM)
			_bar(upper,upper-line*0.88,0.30,0.32,SEAM)
		_box(foot,Vector3(1.18,0.59,1.34),OXIDE)

func _bracing() -> void:
	for i in range(3,PANELS-2,2):
		var t := float(i)/PANELS
		var a := _arch(t,-1)
		var b := _arch(t,1)
		_bar(a,b,0.56,0.86,OXIDE)
		# Knee plates stiffen the transverse portals at both heels.
		_bar(a+Vector3.DOWN*0.75,a.lerp(b,0.17),0.50,0.88,SEAM)
		_bar(b+Vector3.DOWN*0.75,b.lerp(a,0.17),0.50,0.88,SEAM)
		if i+2<=PANELS-3:
			var next_t := float(i+2)/PANELS
			_bar(a,_arch(next_t,1),0.39,0.48,OXIDE)
			_bar(b,_arch(next_t,-1),0.39,0.48,OXIDE)

func _deck(road) -> void:
	for i in PANELS:
		var s := lerpf(FIRST,LAST,float(i)/PANELS)
		var next := lerpf(FIRST,LAST,float(i+1)/PANELS)
		var z := span*(0.5-float(i)/PANELS)
		for side: float in [-1,1]:
			var a := to_local(road.to_global(road.point(s,side*7.40,-0.27)))
			var b := to_local(road.to_global(road.point(next,side*7.40,-0.27)))
			var tie := Vector3(side*FOOT,0,z)
			var next_tie := Vector3(side*FOOT,0,z-span/PANELS)
			_face(a,b,b-Vector3.UP*0.68,a-Vector3.UP*0.68,Vector3.RIGHT*side,SOFFIT)
			_face(a,tie,next_tie,b,Vector3.UP,SOFFIT)
			if i>0: _bar(tie,a-Vector3.UP*0.52,0.40,0.60,WEB)
		var left := to_local(road.to_global(road.point(s,-7.40,-0.84)))
		var right := to_local(road.to_global(road.point(s,7.40,-0.84)))
		var nl := to_local(road.to_global(road.point(next,-7.40,-0.84)))
		var nr := to_local(road.to_global(road.point(next,7.40,-0.84)))
		_face(left,right,nr,nl,Vector3.DOWN,SOFFIT)
		var beam_y := minf(0.0,minf(left.y,right.y)-0.50)
		_bar(Vector3(-FOOT,beam_y,z),Vector3(FOOT,beam_y,z),0.58,0.98,WEB)
		if i%6==3:
			lamp_heights[i/6] = 0.5*(left.y+right.y)+1.77
			for side: float in [-1,1]:
				var lamp := Vector3(side*8.15,lerpf(left.y,right.y,0.5)+1.62,z)
				_box(lamp,Vector3(0.65,0.26,0.83),BEARING)
				_box(lamp+Vector3.UP*0.15,Vector3(0.56,0.049,0.71),WHITE,LIT)
