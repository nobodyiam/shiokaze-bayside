extends Node3D
const Form=preload("res://coupe.gd")
const Asphalt=preload("res://shaders/surface.gdshader")
const Windows=preload("res://shaders/windows.gdshader")
const Bay=preload("res://shaders/bay.gdshader")
const Reflection=preload("res://shaders/reflection.gdshader")
const RoadLamps = preload("res://port_road_lamps.gd")
const STEP=4.0
const LENGTH=2316.0
const WIDTH=6.55
const BARRIER_WIDTH := 0.36
const LANE_WIDTH=3.68
const TUNNEL_START=1400.0
const TUNNEL_END=1712.0
var build_scenery := true
var free_drive := false
var is_circuit := false
var course_id := "free"
var course_scale := 1.0
var length:float=LENGTH
var tunnel_start := TUNNEL_START
var tunnel_end := TUNNEL_END
var finish_line := 2284.0
var corner_start := 1940.0
var corner_end := 2240.0
var points:Array[Vector3]=[]
var rights:Array[Vector3]=[]
var deck_joints := PackedFloat32Array()
var painted_lamp_pools := true
var joint_finish := ShaderMaterial.new()
var fitting_palette := {}
var rng:=RandomNumberGenerator.new()
var steel:=Form.material(Color("#273444"),0.48,0.42)
var chrome:=Form.material(Color("#6d8093"),0.49,0.38)
var concrete:=Form.material(Color("#414a56"),0.12,0.66)
var night:=Form.material(Color("#192331"),0.26,0.53)
var white:=Form.material(Color("#ccdbe1"),0.0,0.58,0.30)
var amber:=Form.material(Color("#ffad6e"),0.04,0.39,1.08)
var cyan:=Form.material(Color("#7ecef7"),0.0,0.38,1.00)
var lime:=Form.material(Color("#75e8cc"),0.0,0.44,0.65)
var red:=Form.material(Color("#ee5358"),0.0,0.42,0.86)
var edge_lenses: Array[Material] = [cyan,amber]

func _ready() -> void:
	_configure()
	joint_finish.shader = preload("res://shaders/bridge_joint.gdshader")
	rng.seed=50224
	# Accumulate in double precision; rounding each 4 m increment in a
	# Vector3 leaves a visible joint on a multi-kilometre closed course.
	var east := 0.0
	var south := 0.0
	for i in range(roundi(length/STEP)+1):
		var s:=i*STEP
		points.append(Vector3(east,vertical_profile(s).x,south))
		rights.append(_across(s))
		var next:=heading_at(s+STEP*0.5)
		east -= sin(next)*STEP
		south -= cos(next)*STEP
	if build_scenery:
		_world()
		_batch_static_boxes()

func _batch_static_boxes() -> void:
	# Fixed guardrail, lamp and gantry pieces share plain materials. Keep each
	# draw local so neither the main eye nor the wet-road reflection draws the whole course.
	var cells: Dictionary = {}
	var to_track := global_transform.affine_inverse()
	for box: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
		if not box.mesh is BoxMesh or not box.material_override is StandardMaterial3D:
			continue
		if box.get_child_count()!=0 or box.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var pose := to_track*box.global_transform
		var shutter := box.get_parent().has_meta(&"road_shutter")
		var cell := Vector4i(floori(pose.origin.x/96),floori(pose.origin.z/96),box.layers,int(shutter))
		if not cells.has(cell):
			cells[cell] = {}
		var groups: Dictionary = cells[cell]
		var finish := box.material_override
		if not groups.has(finish):
			groups[finish] = []
		groups[finish].append(Transform3D(pose.basis.scaled_local(box.mesh.size),pose.origin))
		box.free()
	var unit_box := BoxMesh.new()
	for cell: Vector4i in cells:
		preload("res://static_box_batch.gd").mount(self,unit_box,cells[cell],cell.z,fitting_palette,cell.w==1)

func _configure() -> void:
	length = LENGTH * course_scale
	tunnel_start = TUNNEL_START * course_scale
	tunnel_end = TUNNEL_END * course_scale
	finish_line = 2284.0 * course_scale
	corner_start = 1940.0 * course_scale
	corner_end = 2240.0 * course_scale

