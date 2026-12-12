extends "res://vessel_mesh.gd"
## An open wind screen on the straight after the reef. Frames are in road
## coordinates. Only the two edge trusses are roofed, so rain reaches all lanes.
const ENAMEL := Color("#d9e2dc")
const PLATE := Color("#286574")
const STEEL := Color("#425163")
const GASKET := Color("#182c3a")
const COAST := Color("#47f5ef")
const LAND := Color("#ff9a42")
const STROKE := 16.0
const STATIONS := [4952.0,5168.0,5584.0,5860.0,6152.0,6376.0,6632.0,6872.0]
var rotors: Array[Node3D] = []
var finish := ShaderMaterial.new()

func build(road, span: Vector2) -> void:
	name = "WindGallery"
	road.add_child(self)
	transform = Transform3D(road.road_basis(span.x),road.point(span.x))
	finish.shader = preload("res://shaders/gallery_steel.gdshader")
	finish.set_shader_parameter("patina",preload("res://assets/harbor/quay-steel.jpg"))
	_begin_surfaces(3)
	var lights := Glow.new()
	var count := roundi((span.y-span.x)/STROKE)
	for i in count+1:
		var z := -i*STROKE
		var wave := sin(TAU*i/12.0)
		var cap := Vector3(1.45*wave,8.85+0.65*cos(TAU*i/12.0),z-1.42)
		var gateway := i%6==0
		for side: int in [-1,1]:
			var paint := COAST if side<0 else LAND
			var foot := Vector3(side*7.52,-0.57,z)
			var shoulder := Vector3(side*7.14,5.75,z-0.64)
			var knee := Vector3(side*4.85,7.64+side*wave*0.52,z-1.12)
			var width := 0.62 if gateway else 0.36
			_box(foot,Vector3(1.66,2.60,1.98),STEEL)
			_box(foot+Vector3.UP*1.35,Vector3(1.02,0.12,1.28),ENAMEL)
			_bar(foot,shoulder,width,0.62,PLATE)
			_bar(shoulder,knee,0.46,width,ENAMEL)
			_bar(knee,cap,0.32,width,ENAMEL)
			_bar(shoulder,knee.lerp(cap,0.76),0.14,0.14,STEEL)
			# Set the luminous strip into a recessed housing on the road face.
			var trim := Vector3(-side*(0.5*width+0.014),0.0,0.0)
			var a := foot.lerp(shoulder,0.28)+trim
			var b := foot.lerp(shoulder,0.96)+trim
			_bar(a,b,0.06,0.54,GASKET)
			_strip(a,b,0.11,0.37,paint)
			_strip(shoulder+Vector3.DOWN*0.24,knee+Vector3.DOWN*0.24,0.09,0.20,paint)
			if gateway:
				_strip(knee+Vector3.DOWN*0.18,cap+Vector3.DOWN*0.18,0.09,0.20,paint)
			lights.add(b+Vector3(-side*0.10,0,0.23),paint,0.18)
			if i==count: continue
			for height: float in [1.32,4.78,5.10]:
				var chord := Vector3(side*7.44,height,z-8.0)
				_box(chord,Vector3(0.30,0.23,STROKE),STEEL)
			# The lower baffles face the prevailing crosswind. Leave the
			# seaward side open at eye height to frame the wind farm.
			for j in 4:
				var p := Vector3(side*7.55,3.04,z-2.0-4.0*j)
				var edge := Vector3(side*0.15,1.6,-1.62)
				_bar(p-edge,p+edge,0.16,0.16,ENAMEL if gateway else PLATE)
			for j in 3:
				_box(Vector3(side*7.55,4.58-j*0.33,z-8),Vector3(0.46,0.098,STROKE),
					ENAMEL,PAINT,Basis(Vector3.BACK,-side*0.40))
			_box(Vector3(side*7.22,1.30,z-8),Vector3(0.12,0.082,STROKE-0.35),paint,LIT)
	_mount(self,PAINT,"Frames")
	_mount(self,LIT,"LightStrips")
	lights.mount(self)
	_farm(road)
	surfaces.clear()
	turn(0.0)

func _strip(a: Vector3,b: Vector3,w: float,depth: float,paint: Color) -> void:
	var axis := (b-a).normalized()
	var face := axis.cross(Vector3.BACK).normalized()
	_box((a+b)*0.5,Vector3(w,(b-a).length(),depth),paint,LIT,Basis(face,axis,face.cross(axis)))

func _mount(parent: Node3D, channel: int, title: String) -> MeshInstance3D:
	surfaces[channel].index()
	var mesh := surfaces[channel].commit()
	var skin := finish
	if channel==LIT:
		skin = finish.duplicate()
		skin.set_shader_parameter("lit",true)
	var node := Form.put(parent,mesh,Vector3.ZERO,skin)
	node.name = title
	node.layers = 5
	if channel==LIT: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _farm(road) -> void:
	surfaces.clear()
	_begin_surfaces(2)
	_post(Vector3(0,-5,0),10.0,5.2,4.1,LAND)
	_post(Vector3(0,5,0),66.0,2.88,1.54,ENAMEL)
	_post(Vector3(0,5,0),1.25,4.55,4.55,STEEL)
	_box(Vector3(0,72,-2.16),Vector3(4.65,4.22,9.0),ENAMEL)
	# Each rotor is a single mesh with three tapered, swept blades.
	_box(Vector3.ZERO,Vector3(2.84,2.84,3.14),ENAMEL,PANE)
	for blade in 3:
		var axes := Basis(Vector3.BACK,blade*TAU/3)
		var a := Vector3(0,0,-0.2)
		var width := 1.24
		for p: Vector3 in [Vector3(-0.2,5,2.4),Vector3(0.05,11,3.14),
				Vector3(0.45,26,1.65),Vector3(1.2,36,0.96),Vector3(1.62,40,0.25)]:
			var b := Vector3(p.x,p.y,0.03*p.y)
			_section(axes*a,Vector2(width,width*0.39),axes*b,Vector2(p.z,p.z*0.39),
				LAND if p.y>36 else ENAMEL,PANE,axes)
			width = p.z
			a = b
	var tower := _mount(self,PAINT,"Tower")
	var rotor := _mount(self,PANE,"Blades")
	for i in STATIONS.size():
		var base := tower if i==0 else tower.duplicate() as MeshInstance3D
		var wheel := rotor if i==0 else rotor.duplicate() as MeshInstance3D
		if i>0:
			add_child(base)
			add_child(wheel)
		var site: Vector3 = road.point(STATIONS[i],-148.0-55.0*(i%3))
		site.y = 0.0
		base.position = to_local(road.to_global(site))
		base.rotation.y = 0.72
		wheel.position = base.position+base.basis*Vector3(0,72,3.3)
		rotors.append(wheel)
		var lamp := Glow.new()
		lamp.add(Vector3(0,74.55,-4.5),Glow.RED,0.35)
		lamp.mount(base)

func turn(seconds: float) -> void:
	for i in rotors.size():
		rotors[i].basis = Basis(Vector3.UP,0.72)*Basis(Vector3.BACK,1.1*i-seconds*(0.92+0.034*(i%4)))
