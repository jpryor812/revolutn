extends Control
## A travel print laid over the same cream paper as the shipping journal.
## Cache scenery independently from the eight councils' colorways.
const Art=preload("res://scripts/ui/journal_art.gd")
const Portrait=preload("res://scripts/estate/elder_portrait.gd")
var district:String
var number:int
var victory:bool

func _init(kind,index,won):
	district=kind
	number=index
	victory=won
	custom_minimum_size=Vector2(744,278)
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter=MOUSE_FILTER_IGNORE

func _ready():
	var chief=Portrait.new()
	chief.person=Portrait.elder(number)
	chief.live=true
	chief.framing="body"
	chief.position=Vector2(414,2)
	chief.size=Vector2(196,274)
	add_child(chief)

func _draw():
	var key="village/"+district+("/sunrise" if victory else "/dusk")
	draw_texture_rect(Art.plate(key,landscape,744,278),Rect2(Vector2.ZERO,size),false)

func hut(x,y,k,c):
	var h='<g transform="translate(%d %d) scale(%.2f)">'%[x,y,k]
	h+='''<path d="M0 8L39 -20H110L127 0V58H0Z" fill="#f9de9c"/>
	<path d="M49 5H127V58H49Z" fill="#%s"/>
	<path d="M0 16V10L24 -13L49 10V17L24 -3Z" fill="#de954c"/>
	<path d="M-6 11L22 -21H111L134 9H52L22 -14L-3 14Z" fill="#9e3f2a"/>
	<path d="M22 -21H111L133 3H54Z" fill="#df6536"/>
	<path stroke="#f29a52" stroke-width="1.7" d="M23 -20H111M32 -14H117M41 -7H122M49 0H128"/>
	<path d="M16 25Q24 17 32 25V58H16ZM61 20H74V44H61ZM87 20H100V44H87ZM114 20H124V44H114Z" fill="#154c48"/>
	<path d="M-2 58H137M43 16H135L130 11H45Z" stroke="#8a492c" stroke-width="3"/>
	<path d="M47 16V55M77 16V55M105 16V55M131 16V55M48 38H131" fill="none" stroke="#ffe4ac" stroke-width="3"/>'''%c
	for i in 15:h+='<path stroke="#fce4b8" stroke-width="1.7" d="M%d 39v15"/>'%(51+5*i)
	return h+'</g>'

func palm(x,y,k,c):
	return '''<g transform="translate(%d %d) scale(%.2f %.2f)" fill="#%s">
	<path d="M-5 0Q-6 -66 28 -121Q3 -57 7 0Z"/>
	<path d="M25 -115Q-4 -149 -46 -105Q-30 -112 -18 -112L-10 -118 -11 -113Q10 -117 22 -111Q-14 -121 -21 -75L-4 -94 3 -96 3 -101Q12 -108 26 -112Q7 -96 9 -63L19 -78 21 -88 24 -84 29 -110Q32 -88 50 -76L48 -84 54 -82Q52 -103 30 -114Q69 -120 81 -97Q85 -137 35 -118Q47 -132 64 -138Q49 -153 26 -122Q12 -164 -20 -142Q4 -142 25 -115Z"/>
	</g>'''%[x,y,k,absf(k),c]

