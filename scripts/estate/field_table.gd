extends Control
## A single paint pass for each five-day grid. Values are drawn from the
## journal's unrounded forecast. The day columns share the same right edges.
const DAYS=5
const GREEN=Color("10594e")
const INK=Color("302a22")
const RED=Color("aa3323")
const MUTED=Color("807b68")
const MINT=Color("dcece2")
const RULE=Color("c8cebc")
const LABEL=112
var lines=[]
var step=18
var today=1

func _init(rows,day,spacing,interactive):
	lines=rows
	step=spacing
	today=day
	custom_minimum_size.y=step*lines.size()
	mouse_filter=MOUSE_FILTER_PASS if interactive else MOUSE_FILTER_IGNORE

static func headers(day,units):
	var titles=["Today"]
	for i in range(1,DAYS): titles.append("Day %d"%(day+i))
	return [units,titles,"dates",""]

static func cell(n,kind,compact=false):
	if typeof(n)==TYPE_STRING: return n
	n=int(n)
	if not n and kind not in ["stock","cash"]: return "–"
	var sign="−" if n<0 or (n>0 and kind=="loss") else "+" if n>0 and kind=="gain" else ""
	var unit="$" if kind in ["money","cash"] else ""
	var amount=absi(n)
	if compact and amount>=1000:
		var divisor=1000000. if amount>=1000000 else 1000.
		var suffix="M" if amount>=1000000 else "k"
		return sign+unit+("%.1f"%[amount/divisor]).trim_suffix(".0")+suffix
	return sign+unit+str(amount)

func _get_tooltip(at):
	var index=floori(at.y/step)
	if index<0 or index>=lines.size(): return ""
	var line=lines[index]
	if line[2]=="dates": return ""
	var entries=[line[0]]
	for k in DAYS: entries.append("Day %d    %s"%[today+k,cell(line[1][k],line[3])])
	return "\n".join(entries)

func _draw():
	var font=ThemeDB.fallback_font
	var w=(size.x-LABEL)/DAYS
	for j in lines.size():
		var line=lines[j]
		var y=j*step
		var style=line[2]
		var pt=12 if style in ["dates","detail"] else 13
		var color=RED if style=="warning" else GREEN if style in ["dates","positive","total","cash"] else INK
		if style=="conditional": color=Color("185db7")
		if style in ["dates","cash"]:
			draw_rect(Rect2(0,y,size.x,step),MINT)
		elif style in ["total","warning","short"]:
			draw_line(Vector2(0,y),Vector2(size.x,y),RULE)
		var base=y+roundf((step-font.get_height(pt))/2.)+font.get_ascent(pt)
		var x=8 if style=="detail" else 3
		draw_string(font,Vector2(x,base),line[0],HORIZONTAL_ALIGNMENT_LEFT,LABEL-x,pt,color)
		for k in DAYS:
			var n=line[1][k]
			var value=cell(n,line[3])
			var ink=color
			if style!="dates":
				if n<0 or (n and (style=="short" or line[3]=="loss")): ink=RED
				elif not n and line[3] not in ["cash","stock"]: ink=MUTED
				if font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w-3:
					value=cell(n,line[3],true)
			draw_string(font,Vector2(roundf(LABEL+k*w),base),value,HORIZONTAL_ALIGNMENT_RIGHT,floorf(w)-3,pt,ink)
