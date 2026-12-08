extends Control
## Opaque cover while the driver links the first-use lighting variants.
## The photographs are taken in this course, looking into the first bend.
const MOON := preload("res://assets/harbor/start-moon.jpg")
const DUSK := preload("res://assets/harbor/start-dusk.jpg")
const MINT := Color("#83eed6")
const ICE := Color("#dfeaf5")
var night := false
var entrants := ""
var stage := "准备赛道"
var progress := 0.0
var last_paint := 0
var title := SystemFont.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.font_names = PackedStringArray(["PingFang SC","Microsoft YaHei","Noto Sans CJK SC"])
	title.font_weight = 650
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)

func show_stage(caption: String, done: float) -> void:
	stage = caption
	progress = done
	# Avoid adding a display refresh to every warm draw on a cached run.
	if done>0.0 and done<1.0 and Time.get_ticks_msec()-last_paint<85:
		return
	queue_redraw()
	# Leave the draw callback before requesting another synchronous render.
	await get_tree().process_frame
	await get_tree().process_frame
	last_paint = Time.get_ticks_msec()

func reveal() -> void:
	await show_stage("准备就绪",1.0)
	var fade := create_tween()
	fade.tween_property(self,"modulate:a",0.0,0.38).set_trans(Tween.TRANS_SINE)
	await fade.finished

func _draw() -> void:
	var art := MOON if night else DUSK
	var crop := maxf(size.x/art.get_width(),size.y/art.get_height())
	var area := art.get_size()*crop
	draw_texture_rect(art,Rect2((size-area)*0.5,area),false)
	var scale_ui := minf(size.x/1100.0,size.y/640.0)
	var extent := size/scale_ui
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*scale_ui)
	var edge := Color(0.025,0.048,0.08,0)
	var deep := Color(0.025,0.048,0.08,0.98)
	var bottom := extent.y
	draw_polygon(PackedVector2Array([Vector2(0,bottom-425),Vector2(extent.x,bottom-425),
		extent,Vector2(0,bottom)]),PackedColorArray([edge,edge,deep,deep]))
	var left := 60.0
	var right := extent.x-left
	var phase := "月夜" if night else "黄昏"
	var font := ThemeDB.fallback_font
	draw_string(font,Vector2(left,bottom-191),"S H I O K A Z E     /     %s   ·   阵雨"%phase,HORIZONTAL_ALIGNMENT_LEFT,-1,17,MINT)
	draw_string(title,Vector2(left-3,bottom-115),"港区匝道",HORIZONTAL_ALIGNMENT_LEFT,-1,60,Color.WHITE)
	draw_string(title,Vector2(left,bottom-68),entrants,HORIZONTAL_ALIGNMENT_LEFT,-1,23,ICE)
	draw_string(font,Vector2(right-322,bottom-68),stage,HORIZONTAL_ALIGNMENT_RIGHT,247,17,ICE)
	draw_string(title,Vector2(right-69,bottom-68),"%d%%"%roundi(progress*100),HORIZONTAL_ALIGNMENT_RIGHT,69,22,MINT)
	draw_rect(Rect2(left,bottom-41,right-left,2),Color(0.76,0.87,0.96,0.26))
	draw_rect(Rect2(left,bottom-42,(right-left)*progress,3),MINT)
