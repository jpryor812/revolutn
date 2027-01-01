extends Control
## Freight illustrations share the fleet's scale, inks and highlights.
const Art=preload("res://scripts/ui/journal_art.gd")
var kind="small"

func _ready():
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw():
	Art.fit(self,Art.plate("haul/"+kind,illustrate.bind(kind),100,58,3))

static func wheel(x:int,r:int,wood:=false)->String:
	var s='<g transform="translate(%d %d) scale(%s)">'%[x,51-r,r*.1]
	s+='<circle r="10" fill="#20343b"/><circle r="7.6" fill="%s"/>'%("url(#brass)" if wood else "url(#steel)")
	for i in 4:
		s+='<path transform="rotate(%d)" d="M0 -6V6" stroke-width="1.5"/>'%(45*i)
	return s+'<circle r="2.8" fill="#ffcf68"/></g>'

static func crates(x:int,y:int,count:int)->String:
	var s=""
	for i in count:
		s+='''<g transform="translate(%d %d)"><rect width="13" height="12" rx="1" fill="url(#brass)"/>
		<path d="M2 3H11M2 8H11" stroke="#98501d"/><path d="M2 10L11 2" stroke="#ffe298" stroke-width="2"/></g>'''%[x+i*13,y]
	return s

static func illustrate(id:String)->String:
	var art="""<ellipse cx="50" cy="51" rx="46" ry="2.6" fill="#b4a477"/>
	<g stroke="#20373d" stroke-width="1.5">"""
	match id:
		"train":
			art+='''<path d="M2 52H98M4 55H96" stroke-width="2"/>
			<path d="M7 41V15H32V41M65 26L62 8H76L73 26" fill="url(#hull)"/>
			<path d="M4 15Q12 9 35 13V16H4ZM60 7H78V11H60Z" fill="#bf4430"/>
			<rect x="13" y="20" width="12" height="12" rx="3" fill="url(#linen)"/>
			<rect x="44" y="15" width="10" height="11" rx="5" fill="url(#brass)"/>
			<rect x="32" y="23" width="50" height="16" rx="5" fill="url(#hull)"/>
			<path d="M39 24V38M58 24V38M76 24V38" stroke="#edb442" stroke-width="2"/>
			<path d="M5 37H87L96 49H87L81 43H5Z" fill="#c85430"/>
			<circle cx="82" cy="25" r="4" fill="#ffe793"/>'''
			for x in [15,36,57,76]:art+=wheel(x,10 if x<70 else 7)
			art+='<path d="M13 44H55" stroke="#fcda98" stroke-width="3"/>'
		"truck":
			art+=crates(8,21,3)+crates(14,9,2)
			art+='''<rect x="5" y="28" width="44" height="12" fill="url(#oak)"/>
			<path d="M6 33H48M11 28V39M43 28V39" stroke="#ffd47e"/>
			<path d="M51 42V14H72Q76 14 78 27L91 29Q96 31 94 43Z" fill="url(#hull)"/>
			<path d="M57 18H70L73 27H57Z" fill="url(#linen)"/>
			<path d="M50 14H76M8 41H96" stroke-width="3"/>
			<path d="M58 31H62M81 31V35M85 31V35M89 31V35" stroke="#ffd377"/>
			<circle cx="94" cy="32" r="3" fill="url(#brass)"/>
			<path d="M11 43Q21 21 33 43M67 43Q79 21 90 43" fill="#c9512c"/>'''
			art+=wheel(22,9)+wheel(79,9)
		_:
			var large=id=="large"
			if id=="pack": art+='<g transform="translate(-63,-12) scale(1.35)">'
			else:
				art+=crates(8,18,3)
				if large:art+=crates(14,6,2)
				art+='''<path d="M9 38L4 24H51L47 38Z" fill="url(#oak)"/>
				<path d="M6 27H49M8 32H48" stroke="#ecab59" stroke-width="2"/>
				<path d="M12 24V37M43 24V37M7 38H51" stroke-width="2.3"/>'''
				art+=wheel(15,9,true)+wheel(41,8,true) if large else wheel(26,12,true)
			art+='''<path d="M63 31L57 48H61L70 35 81 48H85L80 30Z" fill="#623c31"/>
			<path d="M59 26Q53 25 54 37L51 40" stroke-width="2.4" fill="none"/>
			<path d="M62 50L63 37Q54 28 62 24Q66 22 76 25L81 15 80 5Q85 6 86 14L91 6Q94 10 89 16L96 23Q97 28 91 28L85 24 82 34 79 50H75L76 36 68 35 66 50Z" fill="url(#oak)"/>
			<path d="M79 15L75 24M61 49H66M75 49H79" stroke-width="3"/>
			<path d="M91 21L89 25Q95 30 96 24Z" fill="#fbe0ab" stroke="none"/>
			<path d="M84 16L91 25M60 25Q67 35 81 29" stroke="#f5c552" fill="none" stroke-width="2"/>
			<circle cx="87" cy="19" r="1.3"/>'''
			if id=="pack":
				art+='<rect x="59" y="18" width="16" height="14" rx="3" fill="#ac502e"/><path d="M61 22H74M67 18V32" stroke="#ffce60"/></g>'
			else: art+='<path d="M45 36L77 31" stroke-width="2.3"/>'
	return art+"</g>"
