extends Control
var title=""
var reward=""
func reveal(game,v,xp,first:=true):
	title=v.name
	reward="+%d XP    /    %s"%[xp,"First discovery" if first else "Rivals arrived first"]
	mouse_filter=MOUSE_FILTER_IGNORE
	game.hud.add_child(self)
	var x=get_viewport_rect().size.x*.5-195.
	position=Vector2(x,-210)
	rotation=-.022
	preload("res://scripts/fx/sfx.gd").play_ui(self,"pluck")
	var tw=create_tween()
	tw.tween_property(self,"position:y",82.,.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.)
	tw.tween_property(self,"position:y",-210.,.35)
	tw.tween_callback(queue_free)

func _draw():
	draw_rect(Rect2(5,7,390,187),Color(0,0,0,.36))
	draw_rect(Rect2(0,0,390,187),Color("ffedc5"))
	for y in 110: draw_line(Vector2(9,9+y),Vector2(381,9+y),Color("57bcb6").lerp(Color("ffda8a"),y/100.))
	draw_circle(Vector2(287,52),31,Color("fff5bd"))
	for i in 14: draw_circle(Vector2(37+i*24,89+cos(i*1.5)*10),28,Color("519571"))
	draw_rect(Rect2(9,93,372,29),Color("236355"))
	for x in [114,189,244]:
		draw_rect(Rect2(x,73,45,37),Color("f5c876"))
		draw_rect(Rect2(x+14,85,12,25),Color("553d36"))
		draw_colored_polygon(PackedVector2Array([Vector2(x-8,76),Vector2(x+22,54),Vector2(x+52,76)]),Color("bd4933"))
	for x in [59,329]:
		draw_line(Vector2(x,112),Vector2(x+8,40),Color("473b27"),7.)
		for j in 7:
			var p=Vector2(x+8,40)
			var d=Vector2.RIGHT.rotated(j*TAU/7)
			draw_colored_polygon(PackedVector2Array([p,p+d*38+Vector2.DOWN*6,p+d.rotated(.42)*22]),Color("135347"))
	draw_string(ThemeDB.fallback_font,Vector2(0,153),title,HORIZONTAL_ALIGNMENT_CENTER,390,28,Color("133f37"))
	draw_string(ThemeDB.fallback_font,Vector2(0,174),reward,HORIZONTAL_ALIGNMENT_CENTER,390,14,Color("93422c"))
