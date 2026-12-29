extends Control
## Survey chart, drawn once per journal refresh. Section coordinates are
## schematic. The distance in the council readout sets actual route times.
signal picked(index)
const SEA=Color("1a5962")
const INK=Color("15392f")
const PAPER=Color("fff5cf")
const RED=Color("ad3527")
# Points on the survey plate, in thousandths of its width and height.
const COAST=[
	[36,310],[65,254],[56,187],[92,93],[164,73],[213,105],[310,52],[384,96],[456,74],
	[515,110],[596,63],[660,81],[745,45],[793,107],[888,97],[921,172],[903,221],
	[959,320],[924,397],[964,473],[931,541],[955,619],[912,674],[937,798],
	[889,891],[817,864],[785,789],[798,730],[697,797],[629,787],[575,825],
	[546,917],[463,922],[394,809],[348,774],[233,770],[189,875],[99,894],[71,813],[90,745],
	[40,688],[76,607],[42,550],[65,455],[33,396],[59,355]]
var points=[]
var selected=-1

func setup(council):
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	custom_minimum_size.y=455
	clip_contents=true
	selected=council.inspected
	var rig_types={}
	for rig in council.g.s.vehicles:
		if rig.partner<0:continue
		rig_types[int(rig.partner)]="rail" if rig.kind=="train" else rig_types.get(int(rig.partner),"road")
	for i in mini(3,council.g.s.rivals.size()):companies[i+1]=council.g.s.rivals[i].name
	for i in council.villages.size():
		var site=council.SITES[i]
		cells[Vector2(site[8],site[9])]=SITES[i]
		var v=council.villages[i]
		var color=Color("e4a937")
		if v.partner:color=RED if v.warned else Color("207447")
		elif v.owner>=0:color=Color("74407e")
		var label=v.name if v.seen else ""
		var tip=label
		if v.partner:tip+="   •   %d / %d crates"%[v.stock,v.capacity]
		if v.warned:tip+="   •   Incoming raid"
		if v.owner>=0:tip+="   •   "+council.g.s.rivals[int(v.owner)].name
		if i==council.c.goal:label="Survey %d%%"%floori(council.c.search*100.)
		points.append({"cell":Vector2(site[8],site[9]),"label":label,"tip":tip,"seen":v.seen,
			"color":color,"route":rig_types.get(i,"")})
	queue_redraw()

# Stable save IDs map to survey positions. The first twelve encircle the
# island, four guard the palace, and the remaining five sit on spurs.
const SITES=[
	Vector2(.152,.31),Vector2(.305,.16),Vector2(.50,.135),Vector2(.695,.155),
	Vector2(.85,.305),Vector2(.88,.47),Vector2(.854,.635),
	Vector2(.70,.725),Vector2(.50,.697),Vector2(.30,.72),
	Vector2(.137,.645),Vector2(.11,.478),
	Vector2(.50,.33),Vector2(.653,.445),Vector2(.50,.565),Vector2(.345,.445),
	Vector2(.31,.303),Vector2(.69,.30),Vector2(.31,.578),Vector2(.693,.582),Vector2(.50,.855)]
const BASES=[Vector2(.142,.156),Vector2(.135,.808),Vector2(.863,.807),Vector2(.856,.16)]
var cells={}
var companies=["Your HQ","Imperial Fruit","El Dorado","Paradise Produce"]

func location(cell):
	return cells.get(cell,BASES[0])*size

func hit(at):
	var best=-1
	var closest=INF
	for i in points.size():
		var delta=(location(points[i].cell)-at).abs()
		if points[i].seen and delta.x<size.x*.077 and delta.y<20 and delta.length()<closest:
			best=i
			closest=delta.length()
	return best

func _gui_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var i=hit(event.position)
		if i>=0:
			accept_event()
			picked.emit(i)
	elif event is InputEventMouseMotion:
		var i=hit(event.position)
		mouse_default_cursor_shape=CURSOR_POINTING_HAND if i>=0 else CURSOR_ARROW
		tooltip_text=points[i].tip if i>=0 else ""

