extends "res://track.gd"

# Photoscan spans 4.04 metres along the road. Each exposure keeps the full
# resolution across the lane, including on the opposite side of a tile seam.
const SCAN_TEXELS := [0, 4, 12, 32, 64, 128, 192, 256]
const SHUTTER_SCANS: Array[Texture2D] = [
	preload("res://assets/harbor/pavement/scan-000.png"),
	preload("res://assets/harbor/pavement/scan-004.png"),
	preload("res://assets/harbor/pavement/scan-012.png"),
	preload("res://assets/harbor/pavement/scan-032.png"),
	preload("res://assets/harbor/pavement/scan-064.png"),
	preload("res://assets/harbor/pavement/scan-128.png"),
	preload("res://assets/harbor/pavement/scan-192.png"),
	preload("res://assets/harbor/pavement/scan-256.png"),
]
var scan_band := -1

const Cutting = preload("res://dock_cutting.gd")
const ReturnRoad = preload("res://harbor_return.gd")
const COURSE_LENGTH := ReturnRoad.LENGTH
const LAP_LINE := 24.0
# The driving eye can see the opposite breakwater and the terminal beyond it.
const BAY_VIEW_DISTANCE := 4200.0
const LEFT_ENTRY := 1680.0
const RIGHT_ENTRY := 1980.0
const S_EXIT := 2336.0
const BRIDGE_REFLECTION := 968.0
const APPROACH_REFLECTION := 1192.0
const EXIT_REFLECTION := 1696.0
const BERTH_REFLECTION := 1756.0
const REFLECTION_HEIGHT := 1.38
var yard := preload("res://container_yard.gd").new()
const Transfer = preload("res://quay_transfer.gd")
var quay_transfer: Transfer
var ferry := preload("res://channel_ferry.gd").new()
var gallery := preload("res://wind_gallery.gd").new()
var railway := preload("res://port_railway.gd").new()
var quay_cranes := preload("res://quay_crane.gd").new()
var pylons := preload("res://bridge_pylon.gd").new()
var cutting_faces: Array[ShaderMaterial]

func _configure() -> void:
	course_id = "harbor"
	is_circuit = true
	fitting_palette = {steel:0,chrome:0,concrete:1,amber:2,cyan:2,night:0,white:0,lime:0,red:0}
	edge_lenses = [Form.material(Color("#eeeada"),0.04,0.30),Form.material(Color("#eba541"),0.04,0.30)]
	for lens in edge_lenses:
		fitting_palette[lens] = 3
	painted_lamp_pools = false
	length = COURSE_LENGTH
	finish_line = 4192.0
	tunnel_start = 1216.0
	tunnel_end = 1680.0
	corner_start = 3016.0
	corner_end = 3744.0

func heading_at(s: float) -> float:
	if s>=ReturnRoad.JOIN and s<=length:
		return ReturnRoad.heading(s)
	if s<0.0 or s>length:
		s = fposmod(s,length)
		if s>=ReturnRoad.JOIN: return ReturnRoad.heading(s)
	var bridge := -0.26*smoothstep(480.0,1080.0,s)
	var esses := 1.04*smoothstep(LEFT_ENTRY,1952.0,s)-1.26*smoothstep(RIGHT_ENTRY,S_EXIT,s)
	var approach := 0.38*smoothstep(2450.0,2840.0,s)
	# Two overlapping arcs progressively tighten the radius of the exit ramp.
	var ramp := -0.58*smoothstep(corner_start,3576.0,s)-1.04*smoothstep(3432.0,corner_end,s)
	return bridge+esses+approach+ramp

func bank_at(s: float) -> float:
	if s<0 or s>=length: s = fposmod(s,length)
	if s>=ReturnRoad.JOIN:
		return clampf(atan(curvature_at(s)*190.0/9.81),-0.07,0.07)
	return crossfall(s)

func curvature_at(s: float) -> float:
	return angle_difference(heading_at(s-2.0),heading_at(s+2.0))/4.0

func point(s: float, x := 0.0, y := 0.0) -> Vector3:
	return super.point(fposmod(s,length) if s<0.0 or s>=length else s,x,y)

const RISE_START := 1680.0
const RISE_END := 2256.0
const CREST_HEIGHT := 6.8

const BRIDGE_END := 1200.0
const BRIDGE_RISE := 18.0
# Start, end and outside shoulder. The arrows and the two colours of
# reflective edge paint must swap sides at the same place.
const TURN_MARKS := [
	Vector3(LEFT_ENTRY,1940,1), Vector3(RIGHT_ENTRY,S_EXIT,-1), Vector3(3300,3744,-1),
	Vector3(4288,4728,-1), Vector3(4880,5152,1), Vector3(5280,5648,-1),
	Vector3(5760,5976,1), Vector3(8240,8436,-1), Vector3(8500,8944,-1)
]

