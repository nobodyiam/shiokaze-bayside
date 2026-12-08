@tool
extends EditorPlugin

class PortMaterials extends EditorExportPlugin:
	const DIRECTORY := "res://shaders"
	const CATALOG := "res://addons/port_material_baker/materials.tres"

	func _get_name() -> String:
		return "PortMaterials"

	func _begin_customize_resources(_platform: EditorExportPlatform, features: PackedStringArray) -> bool:
		return features.has("port_metal") and features.has("shader_baker") and RenderingServer.get_current_rendering_method()=="mobile"

	func _get_customization_configuration_hash() -> int:
		# The exporter normally watches the catalogue's own modification time.
		# A change to a shader or a shared include must also invalidate its bake.
		var inputs := PackedStringArray()
		for filename in DirAccess.get_files_at(DIRECTORY):
			if filename.get_extension() in ["gdshader","gdshaderinc"]:
				inputs.append(filename+":"+FileAccess.get_sha256(DIRECTORY.path_join(filename)))
		return hash(inputs)

	func _customize_resource(_resource: Resource, path: String) -> Resource:
		if path!=CATALOG:
			return null
		# The native baker visits Material resources. Most port shaders are
		# assigned by script after the driver picks a car and starts a race.
		var materials: Array[Material] = []
		for filename in DirAccess.get_files_at(DIRECTORY):
			if filename.get_extension()=="gdshader":
				var material := ShaderMaterial.new()
				material.shader = load(DIRECTORY.path_join(filename))
				materials.append(material)
		var catalog := Resource.new()
		catalog.set_meta("materials",materials)
		return catalog

var exporter := PortMaterials.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
