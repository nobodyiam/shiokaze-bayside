extends Control
var progress:=0.0
var travel_angle := 0.0
var rival_progress := PackedFloat32Array()
var rival_colors := PackedColorArray()
var driver_color := Color("#a3f6e5")
var tunnel := Vector2.ZERO
var circuit := PackedVector2Array()
var covered_road := PackedVector2Array()
var start_mark := PackedVector2Array()

func set_course(track, start_station: float) -> void:
	circuit.clear()
	covered_road.clear()
	start_mark.clear()
	if not track.is_circuit: return
	# Station increases along the polyline, so the marker follows the same
	# route as the wheel contacts, including the two ends of the seawall.
	const SAMPLES := 160
	var bounds := Rect2()
	for i in SAMPLES+1:
		var p: Vector3 = track.point(track.length*i/SAMPLES)
		var plan := Vector2(-p.z,p.x)
		circuit.append(plan)
		bounds = bounds.expand(plan)
	var fit := minf((size.x-18.0)/bounds.size.x,(size.y-16.0)/bounds.size.y)
	for i in circuit.size():
		circuit[i] = size*0.5+(circuit[i]-bounds.get_center())*fit
	var entry: float = SAMPLES*track.tunnel_start/track.length
	var exit: float = SAMPLES*track.tunnel_end/track.length
	covered_road.append(_point_at(entry))
	for i in range(floori(entry)+1,ceili(exit)):
		covered_road.append(circuit[i])
	covered_road.append(_point_at(exit))
	var line: float = SAMPLES*start_station/track.length
	var across := _direction_at(line).orthogonal()*3.5
	start_mark.append(_point_at(line)-across)
	start_mark.append(_point_at(line)+across)

func _point_at(sample: float) -> Vector2:
	var index := floori(sample)
	var span := circuit.size()-1
	return circuit[posmod(index,span)].lerp(circuit[posmod(index+1,span)],sample-index)

func _direction_at(sample: float) -> Vector2:
	return (_point_at(sample+0.25)-_point_at(sample-0.25)).normalized()

func _draw()->void:
	if not circuit.is_empty():
		draw_style_box(_panel(),Rect2(Vector2.ZERO,size))
		draw_polyline(circuit,Color("#8da6b1"),2.3,true)
		draw_polyline(covered_road,Color("#729bd3"),3.2,true)
		draw_line(start_mark[0],start_mark[1],Color("#ffbe87"),1.7,true)
		var sample := clampf(progress,0.0,1.0)*(circuit.size()-1)
		for i in rival_progress.size():
			var color := rival_colors[i] if i<rival_colors.size() else Color("#ffab6e")
			draw_circle(_point_at(rival_progress[i]*(circuit.size()-1)),3.0,color,true,-1.0,true)
		var at := _point_at(sample)
		var ahead := _direction_at(sample).rotated(travel_angle)
		var side := ahead.orthogonal()
		var arrow := PackedVector2Array([at+ahead*5.2,at-ahead*3.2+side*3.7,at-ahead*1.6,at-ahead*3.2-side*3.7])
		draw_colored_polygon(arrow,driver_color)
		arrow.append(arrow[0])
		draw_polyline(arrow,Color("#162e39"),1.1,true)
		return
	var line_y:=size.y*0.5
	var track_width:=size.x-28.0
	var a:=Vector2(14.0,line_y)
	draw_style_box(_panel(),Rect2(Vector2.ZERO,size))
	draw_line(a,a+Vector2(track_width,0),Color("#677889"),3.0,true)
	draw_line(a,a+Vector2(track_width*progress,0),Color("#6af0dc"),3.0,true)
	draw_line(a+Vector2(tunnel.x*track_width,9),a+Vector2(tunnel.y*track_width,9),Color("#729bd3"),2.0,true)
	draw_circle(a+Vector2(track_width,0),3.7,Color("#ffbe87"),true,-1.0,true)
	draw_circle(a+Vector2(track_width*progress,0),4.5,Color("#ebfff9"),true,-1.0,true)
func _panel()->StyleBoxFlat:
	var p:=StyleBoxFlat.new()
	p.bg_color=Color(0.03,0.055,0.09,0.76)
	p.border_color=Color("#405970")
	p.set_corner_radius_all(8)
	p.set_border_width_all(1)
	return p