func vertical_profile(s: float) -> Vector3:
	if s<0 or s>=length: s = fposmod(s,length)
	if s>4688.0 and s<5344.0:
		# Enter the first left uphill, then see the long right open below.
		return _rise(s-4688.0,656.0,6.2)
	if s>ReturnRoad.TideBridge.RAMP_START and s<ReturnRoad.TideBridge.RAMP_END:
		return _rise(s-ReturnRoad.TideBridge.RAMP_START,ReturnRoad.TideBridge.RAMP_END-ReturnRoad.TideBridge.RAMP_START,ReturnRoad.TideBridge.DECK_RISE)
	if s>0.0 and s<BRIDGE_END:
		return _rise(s,BRIDGE_END,BRIDGE_RISE)
	if s<=RISE_START or s>=RISE_END: return Vector3.ZERO
	return _rise(s-RISE_START,RISE_END-RISE_START,CREST_HEIGHT)

static func _rise(station: float, span: float, height: float) -> Vector3:
	# Both viaducts meet their approaches at zero grade and zero curvature.
	var k := PI/span
	var a := sin(station*k)
	var b := cos(station*k)
	var grade := 3.0*height*k*a*a*b
	var second := 3.0*height*k*k*a*(2.0*b*b-a*a)
	return Vector3(height*a*a*a,grade,second/pow(1.0+grade*grade,1.5))

static func crossfall(s: float) -> float:
	# Cross level at the portal, then rotate the deck about its centreline.
	# Both easements meet level in the short straight between the bends.
	var left := smoothstep(LEFT_ENTRY+32.0,1796.0,s)*(1.0-smoothstep(1856.0,1968.0,s))
	var right := smoothstep(1968.0,2096.0,s)*(1.0-smoothstep(2196.0,S_EXIT,s))
	return deg_to_rad(5.5)*left-deg_to_rad(4.5)*right

func tyre_grip(spec: Dictionary, speed: float, curvature: float, bank: float, film: float, profile := Vector3.ZERO, air_pressure := 1.0) -> float:
	var normal := (9.81/sqrt(1.0+profile.y*profile.y)+profile.z*speed*speed)*cos(bank)+curvature*speed*speed*sin(bank)
	return (normal+float(spec.get("aero_grip",0.0))*speed*speed*air_pressure+0.16*(spec.grip-4.3))*lerpf(1.11,0.82,film)

func corner_speed_squared(station: float, spec: Dictionary, reserve: float, across: float, profile: Vector3) -> float:
	var bend := curvature_at(station)
	var roll := bank_at(station)
	# The outside lane follows a longer arc around the same turn centre.
	bend /= maxf(0.8,1.0+across*bend*cos(roll))
	var friction := reserve*lerpf(1.11,0.82,weather.road_film(station,self,across))
	var downforce := float(spec.get("aero_grip",0.0))
	var coefficient := absf(bend)*cos(roll)-friction*(bend*sin(roll)+profile.z*cos(roll)+downforce)
	if coefficient<=0.00001: return INF
	var gravity := 9.81/sqrt(1.0+profile.y*profile.y)
	var support: float = friction*(gravity*cos(roll)+0.16*(spec.grip-4.3))+signf(bend)*gravity*sin(roll)
	return support/coefficient

func approach_pace(s: float, spec: Dictionary, reserve: float, decel: float, across := 0.0, horizon := 480.0) -> float:
	# Work back from each upcoming radius at the available braking rate.
	# Solve the same bank, water-film and downforce balance as the player
	# for speed squared, retaining some tyre force for lane changes.
	var squared: float = spec.top*spec.top
	var height := vertical_profile(s).x
	# Fixed road stations give a continuous brake target as the car moves.
	var first := floori(s/24.0)
	for sample_index in range(first,first+ceili(horizon/24.0)+1):
		var station := maxf(s,sample_index*24.0)
		var distance := station-s
		var profile := vertical_profile(station)
		var corner := corner_speed_squared(station,spec,reserve,across,profile)
		var rise := profile.x-height
		squared = minf(squared,corner+2.0*(decel*distance+9.81*rise))
	return sqrt(squared)