func heading_at(s:float)->float:
	s /= course_scale
	var last_turn := 1.28 if course_scale > 1.0 else 0.41
	return -0.91*smoothstep(478.0,902.0,s)+1.08*smoothstep(955.0,1375.0,s)-0.58*smoothstep(1456.0,1726.0,s)+last_turn*smoothstep(1940.0,2240.0,s)

func barrier_surface(s: float, side: float, height: float) -> Vector3:
	var span := 4*STEP
	var start := clampf(floorf(s/span)*span,0.0,length-span)
	var end := minf(start+span,length)
	var a := point(start,side*WIDTH,0.27)
	var b := point(end,side*WIDTH,0.27)
	# The concrete uses straight, upright boxes between posts, even on a bank.
	var across := (b-a).cross(Vector3.UP).normalized()
	return a.lerp(b,clampf((s-start)/(end-start),0.0,1.0))-across*(side*BARRIER_WIDTH*0.5)+Vector3.UP*(height-0.27)

func barrier_face(s: float, side: float) -> float:
	return side*(barrier_surface(s,side,0.27)-point(s,0.0,0.27)).dot(road_basis(s).x)

# Signed separation on the road, including vehicles straddling the lap seam.
func station_gap(from: float, to: float) -> float:
	return wrapf(to-from,-length*0.5,length*0.5) if is_circuit else to-from

func curvature_at(s: float) -> float:
	return (heading_at(s+2.0)-heading_at(s-2.0))/4.0

func bank_at(_s: float) -> float:
	return 0.0

## Centre elevation, rise per horizontal metre, and signed vertical curvature.
func vertical_profile(_s: float) -> Vector3:
	return Vector3.ZERO

func _across(s: float) -> Vector3:
	var heading := heading_at(s)
	var right := Vector3(cos(heading),0,-sin(heading))
	var roll := bank_at(s)
	if roll==0.0: return right
	var grade := vertical_profile(s).y
	var up := Vector3(sin(heading)*grade,1.0,cos(heading)*grade).normalized()
	return right*cos(roll)+up*sin(roll)

func _along(s: float, x: float) -> Vector3:
	var heading := heading_at(s)
	var tangent := Vector3(-sin(heading),vertical_profile(s).y,-cos(heading))
	if x!=0.0: tangent += (_across(s+0.25)-_across(s-0.25))*(2.0*x)
	return tangent

func metres_per_station(s: float, x: float) -> float:
	return _along(s,x).length()

func road_basis(s: float, x := 0.0) -> Basis:
	var right := _across(s)
	var up := right.cross(_along(s,x)).normalized()
	return Basis(right,up,right.cross(up))

func point(s:float,x:float=0.0,y:float=0.0)->Vector3:
	var units:=clampf(s/STEP,0.0,points.size()-1)
	var i:=mini(floori(units),points.size()-2)
	var f:=units-i
	var pavement := points[i].lerp(points[i+1],f)+rights[i].lerp(rights[i+1],f)*x
	return pavement if y==0.0 else pavement+road_basis(s,x).y*y

func _band(a:float,b:float,y:float,mat:Material,dash:=false,from:=0.0,to:float=-1.0,layers:=2)->void:
	if to < 0.0:
		to = length
	var last := mini(roundi(to/STEP),points.size()-1)
	# Keep the main eye, rear glass and shadow cascades from submitting the
	# entire circuit when just a few hundred metres of pavement are in view.
	const SPANS := 64
	for first in range(roundi(from/STEP),last,SPANS):
		_band_span(first,mini(first+SPANS,last),a,b,y,mat,dash,layers)

func _band_span(first: int,last: int,a: float,b: float,y: float,mat: Material,dash: bool,layers: int) -> void:
	var surf:=SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	surf.set_material(mat)
	for i in range(first,last):
		if dash and i%3==2:
			continue
		var p:=points[i]
		var q:=points[i+1]
		var d:=rights[i]
		var e:=rights[i+1]
		# Subdivide across twisting spans so the tyre plane and its shadow
		# stay on the rendered triangles at either edge of a lane.
		var strips := ceili((b-a)/1.8) if absf(e.y-d.y)>0.00001 else 1
		for strip in strips:
			for corner: int in [0,2,1,0,3,2]:
				var along := corner >= 2
				var lateral := lerpf(a,b,float(strip+int(corner in [1,2]))/strips)
				var v := q+e*lateral if along else p+d*lateral
				surf.set_uv(Vector2(lateral,(i+int(along))*STEP))
				var up := road_basis((i+int(along))*STEP,lateral).y
				surf.set_normal(up)
				surf.set_tangent(Plane(e if along else d,1.0))
				surf.add_vertex(v+up*y)
	surf.index()
	var ribbon := _mesh(surf.commit())
	ribbon.layers = layers
	# The full-width deck beneath the asphalt already shadows the
	# water. Keep the paint and steel strips as shadow receivers.
	if y>=0.0:
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon)

