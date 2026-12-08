extends RefCounted
## Section coordinates are metres lateral to the carriageway, height, and
## distance back toward the bridge from the tunnel entrance.
const REVEAL := [Vector2(7.08,-0.12),Vector2(7.08,3.94),Vector2(6.82,4.76),
	Vector2(6.08,5.62),Vector2(4.95,6.26),Vector2(0,6.26)]
const FASCIA := [Vector2(12.6,-0.12),Vector2(12.6,6.9),Vector2(10.7,7.40),
	Vector2(8.2,7.62),Vector2(5.5,7.84),Vector2(0,8.05)]
var road
var stone := SurfaceTool.new()
var shuttering := SurfaceTool.new()
var planting := preload("res://shore_plants.gd").new()

# The wall flares towards the bridge. At the opposite portal the left wing
# finishes earlier to open the view into the first bend.
static func wing_length(entry: bool, side: float) -> float:
	if entry:
		return 84.0 if side<0.0 else 68.0
	return 32.0 if side<0.0 else 48.0

static func wing_section(distance_m: float, length_m: float) -> Vector2:
	var t := clampf(distance_m/length_m,0,1)
	return Vector2(7.08+4.25*t*t,lerpf(3.94,0.28,smoothstep(0,1,t)))

static func wall_response(distance_m: float, length_m: float) -> Vector2:
	var section := wing_section(distance_m,length_m)
	var strength := smoothstep(0.28,2.4,section.y)
	return Vector2(section.x,strength)

func build(track) -> Array[ShaderMaterial]:
	road = track
	var cast := ShaderMaterial.new()
	cast.shader = preload("res://shaders/port_concrete.gdshader")
	cast.set_shader_parameter("form_color",preload("res://assets/harbor/portal-concrete.jpg"))
	cast.set_shader_parameter("form_normal",preload("res://assets/harbor/portal-concrete-normal.jpg"))
	var riprap := StandardMaterial3D.new()
	riprap.albedo_texture = preload("res://assets/harbor/bank-rock.jpg")
	riprap.albedo_color = Color(0.66,0.67,0.69)
	riprap.normal_enabled = true
	riprap.normal_texture = preload("res://assets/harbor/bank-rock-normal.jpg")
	riprap.normal_scale = 1.0
	riprap.roughness = 0.93
	riprap.uv1_scale = Vector3(1.0/9.0,1.0/9.0,1.0)
	riprap.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for surface in [stone,shuttering]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.set_material(riprap)
	shuttering.set_material(cast)
	var bore: float = road.tunnel_end-road.tunnel_start
	for side: float in [-1,1]:
		for entry: bool in [true,false]:
			_mouth(side,entry,bore)
		# Bed and fill cover the full length, including the two roof edges.
		for bay in ceili(bore/12.0):
			var z1 := -bay*12.0
			var z2 := -minf((bay+1)*12.0,bore)
			_strip(stone,_crown(side,z1,bore),_crown(side,z2,bore),Vector3.UP)
	for surface in [stone,shuttering]:
		surface.generate_tangents()
		surface.index()
		var node := MeshInstance3D.new()
		node.name = "Revetment" if surface==stone else "TunnelAbutments"
		node.mesh = surface.commit()
		node.add_to_group("port_lamp_occluder")
		road.add_child(node)
	return [cast,planting.material]

func _terrain_edge(side: float, z: float, height: float, x: float, scale_m: float) -> PackedVector3Array:
	# Two benches interrupt the riprap slope, with a toe below low water.
	var variation := sin(z*0.075+side)*0.82+sin(z*0.029)*1.12
	var shelf := x+scale_m*(4.4+variation)
	return PackedVector3Array([Vector3(side*x,height,z),Vector3(side*shelf,height-0.18,z),
		Vector3(side*(shelf+scale_m*5.4),height-2.95*scale_m,z),
		Vector3(side*(shelf+scale_m*6.8),height-3.13*scale_m,z),
		Vector3(side*(shelf+scale_m*(18.0+variation)), -5.8,z)])

func _crown(side: float, z: float, bore: float) -> PackedVector3Array:
	var row := PackedVector3Array()
	var rise := 2.8*smoothstep(0,36,minf(-z,bore+z))
	for i in range(FASCIA.size()-1,1,-1):
		var p: Vector2 = FASCIA[i]
		row.append(Vector3(side*p.x,p.y+rise,z))
	row.append_array(_terrain_edge(side,z,6.9+rise,12.6,1.0))
	return row

