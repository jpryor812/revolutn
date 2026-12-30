extends Control
## A layered travel poster for the three headquarters upgrades.
const Art=preload("res://scripts/ui/journal_art.gd")
const Boat=preload("res://scripts/ui/boat_icon.gd")
var era=1

func _init():
	custom_minimum_size=Vector2(840,240)
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw():
	draw_texture_rect(Art.plate("office/sky/%d"%era,panorama,840,240,2),Rect2(Vector2.ZERO,size),false)
	Boat.paint(self,["schooner","coaster","freighter","liner"][era],Vector2(675,161),1.85+era*.25)

func panorama():
	var sky=["","52b7bb","dc8662","665987"][era]
	var print="""<defs>
	<linearGradient id="dawn" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#%s"/><stop offset="1" stop-color="#ffe4a3"/></linearGradient>
	<linearGradient id="bay" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#55bdb0"/><stop offset="1" stop-color="#13667a"/></linearGradient>
	<linearGradient id="shade" x1="0" x2="1"><stop stop-color="#073331"/><stop offset=".62" stop-color="#09463e"/><stop offset="1" stop-color="#0b4a42" stop-opacity="0"/></linearGradient>
	</defs>
	<path fill="url(#dawn)" d="M0 0H840V168H0Z"/>"""%sky
	for i in 16:
		print+='<path transform="rotate(%d 656 87)" d="M656 87l-13 -240h30Z" fill="#fff2c3" opacity=".16"/>'%int(i*22.5)
	print+="""
	<circle cx="656" cy="87" r="53" fill="#fff2b3"/>
	<path fill="#fff0cb" d="M525 72q19 -14 33 -9q16 -29 38 -8q16 -4 26 9l45 4Z M724 94q28 -8 41 -5q20 -35 40 -13q21 -4 35 14Z"/>
	<path fill="#7f9986" d="M290 160L490 67 550 95 580 80 638 126 669 116 712 133 790 72 840 117V180H290Z"/>
	<path fill="#396e67" d="M400 96L477 37 555 105 623 136 650 154 736 137 840 95V175H400Z"/>
	<path fill="#1c5352" d="M368 153L492 87 526 109 581 144 703 161 840 136V172H368Z"/>
	<path fill="url(#bay)" d="M0 162H840V240H0Z"/>
	<path stroke="#f9cc71" stroke-width="3" d="M415 162H840"/>
	<g fill="none" stroke="#213e45" stroke-width="2"><path d="M569 31q6 0 10 6q0 -6 9 -10M594 43q6 0 9 4q2 -5 7 -7M700 29q5 0 8 4q2 -6 8 -6"/></g>"""
	for i in 55:
		print+='<path stroke="#bde7cd" stroke-width="1.6" opacity=".65" d="M%d %dh%d"/>'%[331+(i*109)%505,166+(i*31)%74,5+(i*13)%37]
	for j in era-1:
		print+='<path transform="translate(%d 161)" fill="none" stroke="#304c48" stroke-width="3" d="M0 0L7 -55 15 0M-8 -40H53L7 -56ZM43 -40v20"/>'%[740-44*j]
	# Light on the long facade, deep shade on the seaward side.
	print+='<g transform="translate(417 180)">'
	for j in range(era+1):
		print+='''<g transform="translate(0 %d)">
		<path fill="#ffe1a1" d="M0 0v-24h92V0Z"/><path fill="#cd8153" d="M92 0v-24h38V0Z"/>
		<path stroke="#834835" stroke-width="3" d="M-4 0H134"/>'''%(-23*j)
		for x in range(6,128,14):
			print+='<path fill="#205454" d="M%d -4v-11q4 -6 8 0v11Z"/>'%x
		print+='</g>'
	print+='''<g transform="translate(0 %d)">
	<path fill="#ce4b2c" d="M-8 0L12 -18H105L138 0Z"/><path fill="#923c2d" d="M90 0L105 -18 138 0Z"/>
	<path stroke="#623d2d" stroke-width="2" d="M48 -14v-32"/><path fill="#bd3725" d="M49 -46l23 5 -23 6Z"/>
	<path fill="#ffedbf" stroke="#b3703f" stroke-width="2" d="M20 0L48 -18 77 0Z"/>
	<circle cx="48" cy="-6" r="4" fill="#165450"/></g></g>'''%(-23*(era+1))
	print+='''<path fill="#1e564b" d="M230 178L448 171 502 183 560 180 594 192 505 197 461 218 300 236Z"/>
	<path stroke="#f8c662" stroke-width="2" fill="none" d="M462 218l43 -21 89 -5"/>
	<path fill="url(#shade)" d="M0 0H525V240H0Z"/>'''
	for t in ["translate(836 243) scale(-1.15 1.15)","translate(814 248) scale(-.68 .68)","translate(376 225) scale(.74 .74)"]:
		print+='''<g transform="%s" fill="#083b36">
		<path d="M-4 0Q14 -84 42 -145Q21 -73 10 0Z"/>
		<path d="M42 -142Q0 -194 -34 -140Q-9 -160 32 -141Q-4 -150 -18 -105Q13 -137 39 -137Q3 -115 20 -84Q22 -117 43 -138Q76 -111 68 -82Q91 -119 52 -140Q86 -139 110 -109Q104 -150 55 -147Q86 -169 111 -157Q80 -191 44 -149Q39 -181 10 -188Z"/>
		</g>'''%t
	print+='<path fill="#062e2e" d="M0 211Q50 202 104 224Q162 214 240 234L300 228 422 240H0Z M664 240L740 225 769 226 840 215V240Z"/>'
	return print
