extends RefCounted
# Cross-section lofts. Each row is z, half width, sill, shoulder, and centre height.
const BODY = [
	[-2.25,0.65,0.32,0.55,0.59],[-2.13,0.84,0.22,0.62,0.67],[-1.88,0.98,0.22,0.70,0.71],
	[-1.50,1.00,0.21,0.75,0.74],[-1.14,0.97,0.20,0.72,0.77],[-0.66,0.91,0.20,0.71,0.81],
	[-0.04,0.88,0.21,0.69,0.81],[0.60,0.95,0.21,0.72,0.82],
	[1.13,1.02,0.21,0.81,0.83],[1.55,1.03,0.23,0.82,0.85],
	[1.90,0.99,0.24,0.79,0.85],[2.16,0.85,0.27,0.72,0.80],[2.23,0.70,0.32,0.63,0.74]
]
static func material(color: Color, metal: float=0.0, rough: float=0.5, glow: float=0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=color
	m.metallic=metal
	m.roughness=rough
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	if glow>0:
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=glow
	return m

static func put(parent: Node3D, model: Mesh, p: Vector3, m: Material) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=model
	n.material_override=m
	parent.add_child(n)
	n.position=p
	return n

static func box(parent: Node3D,p: Vector3,s: Vector3,m: Material) -> MeshInstance3D:
	var b:=BoxMesh.new()
	b.size=s
	return put(parent,b,p,m)

static func cyl(parent: Node3D,p: Vector3,r: float,d: float,m: Material,seg: int=32) -> MeshInstance3D:
	var b:=CylinderMesh.new()
	b.top_radius=r
	b.bottom_radius=r
	b.height=d
	b.radial_segments=seg
	b.rings=0
	return put(parent,b,p,m)

static func loft(parent: Node3D, rows: Array, m: Material, glass: bool=false) -> MeshInstance3D:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array]=[]
	for row in rows:
		var z:float=row[0]
		var w:float=row[1]
		var low:float=row[2]
		var sh:float=row[3]
		var top:float=row[4]
		var shape:=PackedVector3Array([
			Vector3(-w*0.83,low,z),Vector3(-w*0.98,low+0.07,z),Vector3(-w,sh-0.09,z),
			Vector3(-w*0.94,sh,z),Vector3(-w*0.71,lerpf(sh,top,0.78),z),Vector3(0,top,z),
			Vector3(w*0.71,lerpf(sh,top,0.78),z),Vector3(w*0.94,sh,z),Vector3(w,sh-0.09,z),
			Vector3(w*0.98,low+0.07,z),Vector3(w*0.83,low,z)
		])
		if glass:
			for i in [3,7]:
				shape[i].y=sh-0.035
		rings.append(shape)
	for j in range(rings.size()-1):
		for i in 11:
			var k:=(i+1)%11
			for v in [rings[j][i],rings[j][k],rings[j+1][i],rings[j][k],rings[j+1][k],rings[j+1][i]]:
				surface.add_vertex(v)
	for i in range(1,10):
		for v in [rings[0][0],rings[0][i+1],rings[0][i],rings[-1][0],rings[-1][i],rings[-1][i+1]]:
			surface.add_vertex(v)
	surface.index()
	surface.generate_normals()
	return put(parent,surface.commit(),Vector3.ZERO,m)

static func angle_plate(parent: Node3D,p: Vector3,a: Vector3,b: Vector3,thick: float,m: Material) -> void:
	var pos:=(a+b)*0.5+p
	var n:=box(parent,pos,Vector3(thick,thick,a.distance_to(b)),m)
	n.look_at(parent.to_global(p+b),Vector3.UP)

