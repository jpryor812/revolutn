extends Control
## One side elevation per class. The sea chart and fleet list share the same drawings.
var kind="schooner"
const INK=Color("1f3642")
const IVORY=Color("fff2cd")
const RED=Color("ad4430")
const GOLD=Color("e6a638")

func _draw():
	paint(self,kind,size*.5,minf(size.x/100.,size.y/58.))

static func paint(canvas:CanvasItem,id:String,center:Vector2,scale_factor:float):
	canvas.draw_set_transform(center-Vector2(50,29)*scale_factor,0,Vector2.ONE*scale_factor)
	var rect=func(x,y,w,h,col): canvas.draw_rect(Rect2(x,y,w,h),col)
	var line=func(x,y,u,v,w,col=INK): canvas.draw_line(Vector2(x,y),Vector2(u,v),col,w,true)
	var shape=func(points,color):
		var poly=PackedVector2Array(points)
		canvas.draw_colored_polygon(poly,color)
		poly.append(poly[0])
		canvas.draw_polyline(poly,INK,1.1,true)
	var hull=INK
	if id=="schooner":
		hull=Color("00675e")
		for x in [30,53,75]:
			line.call(x,40,x-2,4,1.6)
			shape.call([Vector2(x-4,9),Vector2(x-19,18),Vector2(x-20,36),Vector2(x-2,37)],Color("008c85") if x==53 else IVORY)
			line.call(x-19,32,x-3,33,2.6,Color("ffc526"))
			line.call(x-19,35,x-3,36,1.8,hull)
		shape.call([Vector2(42,16),Vector2(48,23),Vector2(42,30),Vector2(36,23)],Color("ffc526"))
		shape.call([Vector2(75,12),Vector2(93,35),Vector2(78,36)],IVORY)
		line.call(82,42,99,34,2)
		rect.call(40,4,11,4,Color("f54c35"))
	else:
		var liner=id=="liner"
		var cargo=id=="freighter"
		if liner: hull=Color("fffefa")
		for x in [17,80]:
			line.call(x,43,x,11 if cargo or liner else 21,1.6)
			if cargo:
				line.call(x,31,x+14,18,2,GOLD)
				line.call(x,12,x+14,18,1)
				rect.call(x-9,37,19,4,RED)
			else: line.call(x,15 if liner else 22,3 if x<50 else 95,40,1)
		var w=28 if cargo else (76 if liner else 60)
		for i in (3 if liner else 2):
			var left=50-w*.5+5*i
			rect.call(left,31-7*i,w-10*i,10,IVORY)
			rect.call(left-2,30-7*i,w+4-10*i,2,INK)
			for j in range(3,w-10*i-2,6): rect.call(left+j,33-7*i,3,3,INK)
		var width=10 if liner else 6
		rect.call(43,5,width,18,INK if not liner else GOLD)
		rect.call(43,7,width,4,RED)
		rect.call(43,4,width,3,INK)
	shape.call([Vector2(4,39),Vector2(68,40),Vector2(96,37),Vector2(85,50),Vector2(16,50)],hull)
	line.call(13,47,87,47,2.5,RED if id!="schooner" else GOLD)
	for x in range(18,86,7): canvas.draw_circle(Vector2(x,43),1.25,INK if id=="liner" else IVORY)
	line.call(7,52,91,52,2,Color("428787"))
	line.call(26,56,69,56,1.5,Color("67a3a1"))
	canvas.draw_set_transform(Vector2.ZERO)