func _mouth(side: float, entry: bool, bore: float) -> void:
	var z := 0.0 if entry else -bore
	var face := 1.0 if entry else -1.0
	var out := Vector3.BACK*face
	var aperture := PackedVector3Array()
	var rim := PackedVector3Array()
	var bank := PackedVector3Array()
	for i in REVEAL.size():
		var p: Vector2 = REVEAL[i]
		var f: Vector2 = FASCIA[i]
		aperture.append(Vector3(p.x*side,p.y,z))
		rim.append(Vector3(lerpf(p.x,f.x,0.15)*side,lerpf(p.y,f.y,0.20),z))
		bank.append(Vector3(f.x*side,f.y,z))
	var lip := aperture.duplicate()
	var nose := rim.duplicate()
	for i in lip.size():
		lip[i] += out*0.52
		nose[i] += out*0.52
	_strip(shuttering,aperture,lip,Vector3(-side,-0.5,0))
	_strip(shuttering,lip,nose,out)
	_strip(shuttering,nose,rim,Vector3(side,0.5,0))
	_strip(shuttering,rim,bank,out)
	var length_m := wing_length(entry,side)
	planting.begin(side,entry)
	var previous_wall := PackedVector3Array()
	var previous_bank := PackedVector3Array()
	for i in range(ceili(length_m/4.0)+2):
		var d := minf(4.0*i,length_m)
		var section := wing_section(d,length_m)
		var toe := i==ceili(length_m/4.0)+1
		var h := -4.8 if toe else section.y
		var station_z := z+face*(length_m+8.0 if toe else d)
		var wall := PackedVector3Array([Vector3(side*section.x,-5.7,station_z),
			Vector3(side*section.x,h,station_z),Vector3(side*(section.x+0.52),h,station_z)])
		var remaining := 1.0-smoothstep(0,length_m,d)
		var flank := PackedVector3Array([wall[2]])
		flank.append_array(_terrain_edge(side,station_z,h+2.96*remaining,
			section.x+1.6+3.92*remaining,0.35+0.65*remaining))
		if i>0:
			_quad(shuttering,previous_wall[0],previous_wall[1],wall[1],wall[0],Vector3.LEFT*side,true)
			_quad(shuttering,previous_wall[1],previous_wall[2],wall[2],wall[1],Vector3.UP)
			_strip(stone,previous_bank,flank,Vector3.UP)
			if not toe:
				planting.grow(_built(previous_bank),_built(flank),d-4.0)
		previous_wall = wall
		previous_bank = flank
	planting.finish(road)

func _built(section: PackedVector3Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	for p: Vector3 in section:
		points.append(road.point(road.tunnel_start-p.z,p.x,p.y))
	return points

func _strip(surface: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, outward: Vector3) -> void:
	for i in a.size()-1:
		_quad(surface,a[i],a[i+1],b[i+1],b[i],outward)

func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, wing := false) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var flip := normal.dot(outward)>0
	if not flip:
		normal = -normal
	var points := [a,b,c,d]
	if wing and absf(outward.x)>0.5:
		var quad := _built(PackedVector3Array(points))
		var group: int = road.sound_field.LEFT_WALL if a.x<0 else road.sound_field.RIGHT_WALL
		var inward: Vector3 = road.global_basis*road.road_basis(road.tunnel_start-a.z).x*outward.x
		road.sound_field.add_panel(group,road.to_global(quad[0]),road.to_global(quad[1]),road.to_global(quad[2]),road.to_global(quad[3]),inward)
	for i: int in ([0,2,1,0,3,2] if flip else [0,1,2,0,2,3]):
		var p: Vector3 = points[i]
		var station: float = road.tunnel_start-p.z
		var absolute := normal.abs()
		var uv := Vector2(p.x,p.y)
		if absolute.y>=absolute.x and absolute.y>=absolute.z:
			uv = Vector2(p.x,-p.z)
		elif absolute.x>=absolute.z:
			uv = Vector2(p.z,p.y)
		surface.set_uv(uv)
		if surface==shuttering:
			surface.set_uv2(Vector2(b.y if i<2 else c.y,signf(a.x)) if wing else Vector2.ZERO)
		surface.set_normal(normal.rotated(Vector3.UP,road.heading_at(station)))
		surface.add_vertex(road.point(station,p.x,p.y))
