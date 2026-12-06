extends Control
var progress:=0.0
var rival_progress := -1.0
const TUNNEL_LEFT:=0.609
const TUNNEL_RIGHT:=0.746
func _draw()->void:
	var line_y:=size.y*0.5
	var track_width:=size.x-28.0
	var a:=Vector2(14.0,line_y)
	draw_style_box(_panel(),Rect2(Vector2.ZERO,size))
	draw_line(a,a+Vector2(track_width,0),Color("#677889"),3.0,true)
	draw_line(a,a+Vector2(track_width*progress,0),Color("#6af0dc"),3.0,true)
	draw_line(a+Vector2(TUNNEL_LEFT*track_width,9),a+Vector2(TUNNEL_RIGHT*track_width,9),Color("#729bd3"),2.0,true)
	draw_circle(a+Vector2(track_width,0),3.7,Color("#ffbe87"),true,-1.0,true)
	if rival_progress >= 0:
		draw_circle(a+Vector2(track_width*rival_progress,-5),3.8,Color("#ffab6e"),true,-1.0,true)
	draw_circle(a+Vector2(track_width*progress,0),4.5,Color("#ebfff9"),true,-1.0,true)
func _panel()->StyleBoxFlat:
	var p:=StyleBoxFlat.new()
	p.bg_color=Color(0.03,0.055,0.09,0.76)
	p.border_color=Color("#405970")
	p.set_corner_radius_all(8)
	p.set_border_width_all(1)
	return p
