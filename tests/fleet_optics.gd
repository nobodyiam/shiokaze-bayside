extends SceneTree
## GPU regression for a close pass. The rim and tyre see the same full beam.
const Fleet = preload("res://traffic.gd")
const Dipped = preload("res://s30_headlamps.gd")

class Bay extends Node3D:
	var course_id := "test"
	var free_drive := false

var failed := false
var camera := Camera3D.new()
var vehicle := Node3D.new()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		push_error(message)
		failed = true

func frame() -> Image:
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func sample(image:Image, local:Vector3) -> Color:
	return image.get_pixelv(Vector2i(camera.unproject_position(vehicle.to_global(local))))

func ring(image:Image, radius:float) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for i in 90:
		var p := Vector2.from_angle(2.0*PI*i/90.0)*radius
		values.append(sample(image,Vector3(0.912,0.323+p.x,1.46+p.y)).get_luminance())
	values.sort()
	return values

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("A GPU viewport is required for the traffic optics test.")
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1200,520)
	var bay := Bay.new()
	bay.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(bay)
	camera.position = Vector3(0,0.910,0)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.50
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	bay.add_child(camera)
	var source := MeshInstance3D.new()
	bay.add_child(source)
	var lamps := Dipped.new()
	bay.add_child(lamps)
	var traffic := Fleet.new()
	traffic.track = bay
	bay.add_child(traffic)
	traffic.reset(5000)
	traffic.finish.set_shader_parameter("coastal",true)
	bay.add_child(vehicle)
	vehicle.position = Vector3(0,0.02,-8)
	vehicle.rotation.y = -PI/2
	var body := traffic._build(vehicle,1,0)
	body.set_instance_shader_parameter("odometer",Vector4(0,0,0,-8))
	lamps.use(source,true)
	# Measure the wheel materials under the same incident beam in scene light.
	var initial_hdr := root.use_hdr_2d
	root.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var parked := await frame()
	var rubber := ring(parked,0.288)
	var rim := ring(parked,0.224)
	var stopped := ring(parked,0.153)
	body.set_instance_shader_parameter("odometer",Vector4(0,32,0,-8))
	var rolling := ring(await frame(),0.153)
	print("sidewall / lip / parked spoke span / moving span ",rubber[45]," / ",rim[45]," / ",stopped[79]-stopped[10]," / ",rolling[79]-rolling[10])
	check(rubber[45]>0.018 and rubber[80]<0.145 and rim[45]>rubber[45]*2.0 and rim[80]<0.84,
		"under a close dipped beam the bright lip and dark tyre remain distinct")
	check(stopped[79]-stopped[10]>0.088 and rolling[79]-rolling[10]<(stopped[79]-stopped[10])*0.36,
		"the ten van spokes resolve when parked and integrate at highway speed")
	root.use_hdr_2d = initial_hdr
	lamps.use(source,false)
	vehicle.rotation.y = 0
	var rear := await frame()
	var point := Vector3(0.743,1.05,2.50)
	body.set_instance_shader_parameter("braking",1.0)
	var brake := await frame()
	check(sample(brake,point).r>sample(rear,point).r+0.06,"the rear cluster brightens under braking")
	# A bright background should be visible through the aligned windscreens
	# while the opaque headrests remain dark.
	camera.environment.background_color = Color.WHITE
	var through := await frame()
	check(sample(through,Vector3(0.16,1.54,0)).get_luminance() >
		sample(through,Vector3(0.39,1.54,0)).get_luminance()+0.10,
		"the rear window transmits the view between the seat backs")
	await check_road(bay)
	bay.queue_free()
	await process_frame
	quit(1 if failed else 0)

func check_road(bay: Node3D) -> void:
	# The eye, the virtual lamp below the road and its specular return
	# must lie on a single ray. Test both pairs without planar reflection.
	vehicle.hide()
	camera.environment.background_color = Color.BLACK
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 32
	camera.look_at_from_position(Vector3(0,1.35,8),Vector3.ZERO)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded;
