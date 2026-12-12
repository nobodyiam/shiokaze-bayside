extends SubViewport
## A shared tangent-space normal and coverage field for both sides of the pane.
const Rain = preload("res://windscreen_rain.gd")
const SIZE := Vector2i(1280,588)
var domain := Rect2(Rain.LOW,Rain.SPAN)
var scale_px := Vector2(SIZE)/Rain.SPAN
var shapes := MultiMesh.new()
var clean := false
var paint := ShaderMaterial.new()
var buffer := PackedFloat32Array()

func _init() -> void:
	size = SIZE
	disable_3d = true
	transparent_bg = true
	render_target_update_mode = UPDATE_DISABLED
	var sprites := MultiMeshInstance2D.new()
	shapes.transform_format = MultiMesh.TRANSFORM_2D
	shapes.use_custom_data = true
	shapes.use_colors = true
	shapes.mesh = QuadMesh.new()
	shapes.instance_count = Rain.LIMIT+Rain.TRAIL_LIMIT
	shapes.visible_instance_count = 0
	buffer.resize(16*shapes.instance_count)
	sprites.multimesh = shapes
	# The shader follows each drop from its own previous position. Slots
	# are reused after a wipe and must never interpolate between beads.
	sprites.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	paint.shader = preload("res://shaders/windscreen_bead.gdshader")
	sprites.material = paint
	add_child(sprites)

func fit_chart(chart: Rect2) -> void:
	domain = chart
	size = Vector2i((chart.size*Vector2(SIZE)/Rain.SPAN).round())
	scale_px = Vector2(size)/chart.size

func upload(rain: Rain) -> void:
	var count := rain.trails.size()+rain.beads.size()
	if count==0 and clean: return
	clean = count==0
	var k := 0
	for mark in rain.trails:
		var step_m := mark.end-mark.start
		var length_m := maxf(0.0001,step_m.length())
		var width := mark.width*smoothstep(0.0,0.85,mark.remaining/mark.lifetime)
		_write(k,(mark.end+mark.start)*0.5,Vector2.ZERO,step_m/length_m,maxf(0.0001,width),length_m,true)
		k += 16
	for b in rain.beads:
		var speed := b.velocity.length()
		var along := b.velocity/speed if speed>0.001 else Vector2.UP
		# A pinned contact line leaves a narrow tail behind the moving head.
		var stretch := 1.0+minf(1.7,speed*1.9)
		var width := 2.0*b.radius/pow(stretch,0.36)
		var length_m := width*stretch
		var centre := b.p-along*(length_m-width)*0.34
		if b.blade>=0:
			# Water held against the lip stretches along the blade, transverse
			# to the wiping motion. Keep the cross-section under the rubber.
			along = b.edge if b.edge!=Vector2.ZERO else Vector2.RIGHT
			width = minf(0.0026,2.0*b.radius)
			length_m = maxf(width,2.2*b.radius*b.radius/width)
			centre = b.p
		_write(k,centre,b.previous-b.p,along,width,length_m,false)
		k += 16
	shapes.buffer = buffer
	shapes.visible_instance_count = count
	render_target_update_mode = UPDATE_ONCE if clean else UPDATE_ALWAYS

func _write(k: int, centre: Vector2, previous: Vector2, along: Vector2, width: float, length_m: float, trail: bool) -> void:
	var across := Vector2(along.y,-along.x)
	var pixel := (centre-domain.position)*scale_px
	# Pad each optical support for the projected pupil on the raked glass.
	var expanded := Vector2(width,length_m)+Vector2.ONE*0.015
	var x := across*expanded.x*scale_px
	var y := along*expanded.y*scale_px
	buffer[k] = x.x
	buffer[k+1] = y.x
	buffer[k+3] = pixel.x
	buffer[k+4] = x.y
	buffer[k+5] = y.y
	buffer[k+7] = pixel.y
	buffer[k+8] = width/expanded.x
	buffer[k+9] = length_m/expanded.y
	buffer[k+10] = 1.0
	buffer[k+11] = 1.0
	buffer[k+12] = previous.dot(across)/expanded.x
	buffer[k+13] = previous.dot(along)/expanded.y
	var shape := 6.0 if trail else minf(4.0,length_m/width)
	buffer[k+14] = along.x*shape
	buffer[k+15] = along.y*shape

func expose(fraction: float) -> void:
	paint.set_shader_parameter("fraction",fraction)