func section_name(s: float) -> String:
	if s>=ReturnRoad.LIGHT_ENTRY: return tr("Lighthouse Turn") if s<ReturnRoad.LAST else tr("Home Straight")
	if s>=ReturnRoad.WEST_ENTRY: return tr("West Seawall Bend")
	if s>=ReturnRoad.TideBridge.FIRST and s<=ReturnRoad.TideBridge.LAST: return tr("West Tide Bridge")
	if s>=6970.0 and s<=7380.0: return tr("Outer Headland")
	if s>=ReturnRoad.GALLERY.x and s<ReturnRoad.GALLERY.y: return tr("Wind Gallery")
	if s>=ReturnRoad.KINK.y: return tr("Outer Breakwater")
	if s>=ReturnRoad.SWEEPER.x: return tr("South Chicane")
	if s>=ReturnRoad.CREST.x-96.0: return tr("Seawall Crest")
	if s>=finish_line: return tr("East Seawall Entrance")
	if s < tunnel_start:
		return tr("Harbor Bridge")
	if s < tunnel_end:
		return tr("Dock Tunnel")
	if s < S_EXIT:
		return tr("Quay S-Bends")
	if s < corner_end:
		return tr("Harbor Exit Ramp")
	return tr("Container Quay Straight")

func race_cue(s: float) -> String:
	if s < tunnel_start-180:
		return ""
	if s < tunnel_start:
		return tr("Tunnel ahead · Watch for slow traffic")
	if s < tunnel_end-175:
		return ""
	if s < LEFT_ENTRY:
		return tr("Left at exit · Lift early")
	if s < RIGHT_ENTRY-70:
		return tr("Uphill left · Lift before entry")
	if s < RIGHT_ENTRY+26:
		return tr("Crest · Prepare for a right")
	if s < S_EXIT:
		return tr("Right bend · Sight the exit before accelerating")
	if s < corner_start-200:
		return tr("Harbor ramp ahead")
	if s < railway.STATION+12.0:
		return tr("Right under the rail bridge · Lift before it tightens")
	if s < corner_end-55:
		return tr("Tightening right · Leave room to turn")
	if s>=5152 and s<5280: return tr("Downhill right · Unwind over the crest")
	if s>=5976 and s<6192: return tr("Wind gallery · Pick a gap ahead")
	if s>=8352 and s<8500: return tr("Two rights · Save room for the second")
	return ""

func _road_signs() -> void:
	_gantry(LAP_LINE,"LAP LINE","港区环线   ·   圈数计时",true)
	_gantry(124,"PORT BRIDGE","港区大桥   ↓   ↓   ↓",false)
	_tunnel_boards()
	_gantry(corner_start-192,"PORT EXIT  09","港区匝道   向右  ↗",false)
	_gantry(finish_line,"QUAY LINE","分段计时   ·   直行往外港",true)
	_gantry(4768,"SOUTH REEF","南礁连弯    ↖   ↗",false)
	_gantry(6000,"WIND GALLERY","海风长廊   ↓   ↓   ↓",false)
	_gantry(8144,"WEST LIGHT","西灯台    ↗   ↗",false)
	for turn: Vector3 in TURN_MARKS:
		_chevrons(turn.x,turn.y,turn.z)
	_bend_rail(LEFT_ENTRY,1948.0)

func _tunnel_boards() -> void:
	var bridge := frame(tunnel_start-156.0)
	for side: float in [-1.0,1.0]:
		Form.cyl(bridge,Vector3(side*6.86,3.55,0),0.17,7.10,steel)
		Form.box(bridge,Vector3(side*6.86,0.12,0),Vector3(0.65,0.24,0.69),concrete)
	for height in [6.25,6.98]:
		Form.box(bridge,Vector3(0,height,0),Vector3(14.05,0.13,0.32),steel)
	for i in 12:
		var brace := Form.box(bridge,Vector3(-6.30+i*1.145,6.62,0),Vector3(1.37,0.085,0.13),steel)
		brace.rotation.z = 0.57 if i%2==0 else -0.57
	_board_face(bridge,6.12,Vector2(6.30,1.90),preload("res://assets/harbor/port-tunnel-sign.png"),0.21)

func _board_face(mount: Node3D, y: float, size_m: Vector2, artwork: Texture2D, emission: float) -> void:
	Form.box(mount,Vector3(0,y,0.19),Vector3(size_m.x+0.12,size_m.y+0.12,0.26),night)
	var face := QuadMesh.new()
	face.size = size_m
	var enamel := StandardMaterial3D.new()
	enamel.albedo_texture = artwork
	enamel.emission_enabled = true
	enamel.emission_texture = artwork
	enamel.emission_energy_multiplier = emission
	enamel.roughness = 0.54
	enamel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	Form.put(mount,face,Vector3(0,y,0.326),enamel)

