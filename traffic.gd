extends Node3D
const Form=preload("res://coupe.gd")
# Route positions, lane (-1/0/1), m/s, type (sedan/van/truck).
# Two adjacent occupied lanes always leave a readable out. No lane changes in this demo.
const SCHEDULE=[
	[89.0,0,15.0,0],[132.0,-1,22.0,1],[176.0,1,25.0,0],
	[267.0,1,24.0,2],[280.0,0,23.0,0],[359.0,-1,34.0,0],
	[465.0,-1,26.0,1],[493.0,1,22.0,0],[546.0,0,27.0,2],
	[648.0,0,17.0,0],[674.0,-1,21.0,1],[798.0,1,33.0,0],
	[905.0,1,22.0,1],[948.0,0,25.0,1],[1060.0,-1,29.0,0],
	[1142.0,0,20.0,2],[1185.0,-1,29.0,0],[1278.0,1,26.0,0],
	[1407.0,1,22.0,2],[1429.0,0,29.0,0],[1510.0,-1,31.0,1],
	[1613.0,0,24.0,0],[1705.0,1,28.0,0],[1766.0,-1,25.0,1],
	[1894.0,0,24.0,0],[1948.0,1,28.0,2],[2070.0,1,22.0,0],
	[2084.0,-1,23.0,0],[2160.0,0,28.0,1]
]
# Chase traffic starts together at race time zero, independently of either driver.
# The box truck in the right lane reaches the tunnel alongside the rival.
const CHASE_SCHEDULE = [
	[150,-1,31,0], [218,0,36,1], [452,-1,37,0], [630,0,35,0],
	[835,-1,31,1], [1000,-1,30,0], [1030,0,37,0], [1350,1,44,2],
	[1720,0,34,1],
	[2250,-1,46,0], [2430,-1,38,1], [3010,1,32,0]
]
const HARBOR_SCHEDULE = [
	[170,0,32,1], [320,-1,30,0], [595,1,31,2], [840,0,40,0],
	[1050,1,36,0], [1260,-1,37,1], [1490,0,32,2], [1850,1,40,0],
	[2220,-1,34,1], [2480,0,37,0], [2790,1,35,1], [3020,-1,39,0]
]
var schedule: Array = SCHEDULE
var track:Node3D
var cursor:=0
var active:Array[Dictionary]=[]
var paint_palette=[Color("#76889d"),Color("#c1bfba"),Color("#5e7891"),Color("#765468"),Color("#847e71"),Color("#404e66")]
var dark:=Form.material(Color("#131923"),0.17,0.51)
var glass:=Form.material(Color("#253645"),0.66,0.26)
var lamp:=Form.material(Color("#ff3948"),0.0,0.43,1.1)
var high:=Form.material(Color("#c8ddeb"),0.10,0.48,0.78)
var trim:=Form.material(Color("#a9b5b9"),0.49,0.45)
var truck:=Form.material(Color("#677785"),0.16,0.47)
var decal:ShaderMaterial

func _ready()->void:
	decal=ShaderMaterial.new()
	decal.shader=preload("res://shaders/contact.gdshader")

func reset(start:float, chase:bool=false)->void:
	schedule = CHASE_SCHEDULE if chase else SCHEDULE
	if track.course_id == "harbor":
		schedule = HARBOR_SCHEDULE
	for row in active:
		row["node"].queue_free()
	active.clear()
	cursor=0
	while cursor<schedule.size() and float(schedule[cursor][0])<start-20.0:
		cursor+=1
	_spawn_until(INF if chase else start)

func _spawn_until(s:float)->void:
	while cursor<schedule.size() and float(schedule[cursor][0])-s<197.0:
		var r:Array=schedule[cursor]
		var car:=Node3D.new()
		add_child(car)
		_build(car,int(r[3]),cursor)
		var is_heavy:bool=int(r[3])==2
		var row:Dictionary={
			"s":float(r[0]), "x":float(r[1])*track.LANE_WIDTH, "speed":float(r[2]), "cruise":float(r[2]), "node":car,
			"w":1.05 if is_heavy else (0.90 if int(r[3])==1 else 0.84),
			"l":4.05 if is_heavy else (2.54 if int(r[3])==1 else 2.26),
			"bad":false, "counted":false,"closest":INF
		}
		active.append(row)
		_position(row)
		cursor+=1

func tick(dt:float,s:float)->void:
	_spawn_until(s)
	var order:=active.duplicate()
	order.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return float(a["s"])>float(b["s"]))
	var leaders:Dictionary={}
	for row in order:
		var lane:=roundi(float(row["x"])/track.LANE_WIDTH)
		var desire:=move_toward(float(row["speed"]),float(row["cruise"]),dt*1.7)
		var next:=float(row["s"])+desire*dt
		if leaders.has(lane):
			var lead:Dictionary=leaders[lane]
			var safe_end:=float(lead["s"])-float(lead["l"])-float(row["l"])-5.0
			next=minf(next,maxf(float(row["s"]),safe_end))
			desire=(next-float(row["s"]))/dt
		row["speed"]=desire
		row["s"]=next
		leaders[lane]=row
	for i in range(active.size()-1,-1,-1):
		var row:=active[i]
		if row["s"]<s-26.0 or row["s"]>track.length-2.0:
			row["node"].queue_free()
			active.remove_at(i)
		else:
			_position(row)

