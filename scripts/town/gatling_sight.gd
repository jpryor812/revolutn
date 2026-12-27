extends Control
## The hopper is attached to the sight. A single belt pitch advances per shot.
var kick:=0.
var rounds:=0

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE

func feed(n:int):
	rounds=n
	kick=1.
	queue_redraw()

func _process(dt):
	if kick>0:
		kick=maxf(0,kick-dt*4)
		queue_redraw()

func _draw():
	var mid:=size*.5
	var r:=mid.y*.85
	var ink:=Color("182224")
	var brass:=Color("d4ad60")
	draw_arc(mid,r*1.6,0,TAU,128,Color(0,0,0,.32),r*1.2,true)
	for i in 3:
		draw_arc(mid,r+i*4,0,TAU,128,[ink,brass,ink][i],3,true)
	for i in 4:
		var u:=Vector2.RIGHT.rotated(i*PI/2)
		draw_line(mid+u*4,mid+u*r,ink,1.6,true)
		draw_line(mid+u*r*.72,mid+u*r,ink,5,true)
		for j in range(1,6):
			var p:=mid+u*j*r*.105
			draw_line(p-u.orthogonal()*4,p+u.orthogonal()*4,ink,2)
	draw_circle(mid,2,Color("ed6232"))
	var base:=Vector2(mid.x,size.y-30.)
	draw_rect(Rect2(base-Vector2(0,17),Vector2(mid.x,34)),ink)
	for i in mini(rounds,32):
		var at:=base+Vector2(55+(i+kick)*30,0)
		draw_arc(at-Vector2(19,4),28,-.68,1.,16,Color("92561e"),14,true)
		draw_arc(at-Vector2(19,4),28,-.68,1.,16,Color("ffcc37"),11,true)
		draw_arc(at-Vector2(19,4),30,-.53,.91,16,Color("fff185"),3,true)
		draw_circle(at+Vector2(3,-22),3,Color("72502a"))
		for y in [-10,10]:
			draw_rect(Rect2(at+Vector2(-12,y-3),Vector2(30,6)),Color("52605b"))
			draw_circle(at+Vector2(2,y),4,brass)
		draw_rect(Rect2(at+Vector2(0,-8),Vector2(18,16)),brass)
		draw_circle(at+Vector2(9,0),3,ink)
		draw_circle(at+Vector2(8,-1),1.5,Color("ffe0a1"))
	draw_rect(Rect2(base-Vector2(50,27-kick*6),Vector2(100,60)),ink)
	draw_string(ThemeDB.fallback_font,base+Vector2(-48,10),str(rounds),HORIZONTAL_ALIGNMENT_CENTER,96,26,brass)
