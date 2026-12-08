extends RefCounted
## A train of showers in wind-relative metres. The green channel is the water
## left at a fixed point by the rain that passed over it in preceding minutes.
const FIELD := preload("res://assets/harbor/showers.png")
const WIND_AXIS := Vector2(0.8,0.6)
const ACROSS := Vector2(-0.6,0.8)
const LENGTH := 8192.0
const WIDTH := 6144.0
const SPEED := 11.6
const BASE := 320.0
const SHEAR := 0.32
static var grid: Image

static func clock(seconds: float) -> Vector2:
	return Vector2(fposmod(seconds*SPEED/LENGTH,1.0),smoothstep(106.0,164.0,seconds))

static func sample(xz: Vector2, phase: float) -> Color:
	if not grid:
		grid = FIELD.get_image()
		if grid.is_compressed(): grid.decompress()
	var uv := Vector2(xz.dot(WIND_AXIS)/LENGTH-phase,xz.dot(ACROSS)/WIDTH)
	var texel := uv*Vector2(grid.get_size())-Vector2(0.5,0.5)
	var column := floori(texel.x)
	var row := floori(texel.y)
	var x0 := posmod(column,grid.get_width())
	var y0 := posmod(row,grid.get_height())
	var x1 := (x0+1)%grid.get_width()
	var y1 := (y0+1)%grid.get_height()
	var lower := grid.get_pixel(x0,y0).lerp(grid.get_pixel(x1,y0),texel.x-column)
	var upper := grid.get_pixel(x0,y1).lerp(grid.get_pixel(x1,y1),texel.x-column)
	return lower.lerp(upper,texel.y-row)

static func transmission(at: Vector3, key: Vector3, phase: float, night: bool) -> float:
	var slope := Vector2(key.x,key.z)/key.y
	var beneath := Vector2(at.x,at.z)+slope*(BASE-at.y)+WIND_AXIS*(BASE*SHEAR)
	var path := sample(beneath,phase)
	return path.a if night else path.b
