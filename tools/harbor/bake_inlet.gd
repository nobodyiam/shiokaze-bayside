extends SceneTree
## Capture the actual inlet in depth slices. Packed faces have a one-pixel
## border. The same local frame and extents are used by inlet_water.gdshaderinc.
const LAYER := 1<<18
const WIDTH := 1160
const HEIGHT := 1452
const CENTRE := Vector3(136,24,-40)
const EXTENT := Vector3(288,64,544)

func _initialize() -> void: call_deferred("_bake")

func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]) or DisplayServer.get_name()=="headless":
		push_error("A render device and an output directory are required")
		quit(1)
		return
	var game := preload("res://game.tscn").instantiate()
	game.profiles.path = args[0].path_join("inlet-bake.save")
	game.profiles.legacy_path = game.profiles.path+".old"
	root.add_child(game)
	game._start()
	game.set_physics_process(false)
	game._restart(7540.0)
	game.music.stop()
	game.sound.stop()
	game.sound.set_process(false)
	var inlet := game.harbor_track.get_node("FishingInlet") as Node3D
	for geo: GeometryInstance3D in inlet.find_children("*","GeometryInstance3D",true,false):
		# Billboard glare belongs to the driving lens. Reflect its real fixture.
		if geo is MeshInstance3D: geo.layers |= LAYER
	var capture := SubViewport.new()
	capture.world_3d = root.world_3d
	capture.transparent_bg = true
	capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(capture)
	var eye := Camera3D.new()
	eye.cull_mask = LAYER
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	capture.add_child(eye)
	var section := MeshInstance3D.new()
	section.layers = LAYER
	section.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inlet.add_child(section)
	section.material_override = inlet.finish_material
	var saved := true
	for night: bool in [false,true]:
		game.profiles.current().port_weather = game.Profiles.Weather.NIGHT if night else game.Profiles.Weather.DUSK
		game.harbor_track.set_night(night,game.port_sky.sky_material)
		game._update_camera(1.0,true)
		RenderingServer.global_shader_parameter_set("port_front",Vector4.ZERO)
		var env := game.environment.duplicate() as Environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.glow_enabled = false
		env.fog_enabled = false
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
		eye.environment = env
		var atlas := Image.create_empty(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8)
		for along_x: bool in [true,false]:
			var bins := 12 if along_x else 20
			var tile := Vector2i(544 if along_x else 288,64)
			capture.size = tile*2
			var axis := Vector3.RIGHT if along_x else Vector3.BACK
			var depth := EXTENT.dot(axis)
			var stride := depth/bins
			for from_low: bool in [true,false]:
				var direction := axis if from_low else -axis
				var axes := Basis.looking_at(direction,Vector3.UP)
				for i in bins:
					var centre := CENTRE+axis*((i+0.5)*stride-depth*0.5)
					section.mesh = _cut_through_bank(along_x,centre,-direction)
					eye.global_transform = inlet.global_transform*Transform3D(axes,centre-direction*(stride*0.5+1.0))
					eye.set_orthogonal(EXTENT.y,1.0,stride+1.002)
					eye.force_update_transform()
					capture.render_target_update_mode = SubViewport.UPDATE_ONCE
					await RenderingServer.frame_post_draw
					var photo := capture.get_texture().get_image()
					photo.resize(tile.x,tile.y,Image.INTERPOLATE_BILINEAR)
					var left := (0 if from_low else WIDTH/2)+(0 if along_x else (i%2)*290)
					var top := 66*(i if along_x else 12+i/2)
					atlas.blit_rect(photo,Rect2i(Vector2i.ZERO,tile),Vector2i(left+1,top+1))
		var filename := "inlet-%s.png"%("moon" if night else "dusk")
		saved = saved and atlas.save_png(args[0].path_join(filename))==OK
		print("Saved ",filename)
	capture.free()
	game.free()
	await process_frame
	quit(0 if saved else 1)

# An orthographic clip of the sloping bank sees through its hollow mesh
# from oblique water rays. Close the earth at the survey plane, behind its
# actual visible surface. Boat bays, glazing and tree crowns stay open.
func _cut_through_bank(across: bool, centre: Vector3, normal: Vector3) -> ArrayMesh:
	const Inlet = preload("res://fishing_inlet.gd")
	var line := PackedVector3Array()
	if across:
		for z in range(-302,227,4):
			var row := Inlet._section_at(z)
			var y := -6.8
			for i in range(1,row.size()):
				if centre.x<row[i-1].x or centre.x>row[i].x: continue
				var t := inverse_lerp(row[i-1].x,row[i].x,centre.x)
				y = lerpf(row[i-1].y,row[i].y,t)
				break
			line.append(Vector3(centre.x,y,z))
	else:
		var low := -302.0+4.0*floorf((centre.z+302.0)/4.0)
		var a := Inlet._section_at(low)
		var b := Inlet._section_at(low+4.0)
		for i in a.size():
			line.append(a[i].lerp(b[i],(centre.z-low)/4.0))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,line.size()):
		var a := line[i-1]
		var b := line[i]
		var foot := Vector3(a.x,-7.2,a.z)
		var toe := Vector3(b.x,-7.2,b.z)
		var vertices := [a,b,toe,a,toe,foot] if (b-a).cross(toe-a).dot(normal)<0 else [a,toe,b,a,foot,toe]
		for v: Vector3 in vertices:
			surface.set_normal(Vector3(-0.49,0.86,0.12).normalized())
			surface.set_uv(Vector2(v.z+v.x,-v.y)*0.23)
			surface.set_uv2(Vector2(Inlet.Finish.ROCK,0))
			surface.set_color(Color("#868a6e"))
			surface.add_vertex(v)
	surface.index()
	return surface.commit()
