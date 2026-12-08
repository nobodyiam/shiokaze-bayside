extends SceneTree
## Compare the production GPU traversal with all triangle boundaries along each
## transect through the original survey, independent of the GPU bounds tree.
const WIDTH := 64
const ROWS := 4
const EYES := [Vector3(0,8,-720),Vector3(-820,22,65),Vector3(1180,3,-1970),Vector3(-2150,-26,-3450)]
const ATLAS = preload("res://assets/harbor/ridges.png")

func _initialize() -> void: call_deferred("_test")

func ground(image: Image,p: Vector2) -> float:
	var cell := Vector2i(p.floor())
	var uv := p-Vector2(cell)
	var corners := [cell+Vector2i.RIGHT,cell+Vector2i.DOWN]
	var upper := uv.x+uv.y>1.0
	var weights := Vector3(1.0-uv.x-uv.y,uv.x,uv.y)
	if upper: weights = Vector3(uv.x+uv.y-1.0,1.0-uv.y,1.0-uv.x)
	corners.push_front(cell+Vector2i.ONE if upper else cell)
	var height := 0.0
	for i in 3:
		var col := image.get_pixelv(corners[i])
		height += weights[i]*(col.r8*256+col.g8)*0.125
	return height

func reference(image: Image,eye: Vector3,ray: Vector3) -> float:
	var entry := maxf(0.0,(0.5-eye.y-4.05)/ray.y)
	var start_eye := eye+ray*entry
	var start := (Vector2(start_eye.x,start_eye.z+720.0)/60.0)+Vector2(1024,1024)
	var dir := Vector2(ray.x,ray.z)/60.0
	# X, Z and X+Z integer crossings partition a ray into planar intervals.
	var origin := Vector3(start.x,start.y,start.x+start.y)
	var directions := Vector3(dir.x,dir.y,dir.x+dir.y)
	var edges := Vector3.ZERO
	var spacing := Vector3.ZERO
	for axis in 3:
		var rate := directions[axis]
		if absf(rate)<0.0000001:
			edges[axis] = INF
			spacing[axis] = INF
		else:
			var boundary := floorf(origin[axis])+1.0 if rate>0.0 else ceilf(origin[axis])-1.0
			edges[axis] = (boundary-origin[axis])/rate
			spacing[axis] = 1.0/absf(rate)
	var previous_t := 0.0
	var previous_delta := ground(image,start)-start_eye.y-4.05
	if previous_delta>=0.0: return entry
	# Compute each boundary from its first crossing to avoid summed drift.
	var first := edges
	var count := Vector3i.ZERO
	while true:
		var axis := edges.min_axis_index()
		var t := edges[axis]
		var point := start+dir*t
		if point.x<0 or point.y<0 or point.x>=2047 or point.y>=2047 or t>68000: break
		var ground_m := ground(image,point)
		var delta := ground_m-(start_eye.y+4.05+t*ray.y)
		if delta>=0.0: return entry+lerpf(previous_t,t,-previous_delta/(delta-previous_delta))
		previous_t=t
		previous_delta=delta
		count[axis]+=1
		edges[axis]=first[axis]+count[axis]*spacing[axis]
	return 0.0

func _test() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	var dem := Image.new()
	if dem.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/harbor/ridges.png"))!=OK:
		quit(2)
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(WIDTH,ROWS)
	stage.disable_3d=true
	stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var rect := ColorRect.new()
	rect.size=stage.size
	var material := ShaderMaterial.new()
	material.shader=Shader.new()
	material.shader.code="""
shader_type canvas_item;
render_mode unshaded,blend_disabled;
#include "res://shaders/bay_terrain.gdshaderinc"
uniform vec3 eye;
void fragment() {
	float angle=(floor(UV.x*64.0)+0.45)*TAU/64.0;
	float y=0.010+0.035*floor(UV.y*4.0);
	vec3 ray=normalize(vec3(sin(angle),y,-cos(angle)));
	float metres=terrain_hit(eye,ray,false).x;
	float code=floor(metres/2.0+0.5);
	COLOR=vec4(floor(code/256.0)/255.0,mod(code,256.0)/255.0,0.0,1.0);
}"""
	material.set_shader_parameter("ridges",ATLAS)
	rect.material=material
	stage.add_child(rect)
	var misses:=0
	var hits:=0
	var sky:=0
	var largest:=0.0
	for eye:Vector3 in EYES:
		material.set_shader_parameter("eye",eye)
		for j in 3: await RenderingServer.frame_post_draw
		var output:=stage.get_texture().get_image()
		for y in ROWS:
			for x in WIDTH:
				var angle:=(x+0.45)*TAU/WIDTH
				var ray:=Vector3(sin(angle),0.010+0.035*y,-cos(angle)).normalized()
				var expected:=reference(dem,eye,ray)
				var col:=output.get_pixel(x,y)
				var actual:=2.0*(col.r8*256+col.g8)
				if expected==0: sky+=1
				else: hits+=1
				if absf(expected-actual)>4.0:
					misses+=1
					if misses<=6: print("range mismatch ",eye," ",Vector2i(x,y)," expected ",expected," measured ",actual)
				largest=maxf(largest,absf(expected-actual))
	print("terrain rays ",hits," land, ",sky," sky; ",misses," mismatches, largest range error ",largest," m")
	var passed:=misses==0 and hits>120 and sky>120
	if passed: print("PASS: terrain and clear sky follow the survey from the road and reflected viewpoints")
	else: push_error("survey intersection mismatch")
	quit(0 if passed else 1)
