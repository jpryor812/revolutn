extends Control
## Original two-colour fruit-label cuts. Redraw only when a control changes size.
const Pine=Color("103f39")
const Jade=Color("187360")
const Gold=Color("ffcb47")
const Pulp=Color("fff2cf")
const Red=Color("b73425")
var motif=""
var tint=Gold

static func cut(kind:String,w:float,h:float,ink:=Gold):
	var woodcut=new()
	woodcut.motif=kind
	woodcut.clip_contents=kind=="coast"
	woodcut.tint=ink
	woodcut.custom_minimum_size=Vector2(w,h)
	woodcut.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return woodcut

func poly(a:Array,c:Color):
	var pts=PackedVector2Array()
	for k in range(0,a.size(),2): pts.append(Vector2(a[k],a[k+1]))
	draw_colored_polygon(pts,c)

func stroke(a:Array,c:Color,w:=1.5):
	var pts=PackedVector2Array()
	for k in range(0,a.size(),2): pts.append(Vector2(a[k],a[k+1]))
	draw_polyline(pts,c,w,true)

func leaf(base:Vector2,angle:float,length:float,ink:Color):
	var stem=Vector2.from_angle(angle)*length
	var side=stem.orthogonal()*.2
	var pts=PackedVector2Array([base,base+stem*.25+side*.85,base+stem*.59+side,base+stem*.83+side*.66,base+stem])
	for i in [8,7,6,5,4,3,2,1]:
		pts.append(base+stem*i*.1-side*sin(i*.31))
		pts.append(base+stem*(i*.1-.052)-side*sin(i*.31)*.48)
	draw_colored_polygon(pts,ink)
	draw_line(base,base+stem*.83,Color(Pine,.55),.9,true)

func seal():
	var mid=Vector2(32,32)
	draw_circle(mid,31,Gold)
	draw_circle(mid,28,Pine)
	draw_arc(mid,25,0,TAU,64,Pulp,1.1,true)
	for a in 28:
		var v=Vector2.from_angle(a*TAU/28)
		draw_line(mid+v*28,mid+v*30,Pine,1.)
	# Three fruit and the cut stalk.
	for i in 3:
		var x=17.+i*4
		var y=17.+i*5
		var curve=Curve2D.new()
		curve.add_point(Vector2(x,y),Vector2.ZERO,Vector2(1,17))
		curve.add_point(Vector2(47,40+i*2-6),Vector2(-11+i,8),Vector2.ZERO)
		var pts=curve.tessellate(5,2.)
		draw_polyline(pts,Pine,8,true)
		draw_polyline(pts,Gold,5.8,true)
		draw_polyline(pts,Pulp,1.1,true)
		draw_circle(pts[-1],1.65,Red)
	stroke([24,27,17,17,16,13],Gold,4.)
	leaf(Vector2(19,18),-.16,21,Color("72be79"))
	poly([43,16,44.5,21,49,23,44.5,24,43,29,41.5,24,37,23,41.5,21],Pulp)

func coast():
	# Steam, cane and coast in the style of a three-plate produce advertisement.
	draw_rect(Rect2(0,0,240,64),Pine)
	draw_circle(Vector2(156,38),33,Gold)
	for i in 6: draw_rect(Rect2(121,32+i*3,70,.9),Color("ed9135"))
	poly([0,18,41,35,65,20,83,29,101,16,132,42,169,49,196,28,208,31,239,13,240,64,0,64],Jade)
	poly([0,54,50,37,109,48,198,49,240,37,240,64,0,64],Pine)
	for i in 3:
		var x=106+i*11
		var y=9+i%2*5
		stroke([x,y,x+3,y+2,x+6,y-1],Pulp,1.)
	for x in [125,179]:
		stroke([x,43,x,22,x+12,39],Pine,1.)
	poly([112,40,151,41,194,38,187,48,120,48],Pine)
	draw_rect(Rect2(135,31,37,10),Pulp)
	draw_rect(Rect2(133,30,41,2),Pine)
	draw_rect(Rect2(147,19,7,11),Red)
	draw_rect(Rect2(147,18,7,3),Pine)
	for j in 7: draw_rect(Rect2(137+j*5,34,3,4),Pine)
	stroke([116,43,162,44,190,42],Red,1.8)
	for j in 21:
		var x=63+(j*37)%129
		var y=49+j%5*3
		draw_line(Vector2(x,y),Vector2(x+8+j%7,y),Jade if j%3 else Gold,1.)
	for s in [-1,1]:
		var p=Vector2(28 if s<0 else 219,21 if s<0 else 28)
		stroke([p.x,p.y,p.x+s*8,44,p.x+s*11,64],Gold,3.)
		for i in 7:
			leaf(p,-2.96+i*.71,22+(i*7)%11,Color("64ac74") if i%2 else Gold)
		for i in 5:
			leaf(Vector2(0 if s<0 else 240,64),(-1.25 if s<0 else -3.1)+i*.3,42+i*4,Jade if i%2 else Color("86b467"))

func _draw():
	if motif=="seal":
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE*minf(size.x,size.y)/64.)
		seal()
	elif motif=="coast":
		var scale_by=minf(size.x/240.,size.y/64.)
		draw_set_transform(Vector2((size.x-240*scale_by)*.5,0),0,Vector2.ONE*scale_by)
		coast()
	elif motif=="trim":
		draw_rect(Rect2(Vector2.ZERO,size),tint)
		for x in range(6,int(size.x)-16,22):
			poly([x-4,size.y*.5,x,0,x+4,size.y*.5,x,size.y],Pine)
			draw_circle(Vector2(x+11,size.y*.5),1.3,Red)
	elif motif=="rule":
		var mid=size.x*.5
		for y in [2,5]:
			draw_line(Vector2(0,y),Vector2(mid-11,y),tint,1.)
			draw_line(Vector2(mid+11,y),Vector2(size.x,y),tint,1.)
		poly([mid-7,3.5,mid,0,mid+7,3.5,mid,7],tint)
