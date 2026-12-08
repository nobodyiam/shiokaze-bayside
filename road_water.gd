extends RefCounted
## Depth to the spillway on the authored port pavement, sampled in road metres.
const LAP := preload("res://harbor_return.gd").LENGTH
const STORAGE := preload("res://assets/harbor/road-storage.png")
static var storage: Image

static func depth_mm(x: float, station: float, wet: float) -> float:
	if wet<=0.08: return 0.0
	if not storage: storage = STORAGE.get_image()
	var s := fposmod(station,LAP) if station<0.0 or station>=LAP else station
	var tile := floori(s/256.0)
	var u := clampf((x+8.0)*4.0,0.0,62.99)+tile*64
	var v := (s-tile*256.0)*2.0+8.0
	var col := floori(u)
	var row := floori(v)
	var first := lerpf(storage.get_pixel(col,row).r,storage.get_pixel(col+1,row).r,u-col)
	var second := lerpf(storage.get_pixel(col,row+1).r,storage.get_pixel(col+1,row+1).r,u-col)
	var capacity := 16.0*lerpf(first,second,v-row)
	return maxf(0.0,capacity*wet-1.6*(1.0-wet))*smoothstep(0.08,0.27,wet)
