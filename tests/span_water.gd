extends SceneTree
## Project each flat-water ray back through the built span and compare its
## coverage against a real camera at the reflected eye below the channel.
const STRUCTURE := 1<<17
const TARGET := 1<<16
var failed := false

func _initialize() -> void: call_deferred("_test")

func frame() -> Image:
	for tick in 3: await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _test() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,384)
	root.transparent_bg = true
	var road := preload("res://harbor.gd").new()
	root.add_child(road)
	road.process_mode = Node.PROCESS_MODE_DISABLED
	var core := road.get_node("BridgeDeck")
	var tide := road.get_node("TideBridge") as Node3D
	for section in get_nodes_in_group("bridge_pylon")+[core,tide]:
		for geo: GeometryInstance3D in section.find_children("*","GeometryInstance3D",true,false):
			geo.layers |= STRUCTURE
	# Parapets and the pier bearings have been batched outside BridgeDeck by
	# the time the scene is visible. Include their real draw calls in the reference.
	var posts: Array[Transform3D] = []
	for batch: MultiMeshInstance3D in road.find_children("*","MultiMeshInstance3D",true,false):
		var buf := batch.multimesh
		if not buf or not buf.mesh is BoxMesh or batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		for i in buf.instance_count:
			var pose := batch.global_transform*buf.get_instance_transform(i)
			var at := pose.origin
			var local := tide.to_local(at)
			if absf(local.x)<14.5 and absf(local.z)<165.0 and at.y>-7.05 and at.y<80.0:
				if (pose.basis.get_scale()*buf.mesh.size).length()>0.45: posts.append(pose.scaled_local(buf.mesh.size))
				continue
			if at.z>0 or at.z<road.point(road.BRIDGE_END).z: continue
			var station := clampf(-at.z,0,road.BRIDGE_END)
			for j in 2:
				station -= (at.z-road.point(station).z)/cos(road.heading_at(station))
			if absf((at-road.point(station)).dot(road.road_basis(station).x))<16:
				posts.append(pose.scaled_local(buf.mesh.size))
	var fixtures := MultiMeshInstance3D.new()
	fixtures.multimesh = MultiMesh.new()
	fixtures.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	fixtures.multimesh.mesh = BoxMesh.new()
	fixtures.multimesh.instance_count = posts.size()
	for i in posts.size(): fixtures.multimesh.set_instance_transform(i,posts[i])
	fixtures.layers = STRUCTURE
	road.add_child(fixtures)
	var eye := Camera3D.new()
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(eye)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	eye.environment = env
	eye.far = 2500.0
	var screen := MeshInstance3D.new()
	screen.mesh = QuadMesh.new()
	screen.layers = TARGET
	screen.custom_aabb = AABB(Vector3(-3000,-3000,-3000),Vector3(6000,6000,6000))
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = """shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/span_water.gdshaderinc"
varying vec2 gate;
void vertex() { gate=2.0*VERTEX.xy; POSITION=vec4(gate,1.0,1.0); }
void fragment() {
	vec4 local=INV_PROJECTION_MATRIX*vec4(gate,1.0,1.0);
	vec3 dir=normalize(mat3(INV_VIEW_MATRIX)*local.xyz);
	float t=(-4.05-CAMERA_POSITION_WORLD.y)/max(0.00001,dir.y);
	float depth;
	vec4 sample_span=bridge_waterfront(CAMERA_POSITION_WORLD+t*dir,dir,vec2(t,2.0/(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]))),false,depth);
	ALBEDO=vec3(1.0);
	ALPHA=dir.y>0.0 ? sample_span.a : 0.0;
}"""
	screen.material_override = ink
	root.add_child(screen)
	ink.set_shader_parameter("span_geometry",road.harbor_water.get_shader_parameter("span_geometry"))
	var towers := get_nodes_in_group("bridge_pylon")
	var center: Vector3 = towers[1].global_position
	var poses := [Vector3(310,-11,0),Vector3(-490,-8,155),Vector3(44,-19,141),
		Vector3(0,-29,-3),Vector3(11,-12,-180),Vector3(1040,-10,98),
		tide.basis*Vector3(260,-10,23),tide.basis*Vector3(-116,-9,-151)]
	for i in poses.size():
		var offset: Vector3 = poses[i]
		var at: Vector3 = center if i!=1 else towers[2].global_position
		if i>=6: at = tide.global_position
		eye.position = Vector3(at.x+offset.x,offset.y,at.z+offset.z)
		eye.look_at(at+Vector3.UP*(15.0 if i==3 else 24.0))
		eye.fov = [20.0,13.0,35.0,76.0,33.0,7.0,22.0,29.0][i]
		eye.cull_mask = STRUCTURE
		var real_mask := await frame()
		eye.cull_mask = TARGET
		var ray_mask := await frame()
		var overlap := 0.0
		var real_sum := 0.0
		var estimate := 0.0
		for y in range(2,real_mask.get_height()-2):
			for x in range(2,real_mask.get_width()-2):
				# Omit underwater foundations, unreachable by a water reflection.
				var direction := eye.project_ray_normal(Vector2(x,y))
				if direction.y<=0.0: continue
				var a := real_mask.get_pixel(x,y).a
				var b := ray_mask.get_pixel(x,y).a
				overlap += minf(a,b)
				real_sum += a
				estimate += b
		var recall := overlap/maxf(1,real_sum)
		var precision := overlap/maxf(1,estimate)
		print("View ",i," actual ",roundi(real_sum)," reflected ",roundi(estimate)," recall %.3f precision %.3f"%[recall,precision])
		if not OS.get_cmdline_user_args().is_empty():
			var dest := OS.get_cmdline_user_args()[0]
			real_mask.save_png(dest.path_join("real%d.png"%i))
			ray_mask.save_png(dest.path_join("ray%d.png"%i))
		if real_sum<300.0 or recall<0.85 or precision<0.82:
			failed = true
			push_error("Bridge silhouette misses geometry in view %d"%i)
	root.remove_child(screen)
	screen.free()
	eye.free()
	road.free()
	quit(int(failed))