static func build(root: Node3D, paint: Color, variant: int) -> Dictionary:
	var p:=material(paint,0.52,0.26)
	var graphite:=material(Color("#101720"),0.35,0.36)
	var tire_m:=material(Color("#171a20"),0.04,0.83)
	var wheel_m:=material(Color("#8d949d"),0.72,0.24)
	var disk_m:=material(Color("#515766"),0.7,0.46)
	var glass_m:=material(Color("#18283a"),0.72,0.18)
	var glass_high:=material(Color("#405678"),0.68,0.30)
	var white:=material(Color("#e8f4ff"),0.0,0.22,1.25)
	var red:=material(Color("#ff182b"),0.0,0.35,1.0)
	var deep_red:=material(Color("#7f1626"),0.08,0.44,0.20)
	var shell:=Node3D.new()
	root.add_child(shell)
	var by:=1.0 if variant==0 else (0.93 if variant==1 else 1.15)
	var bz:=1.0 if variant==0 else (1.06 if variant==1 else 0.88)
	shell.scale=Vector3(1.0,by,bz)
	var body_rows:=BODY.duplicate(true)
	if variant==1:
		body_rows[5][4]=0.79
		body_rows[6][4]=0.81
		body_rows[0][3]=0.49
	if variant==2:
		for i in range(2,11):
			body_rows[i][3]+=0.025
	loft(shell,body_rows,p)
	var cabin_end:=1.34 if variant!=2 else 1.88
	var cabin_top:=1.28 if variant!=2 else 1.38
	loft(shell,[
		[-1.0,0.66,0.72,0.78,0.79],[-0.79,0.69,0.76,0.83,0.90],[-0.42,0.61,0.77,cabin_top-0.13,cabin_top-0.05],
		[-0.22,0.59,0.77,cabin_top-0.07,cabin_top],[0.22,0.60,0.77,cabin_top-0.07,cabin_top+0.015],
		[0.55,0.63,0.78,cabin_top-0.10,cabin_top-0.03],[cabin_end-0.14,0.69,0.80,0.91 if variant!=2 else 1.13,0.95 if variant!=2 else 1.20],
		[cabin_end,0.66,0.80,0.84,0.86]
	],glass_m,true)
	loft(shell,[[-0.39,0.59,cabin_top-0.09,cabin_top-0.10,cabin_top-0.045],
		[-0.22,0.59,cabin_top-0.08,cabin_top-0.054,cabin_top+0.012],
		[0.22,0.60,cabin_top-0.08,cabin_top-0.054,cabin_top+0.027],
		[0.51,0.61,cabin_top-0.10,cabin_top-0.083,cabin_top-0.016]],p)
	for side in [-1,1]:
		var edge:=float(side)
		angle_plate(shell,Vector3.ZERO,Vector3(0.65*edge,0.83,0.23),Vector3(0.57*edge,cabin_top-0.064,0.16),0.066,graphite)
		angle_plate(shell,Vector3.ZERO,Vector3(0.70*edge,0.80,-0.79),Vector3(0.59*edge,cabin_top-0.05,-0.26),0.038,glass_high)
		box(shell,Vector3(0.92*edge,0.89,-0.61),Vector3(0.26,0.105,0.22),p).rotation.y=edge*0.21
		box(shell,Vector3(0.95*edge,0.86,-0.60),Vector3(0.19,0.056,0.17),graphite)
		box(shell,Vector3(0.94*edge,0.34,0.11),Vector3(0.10,0.1,1.73),graphite)
		box(shell,Vector3(0.91*edge,0.68,0.43),Vector3(0.021,0.023,0.17),wheel_m)
		box(shell,Vector3(0.61*edge,0.53,-2.16),Vector3(0.44,0.10,0.16),graphite).rotation.y=edge*0.25
		box(shell,Vector3(0.61*edge,0.57,-2.215),Vector3(0.39,0.035,0.052),white).rotation.y=edge*0.25
		box(shell,Vector3(0.57*edge,0.63,2.185),Vector3(0.56,0.073,0.105),deep_red).rotation.y=-edge*0.14
		box(shell,Vector3(0.57*edge,0.652,2.239),Vector3(0.53,0.029,0.032),red).rotation.y=-edge*0.16
		box(shell,Vector3(0.811*edge,0.612,2.19),Vector3(0.029,0.073,0.08),red).rotation.y=-edge*0.16
		var exh:=cyl(shell,Vector3(0.61*edge,0.312,2.174),0.085,0.18,wheel_m)
		exh.rotation.x=PI/2
		cyl(shell,Vector3(0.61*edge,0.312,2.27),0.063,0.016,graphite).rotation.x=PI/2
	box(shell,Vector3(0,0.37,-2.16),Vector3(1.37,0.19,0.16),graphite)
	for j in 5:
		box(shell,Vector3(0,0.303+j*0.033,-2.249),Vector3(1.22,0.012,0.014),disk_m)
	box(shell,Vector3(0,0.27,2.10),Vector3(1.53,0.134,0.21),graphite)
	for j in 6:
		box(shell,Vector3((j-2.5)*0.18,0.227,2.15),Vector3(0.037,0.119,0.21),graphite)
	box(shell,Vector3(0,0.50,2.215),Vector3(0.37,0.113,0.023),material(Color("#bec4cc"),0.22,0.67))
	var plate:=Label3D.new()
	plate.text="P B  /  0"+str(variant+1)
	plate.font_size=28
	plate.pixel_size=0.0031
	plate.modulate=Color("#162131")
	plate.outline_size=0
	shell.add_child(plate)
	plate.position=Vector3(0,0.50,2.230)
	if variant!=0:
		for side in [-1,1]:
			box(shell,Vector3(0.65*side,0.89,1.78),Vector3(0.047,0.25 if variant==1 else 0.17,0.15),graphite)
		box(shell,Vector3(0,1.02 if variant==1 else 0.97,1.78),Vector3(1.91,0.057,0.34),p).rotation.x=-0.16
	var steering:Array[Node3D]=[]
	var spins:Array[Node3D]=[]
	for side in [-1,1]:
		for axle in [-1,1]:
			var hub:=Node3D.new()
			root.add_child(hub)
			hub.position=Vector3(0.93*side,0.346,1.41*axle*bz)
			if axle<0:
				steering.append(hub)
			var wheel:=Node3D.new()
			hub.add_child(wheel)
			spins.append(wheel)
			_tire(wheel,tire_m)
			var center:=Vector3(0.139*side,0,0)
			cyl(wheel,center,0.228,0.032,wheel_m,36).rotation.z=PI/2
			cyl(wheel,center+Vector3(0.020*side,0,0),0.198,0.018,graphite,36).rotation.z=PI/2
			cyl(wheel,center+Vector3(0.028*side,0,0),0.161,0.024,disk_m,36).rotation.z=PI/2
			for k in 10:
				var a:=k*TAU/10.0+0.16
				var spoke:=box(wheel,center+Vector3(0.048*side,cos(a)*0.139,sin(a)*0.139),Vector3(0.022,0.135,0.027),wheel_m)
				spoke.rotation.x=a+0.22
			cyl(wheel,center+Vector3(0.060*side,0,0),0.053,0.029,wheel_m,20).rotation.z=PI/2
	return {"steering":steering,"spins":spins}

static func _tire(parent: Node3D,m: Material) -> void:
	var profile: Array[Vector2]=[Vector2(-0.15,0.23),Vector2(-0.155,0.28),Vector2(-0.129,0.320),Vector2(-0.087,0.344),Vector2(0.087,0.344),Vector2(0.129,0.320),Vector2(0.155,0.28),Vector2(0.15,0.23)]
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(profile.size()-1):
		for j in 36:
			var a:=TAU*j/36.0
			var b:=TAU*(j+1)/36.0
			var c:=profile[i]
			var d:=profile[i+1]
			var p0:=Vector3(c.x,c.y*cos(a),c.y*sin(a))
			var p1:=Vector3(c.x,c.y*cos(b),c.y*sin(b))
			var p2:=Vector3(d.x,d.y*cos(a),d.y*sin(a))
			var p3:=Vector3(d.x,d.y*cos(b),d.y*sin(b))
			for v in [p0,p1,p2,p1,p3,p2]:
				s.add_vertex(v)
	s.index()
	s.generate_normals()
	put(parent,s.commit(),Vector3.ZERO,m)
