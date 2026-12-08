extends "res://vessel_mesh.gd"
## A moored geared freighter. Bow faces -X. The design waterline is at -4.05 m.
const DECK_LAMPS := [Vector3(-18.75,14.95,2.44), Vector3(19.75,14.95,2.44)]
const RAIL_LAMPS := [Vector3(-38,5.22,10.36), Vector3(-6,5.22,10.36),
	Vector3(26,5.22,10.36), Vector3(41,5.39,9.83)]
const PLATE := Color("#d8d1b9")
const FASCIA := Color("#9bada8")
const IRON := Color("#4c5858")
const DECK := Color("#6a645b")
const RED := Color("#945847")
const TACKLE := Color("#394346")
const ENAMEL := Color("#dbc08d")
const GLASS := Color("#30494f")
const ORANGE := Color("#cb6337")
const BULB := Color("#ffd199")

func build() -> void:
	_begin_surfaces(4)
	_hull()
	_holds()
	_deck_crane(-20.0,true,Vector3(-42.5,12.5,-1.7))
	_deck_crane(18.5,false,Vector3(-2.2,24.5,-3.2))
	_accommodation()
	_service_lights()
	var painted := ShaderMaterial.new()
	painted.shader = preload("res://shaders/coaster.gdshader")
	painted.set_shader_parameter("deck",PackedVector3Array(DECK_LAMPS))
	painted.set_shader_parameter("rail",PackedVector3Array(RAIL_LAMPS))
	var glazing := Form.material(Color.WHITE,0.43,0.21)
	var bulbs := Form.material(Color.WHITE,0.04,0.35)
	bulbs.emission_enabled = true
	bulbs.emission = Color("#ffc386")
	bulbs.emission_energy_multiplier = 0.79
	var plated := painted.duplicate() as ShaderMaterial
	plated.set_shader_parameter("hull",true)
	plated.set_shader_parameter("paint",preload("res://assets/harbor/coaster-plating.jpg"))
	for material: StandardMaterial3D in [glazing,bulbs]:
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
	var materials := [painted,glazing,bulbs,plated]
	for i in surfaces.size():
		surfaces[i].index()
		var piece := Form.put(self,surfaces[i].commit(),Vector3.ZERO,materials[i])
		piece.name = ["DeckEquipment","Glazing","Luminaires","ShellPlating"][i]
	surfaces.clear()

func _service_lights() -> void:
	var glare := Glow.new()
	for lamp: Vector3 in DECK_LAMPS:
		glare.add(lamp+Vector3(0,-0.09,0.34),Glow.WARM,0.97)
	for lamp: Vector3 in RAIL_LAMPS:
		var hood := lamp+Vector3.UP*0.15
		_bar(lamp-Vector3(0,0.35,1.46),hood,0.12,0.16,IRON)
		_box(hood,Vector3(0.78,0.22,0.47),IRON)
		_box(lamp,Vector3(0.65,0.10,0.38),BULB,LIT)
		glare.add(lamp+Vector3(0,-0.06,0.20),Glow.WARM,0.56)
	var mast := Vector3(30.62,25.83,-0.76)
	_box(mast,Vector3(0.30,0.25,0.30),PLATE,LIT)
	glare.add(mast+Vector3.BACK*0.18,Glow.COOL,0.54)
	glare.mount(self)

