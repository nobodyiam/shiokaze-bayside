extends SceneTree
## Render the opaque vehicle surfaces seen by low and high roadway lamps.
## Pass an existing directory, then run car_silhouettes.py on the six sheets.
const MODELS := ["devil-z","blackbird","reina-r32","saloon","wagon","freight", "akashio-mr", "umitsubame-r"]
const TILE := 64
const AZIMUTHS := 32
const ELEVATIONS := 8

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		push_error("Pass an existing output directory after --")
		quit(1)
		return
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i.ONE*TILE*2
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	white.albedo_color = Color.WHITE
	var invisible := white.duplicate() as StandardMaterial3D
	invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	invisible.albedo_color = Color.TRANSPARENT
	for model in MODELS:
		var shell := (load("res://assets/garage/"+model+".glb") as PackedScene).instantiate()
		root.add_child(shell)
		if model=="freight":
			var fleet := preload("res://traffic.gd").new()
			var cargo := MeshInstance3D.new()
			cargo.mesh = fleet._cargo_mesh()
			shell.add_child(cargo)
			fleet.free()
		for part: MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
			if part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				part.hide()
				continue
			for i in part.mesh.get_surface_count():
				var finish := part.get_active_material(i) as StandardMaterial3D
				var glass := finish and finish.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED
				part.set_surface_override_material(i,invisible if glass or "windows" in String(part.name).to_lower() else white)
		var truck: bool = model=="freight"
		var centre := Vector3.UP*(1.5 if truck else 0.8)
		camera.set_orthogonal(9.6 if truck else 6.0,0.1,24.0)
		var atlas := Image.create_empty(TILE*AZIMUTHS,TILE*ELEVATIONS,false,Image.FORMAT_L8)
		for j in ELEVATIONS:
			var elevation := deg_to_rad(4.0+86.0*j/(ELEVATIONS-1))
			for i in AZIMUTHS:
				var yaw := TAU*i/AZIMUTHS
				var dir := Vector3(sin(yaw)*cos(elevation),sin(elevation),cos(yaw)*cos(elevation))
				var right := Vector3(cos(yaw),0,-sin(yaw))
				camera.global_transform = Transform3D(Basis(right,dir.cross(right),dir),centre+dir*11.0)
				await process_frame
				await RenderingServer.frame_post_draw
				var tile := root.get_texture().get_image()
				tile.resize(TILE,TILE,Image.INTERPOLATE_LANCZOS)
				tile.convert(Image.FORMAT_L8)
				atlas.blit_rect(tile,Rect2i(0,0,TILE,TILE),Vector2i(i,j)*TILE)
		shell.free()
		if atlas.save_png(args[0].path_join(model+".png"))!=OK:
			push_error("Could not save "+model)
			quit(1)
			return
		print("Captured ",model)
	quit()