func _position(row:Dictionary)->void:
	var n:Node3D=row["node"]
	n.position=track.point(row["s"],row["x"],0.02)
	n.rotation.y=track.heading_at(row["s"])

func check(s:float,previous:float,x:float,v:float)->Dictionary:
	# Bumpers and sides use longitudinal/lateral overlap, not just camera distance.
	var res:Dictionary={"s":s,"x":x,"speed":v,"pass_side":0.0,"hits":0,"near":0,"pass":0}
	for a in active:
		var footprint:float=float(a["l"])+2.22
		var gap:float=absf(x-float(a["x"]))-(float(a["w"])+0.88)
		var dist:float=float(a["s"])-s
		if absf(dist)<footprint+0.82:
			a["closest"]=minf(float(a["closest"]),gap)
		if absf(dist)<footprint and gap<0.0:
			if not a["bad"]:
				a["bad"]=true
				res["hits"]+=1
				res["speed"]=minf(float(res["speed"]),maxf(float(a["speed"])*0.90,v*0.57))
			if float(a["s"])>=previous:
				res["s"]=minf(float(res["s"]),maxf(previous,float(a["s"])-footprint-0.045))
				res["speed"]=minf(float(res["speed"]),float(a["speed"])+0.05)
			else:
				var side:=signf(x-float(a["x"]))
				if side==0:
					side=1.0
				res["x"]=clampf(float(a["x"])+side*(float(a["w"])+0.91),-5.31,5.31)
		if not a["counted"] and dist<-footprint-0.8:
			a["counted"]=true
			if not a["bad"] and is_finite(float(a["closest"])):
				res["pass"]+=1
				if float(a["closest"])<=0.63:
					res["near"]+=1
					res["pass_side"]=signf(float(a["x"])-x)
	return res

func _build(n:Node3D,kind:int,index:int)->void:
	var shell:=Form.material(paint_palette[index%paint_palette.size()],0.37,0.41)
	var l:=2.20 if kind==0 else (2.50 if kind==1 else 3.92)
	var width:=0.88 if kind==0 else (0.93 if kind==1 else 1.02)
	var shad:=PlaneMesh.new()
	shad.size=Vector2(width*2.7,l*2.2)
	Form.put(n,shad,Vector3(0,0.026,0),decal).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind==0:
		Form.loft(n,[[-l,.69,.19,.61,.66],[-l+.19,.87,.17,.68,.71],[-1.16,.90,.20,.71,.75],[.79,.90,.20,.73,.77],[l-.12,.87,.27,.68,.75],[l,.73,.30,.62,.70]],shell)
		Form.loft(n,[[-1.01,.67,.67,.73,.75],[-.47,.60,.69,1.19,1.27],[.26,.61,.70,1.22,1.26],[1.29,.70,.70,.79,.80]],glass,true)
		Form.box(n,Vector3(0,1.252,-0.09),Vector3(1.15,0.046,0.72),shell)
		Form.box(n,Vector3(0,0.38,2.13),Vector3(1.46,0.20,0.17),dark)
	elif kind==1:
		Form.loft(n,[[-l,.75,.22,.78,.86],[-l+.27,.89,.24,1.06,1.12],[-.88,.92,.28,1.48,1.52],[l-.19,.94,.29,1.52,1.55],[l,.90,.31,1.47,1.50]],shell)
		Form.box(n,Vector3(0,1.21,l+0.006),Vector3(1.42,.49,.038),glass)
		Form.box(n,Vector3(0,.35,l+.037),Vector3(1.80,.14,.16),dark)
	else:
		Form.box(n,Vector3(0,.56,.11),Vector3(1.86,.45,7.77),dark)
		Form.loft(n,[[-l,.90,.39,1.77,1.86],[-l+.33,1.0,.38,1.99,2.03],[-1.88,1.0,.38,1.99,2.05]],shell)
		Form.box(n,Vector3(0,1.55,-l-0.005),Vector3(1.55,.47,.03),glass)
		Form.box(n,Vector3(0,1.63,.90),Vector3(2.07,2.15,5.82),truck)
		Form.box(n,Vector3(0,.58,l),Vector3(2.10,.15,.13),trim)
		for x in [-1.0,0.0,1.0]:
			Form.box(n,Vector3(x,1.60,l+.003),Vector3(.026,2.1,.029),trim)
		for y in [.81,2.58]:
			Form.box(n,Vector3(0,y,l+.003),Vector3(2.05,.043,.033),trim)
	for side in [-1.0,1.0]:
		var y:=0.57 if kind!=2 else 0.75
		Form.box(n,Vector3(side*width*.76,y,l+0.025),Vector3(0.33,.069,.061),lamp)
		Form.box(n,Vector3(side*width*.74,y,-l-.03),Vector3(.30,.068,.054),high)
		for axle in ([-1.35,1.46] if kind<2 else [-2.64,.76,2.56]):
			Form.cyl(n,Vector3(side*width,.348,axle),.345,.24,dark,14).rotation.z=PI/2
			Form.cyl(n,Vector3(side*(width+.126),.348,axle),.19,.018,trim,12).rotation.z=PI/2
	Form.box(n,Vector3(0,.48,l+.033),Vector3(.29,.082,.021),trim)
