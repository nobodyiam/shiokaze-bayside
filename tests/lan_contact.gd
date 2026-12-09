extends SceneTree
const Driver = preload("res://lan_driver.gd")
const Contacts = preload("res://lan_contact.gd")
const Impact = preload("res://fleet_impact.gd")
const DT := 1.0/60.0
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, label: String) -> void:
	if ok: print("PASS ",label)
	else:
		push_error(label)
		failed = true

func place(d: Driver, s: float, x: float, ds: float, dx: float) -> void:
	d.set_station(s)
	d.previous_station = s-ds
	d.lateral = x
	d.previous_lane = x-dx
	d.speed_value = Vector2(dx,ds).length()/DT
	d.lateral_v = dx/DT
	d.heading_offset = atan2(dx,ds) if ds!=0.0 or dx!=0.0 else 0.0
	d.axle_slip.angle = -d.heading_offset
	d.axle_slip.rate = 0

func overlap(a: Driver, b: Driver) -> float:
	var impact := Impact.new()
	var delta := Vector2(a.lateral-b.lateral,a.track.station_gap(b.route_s,a.route_s))
	if impact.find(a.rail.hull,0,b.rail.hull,0,delta,Vector2.ZERO,a.rail.cg,DT):
		return impact.depth
	return 0.0

func _test() -> void:
	var game = preload("res://game.tscn").instantiate()
	root.add_child(game)
	game._start_harbor()
	var drivers := {}
	for vehicle in [game.car,game.rivals[0],game.rivals[1]]:
		var driver := Driver.new()
		game.add_child(driver)
		driver.configure(game.track,vehicle,false,250,0)
		drivers[drivers.size()+1] = driver
	var a: Driver = drivers[1]
	var b: Driver = drivers[2]
	var c: Driver = drivers[3]
	var contacts := Contacts.new()
	place(c,600,0,0,0)
	place(a,248,0,1.4,0)
	place(b,251.2,0,0.12,0)
	var momentum := a.speed_value*a.rail.mass+b.speed_value*b.rail.mass
	contacts.advance(drivers,1,DT)
	check(a.hit_count==1 and b.hit_count==1 and c.hit_count==0,"rear impact reaches both drivers only")
	check(a.speed_value<75 and b.speed_value>14 and a.race_station<b.race_station and overlap(a,b)<0.015,"bumpers separate and share closing speed")
	check(absf(a.speed_value*cos(a.heading_offset)*a.rail.mass+b.speed_value*cos(b.heading_offset)*b.rail.mass-momentum)<momentum*0.01,"longitudinal momentum across different car masses")
	place(a,300,0,0.5,0)
	place(b,300,3.8,0.5,0)
	contacts.advance(drivers,15,DT)
	check(a.hit_count==1 and b.hit_count==1,"clear side-by-side pass")
	place(a,300,0,0.6,0.17)
	place(b,300.5,1.55,0.3,0)
	contacts.advance(drivers,16,DT)
	check(a.hit_count==2 and b.hit_count==2 and b.lateral_v>0 and b.contact_load.length()>0,"glancing side impact transfers lateral motion and chassis load")
	check(absf(a.axle_slip.rate)+absf(b.axle_slip.rate)>0.01 and overlap(a,b)<0.015,"off-centre contact produces yaw and separates the panels")
	contacts.advance(drivers,17,DT)
	check(a.hit_count==2 and b.hit_count==2,"sustained side contact counts once")
	var wall: float = game.track.barrier_face(250,1)
	place(a,250,wall-3.4,0.5,0.2)
	place(b,250,wall-2.0,0.5,0.08)
	place(c,250,c.rail.limit_lane(game.track,250,wall,0),0.5,0)
	contacts.advance(drivers,40,DT)
	check(c.lateral<=c.rail.limit_lane(game.track,250,c.lateral,0)+0.002,"outside car stays inside the rail")
	check(overlap(a,b)<0.06 and overlap(b,c)<0.06,"three cars separate when squeezed against the rail")
	# Older and newer laps can occupy the same physical road. Simulate a single
	# long swept step that already carried the rear car completely past the nose.
	place(a,game.track.length+6,0,13,0)
	place(b,0,0,0,0)
	contacts.advance(drivers,60,DT)
	check(a.race_station<game.track.length+b.race_station and a.hit_count>=3 and overlap(a,b)<0.015,"swept hulls stop tunnelling across the lap seam")
	quit(1 if failed else 0)
