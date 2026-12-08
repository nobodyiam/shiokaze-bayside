extends RefCounted
## The cloud bank projected along parallel rays onto each light's image plane.
const Showers := preload("res://harbor_showers.gd")
const PATHS := preload("res://assets/harbor/cloud-transmission.png")
const CENTRE := Vector3(130.0,-4.05,-1500.0)
const WIND := Vector2(3.12,2.46)
const SUN := Vector3(-5.8,-156.5,0.0)
const MOON := Vector3(-13.8,-155.0,0.0)
static var image: Image

static func offshore_drift(seconds: float) -> Vector2:
	var drift := WIND*seconds
	var metres := drift.length()
	if metres<430.0: return drift
	return drift*((430.0+260.0*(1.0-exp(-(metres-430.0)/260.0)))/metres)

static func transmission(point: Vector3, seconds: float, night: bool) -> float:
	var frame := Basis.from_euler((MOON if night else SUN)*(PI/180.0))
	var phase := Showers.clock(seconds)
	var passing := 1.0
	if phase.y>0.0:
		passing = Showers.transmission(point,frame.z,phase.x,night)
	if not image:
		image = PATHS.get_image()
		if image.is_compressed(): image.decompress()
	# The light's +X axis points west; across in the atlas points east.
	var drift := offshore_drift(seconds)
	var p := point-CENTRE-Vector3(drift.x,0,drift.y)
	var uv := Vector2(0.5-p.dot(frame.x)/8100.0,(p.dot(frame.y)+1100.0)/4000.0)
	var pos := (uv*Vector2(image.get_size())-Vector2(0.5,0.5)).clamp(Vector2.ZERO,Vector2(image.get_size()-Vector2i.ONE))
	var ix := floori(pos.x)
	var iy := floori(pos.y)
	var x1 := mini(ix+1,image.get_width()-1)
	var y1 := mini(iy+1,image.get_height()-1)
	var a := image.get_pixel(ix,iy).lerp(image.get_pixel(x1,iy),pos.x-ix)
	var b := image.get_pixel(ix,y1).lerp(image.get_pixel(x1,y1),pos.x-ix)
	var value := a.lerp(b,pos.y-iy)
	return (value.g if night else value.r)*lerpf(1.0,passing,phase.y)

static func direct_fraction(transmit: float) -> float:
	# A broad diffuse source remains behind thin overcast.
	return 0.075+0.925*transmit
