extends Node3D
## One shoreside transfer per run, in metres above the crane rails. Using the
## race clock makes replays and restarts put the load back on the same stack.
const Yard = preload("res://container_yard.gd")
const STACK := -20.0
const TRAILER := 3.2
const TRAILER_DECK := 1.15
const CONTACT := 0.29
var carriage := Node3D.new()
var spreader := Node3D.new()
var wires: MultiMesh
var load_box: MultiMeshInstance3D
var last_time := -1.0

func _ready() -> void:
	add_child(carriage)
	add_child(spreader)

func place(seconds: float) -> void:
	var t := minf(seconds,55.0)
	if is_equal_approx(t,last_time):
		return
	last_time = t
	var x := lerpf(STACK,TRAILER,smoothstep(13.0,34.0,t))
	var cargo_top := lerpf(2.0*Yard.HEIGHT,14.3,smoothstep(4.0,13.0,t))
	cargo_top = lerpf(cargo_top,TRAILER_DECK+Yard.HEIGHT,smoothstep(34.0,45.0,t))
	var hook := cargo_top+CONTACT+9.0*smoothstep(47.0,55.0,t)
	var rail := 23.7+maxf(-11.2-x,0.0)*tan(deg_to_rad(2.0))
	carriage.position = Vector3(x,rail,0)
	spreader.position = Vector3(x,hook,0)
	load_box.position = Vector3(x,cargo_top-0.5*Yard.HEIGHT,0)
	var i := 0
	for side: float in [-1.14,1.14]:
		for z: float in [-3.35,3.35]:
			var a := Vector3(side,-0.75,z*0.85)
			var b := Vector3(side,hook-rail,z*1.41)
			var delta := b-a
			var axes := Basis.looking_at(delta,Vector3.RIGHT)
			wires.set_instance_transform(i,Transform3D(axes.scaled_local(Vector3(0.085,0.085,delta.length())),(a+b)*0.5))
			i += 1
