extends SceneTree
## Compare the reflection rays to the visible production stays, then project
## the actual solar and lunar rays onto receivers at asphalt and bonnet height.
const Harbor := preload("res://harbor.gd")
const Sun := preload("res://port_sunlight.gd")
const WIRE := 1<<8
const TARGET := 1<<9
var failed := false
var eye := Camera3D.new()

func _initialize() -> void: call_deferred("_test")
func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func frame() -> Image:
	for tick in 3: await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _test() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,384)
	var road := Harbor.new()
	root.add_child(road)
	road.process_mode = Node.PROCESS_MODE_DISABLED
	var stage := Node3D.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	stage.add_child(eye)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	eye.environment = env
	var towers := get_nodes_in_group("bridge_pylon")
	var shadows: Array[MeshInstance3D] = []
	for tower in towers:
		tower.reparent(stage,true)
		for model in tower.get_children():
			if model is MeshInstance3D and model.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				model.layers = WIRE
				shadows.append(model)
			elif model is MeshInstance3D and model.material_override==road.pylons.sheath:
				model.layers = WIRE
			else:
				model.hide()
	road.hide()
	check(shadows.size()==3,"each tower has a fixed physical shadow caster independent of the viewing camera")
	if shadows.size()!=3:
		quit(1)
		return
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(6,4)
	screen.mesh = quad
	screen.layers = TARGET
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eye.add_child(screen)
	screen.position.z = -1.0
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
		render_mode unshaded, fog_disabled;
		#include "res://shaders/pylon_reflection.gdshaderinc"
		uniform mat4 to_tower;
		uniform int tower;
		uniform float travel;
		void fragment() {
			vec3 p = (to_tower*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
			vec3 r = normalize(mat3(to_tower)*mat3(INV_VIEW_MATRIX)*VERTEX);
			ALBEDO = stay_reflection(vec4(0.0),tower,p,r,travel,0.0,1.0).rgb;
		}
	"""
	var coat := road.coat_material()
	for param in ["stay_feet","stay_heads","stay_shape"]:
		mat.set_shader_parameter(param,coat.get_shader_parameter(param))
	screen.material_override = mat
	eye.fov = 43.0
	for k in 3:
		var mount: Node3D = towers[k]
		eye.global_position = road.point(road.deck_joints[k]-71.0,1.6,1.2)
		eye.look_at(mount.to_global(Vector3(-8.1,14.5,53)),Vector3.UP)
		mat.set_shader_parameter("tower",k)
		mat.set_shader_parameter("to_tower",mount.global_transform.affine_inverse())
		for travel: float in [0.0,0.57]:
			road.pylons.sheath.set_shader_parameter("travel_m",travel)
			mat.set_shader_parameter("travel",travel)
			eye.cull_mask = WIRE
			var direct := await frame()
			eye.cull_mask = TARGET
			var mirrored := await frame()
			var common := 0.0
			var union_power := 0.0
			for y in range(1,mirrored.get_height()-1,2):
				for x in range(1,mirrored.get_width()-1,2):
					var a := direct.get_pixel(x,y).srgb_to_linear().r
					var b := mirrored.get_pixel(x,y).srgb_to_linear().r
					common += minf(a,b)
					union_power += maxf(a,b)
			print("silhouette ",k," travel ",travel," overlap ",common/maxf(0.001,union_power))
			check(union_power>45 and common>0.72*union_power,"the reflected fan follows the real straight or curved anchorage at both shutter distances")
	screen.hide()
	eye.cull_mask = TARGET|WIRE
	var receiver := MeshInstance3D.new()
	receiver.mesh = PlaneMesh.new()
	receiver.mesh.size = Vector2(16,16)
	receiver.layers = TARGET
	stage.add_child(receiver)
	var key := DirectionalLight3D.new()
	key.layers = TARGET|WIRE
	key.shadow_enabled = true
	key.directional_shadow_pancake_size = road.pylons.SHADOW_REACH
	key.directional_shadow_max_distance = 65.0
	stage.add_child(key)
	eye.set_orthogonal(5.0,0.05,80.0)
	var mount: Node3D = towers[1]
	var foot := road.point(road.deck_joints[1]+94.0,-7.38,0.6)
	var head := mount.to_global(Vector3(-8.85,49.60,-1.83))
	var local_span := mount.to_local(head)-mount.to_local(foot)
	for angles: Vector3 in [Sun.SUN,Sun.MOON]:
		key.rotation_degrees = angles
		for h: float in [0.0,1.10]:
			var u := 0.078
			var spine := foot.lerp(head,u)-Vector3.UP*(road.pylons.SAG*local_span.z*local_span.z*0.875*u)
			var ray := key.global_basis.z
			var target := spine-ray*(spine.y-foot.y+0.6-h)/ray.y
			receiver.position = target
			eye.position = target+Vector3.UP*7.0
			eye.look_at(target,Vector3.FORWARD)
			shadows[1].hide()
			var clear := await frame()
			shadows[1].show()
			var shaded := await frame()
			var centre := clear.get_size()/2
			var dry := clear.get_pixelv(centre).r
			var dark := shaded.get_pixelv(centre).r
			var room := absf(clear.get_pixelv(centre+Vector2i(85,65)).r-shaded.get_pixelv(centre+Vector2i(85,65)).r)
			print("ray ",angles.x," height ",h," clear/shade ",dry,"/",dark," adjacent change ",room)
			check(dry>0.13 and dark<dry*0.78 and room<0.05,"the cable intercepts the harbour key at its projected position and leaves nearby pavement lit")
	stage.free()
	road.free()
	quit(int(failed))
