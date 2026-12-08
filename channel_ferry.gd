extends "res://vessel_mesh.gd"
## An island ferry following the outer shipping lane. Port and starboard meet
## at the stem (-X). Every fixture shares the moving hull's coordinate system.
const SEA := -4.05
const EAST := 970.0
const WEST := -370.0
const CHANNEL := 535.0
const RADIUS := 155.0
const SPEED := 4.65
const WHITE := Color("#dcdcd1")
const BLUE := Color("#22556c")
const DARK := Color("#233843")
const TEAK := Color("#886d52")
const OCHRE := Color("#db8a40")
const WINDOW := Color("#5d8793")
const SPAN := 112.0
const EYE_Y := 11.5
# Outside, middle, and far depth slabs in each of four elevations.
const BEAM_EDGES := [12.0,5.4,-5.4,-12.0]
const STEM_EDGES := [49.0,19.5,-19.5,-49.0]
var water: ShaderMaterial

func build(sea_material: ShaderMaterial) -> void:
	water = sea_material
	_begin_surfaces(3)
	_hull()
	_promenade()
	_bridge_deck()
	for i in 3:
		surfaces[i].index()
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://shaders/ferry.gdshader")
		finish.set_shader_parameter("finish",i)
		var piece := Form.put(self,surfaces[i].commit(),Vector3.ZERO,finish)
		piece.name = ["Paintwork","Glass","CabinLights"][i]
		piece.layers = 5
	surfaces.clear()
	place(0.0)

static func course(time: float) -> Transform3D:
	# Two straights linked by constant-radius turns. Position and velocity
	# match at all four joins, including the wrap of the shipping circuit.
	var straight := EAST-WEST
	var bend := PI*RADIUS
	var d := fposmod(17.0+time*SPEED,2.0*(straight+bend))
	var x: float
	var z: float
	var yaw := 0.0
	if d<straight:
		x = EAST-d
		z = CHANNEL
	elif d<straight+bend:
		yaw = (d-straight)/RADIUS
		x = WEST-RADIUS*sin(yaw)
		z = CHANNEL+RADIUS*(1.0-cos(yaw))
	elif d<2.0*straight+bend:
		yaw = PI
		x = WEST+d-straight-bend
		z = CHANNEL+2.0*RADIUS
	else:
		yaw = PI+(d-2.0*straight-bend)/RADIUS
		x = EAST-RADIUS*sin(yaw)
		z = CHANNEL+RADIUS*(1.0-cos(yaw))
	return Transform3D(Basis(Vector3.UP,yaw),Vector3(x,SEA,z))

func place(time: float) -> void:
	transform = course(time)
	var centre := global_position
	var longitudinal := global_basis.x
	water.set_shader_parameter("ferry_pose",Vector4(centre.x,centre.z,longitudinal.x,longitudinal.z))
	# Keep the old wash on the route the stern actually took through a turn.
	var trail := PackedVector2Array()
	for i in 6:
		var earlier := course(time-5.0*i)
		var stern := earlier*Vector3(40.0,0,0)
		trail.append(Vector2(stern.x,stern.z))
	water.set_shader_parameter("ferry_trail",trail)

func _hull() -> void:
	# Loft each waterline separately. The sheer lifts the bow and the blue
	# rubbing strake follows the shoulders all the way to the transom.
	var offsets := [
		Vector3(-46.5,0.12,5.35),Vector3(-42.0,3.8,5.12),Vector3(-34,7.44,4.84),
		Vector3(-23,9.20,4.72),Vector3(18,9.35,4.72),Vector3(32,8.94,4.73),
		Vector3(41,7.68,4.78),Vector3(44,6.45,4.80)]
	var hues := [Color("#8d4a3e"),BLUE,WHITE,BLUE,WHITE]
	for side: float in [-1,1]:
		var last := PackedVector3Array()
		for o: Vector3 in offsets:
			var row := PackedVector3Array()
			for k: Vector3 in [Vector3(-2.2,0.64,-0.5),Vector3(0.2,0.84,-0.2),Vector3(2.6,0.96,0),
					Vector3(o.z-0.64,1,0),Vector3(o.z-0.25,1.005,0),Vector3(o.z,1,0)]:
				row.append(Vector3(o.x+k.z,k.x,side*o.y*k.y))
			if not last.is_empty():
				for j in row.size()-1:
					_face(last[j],row[j],row[j+1],last[j+1],Vector3(0,0,side),hues[j])
				_face(last[-1],row[-1],Vector3(row[-1].x,row[-1].y,0),Vector3(last[-1].x,last[-1].y,0),Vector3.UP,TEAK)
			if o==offsets.back() or o==offsets.front():
				for j in row.size()-1:
					_face(row[j],row[j+1],Vector3(row[j+1].x,row[j+1].y,0),Vector3(row[j].x,row[j].y,0),
						Vector3.RIGHT if o.x>0 else Vector3.LEFT,hues[j])
			last = row
		# Mooring rails on the open foredeck and the vehicle loading apron.
		for x: float in [-41,-38,-35,-32,27,30,33,36,39,42]:
			var width := minf(8.7,lerpf(3.9,8.7,clampf((x+42)/12.0,0,1)))
			if x>32: width -= (x-32)*0.18
			var foot := Vector3(x,4.88,side*width)
			_bar(foot,foot+Vector3.UP*1.1,0.09,0.09,WHITE)
			if x not in [-41,27]:
				var prev_w := width-(1.2 if x<0 and x<=-32 else -0.54 if x>33 else 0.0)
				for height: float in [5.42,5.98]:
					_bar(Vector3(x-3,height,side*prev_w),Vector3(x,height,side*width),0.075,0.075,WHITE)
		for x in range(-27,35,6):
			_box(Vector3(x,3.64,side*9.07),Vector3(1.0,0.37,0.14),DARK)