func _hull() -> void:
	# X, half-beam at deck, deck sheer, half-beam at waterline.
	var lines := [Vector4(-62,0.24,7.85,0.12),Vector4(-58.7,2.52,7.51,0.78),
		Vector4(-54,5.08,7.15,2.69),Vector4(-48.4,7.04,6.52,4.96),
		Vector4(-42.8,8.35,6.18,7.24),Vector4(-42.65,8.37,4.22,7.26),
		Vector4(-33,9.07,4.06,8.79),Vector4(-18,9.18,4.0,9.04),
		Vector4(23,9.18,4.0,9.04),Vector4(36,8.98,4.13,8.72),
		Vector4(47,8.18,4.53,7.71),Vector4(53.8,6.92,4.95,6.15),Vector4(57,5.34,5.08,4.44)]
	for side: float in [-1.0,1.0]:
		var last := PackedVector3Array()
		for p: Vector4 in lines:
			var section := PackedVector3Array([Vector3(p.x+0.9,-6.0,side*p.w*0.80),
				Vector3(p.x+0.35,-4.05,side*p.w),Vector3(p.x+0.09,0.68,side*lerpf(p.w,p.y,0.69)),
				Vector3(p.x,p.z,side*p.y),Vector3(p.x,p.z+0.16,0)])
			if not last.is_empty():
				for j in 3:
					_face(last[j],section[j],section[j+1],last[j+1],Vector3(0,0,side),Color.WHITE,SHELL)
				_face(last[3],section[3],section[4],last[4],Vector3.UP,DECK)
				_bar(last[3]+Vector3.UP*0.09,section[3]+Vector3.UP*0.09,0.20,0.19,IRON)
				if p.x<=-42.8 or p.x>=47:
					var height := Vector3.UP*0.94
					_face(last[3],section[3],section[3]+height,last[3]+height,Vector3(0,0,side),FASCIA)
					_bar(last[3]+height,section[3]+height,0.21,0.15,PLATE)
			last = section
		for x in [-38.,-22.,-6.,10.,26.,41.]:
			var edge := 8.91 if x<37.0 else 8.36
			_box(Vector3(x,4.69,side*edge),Vector3(0.13,1.14,0.13),PLATE)
		_bar(Vector3(-40,5.27,side*8.9),Vector3(30,5.27,side*8.96),0.13,0.13,PLATE)
		_bar(Vector3(30,5.27,side*8.96),Vector3(46,5.46,side*8.07),0.13,0.13,PLATE)
		# Stockless anchor below the raised forecastle, with flukes at the crown.
		var eye := Vector3(-54.5,4.15,side*4.83)
		var crown := Vector3(-52.81,1.64,side*5.01)
		_bar(eye,crown,0.50,0.43,TACKLE)
		for point: float in [-0.95,0.95]:
			_bar(crown, crown+Vector3(point,0.59,side*0.33),0.46,0.45,TACKLE)
		var end: Vector4 = lines.back()
		_face(Vector3(end.x,5.08,0),Vector3(end.x,5.08,end.y*side),
			Vector3(end.x+0.35,-4.05,end.w*side),Vector3(end.x+0.35,-4.05,0),Vector3.RIGHT,IRON)
	_face(Vector3(-62,7.85,-0.24),Vector3(-62,7.85,0.24),
		Vector3(-61.65,-4.05,0.12),Vector3(-61.65,-4.05,-0.12),Vector3.LEFT,IRON)
	for x in [-50.0,-46.5]:
		for z in [-2.4,2.4]:
			_post(Vector3(x,7.0,z),0.83,0.54,0.65,IRON)
	_post(Vector3(-53.7,6.98,0),6.30,0.27,0.15,PLATE)
	_box(Vector3(-53.7,11.8,0),Vector3(0.29,0.22,2.68),PLATE)

func _holds() -> void:
	for ends: Vector2 in [Vector2(-41.1,-22.3),Vector2(-16.8,15.4)]:
		var mid := (ends.x+ends.y)*0.5
		var length_m := ends.y-ends.x
		_box(Vector3(mid,4.69,0),Vector3(length_m,1.35,13.3),RED)
		var pairs := roundi(length_m/4.0)
		var pitch := length_m/pairs
		for j in pairs:
			var at := ends.x+(j+0.5)*pitch
			_section(Vector3(at,5.35,0),Vector2(pitch-0.09,13.67),
				Vector3(at,5.71,0),Vector2(pitch-0.26,12.46),Color("#a26851") if j%3!=0 else Color("#95604e"))
			for z: float in [-6.83,6.83]:
				_box(Vector3(at,5.16,z),Vector3(0.63,0.51,0.29),IRON)

