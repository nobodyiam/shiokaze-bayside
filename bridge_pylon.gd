extends RefCounted
## The three pylons share plate geometry. Each pair of stay fans is
## strung separately: the deck curves but the tensioned stays do not.
const Form = preload("res://coupe.gd")
const Glow = preload("res://port_glow.gd")
const PAIRS := 10
const HEAD := Vector3(8.85,39.9,1.83)
const HEAD_RISE := 1.94
const FOOT_HEIGHT := 0.6
const RADIUS := 0.092
const SAG := 0.00013
# Low evening light reaches the bridge deck from outside the camera frustum.
const SHADOW_REACH := 96.0
var enamel := ShaderMaterial.new()
var sheath := ShaderMaterial.new()
var structure: ArrayMesh
var frames := PackedVector4Array()
var anchors := PackedVector3Array()
var levels := Vector3.ZERO

func _init() -> void:
	enamel.shader = preload("res://shaders/pylon.gdshader")
	enamel.set_shader_parameter("patina",preload("res://assets/harbor/quay-steel.jpg"))
	sheath.shader = preload("res://shaders/stays.gdshader")
	sheath.set_shader_parameter("cable_radius",RADIUS)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Octagonal hollow steel legs and the haunches at both crossbeams.
	for side: float in [-1.0,1.0]:
		var leg: Array[PackedVector3Array] = []
		for ring: Vector4 in [Vector4(11.4,-5,2.5,3.8),Vector4(11.4,2.1,2.5,3.8),
				Vector4(11.4,3,1.89,2.74),Vector4(11.4,6.2,1.81,2.58),
				Vector4(8.85,39,1.24,1.86),Vector4(8.85,59.3,1.16,1.84),
				Vector4(8.85,60.1,0.97,1.54)]:
			leg.append(_profile(Vector3(side*ring.x,ring.y,0),Vector3.RIGHT,ring.z,ring.w))
		_loft(mesh,leg)
	for level: float in [24.0,55.0]:
		var half_width := 9.58 if level<30.0 else 8.5
		var strut: Array[PackedVector3Array] = []
		for u: float in [-1.0,-0.91,-0.82,-0.73,-0.6,-0.46,0.46,0.6,0.73,0.82,0.91,1.0]:
			var crown := 1.03+1.77*pow(maxf(0,absf(u)-0.46)/0.54,2.7)
			strut.append(_profile(Vector3(half_width*u,level,0),Vector3.UP,crown,1.58))
		_loft(mesh,strut)
	mesh.index()
	structure = mesh.commit()