func _mesh(m:Mesh)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=m
	return n

func frame(s:float,x:float=0.0,y:float=0.0)->Node3D:
	var n:=Node3D.new()
	add_child(n)
	n.position=point(s,x,y)
	n.basis=road_basis(s,x)
	return n

func _link(a:Vector3,b:Vector3,w:float,h:float,m:Material)->void:
	var n:=Form.box(self,(a+b)*0.5,Vector3(w,h,a.distance_to(b)),m)
	n.look_at(b)

func _pool(n:Node3D,p:Vector3,w:float,d:float,c:Color,strength:float)->void:
	if not painted_lamp_pools:
		return
	var q:=PlaneMesh.new()
	q.size=Vector2(w,d)
	var m:=ShaderMaterial.new()
	m.shader=Reflection
	m.set_shader_parameter("tint",Color(c.r,c.g,c.b,strength))
	var decal := Form.put(n,q,p,m)
	decal.layers = 2
	decal.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _water_material() -> ShaderMaterial:
	var water:=ShaderMaterial.new()
	water.shader=Bay
	return water

func _asphalt_material() -> ShaderMaterial:
	var asph:=ShaderMaterial.new()
	asph.shader=Asphalt
	asph.set_shader_parameter("tint",Color("#394652"))
	return asph

func _paint_lanes() -> void:
	_band(-5.73,-5.62,0.013,white)
	_band(5.62,5.73,0.013,white)
	_band(-1.90,-1.80,0.01,white,true)
	_band(1.80,1.90,0.01,white,true)

func _world()->void:
	var extent := length/LENGTH
	var sea := Form.box(self,Vector3(184*extent,-4.25,-1050*extent),Vector3(2300*extent,0.4,3300*extent),_water_material())
	sea.layers = 2
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var edge:=ShaderMaterial.new()
	edge.shader=Asphalt
	edge.set_shader_parameter("tint",Color("#5c606b"))
	_band(-WIDTH-0.18,WIDTH+0.18,-0.032,edge)
	_band(-5.96,5.96,0.0,_asphalt_material(),false,0.0,-1.0,RoadLamps.ROAD_LAYER if course_id=="harbor" else 2)
	_paint_lanes()
	_band(-6.48,-6.27,0.015,steel)
	_band(6.27,6.48,0.015,steel)
	for i in range(0,points.size()-1,4):
		var s:=i*STEP
		var t:=minf(s+4*STEP,length)
		# The port service walkway replaces the deck barrier between portals.
		if course_id=="harbor" and s>=tunnel_start and t<=tunnel_end:
			continue
		for side in [-1.0,1.0]:
			_link(point(s,side*WIDTH,0.27),point(t,side*WIDTH,0.27),BARRIER_WIDTH,0.50,concrete)
			_link(point(s,side*WIDTH,0.67),point(t,side*WIDTH,0.67),0.10,0.11,chrome)
			_link(point(s,side*WIDTH,-0.28),point(t,side*WIDTH,-0.28),0.40,0.51,steel)
			var post := frame(s)
			if course_id=="harbor":
				post.set_meta(&"road_shutter",true)
			Form.box(post,Vector3(side*WIDTH,0.63,0.0),Vector3(0.13,0.40,0.21),steel)
			if i%8==0:
				Form.box(post,Vector3(side*6.37,0.49,0.0),Vector3(0.078,0.10,0.13),edge_lenses[1 if side>0 else 0])
	for i in range(12,points.size()-2,12):
		var s:=i*STEP
		if s>=tunnel_start-15 and s<=tunnel_end+10:
			continue
		_lamp(s,-1.0 if i%24==0 else 1.0)
	_lamp(22.0,-1.0)
	_lamp(74.0,1.0)
	_lamp(115.0,-1.0)
	_road_signs()
	_tunnel()
	_city()
	_bridge()