func _deck_crane(x: float, parked: bool, tip: Vector3) -> void:
	var base := Vector3(x,4.1,0)
	_post(base,6.5,1.43,1.32,PLATE)
	_post(base+Vector3.UP*6.4,0.56,1.66,1.66,IRON)
	var heel := Vector3(x-0.86,12.07,0.18)
	_section(Vector3(x+0.45,11.1,0),Vector2(3.2,3.8),Vector3(x+0.72,15.5,0),Vector2(2.94,3.4),ENAMEL)
	_box(Vector3(x+2.10,12.02,0),Vector3(1.48,2.29,3.5),FASCIA)
	_box(Vector3(x-0.65,13.71,1.65),Vector3(1.95,2.06,1.50),PLATE)
	_box(Vector3(x-0.65,14.01,2.43),Vector3(1.63,1.02,0.08),GLASS,PANE)
	_box(Vector3(x-0.65,14.80,1.70),Vector3(2.14,0.18,1.72),IRON)
	if parked:
		var rest := heel.lerp(tip,0.86)-Vector3.UP*0.68
		for dz: float in [-0.86,0.86]:
			_bar(Vector3(rest.x,5.75,rest.z+dz),rest+Vector3.BACK*dz*0.58,0.29,0.34,FASCIA)
		_box(rest,Vector3(0.61,0.38,1.69),TACKLE)
	var direction := (tip-heel).normalized()
	# Jib formed from box girders of decreasing depth. Trunnion and sheave heads
	# remain distinct when the jib is viewed in profile from the highway.
	var axes := Basis.looking_at(direction,Vector3.UP)
	var root_mid := heel.lerp(tip,0.30)
	var broad := [Vector2(1.33,1.58),Vector2(1.66,1.83),Vector2(0.76,0.83)]
	var centres := [heel,root_mid,tip]
	for k in 2:
		var a: Vector3 = centres[k]
		var b: Vector3 = centres[k+1]
		var aa: Vector2 = broad[k]*0.5
		var bb: Vector2 = broad[k+1]*0.5
		for sign_side: float in [-1.0,1.0]:
			var u := axes.x*sign_side
			var v := axes.y*sign_side
			_face(a+u*aa.x-axes.y*aa.y,b+u*bb.x-axes.y*bb.y,b+u*bb.x+axes.y*bb.y,a+u*aa.x+axes.y*aa.y,u,ENAMEL)
			_face(a+v*aa.y-axes.x*aa.x,b+v*bb.y-axes.x*bb.x,b+v*bb.y+axes.x*bb.x,a+v*aa.y+axes.x*aa.x,v,ENAMEL)
	var back := Vector3(x+1.29,15.39,-0.75)
	var barrel := back.lerp(root_mid,0.61)
	_bar(back,barrel,0.52,0.57,FASCIA)
	_bar(barrel,root_mid,0.30,0.33,IRON)
	_box(tip,Vector3(1.05,1.15,1.14),IRON)
	var hook := tip-Vector3.UP*(2.5 if parked else 7.5)
	for dz in [-0.32,0.32]:
		_bar(tip+Vector3.BACK*dz,hook+Vector3.BACK*dz,0.10,0.10,TACKLE)
	_box(hook,Vector3(0.85,0.87,0.91),ENAMEL)
	var light: Vector3 = DECK_LAMPS[0 if parked else 1]
	_bar(Vector3(x+1.25,15.0,1.5),light,0.20,0.22,IRON)
	_box(light+Vector3.UP*0.18,Vector3(1.24,0.34,0.71),IRON)
	_box(light,Vector3(1.06,0.17,0.61),BULB,LIT)