func _chevrons(start: float, end: float, outside: float) -> void:
	for s in range(int(start)+24,int(end),52):
		var mount := frame(s,outside*6.59,1.35)
		# Aim the sheeting at the approaching lane, including on the tightening ramp.
		mount.look_at(to_global(point(s-42.0,0,1.35)),Vector3.UP,true)
		Form.box(mount,Vector3(0,-0.52,-0.105),Vector3(0.082,1.50,0.092),chrome)
		for y: float in [-0.20,0.20]:
			Form.box(mount,Vector3(0,y,-0.044),Vector3(0.85,0.057,0.056),steel)
		var board := _mesh(preload("res://bend_chevron.gd").mesh(outside))
		mount.add_child(board)

func _bend_rail(start: float, end: float) -> void:
	# Pressed W-beam with two crowns and a returned top edge. The galvanized
	# faces pick up separate bands of sky as the rail turns away from the tunnel.
	var profile := PackedVector2Array([Vector2(6.53,0.98),Vector2(6.42,1.00),
		Vector2(6.31,0.92),Vector2(6.32,0.87),Vector2(6.42,0.81),
		Vector2(6.32,0.74),Vector2(6.31,0.69),Vector2(6.44,0.61),Vector2(6.52,0.62)])
	var beam := SurfaceTool.new()
	beam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zinc := Form.material(Color("#8d9599"),0.58,0.37)
	beam.set_material(preload("res://s30_headlamps.gd").finish(zinc))
	var sections: Array[AABB] = []
	for s in range(int(start),int(end),4):
		if (s-int(start))%16==0:
			sections.append(AABB(point(s,6.42,0.81),Vector3.ZERO))
		for j in profile.size()-1:
			var a := profile[j]
			var b := profile[j+1]
			for corner: int in [0,1,2,0,2,3]:
				var station := s+4 if corner>=2 else s
				var p := b if corner==1 or corner==2 else a
				var across := rights[roundi(station/STEP)]
				beam.set_normal((across*(b.y-a.y)+road_basis(station,p.x).y*(a.x-b.x)).normalized())
				var at := point(station,p.x,p.y)
				beam.add_vertex(at)
				sections[-1] = sections[-1].expand(at)
	var rail := _mesh(beam.commit())
	rail.set_meta(&"beam_sections",sections)
	rail.add_to_group("port_lamp_occluder")
	add_child(rail)
	var backing := Form.material(Color("#454743"),0.35,0.59)
	fitting_palette[backing] = 0
	for station in range(int(start)+4,int(end),8):
		var post := frame(station,6.51,0.75)
		post.set_meta(&"road_shutter",true)
		Form.box(post,Vector3.ZERO,Vector3(0.10,0.55,0.13),steel)
		if (station-int(start)-4)%16==0:
			Form.box(post,Vector3(-0.07,0.34,0),Vector3(0.16,0.21,0.08),backing)
			Form.box(post,Vector3(-0.07,0.35,0.047),Vector3(0.095,0.092,0.02),edge_lenses[1])

func _bridge() -> void:
	ReturnRoad.build(self)
	gallery.build(self,ReturnRoad.GALLERY)
	add_child(ferry)
	ferry.build(harbor_water)
	harbor_water.set_shader_parameter("span_geometry",preload("res://assets/harbor/span-water.res"))
	preload("res://quay_viaduct.gd").new().build(self,int(RISE_START),int(RISE_END))
	deck_joints = PackedFloat32Array([344.0,664.0,984.0,tunnel_start-34.0])
	preload("res://quay_viaduct.gd").new().build(self,0,int(BRIDGE_END),Vector2(deck_joints[0]-150.0,deck_joints[2]+150.0))
	for i in deck_joints.size()-1:
		pylons.install(self,deck_joints[i])
	# The road material and the two axle contacts share the same stations.
	pavement.set_shader_parameter("joint_half_widths",preload("res://deck_joint_profile.gd").WIDTH)
	pavement.set_shader_parameter("joint_stations",Vector4(deck_joints[0],deck_joints[1],deck_joints[2],deck_joints[3]))
	var tide_joints := Vector2(ReturnRoad.TideBridge.FIRST,ReturnRoad.TideBridge.LAST)
	deck_joints.append(tide_joints.x)
	deck_joints.append(tide_joints.y)
	pavement.set_shader_parameter("tide_joints",tide_joints)

func _city() -> void:
	var cargo_order := RandomNumberGenerator.new()
	cargo_order.seed = 50224
	for i in 28:
		var station := 1736+88*i
		var quay := Node3D.new()
		add_child(quay)
		quay.basis = Basis(Vector3.UP,heading_at(station))
		quay.position = point(station)-37.0*quay.basis.x
		quay.position.y = 0.0
		var deck := Form.box(quay,Vector3(0,-3.0,0),Vector3(49,3,91),quay_surface)
		deck.layers = 10
		yard.fill_bay(quay,i,cargo_order)
		if i%2==0:
			yard.light_lane(quay)
		if i in [2,5,9,13,17,21,25]:
			var rails := Node3D.new()
			quay.add_child(rails)
			rails.position = Vector3(-2,-1.5,0)
			quay_cranes.install(rails,i in [2,13,21],i<=5)
	add_child(railway)
	railway.build(self)

