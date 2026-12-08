extends SceneTree
const Wake = preload("res://vehicle_wake.gd")
const Rain = preload("res://windscreen_rain.gd")
const DT := 1.0/60
var failed := false

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		push_error(label)
		failed = true

func section(half_size: Vector2, gap: float, offset: float, wind := Vector3.ZERO, speed := 36.0) -> Vector4:
	var trail := Wake.Trail.new()
	var result := Vector4.ZERO
	for tick in 200:
		var t := tick*DT
		var rear := Vector3(0,half_size.y,-speed*t)
		var probe := Vector3(offset,0.96,rear.z+gap)
		result = trail.measure(t,rear,Vector3.FORWARD,Vector3.RIGHT,speed,wind,half_size,probe,Vector3.RIGHT*0.64)
	return result

func _initialize():
	var box := Vector2(1.05,1.50)
	var core := section(box,10,0)
	var coupe := section(Vector2(0.86,0.65),10,0)
	var far := section(box,45,0)
	var left := section(box,10,-1.15)
	var right := section(box,10,1.15)
	var blown := section(box,28,0,Vector3.RIGHT*3.1)
	print("CORE ",core," COUPE ",coupe," FAR ",far," EDGE ",left," CROSSWIND ",blown)
	check(core.x>1.5*coupe.x and core.x>1.6*far.x and is_equal_approx(core.x,core.y),
		"a tall moving rear face shelters both windows and the deficit recovers downstream")
	check(left.x<left.y and is_equal_approx(left.x,right.y) and is_equal_approx(left.w,right.z),
		"crossing opposite edges mirrors the pressure and shear at the two windows")
	check(blown.x<blown.y and section(box,10,4).length()<0.0001 and section(box,-1,0)==Vector4.ZERO,
		"exposed parcels drift downwind while a clear lane and a car ahead receive no draft")
	check(section(box,10,0,Vector3.ZERO,0)==Vector4.ZERO and section(box,110,0)==Vector4.ZERO,
		"stationary traffic and expired parcels provide no shelter")
	var drops := Rain.new()
	var l = drops.deposit(Vector2(-0.49,0.18),0.0026)
	var r = drops.deposit(Vector2(0.49,0.18),0.0026)
	l.pinning = 1.0
	r.pinning = 1.0
	for tick in 9:
		drops._step(DT,49.0,0.0,0.0,false,[],true,Vector2(0.36,1))
	check(r.p.y>l.p.y+0.014,"water on the exposed windscreen edge climbs sooner at identical road speed")
	quit(1 if failed else 0)