func _accommodation() -> void:
	# Stepped accommodation, open side galleries and the aft engine casing.
	_box(Vector3(38.1,6.25,0),Vector3(23.4,3.93,13.62),PLATE)
	_box(Vector3(45.1,9.55,0),Vector3(8.27,3.3,9.28),FASCIA)
	for level in 2:
		var floor_y := 8.16+level*3.13
		var x := 34.0-level*0.46
		_box(Vector3(x,floor_y,0),Vector3(17.3,0.26,15.92),FASCIA)
		_box(Vector3(x+0.23,floor_y+1.54,0),Vector3(13.45,2.85,12.40),PLATE)
		for side: float in [-1.0,1.0]:
			for j in 5:
				var p := Vector3(x-4.9+j*2.39,floor_y+1.78,side*6.23)
				_box(p,Vector3(0.91,0.95,0.12),BULB if (j+2*level)%5==1 else GLASS,LIT if (j+2*level)%5==1 else PANE)
			for j in 5:
				_box(Vector3(x-7.85+3.89*j,floor_y+0.68,side*7.82),Vector3(0.11,1.20,0.12),PLATE)
			_box(Vector3(x,floor_y+1.28,side*7.82),Vector3(16.0,0.12,0.14),PLATE)
			_bar(Vector3(x+7.82,floor_y,side*7.55),Vector3(x+4.62,floor_y+3.1,side*7.55),0.94,0.36,IRON)
	# Out-flared pilothouse glazing with narrow mullions and bridge wings.
	_section(Vector3(32.4,14.36,0),Vector2(14.86,13.95),Vector3(32.09,15.23,0),Vector2(15.47,14.45),PLATE)
	_section(Vector3(32.09,15.23,0),Vector2(15.47,14.45),Vector3(31.82,17.00,0),Vector2(16.01,15.04),GLASS,PANE)
	_box(Vector3(31.76,17.17,0),Vector3(16.79,0.34,16.18),PLATE)
	for side: float in [-1.0,1.0]:
		for j in 7:
			_bar(Vector3(25.15+j*2.23,15.22,side*7.24),Vector3(24.81+j*2.27,17.0,side*7.55),0.16,0.18,PLATE)
		_box(Vector3(29.35,14.29,side*8.13),Vector3(7.7,0.33,4.28),PLATE)
		_box(Vector3(29.35,14.88,side*10.15),Vector3(7.7,1.14,0.22),FASCIA)
		_bar(Vector3(31.5,11.53,side*6.16),Vector3(29.80,14.15,side*9.51),0.39,0.57,PLATE)
	_box(Vector3(32.4,14.15,7.85),Vector3(1.05,0.15,0.68),BULB,LIT)
	for j in 7:
		var z := (j-3)*2.12
		_bar(Vector3(24.33,15.22,z),Vector3(23.78,17.0,z),0.17,0.18,PLATE)
	_section(Vector3(43.7,11.10,-1.25),Vector2(6.7,5.1),Vector3(45.62,19.74,-1.25),Vector2(5.23,4.26),RED)
	_section(Vector3(45.62,19.74,-1.25),Vector2(5.25,4.28),Vector3(45.96,21.14,-1.25),Vector2(5.05,4.13),TACKLE)
	for z in [-2.14,-0.34]:
		_post(Vector3(46.4,21.12,z),0.78,0.57,0.54,TACKLE)
	_rescue_boat()
	_post(Vector3(30.62,17.36,-0.76),6.9,0.39,0.17,PLATE)
	_bar(Vector3(30.62,21.8,-3.6),Vector3(30.62,21.8,2.5),0.19,0.21,PLATE)
	_box(Vector3(30.62,23.12,-0.76),Vector3(0.39,0.38,4.54),FASCIA)
	_post(Vector3(30.62,24.26,-0.76),1.46,0.14,0.10,TACKLE)

func _rescue_boat() -> void:
	# Enclosed lifeboat stowed outboard in two gooseneck davits.
	var prev := PackedVector3Array()
	for row: Vector3 in [Vector3(-4.4,0.14,0.38),Vector3(-3.3,1.08,1.26),Vector3(-1.75,1.27,1.62),
			Vector3(1.72,1.31,1.61),Vector3(3.37,1.03,1.20),Vector3(4.05,0.63,0.80)]:
		var ring := PackedVector3Array()
		var center := Vector3(46.02+row.x,9.40,6.85)
		for angle in 10:
			var a := TAU*angle/10.0
			ring.append(center+Vector3(0,cos(a)*row.z,sin(a)*row.y))
		if prev.size()>0:
			for i in 10:
				var j := (i+1)%10
				_face(prev[i],ring[i],ring[j],prev[j],(ring[i]+ring[j])*0.5-center,ORANGE)
		if prev.is_empty() or row.x>4.0:
			for i in 10:
				_face(ring[i],ring[(i+1)%10],center,center,Vector3.LEFT if prev.is_empty() else Vector3.RIGHT,ORANGE)
		prev = ring
	_box(Vector3(45.78,10.48,7.74),Vector3(2.11,0.50,0.28),TACKLE,PANE)
	for x: float in [42.94,49.12]:
		_bar(Vector3(x,6.09,5.12),Vector3(x+0.28,11.55,5.42),0.47,0.52,PLATE)
		_bar(Vector3(x+0.28,11.55,5.42),Vector3(x,12.05,7.08),0.40,0.46,PLATE)
		_bar(Vector3(x,12.05,7.08),Vector3(x,10.54,7.08),0.13,0.13,TACKLE)