func landscape():
	var sky="4cbfc2" if victory else "d3654e"
	var coast=district=="fish"
	var image="""<defs>
	<linearGradient id="sky" x2="0" y2="1"><stop stop-color="#%s"/><stop offset=".74" stop-color="#ffda7d"/><stop offset="1" stop-color="#ffeed0"/></linearGradient>
	<linearGradient id="ink" x2="1" y2="0"><stop stop-color="#073532"/><stop offset=".34" stop-color="#0a4038" stop-opacity=".97"/><stop offset=".72" stop-color="#103f39" stop-opacity=".87"/><stop offset="1" stop-color="#10423d" stop-opacity="0"/></linearGradient>
	</defs>
	<path d="M0 0H744V278H0Z" fill="url(#sky)"/>"""%sky
	for n in 20:
		image+='<path transform="rotate(%d 528 98)" d="M528 98L513 -222H557Z" fill="#ffefa3" opacity=".19"/>'%(n*18)
	image+='''<circle cx="528" cy="98" r="77" fill="#fff0ad"/>
	<path fill="#fff8da" d="M258 67Q308 61 331 65Q352 46 368 54Q390 23 421 49Q439 41 455 55L506 60L434 63ZM550 82L604 75Q619 61 640 63Q663 31 702 61Q731 59 744 69V82Z"/>
	<path fill="#b59a72" d="M206 164L323 91 362 118 413 76 449 106 477 95 539 143 613 73 640 105 675 71 744 117V220H206Z"/>
	<path fill="#659585" d="M226 150L363 73 412 125 444 110 492 127 562 156 616 125 658 146 706 84 744 104V230H226Z"/>
	<path fill="#32766b" d="M239 149Q323 84 383 127T510 151T632 146T744 131V210H239Z"/>
	<path fill="#184f48" d="M0 132Q329 101 374 145T506 161L638 171L744 114V223H0Z"/>
	<g fill="none" stroke="#523e31" stroke-width="2"><path d="M407 42q8 -2 13 5q2 -7 12 -10M385 54q8 -2 12 5q3 -7 11 -9M558 46q6 -1 9 4q3 -6 11 -7"/></g>'''
	if coast:
		image+='<path d="M0 161H744V278H0Z" fill="#28a7a4"/>'
		for i in 28:image+='<path d="M%d %dh%d" stroke="#ffe4ad" stroke-width="2"/>'%[285+i*19%315,161+i*7%51,14+i%23]
		image+='<path d="M372 167H418L407 174H378Z" fill="#835335"/><path fill="#fff1bf" d="M388 110V134H374ZM391 106V134H409Z" transform="translate(0 32)"/>'
	else:
		image+='<path d="M0 171Q498 173 744 149V278H0Z" fill="#b4b451"/>'
		for i in 18:image+='<path d="M%d 175l-53 56h14Z" fill="#598746"/>'%(330+i*18)
		image+=hut(317,142,.75,"ce8845")
		if district in ["mine","industrial"]:
			image+='<path fill="#39483d" d="M350 146L354 69H362L366 145ZM368 146L371 81H379L385 145Z"/><path fill="#ffedc0" d="M352 79H364V85H352ZM370 91H380V96H370Z"/>'
	if district=="military":
		image+='<path stroke="#613a26" stroke-width="5" fill="none" d="M385 183L394 94H424L436 184M390 173L425 109M395 109L430 173"/><path fill="#b96135" d="M384 99H435V114H384Z"/><path stroke="#6c3a2b" fill="none" stroke-width="3" d="M387 100V80M432 100V80"/><path d="M377 82L410 61L443 82Z" fill="#6c3a2b"/>'
	elif district=="stone":
		for point in [[366,180],[408,183],[385,158],[429,159],[405,138]]:
			image+='<g transform="translate(%d %d)"><path d="M0 0L3 -18L13 -24H44L40 -7L31 1Z" fill="#8a897d"/><path d="M2 -17L13 -24H44L34 -17Z" fill="#e5dfc0"/><path d="M32 0L34 -17L44 -24L40 -7Z" fill="#474f4e"/></g>'%point
	elif district=="timber":
		for point in [[362,187],[384,187],[406,187],[373,169],[395,169],[384,151]]:
			image+='<g transform="translate(%d %d)"><path d="M0 -10L43 -22Q57 -17 45 -1L0 10Z" fill="#764832"/><circle r="10" fill="#f8cc84" stroke="#794734" stroke-width="2"/><circle r="5" stroke="#c48944" fill="none"/></g>'%point
	elif district=="commercial":
		image+='<path d="M364 153h97v36h-97Z" fill="#436348"/><path fill="#ffedbb" d="M372 133H447L462 155H362Z"/>'
		for x in range(373,448,19):image+='<path d="M%d 133h10l6 22h-15Z" fill="#c54a30"/>'%x
	if district in ["timber","farm"]:image+=palm(418,171,-.73,"31594a")
	image+=palm(595,170,.69,"245d46")
	image+=hut(565,148,1.06,"5daf8b" if victory else "d79f59")
	image+=hut(699,149,.9,"5e8b85")
	image+='<path fill="#d2b064" d="M312 206Q454 201 490 214L650 200L744 214V278H312Z"/><path fill="#ffdd91" d="M684 201Q577 212 620 223Q675 232 645 248L576 278H387Q448 225 585 220Q563 211 684 201Z"/>'
	image+=palm(747,202,-1.6,"17453e")+palm(716,220,-1.0,"27674a")
	if victory:
		image+='<path d="M524 0Q610 74 754 8" fill="none" stroke="#593938" stroke-width="2"/>'
		for i in 10:
			var t=(i+.33)/10.
			image+='<path d="M%d %dl15 -1 -6 20Z" fill="#%s"/>'%[524+172*t+58*t*t,148*t*(1-t)+8*t*t,["e35b35","ffcb48","207368","fff5df"][i%4]]
	else:
		# Company of silhouettes at the head of the road.
		for i in 5:
			image+='''<g transform="translate(%d %d) scale(%.2f)" fill="#413b32"><path d="M0 0l-4 13h4l2 -8 3 8h3L5 -2 9 -10 7 -14 -2 -14 -5 -7Z"/>
			<circle cy="-18" r="4.3"/><path d="M-6 -19H7M6 -5l5 -20" stroke="#413b32" stroke-width="2.7"/></g>'''%[598+i*19,205+i%2*6,.7+i*.1]
	image+='<path fill="#113b36" d="M697 278Q675 246 642 240Q672 233 696 250Q666 216 675 190Q703 215 709 247Q710 213 744 194V278Z"/>'
	image+='<path fill="#4c844f" d="M694 278Q691 265 658 257Q690 254 705 271Q706 244 728 232Q717 249 721 264Q726 252 744 253V278Z"/>'
	image+='<path fill="url(#ink)" d="M0 0H505V278H0Z"/><path fill="#ffd278" d="M0 272H744V278H0Z"/>'
	return image
