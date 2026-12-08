extends SceneTree
## Exercise the same contact stations, uprights and shell used by the game.
const Car = preload("res://car.gd")
const Suspension = preload("res://s30_suspension.gd")
const Track = preload("res://track.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		failed = true
	else:
		print("PASS: ",detail)

func axle_pair(struts: Suspension, step: float) -> void:
	# Front then rear of the same car at 240 km/h, off the tick boundary.
	struts.clear()
	for tick in roundi(0.10/step):
		var start := tick*step
		for i in 4:
			var hit := 0.0137 if i<2 else 0.0137+(struts.fore.x-struts.fore.z)/(240.0/3.6)
			struts.span_joint(i,(start-hit)*(240.0/3.6),(start+step-hit)*(240.0/3.6))
		struts.advance(step,0.0,0.0)

func check_car(car: Car, slot: int) -> void:
	car.pick(slot)
	var struts := car.suspension
	var frame := 1.0/60
	struts.span_joint(0,-0.43,0.59)
	struts.advance(frame,0,0)
	check(struts.hubs.x>struts.body.x and struts.body.y>0 and struts.body.z<0,
		"%s lifts the struck front wheel before its nose and near sill"%car.spec.name)
	struts.clear()
	var peak_roll := 0.0
	for tick in 240:
		var left := 8.0 if tick<36 else (-8.0 if tick<72 else 0.0)
		struts.advance(frame,0.0,left)
		peak_roll = maxf(peak_roll,absf(struts.body.z))
	var settled := struts.body.length()<0.00005 and struts.body_speed.length()<0.0005
	for tick in 150:
		struts.advance(frame,-8.0,0.0)
	var pitch := rad_to_deg(struts.body.y)
	print("%s | reversal roll %.2f deg | braking pitch %.2f deg"%[car.spec.name,rad_to_deg(peak_roll),pitch])
	check(settled and rad_to_deg(peak_roll)>0.7 and rad_to_deg(peak_roll)<6.0 and pitch< -0.5 and pitch> -5.0,
		"a full reversal settles and sustained braking loads the front of %s"%car.spec.name)

func _run() -> void:
	var car := Car.new()
	root.add_child(car)
	car.pick(0)
	var struts := car.suspension
	var track := Track.new()
	track.deck_joints = PackedFloat32Array([984.0])
	var before := car.wheel_stations(track,981.9,1.3,0.13)
	var after := car.wheel_stations(track,984.0,1.3,0.13)
	car.cross_struts(track,before,after)
	var left := -struts.road_from.x/(struts.road_to.x-struts.road_from.x)
	var right := -struts.road_from.y/(struts.road_to.y-struts.road_from.y)
	check(struts.joint_wheels==3 and left>0.0 and right>left and right<1.0,
		"an oblique approach puts the two front tyres on the steel at distinct sub-tick times")
	struts.clear()
	var edge := -struts.Joint.WIDTH.x-struts.contact_half(0)-0.00001
	for i in 2:
		struts.span_joint(i,edge-0.8,edge)
	struts.advance(1.0/60,0,0)
	check(struts.hubs==Vector4.ZERO and struts.body==Vector3.ZERO and struts.hub_speed==Vector4.ZERO,
		"the physical leading edge produces no kick before the tread reaches the header")
	for i in 2:
		struts.span_joint(i,edge,edge+0.005*75)
	struts.advance(0.005,0,0)
	check(struts.hubs.x>struts.body.x and struts.body.x>0 and struts.body.y>0 and absf(struts.body.z)<0.000001
		and struts.joint_response.x>0.1 and struts.joint_response.y==0.0,
		"the front uprights move first and the struts lift the nose symmetrically")
	struts.clear()
	struts.span_joint(2,edge,edge+0.005*75)
	struts.advance(0.005,0,0)
	check(struts.body.y<0 and struts.body.z<0,"a left rear strike lifts the tail and left sill")
	struts.clear()
	for i in 4: struts.span_joint(i,0.0,0.0)
	for tick in 200: struts.advance(1.0/60,0,0)
	check(absf(struts.body.x-struts.road_height.x)<0.00001 and struts.body.x>0.004
		and (struts.normal_forces()-struts.static_load).length()<0.5 and struts.joint_response==Vector2.ZERO,
		"stationary tyres stay supported at plate height without shaking the body")
	axle_pair(struts,0.00025)
	var hub_reference := struts.hubs
	var shell_reference := struts.body
	for hz in [30.0,60.0,120.0]:
		axle_pair(struts,1.0/hz)
		check(struts.hubs.distance_to(hub_reference)<0.0005 and struts.body.distance_to(shell_reference)<0.0003,
			"the paired impact at %d Hz agrees with the 4 kHz reference"%hz)
	for tick in 240:
		struts.advance(1.0/120.0,0,0)
	check(struts.body.length()<0.00001 and struts.hub_speed.length()<0.0001,
		"on flat pavement both sprung and unsprung motion settle")
	for tick in 240:
		struts.advance(1.0/60.0,-6.5,8.0)
	var transferred := -struts.hubs*struts.tire_rate
	var mass_height := struts.sprung_mass*struts.cg_height+4.0*struts.hub_mass*float(car.spec.radius)
	var pitch_moment := -mass_height*6.5
	var roll_moment := -mass_height*8.0
	check(absf(transferred.dot(Vector4.ONE))<1.0 and absf(transferred.dot(struts.fore)+pitch_moment)<2.0
		and absf(transferred.dot(struts.across)+roll_moment)<2.0 and transferred.y>transferred.x,
		"under braking and a left turn the four contact loads balance weight and both moments")
	var extra_normal := 0.84
	for tick in 240:
		struts.advance(1.0/60.0,0.0,7.2,extra_normal)
	var extra_n := (struts.normal_forces()-struts.static_load).dot(Vector4.ONE)
	check(absf(extra_n-extra_normal*(struts.sprung_mass+4.0*struts.hub_mass))<1.0 and struts.body.x<0,
		"the banked corner loads both sprung and unsprung mass at the four tyre contacts")
	car.reset_at(Vector3.ZERO,Vector3.FORWARD)
	check(struts.body==Vector3.ZERO and struts.hubs==Vector4.ZERO and struts.joint_wheels==0 and struts.road_height==Vector4.ZERO,
		"restarting clears suspension travel, speed and pending road strikes")
	for slot in [1,2,3,4,0]:
		check_car(car,slot)
	car.free()
	track.free()
	quit(1 if failed else 0)
