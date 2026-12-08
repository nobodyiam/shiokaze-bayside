extends RefCounted
## Bake a threaded bounding-volume hierarchy from the authored mesh. Each
## triangle carries the two measured colours of its material on the bridge.
const Tide = preload("res://tide_bridge.gd")
const MAIN_SECTIONS := 6
const SECTIONS := MAIN_SECTIONS+2
const SECTION_LENGTH := 200.0
const CENTER_Y := 37.95 # From the waterline at -4.05 m to +79.95 m.
const HALF := Vector3(20.0,42.0,108.0)
const BINS := Vector3i(8,8,12)

static func frame(road, section: int) -> Transform3D:
	var first := section*SECTION_LENGTH
	var last := first+SECTION_LENGTH
	if section>=MAIN_SECTIONS:
		var half := (Tide.LAST-Tide.FIRST)*0.5
		first = Tide.FIRST+(section-MAIN_SECTIONS)*half
		last = first+half
	var start: Vector3 = road.to_global(road.point(first))
	var end: Vector3 = road.to_global(road.point(last))
	var center := (start+end)*0.5
	center.y = CENTER_Y
	return Transform3D(Basis.looking_at(Vector3(end.x-start.x,0,end.z-start.z),Vector3.UP),center)

const WIDTH := 512
const WATER := -4.05
class Piece:
	var low: Vector3
	var high: Vector3
	var words: PackedColorArray
	func _init(bounds: AABB, data: PackedColorArray) -> void:
		low = bounds.position
		high = bounds.end
		words = data

var dusk: Image
var moon: Image
var frames: Array[Transform3D] = []
var local_frames: Array[Transform3D] = []
var cuts := PackedFloat32Array()
var texels := PackedColorArray()
var solids: Array[Piece] = []
var wires: Array[Piece] = []

func bake(road, destination: String, daylight: Image, moonlight: Image) -> bool:
	dusk = daylight
	moon = moonlight
	for i in SECTIONS:
		frames.append(frame(road,i))
		local_frames.append(frames[i].affine_inverse())
	for i in MAIN_SECTIONS+1:
		cuts.append(road.to_global(road.point(i*SECTION_LENGTH)).z)
	var towers := road.get_tree().get_nodes_in_group("bridge_pylon") as Array
	var selected: Array = towers+[road.get_node("BridgeDeck"),road.get_node("TideBridge")]
	for root: Node3D in selected:
		for geo: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
			if geo.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or geo.material_override==road.pylons.sheath:
				continue
			_mesh(geo.mesh,geo.global_transform)
	# Box fittings from the girder, towers and approach piers were already
	# spatially batched when the playing scene was built.
	for batch: MultiMeshInstance3D in road.find_children("*","MultiMeshInstance3D",true,false):
		var buf := batch.multimesh
		if not buf or not buf.mesh is BoxMesh or batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		for i in buf.instance_count:
			var pose := batch.global_transform*buf.get_instance_transform(i)
			var s := _section(pose.origin)
			if s<0 or absf((frames[s].affine_inverse()*pose.origin).x)>15.8: continue
			if pose.origin.y>80.0 or pose.origin.y<WATER-3.0: continue
			if (pose.basis.get_scale()*buf.mesh.size).length()<0.45: continue
			_box(s,pose.scaled_local(buf.mesh.size))
	for j in towers.size():
		var tower: Node3D = towers[j]
		for fan in 4:
			for i in road.pylons.PAIRS:
				var foot: Vector3 = road.pylons.anchors[j*40+fan*10+i]
				var head := Vector3((-1 if fan<2 else 1)*road.pylons.HEAD.x,
					road.pylons.HEAD.y+i*road.pylons.HEAD_RISE,(-1 if fan%2==0 else 1)*road.pylons.HEAD.z)
				var delta := head-foot
				var previous := tower.to_global(foot)
				for k in 8:
					var f := (k+1)/8.0
					var end := tower.to_global(foot+f*delta-Vector3.UP*(road.pylons.SAG*delta.z*delta.z*f*(1.0-f)))
					var radius: float = road.pylons.RADIUS
					var bounds := AABB(previous,Vector3.ZERO).expand(end).grow(radius)
					wires.append(Piece.new(bounds,[_word(previous,radius),_word(end-previous,(k+0.5)/8.0)]))
					previous = end
	texels.append(Color(0,0,0,0))
	_node(solids)
	var wire_root := texels.size()
	_node(wires)
	texels[0] = Color(wire_root,texels.size(),solids.size(),wires.size())
	var height := ceili(float(texels.size())/WIDTH)
	texels.resize(height*WIDTH)
	var img := Image.create_from_data(WIDTH,height,false,Image.FORMAT_RGBAF,texels.to_byte_array())
	print("Bridge water geometry: ",solids.size()," solid primitives, ",wires.size()," stay segments, ",WIDTH," x ",height," texels")
	return ResourceSaver.save(ImageTexture.create_from_image(img),destination.path_join("span-water.res"),ResourceSaver.FLAG_COMPRESS)==OK

