extends RefCounted
## Publish a complete snapshot while earlier draws can still sample the previous one.
var images: Array[ImageTexture] = []
var slot := 0
var material: ShaderMaterial
var parameter: StringName
var pending: Image

func bind(target: ShaderMaterial, name: StringName, samples: Image) -> void:
	pending = null
	images.clear()
	slot = 0
	material = target
	parameter = name
	for i in 3:
		images.append(ImageTexture.create_from_image(samples))
	material.set_shader_parameter(parameter,images[slot])

func publish(samples: Image) -> void:
	if images.is_empty(): return
	pending = samples
	# Several physics ticks can precede one 4K frame. Retain every contact
	# in the CPU image, and advance the GPU ring only for the visible snapshot.
	if Engine.is_in_physics_frame():
		if not RenderingServer.frame_pre_draw.is_connected(_upload):
			RenderingServer.frame_pre_draw.connect(_upload,CONNECT_ONE_SHOT)
	else:
		_upload()

func _upload() -> void:
	if pending==null: return
	slot = (slot+1)%images.size()
	images[slot].update(pending)
	material.set_shader_parameter(parameter,images[slot])
	pending = null