func _water_material() -> ShaderMaterial:
	harbor_water.shader = preload("res://shaders/dock_water.gdshader")
	bind_bay(harbor_water)
	return harbor_water

static func bind_bay(view: ShaderMaterial) -> void:
	RenderingServer.global_shader_parameter_set("shower_cloud",preload("res://assets/harbor/shower-cloud.png"))
	RenderingServer.global_shader_parameter_set("shower_field",preload("res://harbor_showers.gd").FIELD)
	RenderingServer.global_shader_parameter_set("port_cloud_paths",preload("res://port_sunlight.gd").PATHS)
	view.set_shader_parameter("squall",preload("res://assets/harbor/squall.png"))
	view.set_shader_parameter("dusk",preload("res://assets/harbor/dusk.hdr"))
	view.set_shader_parameter("cloudbank",preload("res://assets/harbor/cloudbank.hdr"))
	view.set_shader_parameter("moonrise",preload("res://assets/harbor/moonrise.hdr"))
	view.set_shader_parameter("ridges",preload("res://assets/harbor/ridges.png"))

var weather := preload("res://port_weather.gd").new()
var pavement: ShaderMaterial
var mirror: SubViewport
var sound_field := preload("res://port_sound_paths.gd").new()
var bore_origin := Vector3.ZERO
var bore_forward := Vector3.FORWARD
var quay_surface := ShaderMaterial.new()
var harbor_water := ShaderMaterial.new()
var lining: ShaderMaterial
var service := preload("res://tunnel_service.gd").new()
var street_stations := PackedFloat32Array()
var street_sides := PackedFloat32Array()
var street_lights: Array[SpotLight3D] = []

func _lamp(s: float, side: float) -> void:
	super._lamp(s,side)
	var index := street_stations.bsearch(s)
	street_stations.insert(index,s)
	street_sides.insert(index,side)

func set_night(enabled: bool, sky: ShaderMaterial) -> void:
	set_weather(weather.Weather.NIGHT if enabled else weather.Weather.DUSK,sky)

func set_weather(mode: int, sky: ShaderMaterial) -> void:
	weather.mode = mode
	var night := weather.after_dark
	RenderingServer.global_shader_parameter_set("port_sunny",weather.sunny)
	pavement.set_shader_parameter("mast_power",1.0 if night else 0.4)
	RenderingServer.global_shader_parameter_set("port_night",night)
	var city := preload("res://assets/harbor/city-moon.png") if night else preload("res://assets/harbor/city-dusk.png")
	for view: ShaderMaterial in [sky,harbor_water]:
		view.set_shader_parameter("after_dark",night)
		view.set_shader_parameter("skyline",city)
	harbor_water.set_shader_parameter("inlet_atlas",preload("res://assets/harbor/inlet-moon.png") if night else preload("res://assets/harbor/inlet-dusk.png"))
	harbor_water.set_shader_parameter("berth_atlas",preload("res://assets/harbor/waterline-moon.png") if night else preload("res://assets/harbor/waterline-dusk.png"))
	harbor_water.set_shader_parameter("ferry_atlas",preload("res://assets/harbor/ferry-moon.png") if night else preload("res://assets/harbor/ferry-dusk.png"))
	RenderingServer.global_shader_parameter_set("portal_light_field",
		preload("res://assets/harbor/portal-moon.png") if night else preload("res://assets/harbor/portal-dusk.png"))
	var key := weather.key_color(0.0).srgb_to_linear()
	RenderingServer.global_shader_parameter_set("portal_direct",Vector3(key.r,key.g,key.b)*weather.key_energy())
	for lamp in street_lights:
		lamp.hide()

func _paint_lanes() -> void:
	# The paint and water share a surface. Integrate two painted spans and
	# one gap together when a pixel covers several dashes near the horizon.
	pavement.set_shader_parameter("dash_pitch",3.0*STEP)

# Four panoramas and the rail profiles share a mipmapped array, leaving the
# glass's screen-color and depth samplers free on Compatibility renderers.
static var coast_maps: Array[Texture2DArray] = [null,null]

