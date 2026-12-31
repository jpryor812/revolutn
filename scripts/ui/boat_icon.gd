extends Control
## A shared silhouette on the fleet list, in Operations and on the chart.
const Art=preload("res://scripts/ui/journal_art.gd")
var kind="schooner"

func _ready():
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw():
	paint(self,kind,size*.5,minf(size.x/100.,size.y/58.))

static func paint(canvas:CanvasItem,id:String,center:Vector2,scale_factor:float):
	var texture=Art.plate("fleet/"+id,illustrate.bind(id),100,58,3)
	var extent=Vector2(100,58)*scale_factor
	canvas.draw_texture_rect(texture,Rect2(center-extent*.5,extent),false)

static func illustrate(id:String)->String:
	var liner=id=="liner"
	var sail=id=="schooner"
	var cargo=id=="freighter"
	var art="""<ellipse cx="49" cy="51" rx="45" ry="2.4" fill="#73aaa0"/>
	<path d="M14 54h17m4 1h31m4-1h12" fill="none" stroke="#418e89" stroke-width="1.3"/>
	<g stroke="#213b42" stroke-width="1.25">"""
	if sail:
		art+='''<path d="M4 39L25 12 49 6 73 13 97 39M23 38L47 8 71 38" fill="none" stroke-width=".8"/>
		<path d="M48 4Q55 1 62 5L58 7 61 10Q54 7 48 10" stroke="none" fill="#c4432c"/>'''
		for pair in [[25,10],[48,4],[71,11]]:
			var x=pair[0]
			var y=pair[1]
			art+='<path d="M%d 40V%d" stroke-width="2"/>'%[x,y]
			art+='<path d="M%d %d Q%d 21 %d 36 Q%d 33 %d 36Z" fill="%s"/>'%[x-2,y+3,x-23,x-21,x-12,x-2,"url(#hull)" if x==48 else "url(#linen)"]
			art+='<path d="M%d 32q8-2 16 0" stroke="#eca632" stroke-width="2.6" fill="none"/>'%(x-19)
		art+='''<path d="M74 15Q80 26 92 35L74 35Z" fill="url(#linen)"/>
		<path d="M39 16L44 23 39 29 34 23Z" fill="url(#brass)" stroke="none"/>'''
	else:
		art+='<path d="M12 39V14L31 38M84 39V15L96 39" fill="none"/>'
		if cargo:
			art+='<path d="M12 31L28 17M84 31L67 17" stroke="#b06b2b" stroke-width="2.4"/><path d="M28 17V29M67 17V29" fill="none"/>'
			for x in [14,27,54,67]:
				art+='<rect x="%d" y="30" width="13" height="9" fill="url(#oak)"/>'%x
		for x in ([32,47,62] if liner else [43]):
			art+='''<g transform="translate(%d 0)"><path d="M0 26L-3 6H6L9 26Z" fill="url(#brass)"/>
			<path d="M-3 6H6L7 11H-2Z" fill="#163844"/><path d="M-1 14H6" stroke="#c0422b" stroke-width="3"/></g>'''%x
		var decks=4 if liner else 3
		for n in decks:
			var x=(10 if liner else (35 if cargo else 19))+n*5
			var w=(79 if liner else (27 if cargo else 61))-n*8
			var y=33-n*6
			art+='<rect x="%d" y="%d" width="%d" height="7" rx="1" fill="url(#linen)"/>'%[x,y,w]
			for j in range(x+3,x+w-3,6):
				art+='<path d="M%d %dh2" stroke-width="2.3"/>'%[j,y+3]
		art+='<path d="M12 14l10 2-10 3" fill="#c33f2a" stroke="none"/>'
	art+='''<path d="M3 37Q40 41 98 36L87 49Q60 52 14 49Z" fill="url(#hull)" stroke-width="1.6"/>
	<path d="M7 39Q46 43 94 38" stroke="#f8c44b" fill="none" stroke-width="1.6"/>
	<path d="M14 48Q50 50 87 48" stroke="#cb5230" fill="none" stroke-width="2"/>
	<path d="M8 51H32M45 52H61M76 51H93" stroke="#f9f4ce" fill="none"/></g>'''
	for x in range(18,86,7):
		art+='<circle cx="%d" cy="44" r="1.22" fill="#fff1bc"/>'%x
	return art
