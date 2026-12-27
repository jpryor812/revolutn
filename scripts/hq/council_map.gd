extends Control
## Survey chart, drawn once per journal refresh. Section coordinates are
## schematic. The distance in the council readout sets actual route times.
signal picked(index)
const SEA=Color("1a5962")
const INK=Color("15392f")
const PAPER=Color("fff5cf")
const RED=Color("ad3527")
const COAST=[
	[0.,.16],[.04,.06],[.33,.02],[.48,.05],[.63,.015],[.94,.05],
	[.995,.20],[.96,.4],[1.,.63],[.97,.94],[.91,.99],[.79,.96],
	[.73,.80],[.53,.88],[.39,.83],[.22,.88],[.17,.98],[.055,.98],
	[.006,.87],[.04,.66],[.005,.55],[.03,.33]]
var points=[]
var selected=-1

func setup(council):
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	custom_minimum_size.y=258
	selected=council.inspected
	var rig_types={}
	for rig in council.g.s.vehicles:
		if rig.partner<0:continue
		rig_types[int(rig.partner)]="rail" if rig.kind=="train" else rig_types.get(int(rig.partner),"road")
	for i in council.villages.size():
		var site=council.SITES[i]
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

func location(cell):
	return (cell+Vector2(.5,.5))*size/5.

func hit(at):
	for i in points.size():
		var distance=(location(points[i].cell)-at).abs()
		if points[i].seen and distance.x<size.x*.095 and distance.y<21.:return i
	return -1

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

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),SEA)
	var shore=PackedVector2Array()
	for pair in COAST:shore.append(Vector2(pair[0],pair[1])*size)
	shore.append(shore[0])
	draw_colored_polygon(shore,Color("c8cd9d"))
	draw_polyline(shore,Color("fff3c4"),4.,true)
	var stream=PackedVector2Array()
	for k in 51:
		var t=k*.02
		stream.append(Vector2(.6+.042*sin(t*17.)-.04*t,t)*size)
	draw_polyline(stream,Color("599999"),4.,true)
	var hq=location(Vector2(2,1))
	for p in points:
		if p.route=="":continue
		var dest=location(p.cell)
		if p.route=="rail":
			draw_line(hq,dest,INK,4.,true)
			draw_dashed_line(hq,dest,PAPER,2.,4.)
		else:
			draw_dashed_line(hq,dest,Color("884b24"),2.,6.)
	for i in points.size():
		var p=points[i]
		var at=location(p.cell)
		if p.label=="":draw_circle(at,3.,Color("818d66"))
		else:marker(at,p.label,p.color,i==selected)
	marker(hq,"HQ",SEA,false)
	draw_string(ThemeDB.fallback_font,Vector2(.22*size.x,size.y-12),"– –  Road     ═  Rail",HORIZONTAL_ALIGNMENT_CENTER,size.x*.56,13,PAPER)

func marker(at,title,color,active):
	var width=minf(size.x*.19,ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+16.)
	var rect=Rect2(at-Vector2(width*.5,11.),Vector2(width,22.))
	if active:draw_rect(rect.grow(3.),Color("ffd439"))
	draw_rect(rect,color)
	draw_rect(rect,INK,false,1.)
	draw_string(ThemeDB.fallback_font,rect.position+Vector2(1,16),title,HORIZONTAL_ALIGNMENT_CENTER,width-2.,13,INK if color.get_luminance()>.35 else PAPER)