static func reflection_maps(night: bool) -> Texture2DArray:
	var slot := int(night)
	if not coast_maps[slot]:
		var sources: Array[Texture2D] = [
			preload("res://assets/harbor/bridge-moon.jpg") if night else preload("res://assets/harbor/bridge-dusk.jpg"),
			preload("res://assets/harbor/berth-moon.jpg") if night else preload("res://assets/harbor/berth-dusk.jpg"),
			preload("res://assets/harbor/approach-moon.jpg") if night else preload("res://assets/harbor/approach-dusk.jpg"),
			preload("res://assets/harbor/exit-moon.jpg") if night else preload("res://assets/harbor/exit-dusk.jpg"),
			preload("res://assets/harbor/rail-moon.png") if night else preload("res://assets/harbor/rail-dusk.png")]
		var images: Array[Image] = []
		for source in sources:
			var plate := source.get_image()
			if plate:
				plate.convert(Image.FORMAT_RGBA8)
			images.append(plate)
		var maps := Texture2DArray.new()
		if images[0] and maps.create_from_images(images)==OK:
			coast_maps[slot] = maps
	return coast_maps[slot]

func coat_material(shader: Shader = preload("res://shaders/dock_clearcoat.gdshader")) -> ShaderMaterial:
	var coat := ShaderMaterial.new()
	coat.shader = shader
	coat.set_shader_parameter("squall",preload("res://assets/harbor/squall.png"))
	coat.set_shader_parameter("sky_openings",preload("res://assets/harbor/open-sky.png"))
	var portal := point(tunnel_start)
	var forward := (point(tunnel_start+1)-portal).normalized()
	coat.set_shader_parameter("portal",portal)
	coat.set_shader_parameter("road_forward",Vector2(forward.x,forward.z))
	coat.set_shader_parameter("tunnel_length",tunnel_end-tunnel_start)
	coat.set_shader_parameter("bend_face",service.finish.get_shader_parameter("led_face"))
	coat.set_shader_parameter("bridge_origin",point(BRIDGE_REFLECTION,0,REFLECTION_HEIGHT))
	coat.set_shader_parameter("pylon_frames",pylons.frames)
	coat.set_shader_parameter("pylon_levels",pylons.levels)
	coat.set_shader_parameter("stay_feet",pylons.anchors)
	coat.set_shader_parameter("stay_heads",Vector4(pylons.HEAD.x,pylons.HEAD.y,pylons.HEAD.z,pylons.HEAD_RISE))
	coat.set_shader_parameter("stay_shape",Vector2(pylons.SAG,pylons.RADIUS))
	coat.set_shader_parameter("berth_origin",point(BERTH_REFLECTION,0,REFLECTION_HEIGHT))
	coat.set_shader_parameter("approach_origin",point(APPROACH_REFLECTION,0,REFLECTION_HEIGHT))
	coat.set_shader_parameter("exit_origin",point(EXIT_REFLECTION,0,REFLECTION_HEIGHT))
	coat.set_shader_parameter("port_maps",reflection_maps(weather.after_dark))
	var rail_pose := railway.transform
	coat.set_shader_parameter("railway_frame",Vector4(rail_pose.origin.x,rail_pose.origin.z,rail_pose.basis.x.x,rail_pose.basis.x.z))
	return coat

func _asphalt_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/dock_asphalt.gdshader")
	material.set_shader_parameter("road_storage",preload("res://road_water.gd").STORAGE)
	material.set_shader_parameter("asphalt_rough",preload("res://assets/harbor/asphalt-rough.jpg"))
	pavement = material
	scan_band = -1
	_expose_scan(0.0)
	material.set_shader_parameter("portals",Vector2(tunnel_start,tunnel_end))
	material.set_shader_parameter("turn_marks",PackedVector3Array(TURN_MARKS))
	material.set_shader_parameter("gallery_span",ReturnRoad.GALLERY)
	return material

var fixture_lights: Array[OmniLight3D] = []

func barrier_surface(s: float, side: float, height: float) -> Vector3:
	s = fposmod(s,length)
	if s>=tunnel_start and s<=tunnel_end:
		return point(s,side*(service.KERB_CENTRE-service.KERB_WIDTH*0.5),height)
	return super.barrier_surface(s,side,height)

