extends RefCounted
## The outer breakwater returns from the freight straight to the bridge.
## Station and heading are continuous at the headland and at the lap line.
const JOIN := 4240.0
const LENGTH := 9136.0
const EASE := 0.16
# These two values close the horizontal displacement of the new esses at
# the headland, integrated on the road's 4 m midpoint grid.
const EAST_ENTRY := 4288.0
const EAST_ARC := 439.176653254
const EAST_HEADING := -3.425088832332
const CREST := Vector2(4880,5152)
const SWEEPER := Vector2(5280,5648)
const KINK := Vector2(5760,5976)
const GALLERY := Vector2(6080,6464)
const COAST_HEADING := -3.45
const CAPE := Vector2(6527.3590085,8167.008932)
# The 64 m gap lets the driver change line between the two right turns.
# Both easements solve for the same finish position and tangent as the grid.
const WEST_ENTRY := 8237.498160094
const LIGHT_ENTRY := 8501.033323178
const WEST_ARC := LIGHT_ENTRY-64.0-WEST_ENTRY
const LAST := 8944.0
const LIGHT_ARC := LAST-LIGHT_ENTRY
const TideBridge = preload("res://tide_bridge.gd")

static func _turn(t: float) -> float:
	# Integrate the cosine transition into/out of constant curvature.
	const E := EASE
	t = clampf(t,0.0,1.0)
	if t<E: return 0.5*(t-E/PI*sin(PI*t/E))/(1.0-E)
	if t>1.0-E: return 1.0-0.5*(1.0-t-E/PI*sin(PI*(1.0-t)/E))/(1.0-E)
	return (t-0.5*E)/(1.0-E)

static func heading(s: float) -> float:
	if s<CREST.x:
		return lerpf(-1.72,EAST_HEADING,_turn((s-EAST_ENTRY)/EAST_ARC))
	if s<KINK.y:
		var crest := lerpf(EAST_HEADING,COAST_HEADING+0.7956,smoothstep(CREST.x,CREST.y,s))
		return crest-1.04*smoothstep(SWEEPER.x,SWEEPER.y,s)+0.2444*smoothstep(KINK.x,KINK.y,s)
	if s<CAPE.x: return COAST_HEADING
	if s<CAPE.y:
		var sweep := sin(PI*inverse_lerp(CAPE.x,CAPE.y,s))
		return COAST_HEADING-0.18*sweep*sweep*sweep
	var first := _turn((s-WEST_ENTRY)/WEST_ARC)
	var second := _turn((s-LIGHT_ENTRY)/LIGHT_ARC)
	return lerpf(COAST_HEADING,-TAU,0.36*first+0.64*second)

static func build(road) -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = preload("res://assets/harbor/bank-rock.jpg")
	stone.normal_enabled = true
	stone.normal_texture = preload("res://assets/harbor/bank-rock-normal.jpg")
	stone.roughness = 0.93
	stone.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# The sloped stone armour reaches below low water on both sides.
	for start in range(int(JOIN),int(LENGTH),128):
		var stop := mini(start+128,int(LENGTH))
		if start>=TideBridge.FIRST and stop<=TideBridge.LAST: continue
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(stone)
		for s in range(start,stop,8):
			if s>=TideBridge.FIRST and s<TideBridge.LAST: continue
			for side: float in [-1,1]:
				var corners := PackedVector3Array()
				for along: int in [s,s+8]:
					var height: float = road.vertical_profile(along).x
					var width := 14.2+1.4*height+0.75*sin(along*0.058+side)
					var toe: Vector3 = road.point(along,side*width,-5.7)
					if height>0.0: toe.y = -5.7
					var edge: Vector3 = road.point(along,side*6.78,-0.22)
					if along==s: corners.append_array([edge,toe])
					else: corners.append_array([toe,edge])
					if along==TideBridge.FIRST or along==TideBridge.LAST:
						# Return the exposed riprap into the back of the abutment.
						var foot := Vector3(edge.x,toe.y,edge.z)
						var face := [edge,toe,foot] if (side>0)==(along==TideBridge.FIRST) else [edge,foot,toe]
						for vertex: Vector3 in face:
							surface.set_uv(Vector2(vertex.distance_to(foot)/4.0,vertex.y/4.0))
							surface.add_vertex(vertex)
				for corner: int in ([0,1,2,0,2,3] if side<0.0 else [0,2,1,0,3,2]):
					var along := s+8 if corner>=2 else s
					surface.set_uv(Vector2(along/4.0,2.4 if corner in [1,2] else 0.0))
					surface.add_vertex(corners[corner])
		surface.generate_normals()
		surface.index()
		surface.generate_tangents()
		var slope := MeshInstance3D.new()
		slope.mesh = surface.commit()
		road.add_child(slope)
	_beacon(road,4680.0,-17.0,Color("#75433e"),Color("#e75c41"))
	preload("res://west_light.gd").new().build(road)
	preload("res://headland.gd").build(road)
	preload("res://fishing_inlet.gd").new().build(road)
	TideBridge.new().build(road)

static func _beacon(road, station: float, across: float, stripe: Color, lamp: Color) -> void:
	const Form = preload("res://coupe.gd")
	var tower := Node3D.new()
	road.add_child(tower)
	tower.position = road.point(station,across)
	tower.rotation.y = road.heading_at(station)
	var paint := Form.material(Color("#c5c6b8"),0.08,0.73)
	var band := Form.material(stripe,0.12,0.62)
	var iron := Form.material(Color("#41474a"),0.58,0.46)
	Form.cyl(tower,Vector3(0,-2.0,0),4.6,6.0,road.concrete,16)
	for level in 4:
		var shell := CylinderMesh.new()
		shell.bottom_radius = 1.65-0.15*level
		shell.top_radius = shell.bottom_radius-0.15
		shell.height = 2.45
		shell.radial_segments = 24
		Form.put(tower,shell,Vector3(0,2.225+2.45*level,0),paint if level%2==0 else band)
	Form.cyl(tower,Vector3(0,10.95,0),1.68,0.30,iron,24)
	Form.cyl(tower,Vector3(0,11.67,0),0.70,0.60,Form.material(lamp,0.05,0.22,2.5),16)
	for i in 12:
		var radial := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/12)
		Form.cyl(tower,radial*1.52+Vector3.UP*11.54,0.037,0.88,iron,6)
		var next := radial.rotated(Vector3.UP,TAU/12)
		var rail := Form.box(tower,(radial+next)*0.76+Vector3.UP*11.98,Vector3(0.06,0.07,0.82),iron)
		rail.look_at(tower.to_global(next*1.52+Vector3.UP*11.98))
		if i%2==0: Form.cyl(tower,radial*0.92+Vector3.UP*11.81,0.06,1.48,iron,8)
	var roof := CylinderMesh.new()
	roof.radial_segments = 12
	roof.bottom_radius = 1.32
	roof.top_radius = 0.12
	roof.height = 0.62
	Form.put(tower,roof,Vector3.UP*12.86,band)
