extends SceneTree
## GPU checks of the reflected range, optical projection and linear-light filter.
const Mirror = preload("res://wet_reflection.gd")
var stage := Node3D.new()
var camera := Camera3D.new()
var mirror := Mirror.new()
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func photo() -> Image:
	for tick in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func board(z: float, x: float, width: float, color: Color) -> Rect2:
	var target := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(width,2.1,0.04)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	target.material_override = material
	target.mesh = shape
	target.layers = 1
	stage.add_child(target)
	target.position = Vector3(x,1.58,z-0.02)
	return Rect2(x-width/2,0.53,width,2.1)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(901,541)
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	stage.add_child(camera)
	camera.position = Vector3(0,1.7,0)
	camera.look_at(Vector3(0,0.90,-14))
	camera.fov = 54.0
	camera.cull_mask = 2|16
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	stage.add_child(mirror)
	mirror.attach_to(camera,Vector3.ZERO)
	await check_window_pixels()
	var red := board(-12.0,-0.65,1.4,Color.RED)
	var green := board(-27.0,2.75,2.24,Color.LIME)
	# Exercise transmissive objects in the filter reductions as well.
	var glass := MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(0.65,0.98)
	glass.mesh = card
	var tint := StandardMaterial3D.new()
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color = Color(0.08,0.25,1.0,0.62)
	glass.material_override = tint
	stage.add_child(glass)
	glass.position = Vector3(0.56,1.5,-11.8)
	mirror.follow(camera,true)
	await photo()
	var atlas := mirror.get_texture().get_image()
	check_range(atlas,Vector3(-0.65,1.58,-12))
	check_range(atlas,Vector3(2.75,1.58,-27))
	check_pyramid(atlas)
	if mirror.use_hdr_2d:
		await check_lamp_radiance()

	var road := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100,100)
	road.mesh = plane
	road.layers = 2
	stage.add_child(road)
	road.position.z = -40.0
	var water := ShaderMaterial.new()
	water.shader = Shader.new()
	water.shader.code = """shader_type spatial;
		render_mode unshaded,fog_disabled;
		#include "res://shaders/wet_optics.gdshaderinc"
		uniform vec2 tilt;
		uniform vec4 reference = vec4(0,1,0,0);
		void fragment() {
			vec3 n = normalize(mat3(VIEW_MATRIX)*vec3(tilt.x,1.0,tilt.y));
			vec2 slope = vec2(dot(n,TANGENT),dot(n,BINORMAL))/dot(n,NORMAL);
			vec3 world = (INV_VIEW_MATRIX*vec4(VERTEX,1)).xyz;
			vec3 r = wet_radiance(SCREEN_UV,VERTEX,VIEW,mat3(TANGENT,BINORMAL,NORMAL),PROJECTION_MATRIX,slope,0.00001,mat3(VIEW_MATRIX)*reference.xyz,dot(world,reference.xyz)-reference.w);
			ALBEDO = OUTPUT_IS_SRGB ? mix(12.92*r,1.055*pow(r,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),r)) : r;
		}"""
	road.material_override = water
	water.set_shader_parameter("reflected_scene",mirror.get_texture())
	for projection in 4:
		match projection:
			1: camera.rotate_object_local(Vector3.BACK,deg_to_rad(13.0))
			2:
				camera.rotation = Vector3.ZERO
				camera.look_at(Vector3(0,0.62,-10))
				camera.set_orthogonal(5.5,0.05,100.0)
			3:
				camera.set_frustum(0.055,Vector2(0.0025,0.0007),0.05,100.0)
		mirror.follow(camera,true)
		water.set_shader_parameter("wet_color_rows",mirror.color_rows)
		water.set_shader_parameter("mirror_y_scale",mirror.texcoord_scale)
		for tilt in [Vector2.ZERO,Vector2(0.025,-0.009)]:
			water.set_shader_parameter("tilt",tilt)
			check_projection(await photo(),tilt,red,green)
		road.rotation.z = deg_to_rad(5.5)
		road.position.y = 0.38
		var up := road.basis.y
		var bank_tilt := Vector2(up.x,up.z)/up.y
		water.set_shader_parameter("tilt",bank_tilt)
		check_projection(await photo(),bank_tilt,red,green,Plane(up,up.dot(road.position)))
		road.rotation.z = 0.0
		road.position.y = 0.0
		if projection==0:
			road.rotation.x = atan(0.038)
			road.position.y = 1.52
			var grade := Plane(road.basis.y,road.position)
			mirror.follow(camera,true,grade)
			water.set_shader_parameter("reference",Vector4(grade.normal.x,grade.normal.y,grade.normal.z,grade.d))
			water.set_shader_parameter("wet_color_rows",mirror.color_rows)
			water.set_shader_parameter("mirror_y_scale",mirror.texcoord_scale)
			var slope := Vector2(grade.normal.x,grade.normal.z)/grade.normal.y
			water.set_shader_parameter("tilt",slope)
			check_projection(await photo(),slope,red,green,grade)
			road.rotation.x = 0.0
			road.position.y = 0.0
			water.set_shader_parameter("reference",Vector4(0,1,0,0))
	for child in stage.get_children():
		if child is MeshInstance3D and child!=road: child.hide()
	check_pavement_exposure()
	await check_car_shadows(road)
	stage.queue_free()
	await process_frame
	quit(1 if failed else 0)

