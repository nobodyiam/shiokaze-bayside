extends RefCounted
## Rolling history in asphalt UV metres. Each texel stores both wheel centres,
## the contact time and the absolute road station to disambiguate wrapped cells.
const METRES := 512
const LAP := int(preload("res://harbor_return.gd").LENGTH)
const MAX_RACERS := 5
const RACER_AXLES := 2*MAX_RACERS
const ROWS := RACER_AXLES+3
var stations := Image.create_empty(METRES,ROWS+RACER_AXLES,false,Image.FORMAT_RGBAF)
var texture := preload("res://water_history_texture.gd").new()
var previous: Dictionary[int,Vector4] = {}
var sections: Dictionary[int,Vector4] = {} # left/right contact width and rubber deposition
var rubber_span := Vector2(1e8,-1e8)
var span_dirty := false
var dirty := false

func clear() -> void:
	previous.clear()
	sections.clear()
	rubber_span = Vector2(1e8,-1e8)
	span_dirty = true
	stations.fill(Color(0,0,0,-1000))
	dirty = true
	commit()

func record(axle: int, row: int, contact: Vector3, seconds: float, breadth := Vector2(0.115,0.115), rubber := Vector2.ZERO) -> void:
	# Sample at metre boundaries, independently of speed and frame rate. Only
	# consecutive measurements can join into a track after a teleport or restart.
	var end := Vector4(contact.x,contact.y,seconds,fposmod(contact.z,LAP))
	var start: Vector4 = previous.get(axle,end)
	previous[axle] = end
	var shape := Vector4(breadth.x,breadth.y,rubber.x,rubber.y)
	var prior: Vector4 = sections.get(axle,shape)
	if row<RACER_AXLES:
		sections[axle] = shape
	if end.w-start.w < -0.5*LAP:
		end.w += LAP
	elif end.w-start.w > 0.5*LAP:
		end.w -= LAP
	var travel := end.w-start.w
	if travel==0.0 or absf(travel)>5.0 or seconds-start.z>0.1:
		return
	var step := 1 if travel>0.0 else -1
	var first := floori(start.w)+1 if step>0 else ceili(start.w)-1
	var stop := floori(end.w)+1 if step>0 else ceili(end.w)-1
	for metre in range(first,stop,step):
		var t := (metre-start.w)/travel
		var sample := start.lerp(end,t)
		var section := prior.lerp(shape,t)
		var station := posmod(metre,LAP)
		_store(row,station,sample,section)
		if station==0:
			# The mesh has two UV coordinates at the same physical seam.
			# Preserve linear filtering from both the last and the first metre.
			_store(row,LAP,sample,section)
		dirty = true

func _store(row: int, metre: int, sample: Vector4, section: Vector4) -> void:
	var column := posmod(metre,METRES)
	if row<RACER_AXLES:
		if maxf(section.z,section.w)>0.001 and (metre-1<rubber_span.x or metre+1>rubber_span.y):
			rubber_span = Vector2(minf(rubber_span.x,metre-1),maxf(rubber_span.y,metre+1))
			span_dirty = true
		stations.set_pixel(column,ROWS+row,Color(section.x,section.y,section.z,section.w))
	stations.set_pixel(column,row,Color(sample.x,sample.y,sample.z,metre))

# Average the overlap across the following tyre's contact width. Sample the
# same two metre cells as the asphalt, including their absolute station tags.
func swept_fraction(lateral: float, station: float, half_width: float, seconds: float, reservoir: float, own_front := -1) -> float:
	if half_width<0.001: return 0.0
	if station<0.0 or station>=LAP: station = fposmod(station,LAP)
	var metre := floori(station)
	var blend := station-metre
	var column := posmod(metre,METRES)
	var next := posmod(metre+1,METRES)
	var lane := clampi(roundi(lateral/3.68),-1,1)
	var strongest := 0.0
	# Baseline tyre grip already describes both axles of the following car.
	# Count further drainage from the rival and ambient traffic only.
	var start := own_front if own_front>=0 else 2
	var end := own_front+1 if own_front>=0 else RACER_AXLES+1
	for i in range(start,end):
		var row := i if i<RACER_AXLES else RACER_AXLES+lane+1
		var first := stations.get_pixel(column,row)
		var second := stations.get_pixel(next,row)
		if first.a!=metre or second.a!=metre+1: continue
		var wheel := first.lerp(second,blend)
		var age := seconds-wheel.b
		if age<0.0 or age>=4.0: continue
		var left := absf(lateral-wheel.r)<absf(lateral-wheel.g)
		var swept := 0.124
		if i<RACER_AXLES:
			var width := stations.get_pixel(column,ROWS+row).lerp(stations.get_pixel(next,ROWS+row),blend)
			swept = (width.r if left else width.g)+0.009
		var fill := smoothstep(0.0,lerpf(4.0,1.65,reservoir),age)
		var tread := swept*(1.0-0.55*fill)
		var offset := lateral-(wheel.r if left else wheel.g)
		var overlap := maxf(0.0,minf(offset+half_width,tread)-maxf(offset-half_width,-tread))
		strongest = maxf(strongest,(1.0-fill)*overlap/(2.0*half_width))
	return strongest

func commit() -> void:
	if span_dirty and texture.material:
		texture.material.set_shader_parameter("rubber_span",rubber_span)
		span_dirty = false
	if dirty:
		texture.publish(stations)
		dirty = false