func coast():
	var outline=PackedVector2Array()
	for i in COAST.size():
		var a=Vector2(COAST[i][0],COAST[i][1])
		var b=Vector2(COAST[(i+1)%COAST.size()][0],COAST[(i+1)%COAST.size()][1])
		for k in 8:
			var pt=a.lerp(b,k/8.)
			pt+=(b-a).normalized().orthogonal()*sin(k*PI/8.)*(6.*sin(i*3.+k*2.3)+5.*cos(i+k))
			outline.append(pt*size*.001)
	return outline

func peak(at,h):
	var summit=at+Vector2(0,-h)
	var left=at-Vector2(h*.88,0)
	var right=at+Vector2(h*.93,0)
	draw_colored_polygon([left,summit,right],Color("e4c078"))
	draw_colored_polygon([summit,right,at+Vector2(-h*.16,0)],Color("946541"))
	draw_polyline([left,summit,right],Color("765739"),1.3,true)
	for i in 4:
		var from=summit.lerp(left,.43+i*.14)
		draw_line(from,from+Vector2(h*.11,h*.02),Color("b78451"),1.)

func wood(at,r):
	draw_line(at,at+Vector2(0,r*1.45),Color("426348"),1.)
	draw_circle(at,r,Color("39725b"))
	draw_circle(at-Vector2(.23,.25)*r,r*.81,Color("71944c"))

func compass(at):
	draw_arc(at,16,0,TAU,40,PAPER,1.,true)
	for i in 8:
		var v=Vector2.UP.rotated(i*PI/4.)
		var tip=at+v*(22 if i%2==0 else 11)
		draw_colored_polygon([at+v.orthogonal()*3,tip,at],PAPER)
		draw_colored_polygon([at-v.orthogonal()*3,tip,at],Color("ddab54"))
	draw_string(ThemeDB.fallback_font,at+Vector2(-4,-25),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,11,PAPER)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),SEA)
	for y in range(10,int(size.y),17):
		for x in range(y%35,int(size.x),43):
			var a=Vector2(x,y)
			draw_polyline([a,a+Vector2(5,2),a+Vector2(10,0)],Color("448185"),1.,true)
	var shore=coast()
	var loop=shore.duplicate()
	loop.append(shore[0])
	for band in [[23,"277779"],[14,"559994"],[8,"96bc9e"],[5,"f9e1a1"]]:
		draw_polyline(loop,Color(band[1]),band[0],true)
	draw_colored_polygon(shore,Color("e1d195"))
	# Build the wooded interior from successively smaller contour rings.
	for k in 4:
		var contour=PackedVector2Array()
		for pt in shore:
			var t=.06+k*.105+.04*sin(pt.x*.052+k*.7)*cos(pt.y*.05)
			contour.append(pt.lerp(size*Vector2(.5,.44),t))
		draw_colored_polygon(contour,Color(["c5c982","b6c47c","a6ba74","97af6c"][k]))
	var rng=RandomNumberGenerator.new()
	rng.seed=781
	for patch in [Vector2(.16,.33),Vector2(.27,.56),Vector2(.43,.65),Vector2(.67,.27),Vector2(.79,.5),Vector2(.86,.71),Vector2(.13,.74),Vector2(.45,.26)]:
		for i in 34:
			var at=patch*size+Vector2(rng.randfn(0,20),rng.randfn(0,11))
			if Geometry2D.is_point_in_polygon(at,shore):wood(at,rng.randf_range(2.,4.3))
	for ridge in [Vector2(.23,.22),Vector2(.68,.62),Vector2(.37,.44),Vector2(.78,.23)]:
		for i in 8:
			peak(ridge*size+Vector2(i*10-35,sin(i*3.)*6+i*1.1),rng.randf_range(10.,23.))
	var stream=PackedVector2Array()
	for k in 81:
		var t=k/80.
		stream.append(Vector2(.59+.032*sin(t*17.)-.04*t+.009*cos(t*33.),.079+.72*t)*size)
	draw_polyline(stream,Color("efdc99"),6.,true)
	draw_polyline(stream,Color("3a9097"),3.5,true)
	var hq=BASES[0]*size
	# Double ink lines mark the survey network. Only assigned vehicles
	# receive an active freight overlay.
	for i in 12:
		if i%3==2:
			var corner=BASES[[3,2,1,0][i/3]]*size
			track(SITES[i]*size,corner)
			track(corner,SITES[(i+1)%12]*size)
		else:track(SITES[i]*size,SITES[i+1]*size)
	for i in 4:
		track(SITES[12+i]*size,SITES[12+(i+1)%4]*size)
		track(SITES[12+i]*size,SITES[1+3*i]*size)
	for branch in [[0,16,15],[4,17,13],[10,18,14],[6,19,13],[8,20]]:
		for k in range(1,branch.size()):track(SITES[branch[k-1]]*size,SITES[branch[k]]*size)
	for p in points:
		if p.route=="" and not p.label.begins_with("Survey"):continue
		var dest=location(p.cell)
		if p.route=="rail":
			draw_line(hq,dest,INK,4.,true)
			draw_dashed_line(hq,dest,PAPER,2.,4.)
		elif p.route=="road":draw_dashed_line(hq,dest,Color("884b24"),2.,6.)
		else:draw_dashed_line(hq,dest,Color("c08021"),2.,3.)
	palace(size*Vector2(.5,.445))
	for i in points.size():
		var p=points[i]
		var at=location(p.cell)
		if p.label=="":
			draw_circle(at,8.,Color("796839"),true,-1,true)
			draw_circle(at,6.5,Color("f7e6b3"),true,-1,true)
			draw_circle(at,2.,Color("978055"))
		else:marker(at,p.label,p.color,i==selected)
	for i in 4:
		var at=BASES[i]*size
		var ink=[Color("135441"),Color("8e3229"),Color("89521b"),Color("4a4278")][i]
		draw_line(at,at+Vector2(0,-33),INK,2.)
		draw_colored_polygon([at+Vector2(0,-33),at+Vector2(21,-28),at+Vector2(0,-22)],ink)
		marker(at,companies[i],ink,false)
	compass(Vector2(.047*size.x,37))
	draw_string(ThemeDB.fallback_font,Vector2(.22*size.x,size.y-12),"– –  Road       ═  Rail",HORIZONTAL_ALIGNMENT_CENTER,size.x*.56,12,PAPER)
	draw_rect(Rect2(Vector2.ONE,size-Vector2.ONE*2),Color("d6b473"),false,2.)