func _tunnel() -> void:
	RoadLamps.bind(self,pavement)
	var portal := frame(tunnel_start)
	sound_field.set_frame(portal.global_transform,tunnel_end-tunnel_start)
	cutting_faces = Cutting.new().build(self)
	bore_origin = portal.position
	bore_forward = -portal.basis.z
	var room := Area3D.new()
	room.collision_layer = preload("res://port_reverb.gd").AREA_LAYER
	room.collision_mask = 0
	room.monitoring = false
	room.audio_bus_override = true
	room.audio_bus_name = preload("res://traffic_sound.gd").BUS
	room.reverb_bus_enabled = true
	room.reverb_bus_name = preload("res://port_reverb.gd").SPATIAL_BUS
	room.reverb_bus_amount = 0.60
	room.reverb_bus_uniformity = 0.16
	var volume := CollisionShape3D.new()
	var bore_shape := BoxShape3D.new()
	bore_shape.size = Vector3(14.16,7.2,tunnel_end-tunnel_start)
	volume.shape = bore_shape
	room.add_child(volume)
	portal.add_child(room)
	room.position = Vector3(0,3.3,-bore_shape.size.z*0.5)
	var plate := Form.box(portal,Vector3(0,7.23,0.12),Vector3(3.55,0.59,0.12),steel)
	_sign(plate,"汐風港トンネル",Vector3(0,0,0.074),96,0.0039,Color("#dfdfca"))
	quay_surface.shader = preload("res://shaders/quay_apron.gdshader")
	quay_surface.set_shader_parameter("berth_origin",point(tunnel_end))
	quay_surface.set_shader_parameter("along",Vector2(-portal.basis.z.x,-portal.basis.z.z))
	add_child(weather)
	weather.setup(portal.position,-portal.basis.z,tunnel_end-tunnel_start,pavement)
	var terminal := preload("res://dock_terminal.gd").new()
	terminal.build(portal,tunnel_end-tunnel_start,quay_surface,quay_cranes,yard,sound_field)
	service.build(portal,tunnel_end-tunnel_start)
	quay_transfer = terminal.transfer
	var berth := preload("res://port_berth.gd").new()
	berth.name = "CommercialBerth"
	frame(tunnel_end).add_child(berth)
	berth.build()
	preload("res://berth_reflection.gd").bind(harbor_water,berth,berth.vessel)
	var apron_lamp := terminal.quay_lamp
	berth.water_lamps.append(Vector4(apron_lamp.x,apron_lamp.y,apron_lamp.z,1.0))
	harbor_water.set_shader_parameter("quay_lights",berth.water_lamps)
	lining = terminal.lining
	# Only fixtures bracketing the car need a real specular light.
	for i in 2:
		var light := OmniLight3D.new()
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		light.omni_range = 18.0
		light.light_cull_mask = 2 | RoadLamps.ROAD_LAYER | preload("res://car.gd").VEHICLE_LAYER | preload("res://seated_driver.gd").DRIVER_LAYER
		light.omni_attenuation = 0.78
		light.light_specular = 1.42
		light.hide()
		add_child(light)
		fixture_lights.append(light)
	for i in 3:
		var street := SpotLight3D.new()
		street.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		street.spot_range = 29.0
		street.spot_angle = 65.0
		street.spot_angle_attenuation = 0.72
		street.spot_attenuation = 0.76
		street.light_specular = 1.25
		street.light_cull_mask &= ~RoadLamps.ROAD_LAYER
		street.hide()
		add_child(street)
		street_lights.append(street)

func acoustic_walls(station: float) -> Vector4:
	var entry := station<tunnel_start
	var distance_m := tunnel_start-station if entry else maxf(0.0,station-tunnel_end)
	var left := Cutting.wall_response(distance_m,Cutting.wing_length(entry,-1.0))
	var right := Cutting.wall_response(distance_m,Cutting.wing_length(entry,1.0))
	return Vector4(left.x,right.x,left.y,right.y)

func light_tunnel(s: float) -> void:
	_light_street(s)
	var bay := floori((s-tunnel_start-8.0)/32.0)
	for i in fixture_lights.size():
		var light := fixture_lights[i]
		var index := bay+i
		var station := tunnel_start + 8.0 + index*32.0
		var distance_m := absf(station-s)
		light.visible = station>=tunnel_start and station<tunnel_end and distance_m<18.0
		if light.visible:
			light.position = point(station,0,5.8)
			light.light_color = Color("#ffcf93") if index%4==3 else Color("#d9edff")
			light.light_energy = 1.50 * (1.0-smoothstep(12.0,18.0,distance_m))

func _light_street(s: float) -> void:
	var next := street_stations.bsearch(s)
	for i in street_lights.size():
		var lamp := street_lights[i]
		var index := posmod(next+i-1,street_stations.size())
		var distance_m := absf(wrapf(street_stations[index]-s,-length*0.5,length*0.5))
		lamp.visible = distance_m<80.0
		if lamp.visible:
			var station := street_stations[index]
			var side := street_sides[index]
			lamp.position = point(station,side*RoadLamps.ACROSS,RoadLamps.HEIGHT-0.014)
			lamp.look_at(point(station+2.0,side*2.2,-0.15))
			lamp.light_color = Color("#ffcf99") if side>0.0 else Color("#d3e5eb")
			lamp.light_energy = (5.0 if weather.after_dark else 2.0)*(1.0-smoothstep(58.0,80.0,distance_m))


