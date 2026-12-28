extends Control
const F=preload("res://scripts/town/founder.gd")
const P=preload("res://scripts/ui/paper.gd")
const INK=Color("143e34")
const GOLD=Color("efbb46")
const CREAM=Color("fff2ce")
const EDGE=Color("c59545")
const BASE=Vector2(1260,748)
const CONFIRM=Rect2(928,650,275,44)
const EXIT=Rect2(1130,10,102,49)
var community:Node
var on_pick:Callable
var close:Callable
var selected:=0
var nodes:=[]
var pending:=[]
var draft:Dictionary
var c:Dictionary:
	get:return skill_state()
var zoom:=1.
var origin:=Vector2.ZERO

func skill_state():return community.c

func skill_effect(i):return F.EFFECTS[i]

func _ready():
	set_meta("dispose_after_close",true)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	for i in 38:
		nodes.append(Rect2(43+138*(i/5),125+81*(i%5),138,81) if i<30 else Rect2(43+207*((i-30)%4),573+62*((i-30)/4),201,56))
	rebuild()

func rebuild():
	draft={"founder":c.get("founder",{}).duplicate()}
	for i in pending.duplicate():
		if F.ready(draft,i) and draft.founder.size()-c.get("founder",{}).size()<community.points():
			draft.founder[str(i)]=true
		else: pending.erase(i)
	queue_redraw()

func inspect(i):
	selected=i
	queue_redraw()

func toggle(i):
	inspect(i)
	if pending.has(i): pending.erase(i)
	elif F.ready(draft,i) and pending.size()<community.points(): pending.append(i)
	rebuild()

func confirm():
	var requested=pending.duplicate()
	rebuild()
	if requested!=pending: return
	for i in pending: on_pick.call(str(i))
	pending.clear()
	rebuild()

func keys(e):
	if not e is InputEventKey or not e.pressed or e.echo: return false
	match e.keycode:
		KEY_U,KEY_ESCAPE: close.call()
		KEY_ENTER,KEY_KP_ENTER: confirm()
		KEY_SPACE: toggle(selected)
		KEY_LEFT: inspect(maxi(30 if selected>=30 else 0,selected-(1 if selected>=30 else 5)))
		KEY_RIGHT: inspect(mini(37 if selected>=30 else 29,selected+(1 if selected>=30 else 5)))
		KEY_DOWN: inspect(mini(37,selected+4) if selected>=30 else (30+mini(3,selected/5) if selected%5==4 else selected+1))
		KEY_UP: inspect(selected-4 if selected>=34 else ((selected-30)*5+4 if selected>=30 else maxi(0,selected-1)))
		_:return false
	return true

func _gui_input(e):
	if not e is InputEventMouse: return
	var at=(e.position-origin)/zoom
	var click=e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed
	if click and EXIT.has_point(at): close.call()
	elif click and CONFIRM.has_point(at): confirm()
	else:
		for i in nodes.size():
			if not nodes[i].has_point(at): continue
			if click: toggle(i)
			elif selected!=i: inspect(i)
			return

func box(r,col,border=Color.TRANSPARENT,w=1):
	draw_rect(r,col)
	if border.a>0: draw_rect(r,border,false,w)

func txt(word,x,y,w,pt=13,col=INK,serif=false,align=HORIZONTAL_ALIGNMENT_LEFT,lines=1):
	var font=P._font("founder",PackedStringArray(["Georgia","Rockwell"]),700) if serif else ThemeDB.fallback_font
	var text=str(word)
	if lines==1:
		while pt>8 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w: pt-=1
		draw_string(font,Vector2(x,y),text,align,w,pt,col)
	else:
		draw_multiline_string(font,Vector2(x,y),text,align,w,pt,lines,col)

func meter(x,y,w,have,total,col,bg):
	for i in total: box(Rect2(x+w*i/total,y,w/total-3,3),col if i<have else bg)