func track(a,b):
	draw_line(a,b,Color("937748"),4.,true)
	draw_line(a,b,Color("f6da95"),2.,true)

func palace(at):
	draw_circle(at,32.,Color("724526"),true,-1,true)
	draw_circle(at,30.,Color("ffe8a9"),true,-1,true)
	draw_circle(at,27.,Color("85462e"),true,-1,true)
	draw_colored_polygon([at+Vector2(-17,-9),at+Vector2(0,-19),at+Vector2(17,-9)],PAPER)
	for x in [-13,-5,3,11]:draw_rect(Rect2(at+Vector2(x,-7),Vector2(3,10)),PAPER)
	draw_line(at+Vector2(-16,5),at+Vector2(16,5),PAPER,2.)
	draw_string(ThemeDB.fallback_font,at+Vector2(-22,17),"Palace",HORIZONTAL_ALIGNMENT_CENTER,44,10,PAPER)

func marker(at,title,color,active):
	var font=ThemeDB.fallback_font
	var pts=12
	while pts>9 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x+8>size.x*.15:pts-=1
	var width=minf(size.x*.15,font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x+10.)
	var rect=Rect2(at-Vector2(width*.5,10.),Vector2(width,20.))
	draw_rect(rect.grow(2.),Color("ffda58") if active else PAPER)
	draw_rect(rect,color)
	draw_rect(rect,INK,false,1.)
	draw_string(ThemeDB.fallback_font,rect.position+Vector2(1,14),title,HORIZONTAL_ALIGNMENT_CENTER,width-2.,pts,INK if color==Color("e4a937") else PAPER)
