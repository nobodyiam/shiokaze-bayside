extends SceneTree
const Contact = preload("res://deck_contact_sound.gd")
var deck := Contact.new()
var failed := false

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS: ",message)
	else:
		failed = true
		push_error(message)

func position_axle(head: Transform3D, speed: float, left_load: float, skew := 0.0) -> void:
	for i in 2:
		var wheel := Vector3(-0.74 if i==0 else 0.74,0.0,-1.115)
		deck.locate(i,wheel,head,speed,skew if i==0 else -skew,0.17,left_load if i==0 else 0.0)

func listen(seated: bool) -> Vector4:
	var energy := Vector3.ZERO
	var attack := Vector3i(-100000,-100000,-100000)
	for t in range(deck.first.x,deck.last.x):
		var pressure := deck.sample_axle(0,t,seated)
		energy += pressure*pressure
		for i in 3:
			if attack[i]==-100000 and absf(pressure[i])>0.00001: attack[i] = t
	return Vector4(energy.x,energy.y,energy.z,attack.y-attack.x)

func _test() -> void:
	deck.fit(0.305,2.305)
	var head := Transform3D(Basis.IDENTITY,Vector3(0.35,1.08,0.46))
	position_axle(head,75.0,1.0)
	var seated := listen(true)
	var open := listen(false)
	var fast := deck.edge_spacing.x
	var short_patch := deck.floor_width.x
	print("Left wheel at driver's ears, gain difference %.2f dB, arrival difference %d samples"%[
		10.0*log(seated.x/seated.y)/log(10.0),roundi(seated.w)])
	check(seated.x>1.3*seated.y and seated.w>2 and seated.z>0.1 and open.z==0.0,
		"a single left contact arrives at the left ear first and feeds the floor only in the cabin")
	head.basis = Basis(Vector3.UP,PI)
	position_axle(head,75.0,1.0)
	var reverse := listen(true)
	check(absf(reverse.x-seated.y)<0.001 and absf(reverse.w+seated.w)<1.1,
		"turning the listener swaps the airborne arrivals without moving the tyre")
	position_axle(head,37.5,1.0)
	check(absi(deck.edge_spacing.x-2*fast)<=1 and absi(deck.floor_width.x-2*short_patch)<=1,
		"halving the speed doubles the crossing time of the steel and of the loaded footprint")
	var arrival: Vector2i = deck.air_delay[0]
	position_axle(head,37.5,1.0,0.006)
	check(absi(deck.air_delay[0].x-arrival.x-roundi(0.006*deck.RATE))<=1,
		"an oblique approach carries the individual wheel delay into the two ears")
	position_axle(head,75.0,0.25)
	var light := listen(true)
	check(absf(light.z/seated.z-0.25)<0.001,"a lightly loaded wheel transfers less energy through its strut")
	position_axle(head,75.0,0.0)
	var lifted := listen(true)
	check(lifted.x==0.0 and lifted.y==0.0 and lifted.z==0.0,"an unloaded tyre contributes neither air nor floor sound")
	quit(1 if failed else 0)