func _road_signs() -> void:
	_gantry(93.0,"SHIOKAZE  /  BAYSIDE","湾岸線  ・  EAST BAY",false)
	_gantry(535.0*course_scale,"BAY BRIDGE","海上区間  ↓     ↓     ↓",false)
	_gantry(tunnel_start-60.0,"HARBOR TUNNEL","海底トンネル   ↓     ↓     ↓",false)
	_gantry(finish_line,"SECTOR FINISH","計測終了   ↓     ↓     ↓",true)
	if course_scale > 1.0:
		_gantry(corner_start-120.0,"EAST BAY  /  FINAL LEFT","末弯向左    ↖",false)
		for metres in range(int(corner_start)+50, int(corner_end)-60, 44):
			var sign_post := frame(metres,6.45,1.48)
			Form.box(sign_post,Vector3.ZERO,Vector3(1.3,0.86,0.1),night)
			_sign(sign_post,"❮",Vector3(0,0,0.08),96,0.009,Color("#ffc276"))

func section_name(s: float) -> String:
	if s >= tunnel_end:
		return tr("East Bay Exit")
	if s >= tunnel_start:
		return tr("Harbor Tunnel")
	return tr("Bay Bridge") if s >= 510.0*course_scale else tr("Coastal Viaduct")

func race_cue(s: float) -> String:
	if s > corner_end:
		return tr("Finish!")
	if s > corner_start-150.0:
		return tr("Final left · Lift and take the inside")
	if s > tunnel_end:
		return tr("Exit · Move left")
	if s > tunnel_start-210.0:
		return tr("Tunnel · Pass the truck on the left")
	return tr("Stay on your rival’s tail")

func _lamp(s:float,side:float)->void:
	var n:=frame(s)
	if course_id=="harbor":
		n.set_meta(&"road_shutter",true)
	Form.box(n,Vector3(side*6.81,2.50,0),Vector3(0.15,5.0,0.17),steel)
	var arm:=Form.box(n,Vector3(side*6.28,5.0,0),Vector3(1.1,0.10,0.11),steel)
	arm.rotation.z=side*0.17
	if course_id=="harbor":
		RoadLamps.head(n,side,steel,amber if side>0 else cyan)
	else:
		Form.box(n,Vector3(side*5.72,5.0,0),Vector3(0.61,0.11,0.28),amber if side>0 else cyan)
	_pool(n,Vector3(side*3.1,0.023,1.0),7.4,24.0,Color("#efad83") if side>0 else Color("#78bafa"),0.44)

func _sign(n:Node3D,t:String,pos:Vector3,size:int,pixel:float,col:Color)->void:
	var label:=Label3D.new()
	label.text=t
	label.font_size=size
	label.pixel_size=pixel
	label.outline_size=0
	label.modulate=col
	n.add_child(label)
	label.position=pos

func _gantry(s:float,main:String,sub:String,finish:bool)->void:
	var n:=frame(s)
	for x in [-6.9,6.9]:
		Form.box(n,Vector3(x,2.95,0),Vector3(0.35,5.9,0.56),steel)
		Form.box(n,Vector3(x,1.87,0.31),Vector3(0.07,3.55,0.05),lime if x<0 else amber)
		_pool(n,Vector3(x*0.73,0.026,0),5.4,15.3,Color("#45c9c6") if x<0 else Color("#ffa07a"),0.53)
	Form.box(n,Vector3(0,5.1,0),Vector3(14.1,0.38,0.50),steel)
	Form.box(n,Vector3(0,5.28,0.30),Vector3(9.8,1.36,0.17),Form.material(Color("#102e38"),0.15,0.43,0.67))
	Form.box(n,Vector3(0,4.59,0.41),Vector3(9.80,0.05,0.04),lime)
	_sign(n,main,Vector3(0,5.56,0.40),73,0.0061,Color("#e9fff7"))
	_sign(n,sub,Vector3(0,5.10,0.40),56,0.0058,Color("#a3e6cf"))
	if finish:
		for j in 18:
			for k in 2:
				Form.box(n,Vector3((j-8.5)*0.62,0.012,k*0.54),Vector3(0.62,0.014,0.53),white if (j+k)%2==0 else night)