func _section(at: Vector3) -> int:
	var best := -1
	var nearest := HALF.z
	for i in range(MAIN_SECTIONS,SECTIONS):
		var p := local_frames[i]*at
		if absf(p.x)<HALF.x and absf(p.z)<nearest:
			best = i
			nearest = absf(p.z)
	if best>=0: return best
	if at.z>cuts[0]+0.01: return -1
	for i in MAIN_SECTIONS:
		if at.z>=cuts[i+1]-0.01: return i
	return -1

func _mesh(mesh: Mesh, pose: Transform3D) -> void:
	var faces := mesh.get_faces()
	for i in range(0,faces.size(),3):
		var a := pose*faces[i]
		var b := pose*faces[i+1]
		var c := pose*faces[i+2]
		if maxf(a.y,maxf(b.y,c.y))<WATER: continue
		var centre := (a+b+c)/3.0
		var s := _section(centre)
		if s<0: continue
		var n := (c-a).cross(b-a)
		if n.length_squared()<1.e-12: continue
		var px := _surface_pixel(s,centre,n.normalized())
		var day := _pack(dusk.get_pixelv(px),Color("#343940"))
		var night := _pack(moon.get_pixelv(px),Color("#293342"))
		var bounds := AABB(a,Vector3.ZERO).expand(b).expand(c).grow(0.002)
		solids.append(Piece.new(bounds,[_word(a,day),_word(b-a,night),_word(c-a,0)]))

# Store each parallelepiped once. The inverse basis also accommodates boxes
# that were sheared when their scene transforms were combined.
func _box(section: int, pose: Transform3D) -> void:
	var half := pose.basis.scaled_local(Vector3.ONE*0.5)
	if absf(half.determinant())<0.00000001: return
	var axes := half.inverse().transposed()
	var data := PackedColorArray([_word(pose.origin,-1.0)])
	for j in 3: data.append(_word(axes[j],0))
	for j in 3:
		var neg := _surface_pixel(section,pose.origin-half[j],-axes[j].normalized())
		var pos := _surface_pixel(section,pose.origin+half[j],axes[j].normalized())
		var day := Color("#343940")
		var night := Color("#293342")
		data.append(Color(_pack(dusk.get_pixelv(neg),day),_pack(moon.get_pixelv(neg),night),
			_pack(dusk.get_pixelv(pos),day),_pack(moon.get_pixelv(pos),night)))
	var bounds := pose*AABB(Vector3(-0.5,-0.5,-0.5),Vector3.ONE)
	solids.append(Piece.new(bounds.grow(0.002),data))