func _expose_scan(travel_m: float) -> void:
	var width := clampf(travel_m*(1024.0/4.04),0.0,SCAN_TEXELS[-1])
	var band := clampi(SCAN_TEXELS.bsearch(width,false)-1,0,SHUTTER_SCANS.size()-2)
	if band!=scan_band:
		pavement.set_shader_parameter("scan_short",SHUTTER_SCANS[band])
		pavement.set_shader_parameter("scan_long",SHUTTER_SCANS[band+1])
		scan_band = band
	var blend := inverse_lerp(SCAN_TEXELS[band],SCAN_TEXELS[band+1],width)
	pavement.set_shader_parameter("scan_blend",blend)

func expose_road(travel_m: float) -> void:
	_expose_scan(travel_m)
	pavement.set_shader_parameter("travel_m",travel_m)
	lining.set_shader_parameter("travel_m",travel_m)
	service.finish.set_shader_parameter("travel_m",travel_m)
	pylons.sheath.set_shader_parameter("travel_m",travel_m)
	for surface in cutting_faces:
		surface.set_shader_parameter("travel_m",travel_m)
	var fittings: ShaderMaterial = preload("res://static_box_batch.gd").port_finish
	if fittings!=null:
		fittings.set_shader_parameter("travel_m",travel_m)
	var exposed: ShaderMaterial = preload("res://static_box_batch.gd").port_shutter
	if exposed!=null:
		exposed.set_shader_parameter("travel_m",travel_m)

func _mirror_plane(eye: Vector3, hint: float) -> Plane:
	var local := to_local(eye)
	var station := hint
	if station<0.0 or local.distance_squared_to(point(station))>160.0*160.0:
		var closest := INF
		for i in range(0,points.size(),16):
			var gap := local.distance_squared_to(points[i])
			if gap<closest:
				closest = gap
				station = i*STEP
	# Project a trailing chase eye or roadside replay camera onto the road.
	# A level reference in cross-section leaves the shader to trace each bank.
	for i in 2:
		var bearing := heading_at(station)
		var forward := Vector3(-sin(bearing),0,-cos(bearing))
		station = clampf(station+forward.dot(local-point(station)),0.0,length)
	var grade := vertical_profile(station).y
	var angle := heading_at(station)
	var normal := (global_basis*Vector3(grade*sin(angle),1.0,grade*cos(angle))).normalized()
	return Plane(normal,to_global(point(station)))

func reflect_wet_road(camera: Camera3D, station := -1.0) -> void:
	# Keep the viewport texture bound across both portals, including dry frames.
	if mirror==null:
		if DisplayServer.get_name()=="headless":
			return
		mirror = preload("res://wet_reflection.gd").new()
		add_child(mirror)
		mirror.attach_to(camera,to_global(point((LEFT_ENTRY+RIGHT_ENTRY)*0.5)))
		pavement.set_shader_parameter("reflected_scene",mirror.get_texture())
		pavement.set_shader_parameter("has_mirror",true)
	var old_scale: float = mirror.texcoord_scale
	var old_rows: float = mirror.color_rows
	var plane := _mirror_plane(camera.global_position,station)
	mirror.follow(camera,not weather.sunny and _wet_pavement_in_view(camera),plane)
	pavement.set_shader_parameter("wet_reference",Vector4(plane.normal.x,plane.normal.y,plane.normal.z,plane.d))
	if old_rows!=mirror.color_rows:
		pavement.set_shader_parameter("wet_color_rows",mirror.color_rows)
	if old_scale!=mirror.texcoord_scale:
		pavement.set_shader_parameter("mirror_y_scale",mirror.texcoord_scale)

func _wet_pavement_in_view(camera: Camera3D) -> bool:
	# In dock_asphalt the retained film falls below the reflection threshold
	# 80 m after entry and stays there until 56 m before exit. Reflections
	# also fade to zero 202 m from the eye. Use the actual camera's frustum
	# so a wide, reversed or off-course view can still see the wet approach.
	var from_mouth := to_local(camera.global_position)-bore_origin
	var along := from_mouth.dot(bore_forward)
	if along<80.0 or along>tunnel_end-tunnel_start-56.0-202.0:
		return true
	var across := from_mouth.dot(bore_forward.cross(Vector3.UP))
	if absf(across)>7.08 or from_mouth.y<0.0 or from_mouth.y>6.26 or camera.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		return true
	var view := camera.get_viewport().get_visible_rect()
	var axis := global_basis*bore_forward
	for corner: Vector2 in [view.position,Vector2(view.end.x,view.position.y),view.end,Vector2(view.position.x,view.end.y)]:
		if camera.project_ray_normal(corner).dot(axis)<=0.0:
			return true
	return false