# Stroke coordinates on a 10 by 10 stamp, one engraved mark per skill.
const STAMPS=[
"111919", "155195", "1595", "1191991911 115591", "5193919559251151",
"2181919799 91111989 715343376749", "129293635546363918281412 3646", "42525583877358483517423342","1522335272829588592515 1646546586","1199775979 9119335131",
"111919998981313111 1444 1747 6869", "155195 5159 2288 2882 3241516172 3849596978", "155195 253939797985 49565669","1734537281 29363929 49545949 69727969","1728799817 2426767424 3868",
"11234345161511 18293818 657481937765 79889879","1227878212 14248494 4456666444","191312344272919577784819 4565","213242332421 1926386789 6172837465 768799","1317195951 45557565957577",
"312233 718273 365878 1351829588592513","14238288161514 26394936 9397","1918373342516375779919","5153837669594836254551 386969","1826271124334252617382919577593918",
"59551511245255 558281857655 195989","3161 415325178987655361 2676 4565","1274919579582612 267495 476895","1171771511 3383893933 4575 4777","2272828879181222 1474 3666 4557",
"5159 1595 243172868879382624","155195","1595","13217293591513 1595 35517559","213242332421 1926386789 6172837465 768799","1826271124334252617382919577593918","3551527283 344368769857372534 2757 4548 3161","1292991912 1595 4456666444"]
func stamp(i,p,r,col):
	var pen=maxf(1.45,r*.105)
	if i in [0,4]:
		txt("$",p.x-r,p.y+r*.48,2*r,int(r*1.35),col,true,1)
	if i in [20,30,36]: draw_arc(p+Vector2.DOWN*r*(.26 if i==36 else 0.),r*(.64 if i==36 else .85),0,TAU,36,col,pen,true)
	var paths=STAMPS[i]
	match i:
		0: paths="1191975759191711"
		1,31: paths="21317191841621 1419298984 49566669 16344556748694"
		2,32: paths="14519414 192999 2528 4548 6568 8588"
		10: paths="11313797991911 1222 1525 4759 7789"
		11: paths="5159 1595 2288 2882 3242516272 3848596878"
		12: paths="155195 2529494656697985"
		13: paths="1734537281 29263939 49445959 69627979"
		20: paths="3334 7374 365876"
		25: paths="595511122455 558281857655 195989"
		36: paths="4251517182 32426263 5459 2787"
	for path in paths.split(" "):
		var pts=PackedVector2Array()
		for j in range(0,path.length()-1,2):
			pts.append(p+(Vector2(int(path[j]),int(path[j+1]))-Vector2(5,5))*r*.21)
		if pts.size()>1: draw_polyline(pts,col,pen,true)

func _draw():
	zoom=minf(size.x/BASE.x,size.y/BASE.y)
	origin=(size-BASE*zoom)*.5
	draw_rect(Rect2(Vector2.ZERO,size),Color("103f35"))
	draw_set_transform(origin,0,Vector2.ONE*zoom)
	for d in [7,11]: box(Rect2(Vector2.ONE*d,BASE-Vector2.ONE*d*2),Color.TRANSPARENT,EDGE)
	draw_circle(Vector2(65,41),26,GOLD)
	draw_circle(Vector2(65,41),22,INK,false,1.5,true)
	for a in [0,6]:draw_arc(Vector2(62,31+a),17,.12,2.43,24,INK,5,true)
	txt("B A N A N A   C O M P A N Y     /     O F F I C E   O F   T H E   P R E S I D E N T",108,29,550,11,GOLD)
	txt("Founder Skills",106,60,520,33,CREAM,true)
	var p=community.progress()
	txt("Level "+str(p.level),785,38,85,16,CREAM,true)
	txt("%s / %d XP"%[p.xp,p.goal],865,38,99,12,CREAM,false,2)
	box(Rect2(785,49,179,5),Color("072821"))
	box(Rect2(785,49,179*p.xp/p.goal,5),GOLD)
	box(Rect2(981,21,139,41),Color("195343"),EDGE)
	txt("%d   SKILL POINTS"%(community.points()-pending.size()),986,47,129,15,CREAM,true,1)
	txt("U     Close",1132,47,92,14,CREAM,true,1)
	for rect in [Rect2(31,80,852,631),Rect2(901,80,329,631)]:
		box(rect,Color("f7ebc9"),EDGE,2)
		box(rect.grow(-5),Color.TRANSPARENT,Color("daba7e"))
	for b in 6:
		var x=43+138*b
		var color=Color(F.COLORS[b])
		box(Rect2(x,91,136,36),color)
		txt(F.BRANCHES[b],x+2,112,132,15,CREAM,true,1)
		meter(x+27,119,85,F.depth(draft,b),5,GOLD,color.darkened(.3))
		box(Rect2(x,127,136,406),Color(color,.042))
		draw_dashed_line(Vector2(x+69,127),Vector2(x+69,484),color.lightened(.32),1.4,4)
	txt("Hybrid skills",44,557,140,17,INK,true)
	txt("Required points in each branch",188,556,280,12)
	draw_line(Vector2(399,552),Vector2(868,552),EDGE)
	for i in 38: medal(i)
	sidebar()
	txt("Click to select or undo     •     Space to select     •     Enter to confirm     •     Closing discards selections",40,728,1160,12,CREAM)

