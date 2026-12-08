extends SceneTree
## Run against the exported macOS Metal PCK. A headless export can succeed
## without baking any shaders, even when the preset enables the baker.

func _initialize() -> void:
	var catalog := load("res://addons/port_material_baker/materials.tres")
	var included := {}
	if catalog and catalog.has_meta("materials"):
		for material: ShaderMaterial in catalog.get_meta("materials"):
			if material.shader:
				included[material.shader.resource_path] = true
	var missing := PackedStringArray()
	for file in ResourceLoader.list_directory("res://shaders"):
		var path := "res://shaders".path_join(file)
		if file.get_extension()=="gdshader" and not included.has(path):
			missing.append(file)
	if included.is_empty() or not missing.is_empty():
		push_error("Missing runtime materials in the Metal export: "+str(missing))
		quit(1)
		return
	for group in ["SceneForwardMobileShaderRD","SkyShaderRD","CanvasShaderRD"]:
		var folder := "res://.godot/shader_cache".path_join(group)
		var count := 0
		for variant in DirAccess.get_directories_at(folder):
			var directory := folder.path_join(variant)
			for file in DirAccess.get_files_at(directory):
				if file.ends_with(".metal.cache"):
					var cache := FileAccess.open(directory.path_join(file),FileAccess.READ)
					if cache and cache.get_buffer(4).get_string_from_ascii()=="GDSC":
						count += 1
		if count==0:
			push_error("No baked Metal shaders for "+group)
			quit(1)
			return
		print(group," baked groups ",count)
	print("PASS: Metal export includes ",included.size()," port materials")
	quit()
