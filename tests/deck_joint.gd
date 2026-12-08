extends SceneTree
## Compare the joint material's exposure with directly integrating the stationary image.
const HEIGHT := 512
const SPAN := 1.6
var failed := false
var material := ShaderMaterial.new()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func image(shutter: float, bolts: bool) -> Image:
	material.set_shader_parameter("shutter",shutter)
	material.set_shader_parameter("bolts",bolts)
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,HEIGHT)
	material.shader = Shader.new()
	material.shader.code = """shader_type canvas_item;
		#include "res://shaders/deck_joint.gdshaderinc"
		uniform float shutter;
		uniform bool bolts;
		void fragment() {
			vec2 p=(UV-0.5)*vec2(0.656,1.6);
			float heads;
			vec4 parts=deck_joint_areas(p,fwidth(p),shutter,heads);
			COLOR=vec4(bolts ? vec3(heads,parts.w,0) : parts.xyz,1);
		}"""
	var chart := ColorRect.new()
	chart.material = material
	chart.size = root.size
	root.add_child(chart)
	for bolts: bool in [false,true]:
		var still := await image(0.0,bolts)
		check(still.get_pixel(252,210).r>0.4 if bolts else still.get_pixel(320,258).r>0.98,
			"the stationary chart resolves the actual %s"%("fastener heads" if bolts else "steel fingers"))
		for shutter in [0.1875,0.625]:
			var moving := await image(shutter,bolts)
			var radius := roundi(0.5*shutter*HEIGHT/SPAN)
			var worst := 0.0
			for x in range(1,chart.size.x,11):
				for y in range(3,HEIGHT,5):
					var sum := Vector3.ZERO
					for j in range(-radius,radius+1):
						var row := y+j
						if row<0 or row>=HEIGHT: continue
						var c := still.get_pixel(x,row)
						sum += Vector3(c.r,c.g,c.b)*(0.5 if absi(j)==radius else 1.0)
					var c := moving.get_pixel(x,y)
					var error := (Vector3(c.r,c.g,c.b)-sum/(2.0*radius)).abs()
					worst = maxf(worst,maxf(error.x,maxf(error.y,error.z)))
			check(worst<0.015,"%.3f m shutter agrees with the stationary %s integral (maximum %.4f)"%
				[shutter,"fastener" if bolts else "plate",worst])
	chart.queue_free()
	await process_frame
	quit(1 if failed else 0)
