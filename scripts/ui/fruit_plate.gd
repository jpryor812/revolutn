extends RefCounted
const Art=preload("res://scripts/ui/journal_art.gd")
# Peel, bunch size and spread give each cultivar a silhouette as well as a color.
const FRUIT={
	"Gros Michel":["ffbd1e",3,22],
	"Cavendish":["ffcf26",4,17],
	"Plantain":["90b837",2,22],
	"Lady Finger":["ffe166",5,15],
	"Red Dacca":["db5140",3,25],
	"Pisang Raja":["f58923",4,20],
	"Blue Java":["67bad2",3,23],
	"Purple Majesty":["a464ad",4,17],
	"Golden Emperor":["ffac0c",5,18]
}

static func paint(canvas:Control,fruit:String,c:Vector2,r:float,active:bool):
	var key="fruit/"+fruit+str(active)
	var texture=Art.plate(key,illustrate.bind(fruit,active),64,64,3)
	canvas.draw_texture_rect(texture,Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2),false)

static func illustrate(fruit:String,active:bool)->String:
	var spec=FRUIT[fruit]
	var peel=Color(spec[0])
	if not active:peel=peel.lerp(Color("c5bca4"),.49)
	var ink=peel.darkened(.62).to_html(false)
	var leaf="367c48" if active else "89937b"
	var art='''<path d="M36 21Q12 22 9 7Q28 4 36 21M37 20Q39 3 57 6Q53 22 37 20" fill="#%s"/>
	<path d="M17 10L36 21 52 10" stroke="#e9df99" fill="none" stroke-width="1.2"/>'''%leaf
	for n in spec[1]:
		var angle=(n-(spec[1]-1)*.5)*spec[2]
		var shade=peel.darkened((spec[1]-1-n)*.075)
		art+='''<g transform="rotate(%s 36 21)">
		<path d="M33 18Q30 43 8 40L6 44Q22 58 38 39Q46 30 39 18Z" stroke="#%s" stroke-width="1.65" fill="#%s"/>
		<path d="M35 25Q30 44 13 43" fill="none" stroke="#fff6cd" stroke-width="2.2"/>
		<path d="M39 29Q34 47 14 47Q35 51 39 29" fill="#%s"/>
		<path d="M7 40L5 43" stroke="#453724" stroke-width="4"/></g>'''%[angle,ink,shade.to_html(false),shade.darkened(.29).to_html(false)]
	return art+'''<path d="M33 21L34 10 40 11 39 21Z" stroke="#584224" stroke-width="1.6" fill="#79923e"/>
	<path d="M35 10L40 11" stroke="#553728" stroke-width="3"/>'''
