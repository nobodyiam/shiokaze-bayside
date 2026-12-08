extends "res://tests/windscreen.gd"
## Reuse the windscreen's optical bench and measure the production side panes.
const SideWater = preload("res://side_window_rain.gd")
const Car = preload("res://car.gd")

func _run() -> void:
	var z_mesh: ArrayMesh
	var z_water: SideWater
	for spec in Car.GARAGE:
		var model: Node = spec.model.instantiate()
		var shell := model.find_child("Coachwork",true,false) as MeshInstance3D
		var glazing := ArrayMesh.new()
		for i in shell.mesh.get_surface_count():
			if shell.mesh.surface_get_material(i).resource_name=="Smoked laminated glass":
				glazing.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shell.mesh.surface_get_arrays(i))
				break
		var water := SideWater.new()
		water.fit(glazing)
		check(water.half_width>0.48 and water.normal[0].x< -0.75 and water.normal[1].x>0.75,"both collection surfaces fit "+str(spec.name))
		for k in 4:
			var p := water.sources[k]
			check(signf(p.x)==(-1 if k<2 else 1) and p.y>0.72,"the acoustic centre lies on its side of the cabin")
		if not z_mesh:
			z_mesh = glazing
			z_water = water
		model.free()
	check_drainage(z_water)
	if DisplayServer.get_name()!="headless":
		await side_optics(z_mesh,z_water)
		await side_audio(z_water)
	quit(int(failed))

func check_drainage(w: SideWater) -> void:
	var centre := w.pane_bounds.get_center()
	var dry := w.domain.position.y+w.pane_bounds.size.y*0.52
	var gap := false
	for i in 200:
		var p := Vector2(w.pane_bounds.position.x+w.pane_bounds.size.x*(i+0.5)/200,dry)
		if not w.on_glass(p) and w.on_glass(p+Vector2.RIGHT*0.085) and w.on_glass(p-Vector2.RIGHT*0.085): gap=true
	check(gap,"the physical division between door and quarter light interrupts both water and trails")
	centre.x = 0.21
	check(w.on_glass(centre),"the reference contact is on the left door")
	w.seed_film = false
	var a := w.deposit(centre,0.00072,1.0)
	var b := w.deposit(centre+Vector2.RIGHT*0.06,0.0025,1.0)
	for i in 21: w.flow(DT,0.0,0.0,Vector3.ZERO,Vector2.ZERO,Vector2.ONE)
	check(a.p.distance_to(centre)<0.0001 and b.p.y<centre.y-0.022,"surface tension holds a fine bead while a heavy drop descends at rest")
	var start := b.p
	for i in 18: w.flow(DT,0.0,0.0,Vector3.BACK*48.0,Vector2.ZERO,Vector2.ONE)
	check(b.p.x>start.x+0.085 and b.p.y<start.y and not w.trails.is_empty(),"airflow carries the same drop aft and leaves a draining trail")
	w.reset()
	var count := 0
	for i in 160:
		w.flow(DT,0.8,0.0,Vector3(8,0,38),Vector2.ZERO,Vector2.ONE)
		count+=w.impacts.size()
	check(w.retained.x>0.45 and w.retained.y<0.08 and count>4,"crosswind rain strikes the windward pane independently of the sheltered side")
	var wet := w.retained.x
	for i in 30:
		w.flow(DT,0.0,0.0,Vector3.BACK*43.0,Vector2.ZERO,Vector2.ONE)
		check_silent(w)
	check(w.retained.x>wet*0.94 and w.retained.x<wet,"entering cover stops the rain while water already on the pane drains gradually")
	w.reset()
	for i in 90:
		w.flow(DT,0.0,0.0,Vector3.BACK*38.0,Vector2(0,0.95),Vector2.ONE)
		check_silent(w)
	var unilateral := not w.beads.is_empty()
	for bead in w.beads: unilateral = unilateral and bead.p.y>w.pane_bounds.end.y
	check(unilateral and w.retained.x==0 and w.retained.y>0.3,"quiet wheel spray deposits only on the door entering the cloud")
	w.reset()
	check(w.beads.is_empty() and w.trails.is_empty() and w.retained==Vector2.ZERO,"a new run starts with empty door reservoirs")

func check_silent(w: SideWater) -> void:
	if not w.impacts.is_empty(): check(false,"shelter, runoff and spray must not create airborne impact sounds")

