extends SceneTree
## Bake the depth to each depression's lowest outlet on the actual banked
## course. Heights in tenths of a millimetre allow a monotone bucket queue.
## Priority-Flood, Barnes et al., doi:10.1016/j.cageo.2013.04.024.
const WIDTH := 49 # -6 to +6 metres at 0.25 m
const TILE_ROWS := 512 # 256 metres per strip
const GUTTER := 8
const TARGET := "res://assets/harbor/road-storage.png"
var noise := FastNoiseLite.new()

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	const Port = preload("res://harbor.gd")
	var road := Port.new()
	root.add_child(road)
	noise.seed = 1509
	noise.frequency = 1.0
	var rows := roundi(Port.COURSE_LENGTH*2.0)+1
	var ground := PackedInt32Array()
	ground.resize(WIDTH*rows)
	for row in rows:
		var station := row*0.5
		var centre := road.point(station).y
		var crossfall := road.point(station,1.0).y-centre
		for column in WIDTH:
			var x := column*0.25-6.0
			ground[row*WIDTH+column] = roundi(10000.0*(centre+crossfall*x)+10.0*wear(x,station))
	road.free()
	var spill := fill(ground,rows)
	var tiles := ceili(float(rows)/TILE_ROWS)
	var image := Image.create_empty(tiles*64,TILE_ROWS+2*GUTTER,false,Image.FORMAT_L8)
	for tile in tiles:
		for y in image.get_height():
			var row := clampi(tile*TILE_ROWS+y-GUTTER,0,rows-1)
			for column in WIDTH:
				var i := row*WIDTH+column
				var depth := clampf((spill[i]-ground[i])*0.1,0.0,16.0)
				image.set_pixel(tile*64+8+column,y,Color(depth/16.0,0,0))
	quit(image.save_png(TARGET))

func wear(x: float, s: float) -> float:
	var lane := clampf(roundf(x/3.68),-1.0,1.0)
	var wander := 0.23*noise.get_noise_2d(lane*13.0,s*0.035)+0.11*sin(s*0.031+lane*1.6)
	var rut := (absf(x-lane*3.68-wander)-0.75)/0.31
	var cuts := 7.5+5.0*noise.get_noise_2d(lane*3.8,s*0.073)
	var grit := 3.2*noise.get_noise_2d(x*0.89,s*0.27)+1.2*noise.get_noise_2d(x*2.2,s*0.83)
	var settlement := 5.2*noise.get_noise_2d(x*0.42,s*0.089)+2.5*sin(s*0.14+x*0.3)
	# Settled surfacing beyond the exit joint and on the bridge approach.
	var exit_dish := Vector2((x-2.95)/0.86,(s-1693.0)/4.3)
	var deck_dish := Vector2((x+0.83)/1.07,(s-1136.0)/5.7)
	return -4.8*absf(x)+grit+settlement-cuts*exp(-rut*rut)-16.0*exp(-exit_dish.length_squared())-12.0*exp(-deck_dish.length_squared())

func fill(ground: PackedInt32Array, rows: int) -> PackedInt32Array:
	var low := ground[0]
	var high := low
	for h in ground:
		low = mini(low,h)
		high = maxi(high,h)
	var levels: Array[PackedInt32Array] = []
	levels.resize(high-low+1)
	var spill := PackedInt32Array()
	spill.resize(ground.size())
	spill.fill(low-1)
	for i in ground.size():
		if i<WIDTH or i>=ground.size()-WIDTH or i%WIDTH==0 or i%WIDTH==WIDTH-1:
			spill[i] = ground[i]
			levels[ground[i]-low].append(i)
	for band in levels.size():
		var cursor := 0
		while cursor<levels[band].size():
			var i := levels[band][cursor]
			cursor += 1
			for dy in range(-1,2):
				var row := i/WIDTH+dy
				if row<0 or row>=rows: continue
				for dx in range(-1,2):
					var column := i%WIDTH+dx
					if column<0 or column>=WIDTH: continue
					var j := row*WIDTH+column
					if spill[j]>=low: continue
					spill[j] = maxi(band+low,ground[j])
					levels[spill[j]-low].append(j)
	return spill