#include "res://shaders/wet_optics.gdshaderinc"
#include "res://shaders/fleet_road.gdshaderinc"
uniform float film = 1.0;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec3 light = fleet_sheen(CAMERA_POSITION_WORLD,at,at.x,vec3(0.0),vec2(0.0),0.004,film,dFdx(at.xz),dFdy(at.xz));
	ALBEDO = OUTPUT_IS_SRGB ? mix(12.92*light,1.055*pow(light,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),light)) : light;
}
"""
	var finish := ShaderMaterial.new()
	finish.shader = shader
	var road := PlaneMesh.new()
	road.size = Vector2(14,36)
	Fleet.Form.put(bay,road,Vector3.ZERO,finish)
	var axes := PackedVector4Array()
	var optics := PackedVector4Array()
	var hulls := PackedVector4Array()
	axes.resize(14)
	hulls.resize(14)
	optics.resize(14)
	var tails := PackedVector4Array()
	tails.resize(14)
	var lenses := PackedVector4Array()
	lenses.resize(14)
	lenses[0] = Fleet.LENS[1]
	var rear: Vector3 = Fleet.REAR_OPTIC[1]
	tails[0] = Vector4(rear.x,rear.y+0.02,rear.z,0.0)
	finish.set_shader_parameter("fleet_lens",lenses)
	finish.set_shader_parameter("fleet_tail",tails)
	var lamp: Vector3 = Fleet.OPTIC[1]
	optics[0] = Vector4(-lamp.z,lamp.x,lamp.y+0.02,0)
	finish.set_shader_parameter("fleet_size",1)
	finish.set_shader_parameter("fleet_optics",optics)
	for front: bool in [false,true]:
		axes[0] = Vector4(0,-8,-1 if front else 1,0)
		finish.set_shader_parameter("fleet_frame",axes)
		hulls[0] = Vector4(0.90,2.54,0,0)
		finish.set_shader_parameter("fleet_hull",hulls)
		finish.set_shader_parameter("film",1.0)
		var wet := await frame()
		finish.set_shader_parameter("film",0.0)
		var dry := await frame()
		var pair := true
		var spots: Array[Vector2i] = []
		for side in [-1,1]:
			var height := lamp.y+0.02 if front else rear.y+0.02
			var emitter := Vector3(side*(lamp.x if front else rear.x),-height,-8+(-lamp.z if front else rear.z))
			var hit := camera.position.lerp(emitter,camera.position.y/(camera.position.y+height))
			var spot := Vector2i(camera.unproject_position(hit))
			spots.append(spot)
			var actual := wet.get_pixelv(spot)
			pair = pair and dry.get_pixelv(spot).r<0.01 and actual.r>0.28
			pair = pair and (actual.g>0.51 if front else actual.g<0.06)
		check(pair,"the wet road returns both %s at the reflected lens positions"%("headlamps" if front else "tail lamps"))
		if not front:
			# The same water patch lies outside the wagon's narrow lens but inside
			# a deliberately wider test lens, with identical power and roughness.
			var virtual_lamp := Vector3(rear.x+0.23,-(rear.y+0.02),-8.0+rear.z)
			var ground := camera.position.lerp(virtual_lamp,camera.position.y/(camera.position.y-virtual_lamp.y))
			var shoulder := Vector2i(camera.unproject_position(ground))
			lenses[0].z = 0.82
			finish.set_shader_parameter("film",1.0)
			finish.set_shader_parameter("fleet_lens",lenses)
			var wide := await frame()
			check(wet.get_pixelv(shoulder).r<0.055 and wide.get_pixelv(shoulder).r>0.28,
				"the width of a reflected brake lens follows its emitting surface")
			lenses[0] = Fleet.LENS[1]
			finish.set_shader_parameter("fleet_lens",lenses)
		# Offset the last possible racer between the light and the sheen.
		# Rotate it across both rays, then move it beyond the return.
		finish.set_shader_parameter("film",1.0)
		hulls[0].w = float(1<<13)
		hulls[13] = Vector4(0.86,2.06,0,0)
		finish.set_shader_parameter("fleet_hull",hulls)
		axes[13] = Vector4(-0.9,-2.87,1,0)
		finish.set_shader_parameter("fleet_frame",axes)
		var half := await frame()
		check(half.get_pixelv(spots[0]).r<0.035 and half.get_pixelv(spots[1]).r>0.28,
			"an offset car masks just one of the %s reflections"%("front" if front else "rear"))
		axes[13] = Vector4(-0.9,-2.87,0,1)
		finish.set_shader_parameter("fleet_frame",axes)
		var both := await frame()
		check(both.get_pixelv(spots[0]).r<0.01 and both.get_pixelv(spots[1]).r<0.01,
			"a broadside car masks both lenses")
		axes[13].y = 4.0
		finish.set_shader_parameter("fleet_frame",axes)
		var clear := await frame()
		check(clear.get_pixelv(spots[0]).r>0.28 and clear.get_pixelv(spots[1]).r>0.28,
			"a blocker beyond the reflecting surface no longer shadows it")
	axes[0] = Vector4(0,-8,1,0)
	hulls[0].w = 0.0
	finish.set_shader_parameter("fleet_frame",axes)
	finish.set_shader_parameter("fleet_hull",hulls)
	finish.set_shader_parameter("film",0.38)
	var racer := optics.duplicate()
	for spec in preload("res://car.gd").GARAGE:
		var stop: Vector3 = spec.stop
		lenses[0] = spec.lens
		finish.set_shader_parameter("fleet_lens",lenses)
		tails[0] = Vector4(stop.x,stop.y,stop.z,1.0)
		finish.set_shader_parameter("fleet_tail",tails)
		racer[0] = Vector4(-spec.head.z,spec.head.x,spec.head.y,0.0)
		finish.set_shader_parameter("fleet_optics",racer)
		var coast := await frame()
		racer[0].w = 1.0
		finish.set_shader_parameter("fleet_optics",racer)
		var lit := await frame()
		for side in [-1,1]:
			var reflected := Vector3(side*stop.x,-stop.y,-8.0+stop.z)
			var at := camera.position.lerp(reflected,camera.position.y/(camera.position.y+stop.y))
			var pixel := Vector2i(camera.unproject_position(at))
			var red := coast.get_pixelv(pixel).r
			check(red>0.10 and lit.get_pixelv(pixel).r>1.45*red,
				"braking strengthens the return at the coupe's reflected lens")
	await check_following(bay,axes,hulls,optics)

func check_following(bay: Node3D, axes: PackedVector4Array, hulls: PackedVector4Array, optics: PackedVector4Array) -> void:
	# A vertical sample of the S30 exterior lies inside its own footprint.
	# Subtract that footprint only, keeping intervening traffic in the beam.
	camera.look_at_from_position(Vector3(0,0.68,4),Vector3(0,0.68,0))
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded;
#include "res://shaders/following_beam.gdshaderinc"
uniform bool curve = false;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	if (curve) {
		// Both receivers are inside the parapet. Only the outside
		// lamp's chord crosses it halfway through the bend.
		vec2 ray = vec2(6.5,-43.0);
		vec2 visible = fleet_clearance(0,ray,5.65,ray,43.0-fleet_optics[0].x,fleet_optics[0].y,0);
		ALBEDO = vec3(visible,0);
	} else {
		ALBEDO = following_beam(at,vec3(0,0,1),normalize(CAMERA_POSITION_WORLD-at),vec3(0.5),0.25);
	}
}
"""
	var finish := ShaderMaterial.new()
	finish.shader = shader
	var panel := QuadMesh.new()
	panel.size = Vector2(2,1.8)
	Fleet.Form.put(bay,panel,Vector3(0,0.9,0),finish)
	axes[0] = Vector4(0,10,1,0)
	axes[1] = Vector4(0,-1.96,1,0)
	hulls[0].w = 2
	hulls[1] = Vector4(0.83,2.06,0,0)
	finish.set_shader_parameter("fleet_frame",axes)
	finish.set_shader_parameter("fleet_size",1)
	finish.set_shader_parameter("fleet_optics",optics)
	finish.set_shader_parameter("fleet_hull",hulls)
	var plate := Vector2i(camera.unproject_position(Vector3(0,0.44,0)))
	var roof := Vector2i(camera.unproject_position(Vector3(0,1.45,0)))
	var lit := await frame()
	check(lit.get_pixelv(plate).r>0.20 and lit.get_pixelv(roof).r<0.01,
		"a following beam lights the lower panel below the cutoff without self-shadow")
	hulls[0].w = 2+(1<<13)
	axes[13] = Vector4(0,3.5,1,0)
	finish.set_shader_parameter("fleet_frame",axes)
	finish.set_shader_parameter("fleet_hull",hulls)
	var masked := await frame()
	check(masked.get_pixelv(plate).r<0.01,"an intervening car occludes the following beam on the paint")
	hulls[0].w = 0
	hulls[0].z = 4.65
	finish.set_shader_parameter("fleet_hull",hulls)
	finish.set_shader_parameter("curve",true)
	var around := await frame()
	check(around.get_pixelv(plate).r<0.02 and around.get_pixelv(plate).g>0.98,
		"on a tight bend one ray clips the inside parapet while the other clears it")