func _tunnel()->void:
	var tile:=ShaderMaterial.new()
	tile.shader=preload("res://shaders/tile.gdshader")
	for s in range(int(tunnel_start),int(tunnel_end),8):
		var tile_index := floori((s-tunnel_start)/8.0)
		var n:=frame(s+4)
		Form.box(n,Vector3(0,5.87,0),Vector3(14.5,0.32,8.8),night)
		for side in [-1.0,1.0]:
			Form.box(n,Vector3(side*7.10,2.65,0),Vector3(0.50,5.3,8.8),tile)
			Form.box(n,Vector3(side*6.81,1.10,0),Vector3(0.075,0.23,8.60),chrome)
			Form.box(n,Vector3(side*6.63,4.46,0),Vector3(0.09,0.06,5.9),cyan)
		if tile_index%2==0:
			Form.box(n,Vector3(0,5.61,0),Vector3(5.10,0.11,0.22),cyan)
			_pool(n,Vector3(0,0.028,0),10.0,12.0,Color("#70c9f9"),0.49)
		if tile_index%5==0:
			Form.box(n,Vector3(-6.81,2.82,0),Vector3(0.14,0.52,1.6),lime)
	var portal:=frame(tunnel_start)
	Form.box(portal,Vector3(0,6.3,0),Vector3(17.2,0.55,1.3),concrete)
	for side in [-1.0,1.0]:
		Form.box(portal,Vector3(side*7.95,2.99,0),Vector3(1.35,5.95,1.3),concrete)
		Form.box(portal,Vector3(side*7.0,3.0,0.67),Vector3(0.19,5.83,0.11),cyan)

func _city()->void:
	for origin in [-120.0,315.0,790.0,1160.0,1800.0,2140.0]:
		for side in [-1.0,1.0]:
			for i in 17:
				var s:=clampf(origin*course_scale+rng.randf_range(-120,215),0,length)
				var lateral:=float(side)*rng.randf_range(24.0,153.0)
				var height:=rng.randf_range(10.0,80.0)*(1.12 if origin<410 or origin>1800 else 0.78)
				var shader:=ShaderMaterial.new()
				shader.shader=Windows
				shader.set_shader_parameter("seed_shift",rng.randf()*118.0)
				shader.set_shader_parameter("wall",Color("#263449").lerp(Color("#59637a"),rng.randf()*0.32))
				var w:=rng.randf_range(6.0,20.0)
				Form.box(self,point(s,lateral,height/2.0-4.1),Vector3(w,height,w*rng.randf_range(0.78,1.62)),shader)
	for s in [20.0,122.0,202.0,322.0,1928.0,2052.0,2196.0]:
		var n:=frame(s*course_scale)
		for side in [-1.0,1.0]:
			Form.box(n,Vector3(side*21.6,0.10,0),Vector3(26.0,7.0,39.0),night)
			Form.box(n,Vector3(side*8.95,2.83,0),Vector3(0.06,0.095,35.0),cyan if side<0 else amber)

func _bridge()->void:
	for base in [630.0,910.0,1100.0]:
		_bridge_tower(base*course_scale)

func crossed_joint(previous: float, current: float) -> float:
	var index := deck_joints.bsearch(previous,false)
	if index<deck_joints.size() and deck_joints[index]<=current:
		return deck_joints[index]
	return -1.0

func _deck_joint(station: float) -> void:
	deck_joints.insert(deck_joints.bsearch(station),station)
	var strip := PlaneMesh.new()
	strip.size = Vector2(11.98,0.44)
	var metal := Form.put(frame(station),strip,Vector3.UP*0.025,joint_finish)
	metal.layers = 2
	metal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _bridge_tower(s: float) -> void:
	_deck_joint(s)
	var n:=frame(s)
	Form.box(n,Vector3(0,16.0,0),Vector3(23.0,0.80,0.70),steel)
	for side in [-1.0,1.0]:
		Form.box(n,Vector3(side*11.2,7.2,0),Vector3(0.70,24.5,1.04),concrete)
		Form.box(n,Vector3(side*11.2,19.5,0),Vector3(1.00,0.36,1.0),red)
		for offset in [-68.0,-51.0,-36.0,36.0,51.0,68.0]:
			_link(point(s,side*11.2,16.0),point(s+offset,side*6.85,-0.20),0.069,0.072,chrome)
