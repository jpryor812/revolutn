extends HBoxContainer
## Live route diagram. Each stop doubles as a shortcut to its journal page.
const Paper = preload("res://scripts/ui/paper.gd")
const SPRUCE = Color("174840")
const GOLD = Color("f1bf46")
const BRICK = Color("ab432f")

func setup(activate,stops):
	add_theme_constant_override("separation",3)
	for i in stops.size():
		var stop = stops[i]
		var button = Button.new()
		button.flat = true
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0,91)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = stop[3]
		button.pressed.connect(activate.bind(stop[4]))
		add_child(button)
		button.draw.connect(paint.bind(button,i,stop))
		button.mouse_entered.connect(button.queue_redraw)
		button.mouse_exited.connect(button.queue_redraw)
	return self

func paint(canvas,index,stop):
	var w = canvas.size.x
	var ink = BRICK if stop[2] else SPRUCE
	var hover = canvas.is_hovered() or canvas.has_focus()
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Paper.FORM if hover else Color("f5dfc0" if stop[2] else "ece4ca"))
	canvas.draw_rect(Rect2(0,0,w,3),ink)
	canvas.draw_string(Paper.plate(),Vector2(0,21),stop[0],HORIZONTAL_ALIGNMENT_CENTER,w,13,ink)
	canvas.draw_string(Paper.typed_bold(),Vector2(0,81),stop[1],HORIZONTAL_ALIGNMENT_CENTER,w,14,ink)
	canvas.draw_set_transform(Vector2(w*.5,46))
	if index<4:
		canvas.draw_polyline(PackedVector2Array([Vector2(w*.5-15,-5),Vector2(w*.5-10,0),Vector2(w*.5-15,5)]),Paper.KRAFT_DARK,2,true)
	match index:
		0:
			canvas.draw_line(Vector2(-2,15),Vector2(0,-6),ink,4,true)
			for d in [-1,1]:
				for y in [-12,-3]:
					var pts = [Vector2(0,-5),Vector2(6*d,y-5),Vector2(14*d,y-5),Vector2(20*d,y+3),Vector2(8*d,y)]
					canvas.draw_colored_polygon(PackedVector2Array(pts),ink)
			for k in 3: canvas.draw_circle(Vector2(4+3*k,2-k),2.6,GOLD)
		1:
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-22,-4),Vector2(0,-17),Vector2(22,-4)]),ink)
			canvas.draw_rect(Rect2(-17,-3,34,18),ink)
			canvas.draw_rect(Rect2(-10,0,20,15),GOLD)
			for k in 3: canvas.draw_rect(Rect2(-10,3+4*k,20,1),ink)
		2:
			canvas.draw_rect(Rect2(-19,-6,31,14),ink)
			canvas.draw_line(Vector2(9,6),Vector2(23,-6),ink,3,true)
			for x in [-14,-4]: crate(canvas,x,-12)
			for x in [-11,7]:
				canvas.draw_circle(Vector2(x,10),6,ink)
				canvas.draw_circle(Vector2(x,10),2.5,GOLD)
		3:
			for x in [-17,-6,5]: crate(canvas,x,-7)
			crate(canvas,-6,-17)
			canvas.draw_rect(Rect2(-21,4,42,4),ink)
			for x in [-16,13]: canvas.draw_rect(Rect2(x,8,4,7),ink)
		4:
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-22,5),Vector2(22,5),Vector2(12,15),Vector2(-15,15)]),ink)
			for x in [-10,5]:
				canvas.draw_rect(Rect2(x,-17,2,24),ink)
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(x+3,-16),Vector2(x+3,2),Vector2(x+15,2)]),GOLD)

func crate(canvas,x,y):
	canvas.draw_rect(Rect2(x,y,10,10),GOLD)
	canvas.draw_rect(Rect2(x,y,10,10),Paper.PENCIL,false,1)
	canvas.draw_line(Vector2(x,y),Vector2(x+10,y+10),Paper.PENCIL,1,true)
