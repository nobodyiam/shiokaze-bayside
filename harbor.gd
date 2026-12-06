extends "res://track.gd"

const LEFT_ENTRY := 1680.0
const RIGHT_ENTRY := 1980.0
const S_EXIT := 2336.0

func _configure() -> void:
	course_id = "harbor"
	length = 4240.0
	finish_line = 4192.0
	tunnel_start = 1216.0
	tunnel_end = 1680.0
	corner_start = 3016.0
	corner_end = 3744.0

func heading_at(s: float) -> float:
	var bridge := -0.26*smoothstep(480.0,1080.0,s)
	var esses := 1.04*smoothstep(LEFT_ENTRY,1952.0,s)-1.26*smoothstep(RIGHT_ENTRY,S_EXIT,s)
	var approach := 0.38*smoothstep(2450.0,2840.0,s)
	# Two overlapping arcs progressively tighten the radius of the exit ramp.
	var ramp := -0.58*smoothstep(corner_start,3576.0,s)-1.04*smoothstep(3432.0,corner_end,s)
	return bridge+esses+approach+ramp

func section_name(s: float) -> String:
	if s < tunnel_start:
		return "港区大桥"
	if s < tunnel_end:
		return "码头隧道"
	if s < S_EXIT:
		return "码头连续弯"
	if s < corner_end:
		return "港区出口匝道"
	return "集装箱码头直道"

func race_cue(s: float) -> String:
	if s < tunnel_start-180:
		return "港区大桥 · 趁直道加速"
	if s < LEFT_ENTRY-220:
		return "前方隧道 · 留意慢车"
	if s < RIGHT_ENTRY-140:
		return "出口先左后右 · 提前松油"
	if s < S_EXIT:
		return "右弯 · 看准出口再给油"
	if s < corner_start-200:
		return "前方港区匝道"
	if s < corner_end-55:
		return "右弯逐渐收紧 · 留出转向余量"
	return "码头直道 · 全油门冲线"

func _road_signs() -> void:
	_gantry(124,"PORT BRIDGE","港区大桥   ↓   ↓   ↓",false)
	_gantry(tunnel_start-156,"DOCK TUNNEL","码头隧道   ↓   ↓   ↓",false)
	_gantry(LEFT_ENTRY-186,"DOCKS  /  S-BENDS","出口连续弯    ↖  ↗",false)
	_gantry(corner_start-192,"PORT EXIT  09","港区匝道   向右  ↗",false)
	_gantry(finish_line,"PORT FINISH","码头终点   ↓   ↓   ↓",true)
	_chevrons(LEFT_ENTRY,1940,1.0)
	_chevrons(RIGHT_ENTRY,S_EXIT,-1.0)
	_chevrons(3300,corner_end,-1.0)

func _chevrons(start: float, end: float, outside: float) -> void:
	for s in range(int(start)+24,int(end),52):
		var post := frame(s,outside*6.45,1.35)
		Form.box(post,Vector3.ZERO,Vector3(1.5,0.94,0.14),night)
		_sign(post,"❮" if outside>0 else "❯",Vector3(0,0,0.08),96,0.009,Color("#ffd072"))

func _bridge() -> void:
	for s in [344.0,664.0,984.0]:
		_bridge_tower(s)

func _city() -> void:
	# Container stacks and gantry cranes line the quays after the tunnel.
	var paints := [Form.material(Color("#386478")),Form.material(Color("#884c42")),Form.material(Color("#417466"))]
	var crane_paint := Form.material(Color("#b36b39"),0.40,0.55)
	for s in range(1736,4160,88):
		var quay := frame(s,-37.0)
		Form.box(quay,Vector3(0,-3.0,0),Vector3(49,3,91),concrete)
		for stack in 4:
			var count := rng.randi_range(1,3)
			for level in count:
				var box := Form.box(quay,Vector3(stack*4.0,level*2.65-0.15,-5),Vector3(3.8,2.58,15),paints[(level+stack+int(s/88))%3])
				Form.box(box,Vector3(0,0,7.52),Vector3(0.09,2.45,0.07),steel)
	for s in [1900,2240,2570,2900,3240,3590,3950]:
		var crane := frame(s,-40.0)
		for x in [-7.0,7.0]:
			for z in [-3.5,3.5]:
				Form.box(crane,Vector3(x,9,z),Vector3(1.1,22,1.4),crane_paint)
			Form.box(crane,Vector3(x,19.6,0),Vector3(1.3,1.6,8.4),crane_paint)
		Form.box(crane,Vector3(-4,20.5,0),Vector3(37,1.8,2.4),crane_paint)
		Form.box(crane,Vector3(6,24.8,0),Vector3(1.2,9,1.5),crane_paint)
		var stay := Form.box(crane,Vector3(-6.8,25.1,0),Vector3(27,0.26,0.25),chrome)
		stay.rotation.z = 0.31
		Form.box(crane,Vector3(3.0,22,0),Vector3(4,2.1,2.5),steel)
		Form.box(crane,Vector3(-18,16,0),Vector3(0.13,8,0.13),chrome)
		Form.box(crane,Vector3(-18,12,0),Vector3(3.6,0.5,1.2),amber)
		Form.box(crane,Vector3(6,29.5,0),Vector3(0.54,0.4,0.54),red)