func _promenade() -> void:
	# Two glazed saloons step back from the open aft deck. Keep the panes
	# behind the mullions and vary the occupied cabins along both decks.
	for deck in 2:
		var y := 4.75+3.12*deck
		var bow := -32.4+deck*1.8
		var stern := 32.4-deck*7.2
		var width := 7.85-0.88*deck
		var mid := 0.5*(bow+stern)
		_section(Vector3(mid,y,0),Vector2(stern-bow,2*width),Vector3(mid,y+2.92,0),Vector2(stern-bow-1.6,2*width-0.45),WHITE)
		_box(Vector3(mid,y+3.03,0),Vector3(stern-bow+1.4,0.24,2.0*width+1.14),WHITE)
		for side: float in [-1,1]:
			var z := side*(width+0.07)
			_box(Vector3(mid,y+1.66,z),Vector3(stern-bow-1.5,1.52,0.10),DARK)
			var bays := floori((stern-bow-3.4)/2.90)
			for i in bays:
				var x := mid+(i-(bays-1)*0.5)*2.90
				var lit := (i+deck*2)%9 not in [0,5]
				var tint := [Color("#ffce93"),Color("#ffe1b3"),Color("#d6c6a9"),Color("#efad70")][(i/3+deck)%4] as Color
				var pane := Vector3(x,y+1.67,z+side*0.077)
				_box(pane,Vector3(2.54,1.19,0.065),tint if lit else WINDOW,LIT if lit else PANE)
				_box(pane+Vector3(0.52,0,side*0.054),Vector3(0.084,1.20,0.06),DARK)
				if lit and i%3!=1:
					_box(pane+Vector3(-0.54,-0.44,side*0.051),Vector3(0.82,0.29,0.055),Color("#57616a"))
				if i%6==4:
					_box(pane+Vector3(0,0.41,side*0.06),Vector3(2.54,0.36,0.07),Color("#baaa94"))
			for x: float in [bow+1,stern-1]:
				_box(Vector3(x,y+1.28,z),Vector3(0.62,2.34,0.12),WHITE)
		for end: float in [bow,stern]:
			var outward := signf(end-mid)
			for i in range(-3,4):
				_box(Vector3(end+outward*0.12,y+1.73,i*1.82),Vector3(0.12,1.14,1.52),WINDOW,PANE)
	# Outboard companionways between the aft landing and boat deck.
	for side: float in [-1,1]:
		var z := side*6.28
		for i in 13:
			_box(Vector3(38.1-i*0.42,4.95+i*0.235,z),Vector3(0.50,0.11,1.34),WHITE)
		for dz: float in [-0.70,0.70]:
			_bar(Vector3(38.2,5.89,z+dz),Vector3(32.9,8.91,z+dz),0.09,0.09,WHITE)

func _bridge_deck() -> void:
	# A forward wheelhouse, single raked funnel and two enclosed lifeboats
	# distinguish the silhouette when the cabin band drops behind the rail.
	_section(Vector3(-16.8,10.96,0),Vector2(13.5,12.0),Vector3(-17.4,13.07,0),Vector2(14.1,12.8),WHITE)
	_section(Vector3(-17.4,13.07,0),Vector2(14.1,12.8),Vector3(-17.78,14.24,0),Vector2(14.8,13.4),WINDOW,PANE)
	_box(Vector3(-17.8,14.36,0),Vector3(15.7,0.24,14.04),WHITE)
	for i in range(-3,4):
		_bar(Vector3(-24.44,13.05,i*1.78),Vector3(-25.2,14.24,i*1.87),0.15,0.14,WHITE)
	for side: float in [-1,1]:
		for i in 5:
			_bar(Vector3(-23+i*2.7,13.05,side*6.43),Vector3(-23.3+i*2.7,14.27,side*6.75),0.13,0.12,WHITE)
		var z := side*5.45
		_section(Vector3(13.1,10.98,z),Vector2(7.7,1.26),Vector3(13.1,11.86,z),Vector2(10.3,2.3),WHITE)
		_section(Vector3(13.1,11.86,z),Vector2(10.3,2.3),Vector3(13.1,12.65,z),Vector2(6.6,1.36),OCHRE)
		for x: float in [9.5,16.9]:
			_bar(Vector3(x,10.95,z-side*1.45),Vector3(x,13.1,z),0.18,0.18,WHITE)
	var stack := Vector3(3.8,10.96,0)
	for pair: Vector3 in [Vector3(0,3.65,0),Vector3(3.65,4.47,1),Vector3(4.47,5.52,2)]:
		var low := stack+Vector3(pair.x*0.40,pair.x,0)
		var high := stack+Vector3(pair.y*0.40,pair.y,0)
		_section(low,Vector2(5.1,3.7),high,Vector2(5.1,3.7),[BLUE,WHITE,DARK][int(pair.z)])
	_post(Vector3(-14.6,14.46,0),6.12,0.23,0.10,WHITE)
	_bar(Vector3(-14.6,17.78,-2.5),Vector3(-14.6,17.78,2.5),0.17,0.15,WHITE)
	_box(Vector3(-14.6,18.43,0),Vector3(0.47,0.23,3.4),WHITE)
	var navigation := Glow.new()
	navigation.add(Vector3(-14.6,20.66,0),Glow.WARM,0.39)
	navigation.add(Vector3(-18.1,14.53,-6.79),Color("#74e0bd"),0.34)
	navigation.add(Vector3(-18.1,14.53,6.79),Glow.RED,0.34)
	for side: float in [-1,1]:
		for x: float in [-28,22]:
			navigation.add(Vector3(x,7.75,side*8.15),Glow.WARM,0.20)
	navigation.mount(self)
