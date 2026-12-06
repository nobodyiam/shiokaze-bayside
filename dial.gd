extends Control
var amount:=0.0
var braking:=false
var accent:=Color("#63efe0")

func _draw() -> void:
	var width:=size.x
	# Thin segmented rev gauge rather than a giant dashboard.
	var margin:=3.0
	for i in 24:
		var x:=(width+margin)*i/24.0
		var h:=10.0+12.0*i/23.0
		var lit:=float(i)/24.0<amount
		var c:=accent if i<19 else Color("#ff6356")
		if not lit:
			c=Color(0.42,0.54,0.66,0.37)
		draw_rect(Rect2(x,size.y-h,(width+margin)/24.0-margin,h),c)
	draw_line(Vector2(0,size.y+4),Vector2(width,size.y+4),Color(0.49,0.65,0.76,0.36),1.0,true)