func check_window_pixels() -> void:
	const Raster = preload("res://port_render_size.gd")
	var prior_size := root.size
	var prior_canvas := root.content_scale_size
	var prior_aspect := root.content_scale_aspect
	root.content_scale_size = Vector2i(1100,640)
	root.size = Vector2i(2560,1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	for aspect in [Window.CONTENT_SCALE_ASPECT_KEEP,Window.CONTENT_SCALE_ASPECT_EXPAND]:
		root.content_scale_aspect = aspect
		var actual := (await photo()).get_size()
		mirror.follow(camera,true)
		var density := roundi(actual.x*0.39)
		check(Raster.pixels(root)==actual and mirror.size.x==density,
			"the wet-road eye samples the actual %s raster at %d pixels across"%[actual,density])
		if aspect==Window.CONTENT_SCALE_ASPECT_EXPAND:
			check(actual==root.size,"the expanded driving view fills the window")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = prior_aspect
	root.content_scale_size = prior_canvas
	root.size = prior_size
	await photo()

# Compare each imported exposure to a direct, periodic line integral of the
# stationary scan. Sample both ends of the tile as well as interior rows.
func check_pavement_exposure() -> void:
	const Harbor = preload("res://harbor.gd")
	var still := Harbor.SHUTTER_SCANS[0].get_image()
	for k in range(1,Harbor.SHUTTER_SCANS.size()):
		var band := Harbor.SHUTTER_SCANS[k].get_image()
		var width: int = Harbor.SCAN_TEXELS[k]
		var error := Vector3.ZERO
		for row: int in [0,1,band.get_height()/2,band.get_height()-1]:
			var centre := (float(row)+0.5)*still.get_height()/band.get_height()
			var first := centre-width*0.5
			for x in range(0,still.get_width(),23):
				var light := 0.0
				var slope := Vector2.ZERO
				var moment := 0.0
				var grain := 0.0
				for y in range(floori(first),ceili(first+width)):
					var weight := (minf(y+1,first+width)-maxf(y,first))/width
					var pixel := still.get_pixel(x,posmod(y,still.get_height()))
					var n := Vector2(pixel.g,pixel.b)*2.0-Vector2.ONE
					var tangent := n/sqrt(maxf(0.01,1.0-n.length_squared()))
					light += weight*pixel.srgb_to_linear().r
					slope += weight*tangent
					moment += weight*tangent.length_squared()
					grain += weight*pow(0.48+0.36*pixel.a,4)
				var result := band.get_pixel(x,row)
				var normal := slope/sqrt(1.0+slope.length_squared())
				var normal_error := (Vector2(result.g,result.b)*2.0-Vector2.ONE-normal).abs()
				var ggx := minf(pow(0.84,4),grain+0.5*pow(0.38,2)*(moment-slope.length_squared()))
				error = error.max(Vector3(absf(result.srgb_to_linear().r-light),
					maxf(normal_error.x,normal_error.y),absf(pow(0.48+0.36*result.a,4)-ggx)))
		check(band.get_width()==still.get_width() and error.x<0.005 and error.y<0.005 and error.z<0.002,
			"road exposure over %d texels retains cross-lane light, normal and roughness (%s)"%[width,error])

func check_lamp_radiance() -> void:
	var emitter := MeshInstance3D.new()
	emitter.mesh = BoxMesh.new()
	emitter.position = Vector3(0,1.58,-9)
	var lamp := ShaderMaterial.new()
	lamp.shader = Shader.new()
	lamp.shader.code = """shader_type spatial;
		render_mode unshaded,fog_disabled;
		void fragment() { ALBEDO = vec3(2.0,0.18,0.018); }"""
	emitter.material_override = lamp
	stage.add_child(emitter)
	await photo()
	var atlas := mirror.get_texture().get_image()
	var pixel := Vector2i(mirror.eye.unproject_position(emitter.position))
	var light := atlas.get_pixelv(pixel)
	check(absf(light.r-2.0)<0.02 and absf(light.g-0.18)<0.004 and absf(light.b-0.018)<0.002,
		"wet mirror retains bright, middle and dark scene radiance before exposure (%s)"%light)
	emitter.queue_free()

func check_range(atlas: Image, point: Vector3) -> void:
	var pixel := mirror.eye.unproject_position(point)
	var size := atlas.get_size()
	var shelf := Vector2(floorf(size.x*0.5),size.y-mirror.color_height)
	var uv := pixel/Vector2(size.x,mirror.color_height)
	var at := Vector2i(uv*shelf)+Vector2i(0,mirror.color_height)
	var col := atlas.get_pixelv(at)
	var digits := ((Vector3(col.r,col.g,col.b)-Vector3.ONE*0.18)*(15.0/0.70)).round()
	var code := digits.dot(Vector3(256,16,1))
	var metres := 0.25*pow(2.0,(code-1.0)*11.0/4094.0)
	var expected := -mirror.eye.to_local(point).z
	check(code>0.0 and absf(expected-metres)<expected*0.015,
		"reflected range at %.1f m agrees with the physical board (%.2f m)"%[expected,metres])

func check_pyramid(atlas: Image) -> void:
	var linear := mirror.use_hdr_2d
	var source := Rect2i(0,0,atlas.get_width(),mirror.color_height)
	var x := atlas.get_width()/2
	for level in 4:
		var step := 4 if level==0 else 2
		var extent := Vector2i((Vector2(source.size)/step).ceil())
		var max_error := 0.0
		var edges := 0
		for y in extent.y:
			for u in extent.x:
				var expected := Color(0,0,0)
				for v in step:
					for k in step:
						var p := source.position+Vector2i(step*u+k,step*y+v).min(source.size-Vector2i.ONE)
						var pixel := atlas.get_pixelv(p)
						expected += pixel if linear else pixel.srgb_to_linear()
				expected /= float(step*step)
				var actual := atlas.get_pixel(x+u,mirror.color_height+y)
				if not linear: actual = actual.srgb_to_linear()
				max_error = maxf(max_error,maxf(absf(actual.r-expected.r),maxf(absf(actual.g-expected.g),absf(actual.b-expected.b))))
				if expected.r>0.03 and expected.r<0.92: edges+=1
		check(edges>0 and max_error<0.012,"wet reflection mip %d preserves bright edges in linear light (max error %.4f)"%[level+2,max_error])
		source = Rect2i(Vector2i(x,mirror.color_height),extent)
		x += extent.x

func check_projection(image: Image, tilt: Vector2, red: Rect2, green: Rect2, pavement := Plane(Vector3.UP,0.0)) -> void:
	var counts := Vector2i.ZERO
	var correct := Vector2i.ZERO
	var n := Vector3(tilt.x,1.0,tilt.y).normalized()
	var inverse := camera.get_camera_projection().inverse()
	var pose := camera.get_camera_transform()
	var visible := Vector2(image.get_size())
	for y in range(image.get_height()/2-32,image.get_height(),2):
		for x in range(0,image.get_width(),2):
			var pixel := Vector2(x+0.5,y+0.5)
			var ndc := (2.0*pixel/visible-Vector2.ONE)*Vector2(1,-1)
			var sample := inverse*Vector4(ndc.x,ndc.y,0,1)
			var at := pose*(Vector3(sample.x,sample.y,sample.z)/sample.w)
			var ortho := camera.projection==Camera3D.PROJECTION_ORTHOGONAL
			var direction := -pose.basis.z if ortho else pose.origin.direction_to(at)
			var origin := camera.project_ray_origin(pixel) if ortho else pose.origin
			var toward := direction.dot(pavement.normal)
			if toward>=-0.001 or pavement.distance_to(origin)<=0.0: continue
			var ground := origin-direction*pavement.distance_to(origin)/toward
			var ray := direction.bounce(n)
			if ray.z>=-0.01: continue
			var color := image.get_pixel(x,y)
			for i in 2:
				var z := -12.0 if i==0 else -27.0
				var distance_m := (z-ground.z)/ray.z
				if distance_m<=0: continue
				var hit := ground+ray*distance_m
				var shape := red if i==0 else green
				if not shape.grow(-0.11).has_point(Vector2(hit.x,hit.y)): continue
				counts[i]+=1
				var lit := color.r>0.69 and color.g<0.26 if i==0 else color.g>0.69 and color.r<0.26
				if lit:
					correct[i]+=1
	print("Water projection ",camera.projection," slope ",tilt," expected / correct ",counts," / ",correct)
	for i in 2:
		check(counts[i]>12 and correct[i]>0.92*counts[i],"water returns board %d at its ray intersection"%i)

func check_car_shadows(road: MeshInstance3D) -> void:
	var probe := ShaderMaterial.new()
	probe.shader = Shader.new()
	probe.shader.code = """shader_type spatial;
		render_mode unshaded,fog_disabled;
		#include "res://shaders/wet_optics.gdshaderinc"
		#include "res://shaders/fleet_visibility.gdshaderinc"
		#include "res://shaders/road_lamps.gdshaderinc"
		varying vec3 point;
		void vertex() { point=(MODEL_MATRIX*vec4(VERTEX,1)).xyz; }
		void fragment() { ALBEDO=vec3(1.0-mast_visibility(point,CAMERA_POSITION_WORLD-point)); }"""
	probe.set_shader_parameter("mast_shapes",preload("res://assets/harbor/mast-silhouettes.png"))
	var poses := PackedVector4Array()
	poses.resize(17)
	poses[0] = Vector4(0,0,1,0)
	probe.set_shader_parameter("fleet_frame",poses.duplicate())
	probe.set_shader_parameter("mast_count",1)
	road.material_override = probe
	road.position = Vector3.ZERO
	camera.set_perspective(59.0,0.05,100.0)
	camera.cull_mask = 1|2
	mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var fleet := preload("res://traffic.gd").new()
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	white.albedo_color = Color.WHITE
	var transparent := white.duplicate() as StandardMaterial3D
	transparent.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	transparent.albedo_color = Color.TRANSPARENT
	var vehicles := {0: preload("res://assets/garage/devil-z.glb"), 5: preload("res://assets/garage/freight.glb"),
		6: preload("res://assets/garage/akashio-mr.glb"), 7: preload("res://assets/garage/umitsubame-r.glb")}
	for model: int in vehicles:
		var scene: PackedScene = vehicles[model]
		var body := scene.instantiate() as Node3D
		stage.add_child(body)
		if model==5:
			var trailer := MeshInstance3D.new()
			trailer.mesh = fleet._cargo_mesh()
			body.add_child(trailer)
		for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			if part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: part.hide()
			for i in part.mesh.get_surface_count():
				var finish := part.get_active_material(i) as StandardMaterial3D
				var glass := finish and finish.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED
				part.set_surface_override_material(i,transparent if glass or "windows" in String(part.name).to_lower() else white)
		poses[0] = Vector4(0.9 if model==0 else 1.04,2.1 if model==0 else 4.0,0,0)
		probe.set_shader_parameter("fleet_hull",poses.duplicate())
		poses[0] = Vector4(0,0,0,model)
		probe.set_shader_parameter("mast_casters",poses.duplicate())
		for eye: Vector3 in [Vector3(4.7,4.938,3.8),Vector3(-6.2,4.938,12.0)]:
			camera.position = eye
			camera.look_at(Vector3(0,0.8,0))
			road.hide()
			body.show()
			var silhouette := await photo()
			body.hide()
			road.show()
			var shadow := await photo()
			var overlap := 0
			var total := 0
			for y in range(0,shadow.get_height(),2):
				for x in range(0,shadow.get_width(),2):
					var actual := silhouette.get_pixel(x,y).r>0.5
					var projected := shadow.get_pixel(x,y).r>0.5
					if actual or projected: total+=1
					if actual and projected: overlap+=1
			var iou := float(overlap)/maxi(total,1)
			check(total>400 and iou>0.89,"lamp shadow of model %d agrees with the rendered vehicle (overlap %.3f)"%[model,iou])
		body.free()
	fleet.free()
