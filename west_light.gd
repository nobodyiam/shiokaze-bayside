extends "res://vessel_mesh.gd"
## Western landfall light, plumb on a tidal caisson. The service landing
## faces the causeway; the shuttered lantern remains visible out to sea.
const STATION := 8736.0
const SIDE := -18.0
const FOCAL_HEIGHT := 18.85
const REVOLUTION := 11.6
const CHALK := Color("#d6d3bf")
const GREEN := Color("#376557")
const GRANITE := Color("#727975")
const IRON := Color("#475652")
const COPPER := Color("#47665e")
const DARK := Color("#2d3738")
const WARM := Color("#dec59d")
const LIGHT_MATERIAL := preload("res://shaders/landfall_finish.gdshader")

static func direction(seconds: float) -> Vector2:
	return Vector2.from_angle(0.68+TAU*fposmod(seconds,REVOLUTION)/REVOLUTION)

func build(road) -> void:
	name = "WestLight"
	road.add_child(self)
	position = road.point(STATION,SIDE)
	position.y = 0.0
	rotation.y = road.heading_at(STATION)
	_begin_surfaces(3)
	# Reinforced tidal footing, drainage lip and a raised storm-door sill.
	_shell(-5.3,-1.05,5.25,4.90,GRANITE)
	_shell(-1.05,0.70,4.90,4.60,GRANITE)
	_shell(0.70,0.96,4.76,4.73,CHALK)
	_shell(0.96,1.30,3.22,3.07,GRANITE)
	_shell(1.30,2.4,2.76,2.63,CHALK)
	_shell(2.4,7.55,2.63,2.23,CHALK)
	_shell(7.55,12.85,2.23,1.86,GREEN)
	_shell(12.85,16.30,1.86,1.64,CHALK)
	_shell(16.30,16.66,1.66,2.34,CHALK)
	_shell(16.66,16.95,2.49,2.49,IRON)
	_shell(16.95,17.15,2.49,2.37,CHALK)
	_shell(17.15,17.83,1.53,1.50,GREEN)
	_shell(17.82,17.98,1.60,1.60,IRON)
	_shell(19.72,19.86,1.77,1.80,IRON)
	# A shallow spun copper cap and ventilator crown above the lantern.
	_shell(19.86,20.15,1.82,1.42,COPPER)
	_shell(20.15,20.60,1.42,0.60,COPPER)
	_shell(20.60,20.68,0.60,0.23,COPPER)
	_shell(20.68,21.04,0.24,0.24,IRON)
	_shell(21.04,21.17,0.35,0.09,COPPER)
	_post(Vector3.UP*21.17,0.58,0.05,0.012,IRON)
	for i in 16:
		var r := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/16)
		var next := r.rotated(Vector3.UP,TAU/16)
		_bar(r*2.35+Vector3.UP*17.12,r*2.35+Vector3.UP*18.15,0.049,0.049,IRON)
		for y: float in [17.58,18.12]:
			_bar(r*2.35+Vector3.UP*y,next*2.35+Vector3.UP*y,0.04,0.045,IRON)
		if i%2==0:
			_bar(r*1.48+Vector3.UP*17.94,r*1.50+Vector3.UP*19.76,0.066,0.084,IRON)
			var n := r.rotated(Vector3.UP,TAU/8)
			_bar(r*1.50+Vector3.UP*18.12,n*1.50+Vector3.UP*19.52,0.020,0.025,IRON)
	_bar(Vector3(0,17.91,0),Vector3(0,19.76,0),0.17,0.17,DARK)
	# Deep window reveals follow the rising internal stair around the tower.
	for i in 4:
		var yaw := 0.46+i*1.66
		var y := 4.65+i*3.18
		var r := lerpf(2.63,1.64,clampf((y-2.4)/13.9,0,1))
		var axes := Basis(Vector3.UP,yaw)
		_box(axes.z*(r+0.019)+Vector3.UP*y,Vector3(0.82,1.06,0.24),CHALK,PAINT,axes)
		_box(axes.z*(r+0.15)+Vector3.UP*y,Vector3(0.62,0.84,0.028),DARK,PAINT,axes)
		_box(axes.z*(r+0.17)+Vector3.UP*y,Vector3(0.48,0.68,0.025),WARM if i==0 else IRON,LIT if i==0 else PAINT,axes)
		_box(axes.z*(r+0.19)+Vector3.UP*y,Vector3(0.036,0.73,0.023),DARK,PAINT,axes)
	_box(Vector3(2.62,2.53,0),Vector3(0.22,2.30,1.40),GRANITE)
	_box(Vector3(2.76,2.54,0),Vector3(0.08,2.12,1.15),GREEN)
	_box(Vector3(2.87,3.91,0),Vector3(0.32,0.09,0.56),IRON)
	_box(Vector3(2.87,3.84,0),Vector3(0.26,0.07,0.46),WARM,LIT)
	for i in 3:
		_box(Vector3(3.54-i*0.23,1.03+0.09*i,0),Vector3(0.44,0.17,1.63),GRANITE)
	# Open service footbridge from the embankment onto the footing.
	_box(Vector3(7.9,0.77,0),Vector3(7.20,0.26,1.60),IRON)
	for z: float in [-0.74,0.74]:
		for i in 6:
			var x := 4.44+1.36*i
			_bar(Vector3(x,0.88,z),Vector3(x,1.87,z),0.054,0.054,IRON)
		for y: float in [1.32,1.86]:
			_bar(Vector3(4.44,y,z),Vector3(11.25,y,z),0.051,0.055,IRON)
	for j in [PAINT,LIT]:
		var finish := ShaderMaterial.new()
		finish.shader = LIGHT_MATERIAL
		finish.set_shader_parameter("masonry",preload("res://assets/harbor/portal-concrete.jpg"))
		finish.set_shader_parameter("lamplit",j==LIT)
		surfaces[j].index()
		var draw := Form.put(self,surfaces[j].commit(),Vector3.ZERO,finish)
		draw.layers = 5
	surfaces.clear()
	var lens := ShaderMaterial.new()
	lens.shader = preload("res://shaders/landfall_lens.gdshader")
	var optical := CylinderMesh.new()
	optical.top_radius = 0.76
	optical.bottom_radius = 0.76
	optical.height = 1.56
	optical.rings = 0
	optical.radial_segments = 48
	var drum := Form.put(self,optical,Vector3.UP*FOCAL_HEIGHT,lens)
	drum.layers = 5
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://shaders/landfall_glare.gdshader")
	var pupil := Form.put(self,QuadMesh.new(),Vector3.UP*FOCAL_HEIGHT,glow)
	pupil.extra_cull_margin = 19.0
	pupil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pupil.layers = 5
	var air := road.weather.mist.material_override as ShaderMaterial
	for surface: ShaderMaterial in [road.harbor_water,glow]:
		surface.set_shader_parameter("turbulence",air.get_shader_parameter("turbulence"))
	var source := to_global(Vector3.UP*FOCAL_HEIGHT)
	for surface: ShaderMaterial in [road.harbor_water,air,lens,glow]:
		surface.set_shader_parameter("west_light",Vector4(source.x,source.y,source.z,1.0))

func _shell(low: float, high: float, foot: float, crown: float, tint: Color) -> void:
	for i in 40:
		var u := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/40)
		var v := u.rotated(Vector3.UP,TAU/40)
		_face(u*foot+Vector3.UP*low,v*foot+Vector3.UP*low,v*crown+Vector3.UP*high,u*crown+Vector3.UP*high,u+v,tint)
		var cap := Vector3.UP*high
		_face(cap+v*crown,cap+u*crown,cap,cap,Vector3.UP,tint)
