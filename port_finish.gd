extends RefCounted
## Display transform for the driving camera and diffuse paint return at the
## position of each car. No GPU jobs or network access are needed at runtime.
const Light = preload("res://assets/harbor/paint_light.gd")
const Harbor = preload("res://harbor.gd")
const STRENGTH := [0.82,0.50,0.70]
var enabled := true
var _curves: Dictionary[int,GradientTexture1D] = {}
var _active := -1

func curve(mode: int, linear_target: bool) -> GradientTexture1D:
	var slot := 2*mode+int(linear_target)
	if _curves.has(slot):
		return _curves[slot]
	var values := PackedColorArray()
	var offsets := PackedFloat32Array()
	for i in 256:
		var x := i/255.0
		# Protect the metered 18% patch and leave the last three exposure
		# stops distinct in headlights. Keep the fitted curve in the shadows.
		var mid := 1.0-0.28*exp(-pow((x-0.46)/0.072,2.0))
		var shoulder := 1.0-0.68*smoothstep(0.79,0.97,x)
		var y: float = x+STRENGTH[mode]*mid*shoulder*Light.GAIN*x*(1.0-x)*(x-Light.PIVOT)*x/(x+0.06)
		# The LUT is applied to the filmic result before the final presentation.
		# On the HDR canvas the texture has to return linear values.
		if linear_target: y = Color(y,0.0,0.0).srgb_to_linear().r
		values.append(Color(y,y,y))
		offsets.append(x)
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = values
	var lut := GradientTexture1D.new()
	lut.use_hdr = true
	lut.width = 1024
	lut.gradient = gradient
	_curves[slot] = lut
	return lut

func grade(environment: Environment, mode: int, linear_target: bool) -> void:
	var slot := 2*mode+int(linear_target) if enabled else -1
	if _active==slot: return
	_active = slot
	environment.adjustment_enabled = enabled
	environment.adjustment_color_correction = curve(mode,linear_target) if enabled else null
	RenderingServer.global_shader_parameter_set(&"port_detail",1.0 if enabled else 0.0)

func clear(environment: Environment) -> void:
	_active = -1
	environment.adjustment_enabled = false
	environment.adjustment_color_correction = null
	RenderingServer.global_shader_parameter_set(&"port_detail",0.0)

# First axis selects the left sample of a pair, second blends toward the
# next sample, third gates the outdoor return under the tunnel ceiling.
func weights(road, station: float) -> Vector3:
	var s := fposmod(station,Harbor.COURSE_LENGTH)
	if not enabled: return Vector3.ZERO
	if s<road.tunnel_start+16.0:
		return Vector3(0,smoothstep(Harbor.BRIDGE_REFLECTION,Harbor.APPROACH_REFLECTION,s),
			1.0-smoothstep(road.tunnel_start,road.tunnel_start+16.0,s))
	if s<=road.tunnel_end-16.0: return Vector3.ZERO
	if s<Harbor.BERTH_REFLECTION:
		return Vector3(2,smoothstep(Harbor.EXIT_REFLECTION,Harbor.BERTH_REFLECTION,s),
			smoothstep(road.tunnel_end-16.0,road.tunnel_end,s))
	# Fade back to the bridge sample before the lap boundary.
	return Vector3(3,smoothstep(Harbor.COURSE_LENGTH-420.0,Harbor.COURSE_LENGTH-60.0,s),1.0)

func illuminate(road, vehicle, station: float) -> void:
	var paint: ShaderMaterial = vehicle.port_paint
	if not paint: return
	var mix_at := weights(road,station)
	var mode: int = road.weather.mode
	var tag := Vector4(mix_at.x,mix_at.y,mix_at.z,mode)
	if tag==vehicle.paint_sample: return
	vehicle.paint_sample = tag
	var idx := int(mix_at.x)
	var a: Array = Light.PROBES[mode][idx]
	var b: Array = Light.PROBES[mode][(idx+1)%4]
	var light := PackedVector3Array()
	# The clear sky already has a strong directional key.
	var weight := mix_at.z*(0.46 if road.weather.sunny else 1.0)
	for i in 6:
		light.append(a[i].lerp(b[i],mix_at.y)*weight)
	paint.set_shader_parameter(&"port_bounce",light)