func _surface_pixel(section: int, centre: Vector3, normal: Vector3) -> Vector2i:
	var pose := frames[section]
	var p := local_frames[section]*centre
	var n := normal*pose.basis
	# Up-facing faces receive light but are seen from below only at grazing
	# incidence. For these use the nearest side elevation.
	if n.y>0.0: n.y = 0.0
	var axis := n.abs().max_axis_index()
	var face := signf(n[axis]) if axis!=1 else -1.0
	var bins: int = BINS[axis]
	var i := clampi(floori(0.5*bins*(1.0-face*p[axis]/HALF[axis])),0,bins-1)
	var tile: Vector2i
	var origin: Vector2i
	var uv: Vector2
	match axis:
		0:
			tile=Vector2i(432,168)
			origin=Vector2i(0 if face>0.0 else tile.x,i*tile.y)
			uv=Vector2(-face*p.z,-p.y)
		2:
			tile=Vector2i(80,168)
			origin=Vector2i(i*tile.x,1344+(0 if face>0.0 else tile.y))
			uv=Vector2(face*p.x,-p.y)
		1:
			tile=Vector2i(432,80)
			origin=Vector2i((i%2)*tile.x,1680+(i/2)*tile.y)
			uv=Vector2(-p.z,-p.x)
	return Vector2i(section%3*1024,section/3*2048)+origin+Vector2i(Vector2(tile)*0.5+uv*2.0).clamp(Vector2i.ZERO,tile-Vector2i.ONE)

func _pack(c: Color, fallback: Color) -> float:
	if c.a<0.25: c=fallback
	return float((c.r8<<16)|(c.g8<<8)|c.b8)

func _word(v: Vector3, w: float) -> Color: return Color(v.x,v.y,v.z,w)

func _node(parts: Array[Piece]) -> void:
	var low := parts[0].low
	var high := parts[0].high
	for piece in parts:
		low = low.min(piece.low)
		high = high.max(piece.high)
	var start := texels.size()
	texels.resize(start+2)
	var count := parts.size()
	if count<=4:
		for piece in parts: texels.append_array(piece.words)
	else:
		var left: Array[Piece]=[]
		var right: Array[Piece]=[]
		var best_cost := INF
		var split_axis := 0
		var split_at := 0.0
		for axis in 3:
			var width := (high[axis]-low[axis])/8.0
			if width<0.0001: continue
			var sizes := PackedInt32Array()
			sizes.resize(8)
			var boxes: Array[AABB]=[]
			boxes.resize(8)
			for piece in parts:
				var center := (piece.low[axis]+piece.high[axis])*0.5
				var cell := clampi(int((center-low[axis])/width),0,7)
				var bounds := AABB(piece.low,piece.high-piece.low)
				boxes[cell]=bounds if sizes[cell]==0 else boxes[cell].merge(bounds)
				sizes[cell]+=1
			for i in range(1,8):
				var lhs := AABB()
				var rhs := AABB()
				var n := 0
				var m := 0
				for j in 8:
					if sizes[j]==0: continue
					if j<i:
						lhs=boxes[j] if n==0 else lhs.merge(boxes[j])
						n+=sizes[j]
					else:
						rhs=boxes[j] if m==0 else rhs.merge(boxes[j])
						m+=sizes[j]
				if mini(n,m)==0: continue
				var cost := n*_area(lhs.size)+m*_area(rhs.size)
				if cost<best_cost:
					best_cost=cost
					split_axis=axis
					split_at=low[axis]+i*width
		for piece in parts:
			if 0.5*(piece.low[split_axis]+piece.high[split_axis])<split_at: left.append(piece)
			else: right.append(piece)
		if left.is_empty() or right.is_empty():
			left=parts.slice(0,count/2)
			right=parts.slice(count/2)
		_node(left)
		_node(right)
		count=0
	texels[start] = _word(low,texels.size())
	texels[start+1] = _word(high,count)

func _area(s: Vector3) -> float: return s.x*s.y+s.y*s.z+s.z*s.x