func medal(i):
	var rect=nodes[i]
	var hybrid=i>=30
	var col=Color(F.COLORS[F.PAIRS[i-30][0] if hybrid else i/5])
	var owned=F.owned(c,i)
	var staged=i in pending
	var locked=not F.ready(draft,i) and not owned and not staged
	var ink=Color("948666") if locked else col
	var fill=GOLD if staged else (col if owned else (Color("eadfbe") if locked else CREAM))
	var pos=rect.position+(Vector2(24,28) if hybrid else Vector2(69,29))
	if hybrid:
		var a=F.PAIRS[i-30]
		box(rect,Color("ffe6a2") if i==selected or staged else Color("fff6da"),GOLD if i==selected else EDGE)
		var other=Color(F.COLORS[a[2]])
		var dx=Vector2.RIGHT*20
		var dy=Vector2.DOWN*20
		draw_colored_polygon([pos-dx,pos-dy,pos+dx,pos+dy],col)
		draw_colored_polygon([pos-dx,pos+dx,pos+dy],other)
		stamp(i,pos,13,CREAM)
		if i==36:
			txt("Weapons Grade\nPotassium",pos.x+24,pos.y-10,130,12,ink if locked else INK,true,0,2)
		else: txt(F.NAMES[i],pos.x+24,pos.y-3,130,12,ink if locked else INK,true)
		txt("%s %d + %s %d"%[F.BRANCHES[a[0]],a[1],F.BRANCHES[a[2]],a[3]],pos.x+24,pos.y+19 if i==36 else pos.y+13,143,10)
		pos+=Vector2(160,0)
	else:
		var req=F.PAIRS[selected-30] if selected>=30 else []
		if i==selected or (req and i in [5*req[0]+req[1]-1,5*req[2]+req[3]-1]):
			draw_circle(pos,26,GOLD,false,3,true)
		draw_circle(pos,22,fill,true,-1,true)
		draw_circle(pos,22,ink,false,2,true)
		draw_circle(pos,19,CREAM if owned else ink,false,1,true)
		stamp(i,pos,14,CREAM if owned else ink)
		box(Rect2(pos.x-64,pos.y+24,128,25),Color("f7ebc9"))
		txt(F.NAMES[i],pos.x-67,pos.y+39,134,12,ink if locked else INK,true,1)
		pos+=Vector2(16,16)
	draw_circle(pos,8,CREAM)
	draw_circle(pos,7,ink if locked else (Color("206148") if owned else GOLD))
	if locked:
		draw_arc(pos,2.1,PI,TAU,12,CREAM,1.4)
		box(Rect2(pos-Vector2(3,0),Vector2(6,4)),CREAM)
	else: txt("✓" if owned or staged else "✦",pos.x-7,pos.y+4,14,11,CREAM if owned else INK,false,1)

func sidebar():
	var i=selected
	var pair=F.PAIRS[i-30] if i>=30 else [i/5,i%5]
	var col=Color("956136") if i>=30 else Color(F.COLORS[i/5])
	var center=Vector2(1065,193)
	var rect=Rect2(920,100,290,186)
	box(rect,col)
	for j in 20:
		var pts=Geometry2D.intersect_polygons([center,center+Vector2.from_angle(j*PI/10)*215,center+Vector2.from_angle((j+.5)*PI/10)*215],[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])
		for tri in pts:draw_colored_polygon(tri,col.darkened(.1))
	draw_circle(center,63,col)
	draw_circle(center,63,CREAM,false,1.6,true)
	stamp(i,center,49,CREAM)
	txt("HYBRID SKILL" if i>=30 else F.BRANCHES[i/5].to_upper(),924,315,283,13,col,true)
	txt(F.NAMES[i],924,346,283,22,INK,true,0,2)
	txt(skill_effect(i),924,396,282,15,INK,false,0,5)
	txt("REQUIRES",924,500,282,12,col,true)
	for j in range(0,pair.size(),2):
		var b=pair[j]
		var n=pair[j+1]
		var y=525+35*j
		var color=Color(F.COLORS[b])
		txt(F.BRANCHES[b] if n else "Starting skill",924,y,196,14,color,true)
		if not n: continue
		txt("%d / %d pts"%[F.depth(draft,b),n],1120,y,87,13,color,true,2)
		meter(924,y+9,285,F.depth(draft,b),n,color,Color("d7c9a4"))
		txt("Through "+F.NAMES[b*5+n-1],924,y+30,282,12,color)
	if F.owned(c,i): txt("Learned",924,488,280,13,INK,true)
	box(CONFIRM,INK if pending else Color("e3d6b2"),EDGE)
	txt("Confirm %d selected"%pending.size() if pending else "Select skills to confirm",930,678,270,16,CREAM if pending else INK,true,1)
