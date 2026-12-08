extends SceneTree
## Compare the water's baked silhouettes against the drawn settlement from
## reflected eye positions on the road, at the end of the pier and abeam.
const LAND := 1<<17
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
	var inlet := road.get_node("FishingInlet") as Node3D
	for geo: MeshInstance3D in inlet.find_children("*","MeshInstance3D",true,false): geo.layers |= LAND
	var bank := inlet.get_node("BankAndBoatHouses") as MeshInstance3D
	var body := StaticBody3D.new()
	body.collision_layer = LAND
	body.process_mode = Node.PROCESS_MODE_ALWAYS
	bank.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = bank.mesh.create_trimesh_shape()
	body.add_child(collision)
	await physics_frame
	await physics_frame
	var space := road.get_world_3d().direct_space_state
	var water_ray := PhysicsRayQueryParameters3D.new()
	water_ray.collision_mask = LAND
	water_ray.hit_back_faces = true
	for station in range(7220,7910,4):
		for across: float in [-8.0,-3.3,0.0,3.3,8.0]:
			var pavement := road.to_global(road.point(station,across))
			water_ray.from = pavement+Vector3.UP*64.0
			water_ray.to = pavement-Vector3.UP*0.25
			if not space.intersect_ray(water_ray).is_empty():
				push_error("Shore geometry crosses the road at %.0f m"%station)
				failed=true
				break
	var eye := Camera3D.new()
	root.add_child(eye)
	var screen := MeshInstance3D.new()
	screen.mesh = QuadMesh.new()
	screen.layers = TARGET
	screen.custom_aabb = AABB(-Vector3.ONE*5000.0,Vector3.ONE*10000.0)
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = """shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/span_water.gdshaderinc"
#include "res://shaders/inlet_water.gdshaderinc"
varying vec2 gate;
void vertex() {gate=VERTEX.xy*2.0; POSITION=vec4(gate,1.0,1.0);}
void fragment() {
	vec4 local=INV_PROJECTION_MATRIX*vec4(gate,1,1);
	vec3 dir=normalize(mat3(INV_VIEW_MATRIX)*local.xyz);
	float t=(-4.05-CAMERA_POSITION_WORLD.y)/max(0.00001,dir.y);
	vec3 at=(world_to_inlet*vec4(CAMERA_POSITION_WORLD+t*dir,1)).xyz;
	float depth;
	vec4 result=inlet_reflection(at,dir,false,depth);
	ALBEDO=vec3(1); ALPHA=dir.y>0.0 ? result.a : 0.0;
}"""
	screen.material_override = ink
	root.add_child(screen)
	ink.set_shader_parameter("world_to_inlet",inlet.global_transform.affine_inverse())
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://shaders/port_sky.gdshader")
	var views := [Vector3(-8,-9,325),Vector3(-15,-10,72),Vector3(-40,-17,-260),Vector3(175,-10,-382)]
	for night: bool in [false,true]:
		road.set_night(night,sky)
		var sampled: Texture2D = road.harbor_water.get_shader_parameter("inlet_atlas")
		ink.set_shader_parameter("inlet_atlas",sampled)
		if sampled.get_size()!=Vector2(1160,1452) or not sampled.resource_path.ends_with("moon.png" if night else "dusk.png"): failed=true
		for i in views.size():
			eye.position = inlet.to_global(views[i])
			eye.look_at(inlet.to_global(Vector3(89.0,8.0,clampf(views[i].z-85.0,-150,114))))
			eye.fov=43.0
			eye.cull_mask=LAND
			var actual := await frame()
			eye.cull_mask=TARGET
			var reflected := await frame()
			var intersect:=0.0
			var total:=Vector2.ZERO
			for y in range(2,actual.get_height()-2,2):
				for x in range(2,actual.get_width()-2,2):
					var dir := eye.project_ray_normal(Vector2(x,y))
					if dir.y<=0.0: continue
					# Compare only rays reaching visible water. From above, the
					# projecting hill and quay hide their own submerged footprint.
					var mirror_eye := eye.global_position
					water_ray.from = Vector3(mirror_eye.x,-8.10-mirror_eye.y,mirror_eye.z)
					water_ray.to = mirror_eye+dir*((-4.05-mirror_eye.y)/dir.y)
					if not space.intersect_ray(water_ray).is_empty(): continue
					var a:=actual.get_pixel(x,y).a
					var b:=reflected.get_pixel(x,y).a
					intersect+=minf(a,b)
					total+=Vector2(a,b)
			var recall:=intersect/maxf(1.0,total.x)
			var precision:=intersect/maxf(1.0,total.y)
			print("Inlet view %d %s: coverage %.0f, recall %.3f, precision %.3f"%[i,"moon" if night else "dusk",total.x,recall,precision])
			if total.x<350 or recall<0.86 or precision<0.85: failed=true
	screen.free()
	eye.free()
	road.free()
	if failed: push_error("The reflected shore no longer matches the built inlet")
	quit(int(failed))