func _profile(center: Vector3, along: Vector3, span: float, depth: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p: Vector2 in [Vector2(0.73,1),Vector2(1,0.82),Vector2(1,-0.82),Vector2(0.73,-1),
			Vector2(-0.73,-1),Vector2(-1,-0.82),Vector2(-1,0.82),Vector2(-0.73,1)]:
		ring.append(center+along*p.x*span+Vector3.BACK*p.y*depth)
	return ring

func _triangle(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outside: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	var reverse := n.dot(outside)<0
	mesh.set_normal(-n if reverse else n)
	mesh.add_vertex(a)
	mesh.add_vertex(c if reverse else b)
	mesh.add_vertex(b if reverse else c)

func _loft(mesh: SurfaceTool, rings: Array[PackedVector3Array]) -> void:
	for r in rings.size():
		var a := rings[r]
		var centre := (a[0]+a[4])*0.5
		for i in 8:
			var j := (i+1)%8
			if r==0 or r==rings.size()-1:
				var adj := rings[1 if r==0 else r-1]
				_triangle(mesh,centre,a[i],a[j],a[i]-adj[i])
			if r==0:
				continue
			var b := rings[r-1]
			var out := (a[i]+a[j])*0.5-centre
			_triangle(mesh,b[i],a[i],a[j],out)
			_triangle(mesh,b[i],a[j],b[j],out)

func install(track, s: float) -> void:
	var mount: Node3D = track.frame(s)
	mount.add_to_group("bridge_pylon")
	# The deck slopes through the pylon, while the tower is plumb.
	mount.basis = Basis(Vector3.UP,track.heading_at(s))
	var right := mount.global_basis.x
	var at := mount.global_position
	levels[frames.size()] = at.y
	frames.append(Vector4(at.x,at.z,right.x,right.z))
	Form.put(mount,structure,Vector3.ZERO,enamel)
	var fixtures := {}
	_foundations(track,mount,fixtures)
	var lights := Glow.new()
	var wires := SurfaceTool.new()
	wires.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shadow_vertices := PackedVector3Array()
	var shadow_normals := PackedVector3Array()
	var shadow_indices := PackedInt32Array()
	for side: float in [-1.0,1.0]:
		var tip := Vector3(side*8.85,60.44,0)
		_mounting(fixtures,tip,Vector3(0.56,0.69,0.58),track.red)
		lights.add(tip+Vector3.UP*0.4,Glow.RED,0.81)
		var centre := Vector3(2.12*side,22.9,0)
		_mounting(fixtures,centre,Vector3(3.62,0.23,0.66),track.steel)
		_mounting(fixtures,centre-Vector3.UP*0.17,Vector3(3.45,0.12,0.5),track.amber)
		for end: float in [-1.0,1.0]:
			var flood := Vector3(side*11.35,2.56,end*3.46)
			_mounting(fixtures,flood,Vector3(1.48,0.41,0.69),track.steel)
			_mounting(fixtures,flood+Vector3.UP*0.25,Vector3(1.24,0.10,0.52),track.cyan)
			lights.add(flood+Vector3.UP*0.37,Glow.COOL,0.41)
			for i in PAIRS:
				var station := s-end*(27.0+13.4*i)
				var plinth: Node3D = track.frame(station,side*7.38)
				Form.box(plinth,Vector3(-side*0.47,-0.32,0),Vector3(2.14,0.68,1.79),track.steel)
				Form.box(plinth,Vector3.UP*0.37,Vector3(0.82,0.71,1.02),track.concrete)
				var foot := mount.to_local(plinth.to_global(Vector3.UP*FOOT_HEIGHT))
				var head := Vector3(side*HEAD.x,HEAD.y+HEAD_RISE*i,end*HEAD.z)
				anchors.append(foot)
				_mounting(fixtures,head,Vector3(0.54,0.89,0.27),track.steel)
				_stay(wires,foot,head)
				_stay_shadow(shadow_vertices,shadow_normals,shadow_indices,foot,head)
	preload("res://static_box_batch.gd").mount(mount,BoxMesh.new(),fixtures,1,track.fitting_palette)
	wires.index()
	var cable := Form.put(mount,wires.commit(),Vector3.ZERO,sheath)
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cable.extra_cull_margin = 2.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shadow_vertices
	arrays[Mesh.ARRAY_NORMAL] = shadow_normals
	arrays[Mesh.ARRAY_INDEX] = shadow_indices
	var jackets := ArrayMesh.new()
	jackets.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var caster := Form.put(mount,jackets,Vector3.ZERO,null)
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	lights.mount(mount,1)

func _foundations(track, mount: Node3D, groups: Dictionary) -> void:
	var bed := -6.25-mount.position.y
	var tidal := -3.60-mount.position.y
	for side: float in [-1,1]:
		var x := side*11.4
		for ring: Vector4 in [Vector4(bed,tidal,3.8,5.25),Vector4(tidal,-1.0,2.95,4.35)]:
			var drum := CylinderMesh.new()
			drum.radial_segments = 24
			drum.rings = 0
			drum.height = ring.y-ring.x
			drum.bottom_radius = 1.0
			drum.top_radius = 0.96
			var caisson := Form.put(mount,drum,Vector3(x,0.5*(ring.x+ring.y),0),track.concrete)
			caisson.scale = Vector3(ring.z,1.0,ring.w)
		_mounting(groups,Vector3(x,-0.87,0),Vector3(5.35,0.36,8.35),track.concrete)
		_mounting(groups,Vector3(3.2*side,-1.80,0),Vector3(1.08,0.40,1.82),track.steel)
	_mounting(groups,Vector3(0,-2.62,0),Vector3(24.6,1.25,2.74),track.concrete)

func _mounting(groups: Dictionary, p: Vector3, size_m: Vector3, finish: Material) -> void:
	if not groups.has(finish):
		groups[finish] = []
	groups[finish].append(Transform3D(Basis.from_scale(size_m),p))

func _stay(mesh: SurfaceTool, foot: Vector3, head: Vector3) -> void:
	var delta := head-foot
	var sag := SAG*delta.z*delta.z
	for i in 8:
		for corner: Vector2 in [Vector2(-1,0),Vector2(1,0),Vector2(-1,1),
				Vector2(1,0),Vector2(1,1),Vector2(-1,1)]:
			var t := (i+corner.y)/8.0
			mesh.set_normal((delta-Vector3.UP*sag*(1.0-2.0*t)).normalized())
			mesh.set_uv(Vector2(corner.x,t))
			mesh.set_uv2(Vector2(t*delta.length(),0.0))
			mesh.add_vertex(foot+delta*t-Vector3.UP*sag*t*(1.0-t))

func _stay_shadow(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, foot: Vector3, head: Vector3) -> void:
	# The visible ribbon faces each camera. The light sees a fixed round
	# sheath, including the thicker socket and rubber boot at the anchorage.
	const SIDES := 8
	var span := head-foot
	var sag := SAG*span.z*span.z
	var along := span.length()
	var rings := PackedFloat32Array([0.0,0.55/along,0.62/along,2.18/along,2.20/along])
	for i in range(1,9): rings.append(i/8.0)
	for ring in rings.size():
		var t := rings[ring]
		var reach := along*t
		var centre := foot+span*t-Vector3.UP*sag*t*(1.0-t)
		var tangent := (span-Vector3.UP*sag*(1.0-2.0*t)).normalized()
		var u := tangent.cross(Vector3.UP).normalized()
		var v := tangent.cross(u)
		var radius := RADIUS+0.052*(1.0-smoothstep(2.18,2.20,reach))+0.07*(1.0-smoothstep(0.55,0.62,reach))
		var start := vertices.size()
		for side in SIDES:
			var radial := Vector2.from_angle(side*TAU/SIDES)
			var normal := u*radial.x+v*radial.y
			vertices.append(centre+radius*normal)
			normals.append(normal)
			if ring>0:
				var i := start+side
				var j := start+(side+1)%SIDES
				indices.append_array(PackedInt32Array([i-SIDES,i,j,j,j-SIDES,i-SIDES]))
