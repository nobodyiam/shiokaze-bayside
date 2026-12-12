extends SceneTree
## Inspect the moving rail service from the playable course, including the
## separate geometry recorded by the reflection shader on paint and glass.
var failed := false
var g
var rail

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		push_error(message)
		failed = true

func _test() -> void:
	g = load("res://game.tscn").instantiate()
	var path := "user://railway-%d.save"%OS.get_process_id()
	g.profiles.path = path
	g.profiles.legacy_path = path+".old"
	root.add_child(g)
	g.set_physics_process(false)
	g.primed_port_modes[Vector3i(g.picked,1,0)] = true
	await g._start_harbor()
	rail = g.track.railway
	var west: float = rail.position_at(0.0)
	var east: float = rail.position_at(rail.DWELL+rail.TRAVEL)
	var maximum_speed := 0.0
	for tick in range(1,ceili(2.0*(rail.TRAVEL+rail.DWELL)*60.0)):
		var now := tick/60.0
		maximum_speed = maxf(maximum_speed,absf(rail.position_at(now)-rail.position_at(now-1.0/60.0))*60.0)
	check(absf(west-rail.WEST)<0.001 and absf(east-rail.EAST)<0.001 and absf(maximum_speed-rail.SPEED)<0.002,
		"the coupled train reaches both sidings without jumping when it changes direction")
	var parked := Vector2(west-rail.wheelsets[-1],east-rail.wheelsets[0])
	check(rail.wheelsets.size()==44 and parked.x>-301.0 and parked.y<301.0,"the four-axle shunter and ten flats stop inside the buffers")
	var envelope := AABB(Vector3(-1.6,rail.Bridge.RAIL-1.6,-308),Vector3(3.2,5.9,616))
	var frame: Transform3D = rail.global_transform.affine_inverse()
	var stored := 0
	var overlaps := 0
	for draw: MultiMeshInstance3D in g.track.find_children("*","MultiMeshInstance3D",true,false):
		if draw.multimesh.mesh!=g.track.yard.box_mesh or rail.is_ancestor_of(draw): continue
		var m := draw.multimesh
		for i in m.instance_count:
			var pose := frame*draw.global_transform*m.get_instance_transform(i)
			stored += 1
			if (pose*m.mesh.get_aabb()).intersects(envelope): overlaps += 1
	check(stored>1500 and overlaps==0,"the rail corridor clears all %d stored cargo boxes"%stored)
	var time_at_bridge: float = rail.DWELL+0.5*rail.RUN_UP-rail.WEST/rail.SPEED
	rail.place(time_at_bridge,rail.STATION,0.0,false)
	check(absf(rail.train.position.z)<0.002,"its locomotive reaches the physical road crossing on the race clock")
	g._restart(g.START)
	check(absf(rail.train.position.z+west)<0.001 and not rail.strike.playing,"restart returns the consist to its western siding and clears rail audio")
	if DisplayServer.get_name()!="headless":
		await _optics(time_at_bridge)
	g.free()
	DirAccess.remove_absolute(path)
	# The audio server releases the exhaust playbacks after the scene.
	if DisplayServer.get_name()!="headless":
		await create_timer(0.42,true,false,true).timeout
	quit(1 if failed else 0)

func _optics(time_at_bridge: float) -> void:
	var gate := SubViewport.new()
	gate.size = Vector2i(128,32)
	gate.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(gate)
	var strip := ColorRect.new()
	strip.size = gate.size
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
	uniform sampler2DArray port_maps : source_color,filter_linear_mipmap,repeat_enable;
	#include "res://shaders/railway_reflection.gdshaderinc"
	void fragment() {
		int i = int(UV.x*4.0);
		float z = i==0 ? 15.6 : 61.8;
		vec3 p = vec3(24.0,1.3,z);
		vec3 target = vec3(1.24,12.58,z);
		if (i>=2) {
			p = vec3(0,1.3,-6.0);
			target = i==2 ? vec3(-1.64,8.08,-6.0) : vec3(4.5,8.08,0.0);
		}
		vec4 hit = railway_reflection(vec4(0.0),p,normalize(target-p),0.05,0.0);
		COLOR=vec4(hit.aaa,1.0);
	}"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("port_maps",g.track.reflection_maps(false))
	mat.set_shader_parameter("railway_frame",Vector4(0,0,1,0))
	strip.material = mat
	gate.add_child(strip)
	rail.place(time_at_bridge,rail.STATION,0,false)
	var present := await _samples(gate)
	rail.place(0.0,rail.STATION,0,false)
	var parked := await _samples(gate)
	print("Optical coverage at a loaded flat, empty flat, deck lamp and clear sky: ",present," | parked ",parked)
	check(present.x>0.90 and parked.x<0.08 and present.y<0.08,"paint reflections follow a loaded wagon and leave the actual empty flat open")
	check(present.z>0.90 and parked.z>0.90 and present.w<0.08,"the reflected soffit covers its physical lamp while a clear ray sees the sky")
	await process_frame
	gate.free()

func _samples(gate: SubViewport) -> Vector4:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := gate.get_texture().get_image()
	var samples := Vector4.ZERO
	for i in 4: samples[i] = image.get_pixel(i*32+16,16).r
	return samples