func side_optics(panes: ArrayMesh, water: SideWater) -> void:
	root.content_scale_size = Vector2i(900,600)
	root.size=root.content_scale_size
	var stage := Node3D.new()
	stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	var camera:=Camera3D.new()
	stage.add_child(camera)
	camera.current=true
	camera.near=0.02
	var glass:=MeshInstance3D.new()
	var lens:=ShaderMaterial.new()
	lens.shader=preload("res://shaders/s30_inner_glass.gdshader")
	var chart:=water.domain
	lens.set_shader_parameter("side_chart",Vector4(chart.position.x,chart.position.y,1.0/chart.size.x,1.0/chart.size.y))
	glass.mesh=panes
	glass.material_override=lens
	stage.add_child(glass)
	var back:=board(stage,Vector2(14,12),Color(0.08,0.09,0.12))
	var signboard:=board(stage,Vector2.ONE,Color(0.08,0.96,0.30))
	var array:=panes.surface_get_arrays(0)
	var vertices:PackedVector3Array=array[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=array[Mesh.ARRAY_NORMAL]
	var indices:PackedInt32Array=array[Mesh.ARRAY_INDEX]
	for side:float in [-1,1]:
		var aim:=Vector3(side*0.67,1.02,0.14)
		var distance:=INF
		var at:=Vector3.ZERO
		var n:=Vector3.ZERO
		for i in range(0,indices.size(),3):
			var a:=indices[i]
			var b:=indices[i+1]
			var c:=indices[i+2]
			var tri:Vector3=(vertices[a]+vertices[b]+vertices[c])/3.0
			if tri.x*side<0.4 or absf(normals[a].x)<0.68:continue
			if tri.distance_squared_to(aim)<distance:
				distance=tri.distance_squared_to(aim)
				at=tri
				n=(normals[a]+normals[b]+normals[c]).normalized()
		n *= signf(n.x*side)
		camera.position=Vector3(0.353,1.11,0.384)
		camera.look_at(at)
		camera.rotate_object_local(Vector3.BACK,0.09*side)
		var incoming:Vector3=(at-camera.position).normalized()
		var slope:=Vector2(0.30,-0.10)
		var prism:=Vector3(0,slope.y,slope.x)
		var outside:Vector3=transmitted(transmitted(incoming,n,1/1.333),(n+prism-n*n.dot(prism)).normalized(),1.333)
		back.position=at+incoming*2.35
		back.look_at(camera.position,Vector3.UP,true)
		signboard.position=at+outside*(2.34/incoming.dot(outside))
		signboard.look_at(camera.position,Vector3.UP,true)
		signboard.scale=Vector3.ONE*0.12
		lens.set_shader_parameter("side_drops",uniform_drop(slope))
		var pixel:=Vector2i(camera.unproject_position(at))
		glass.hide()
		await frame()
		var no_water:=root.get_texture().get_image().get_pixelv(pixel)
		glass.show()
		await frame()
		var seen:=root.get_texture().get_image().get_pixelv(pixel)
		print("Door ",side," geometric target ",seen," clear ",no_water)
		check(no_water.g<0.42 and seen.g>0.72 and seen.g>2*seen.r,"roll and head angle preserve the refracted sign's measured location")
	stage.free()
	await process_frame

func side_audio(w: SideWater) -> void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var ear:=Camera3D.new()
	stage.add_child(ear)
	ear.position=Vector3(0.353,1.11,0.384)
	ear.current=true
	var panel:=preload("res://windscreen_sound.gd").new()
	stage.add_child(panel)
	panel.fit_doors(w)
	panel.listen(true)
	var capture:=AudioEffectCapture.new()
	capture.buffer_length=0.65
	var slot:=AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,capture,slot)
	await create_timer(0.12).timeout
	for aim in [0,1,2]:
		var k: int = mini(1,aim)
		if aim==2:
			ear.look_at(w.sources[2])
			await create_timer(0.10).timeout
		var uv:=Vector2(0.28,k+0.55)
		var chart:=w.pane_bounds.position+uv*w.pane_bounds.size
		var hit:=PackedVector4Array([Vector4(chart.x,chart.y,2.4,0.005)])
		capture.clear_buffer()
		panel.door_impacts(hit,Vector2.ONE*6.2)
		await create_timer(0.19).timeout
		var energy:=Vector2.ZERO
		for sample in capture.get_buffer(capture.get_frames_available()): energy+=sample*sample
		print("Door impact ",k," aimed ",aim==2," stereo power ",energy)
		if aim==2:
			check(energy.x>1e-7 and absf(energy.x-energy.y)<0.12*energy.length(),"looking at the point of impact brings the strike to the centre of the stereo image")
		else:
			check(energy[k]>1e-7 and energy[k]>2.0*energy[1-k],"a physical door strike reaches its own side in the rendered stereo mix")
	AudioServer.remove_bus_effect(0,slot)
	stage.free()
	await process_frame
