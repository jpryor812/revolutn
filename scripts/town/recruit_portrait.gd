extends Control
## Printed character medallion. Coordinates use a 144-unit square.
var person:Dictionary

const Art=preload("res://scripts/ui/journal_art.gd")

func _draw() -> void:
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Art.fit(self,Art.plate("portrait/"+person.name+"/"+person.role,portrait,144,144))

func portrait() -> String:
	var seed_id:=absi(hash(person.name))
	var female:bool=person.name.split(" ")[0] in ["Inés","Flora","Alba","Marina","Ana","Rosa","Clara","Yara","Elena","Pilar","Dora","Nina","Eva","Vera","Marta"]
	var skin:String=["df9155","bc6b42","efb477","a1593e","d57b49"][seed_id%5]
	var dark:=Color(skin).darkened(.19).to_html(false)
	var hair:String=["392432","462a24","703b25","2b272b"][seed_id%4]
	var shirt:String=["185958","9d4031","2b5573","705074"][(seed_id/5)%4]
	var hat:bool=person.role in ["Mercenary","Negotiator","Agronomist","Engineer"]
	var shade=Color(skin).darkened(.34).to_html(false)
	var light=Color(skin).lightened(.25).to_html(false)
	var art="""<rect width="144" height="144" fill="#ebc77d"/>
	<circle cx="72" cy="68" r="60" fill="#fff1be"/>
	<circle cx="72" cy="68" r="56" stroke="#f8d889" stroke-width="1.4" fill="none"/>"""
	for mirror in ["","translate(144 0) scale(-1 1)"]:
		art+='<g transform="'+mirror+'">' if mirror else '<g>'
		art+="""<path d="M4 140V80Q17 85 21 98Q22 73 33 63Q40 81 34 107L52 80 54 134Z" fill="#92a565"/>
		<path d="M4 144V105Q15 105 25 124L27 93Q41 115 37 144" fill="#467860"/>
		<path d="M7 112L23 134M24 110L11 88M25 104L31 76" fill="none" stroke="#d9c57b" stroke-width="2"/></g>"""
	if female:art+='<path d="M37 57Q14 123 40 126H111Q128 107 106 54" fill="#HAIR"/>'
	art+="""<path d="M6 144Q14 118 53 111L91 111Q130 119 138 144Z" fill="#SHIRT"/>
	<path d="M10 144Q16 127 40 121L30 144M134 144Q128 124 102 121L113 144" fill="#183849" opacity=".3"/>
	<path d="M54 90L53 115 72 136 92 115 90 91Z" fill="#DARK"/>
	<path d="M54 100Q67 121 91 111V96" fill="#SHADE"/>
	<path d="M51 107L71 132 46 125 39 116ZM93 107L73 132 98 125 105 116Z" fill="#fff6dc"/>
	<circle cx="72" cy="139" r="2" fill="#f8c757"/>
	<path d="M35 78C19 34 47 16 72 18C118 15 118 57 108 78Z" fill="#HAIR"/>
	<ellipse cx="36" cy="75" rx="9" ry="13" fill="#DARK"/><ellipse cx="108" cy="75" rx="9" ry="13" fill="#DARK"/>
	<path d="M39 68C36 41 50 31 72 31S111 45 105 76Q105 104 75 114Q60 116 44 93Q39 83 39 68" fill="#SKIN"/>
	<path d="M92 43Q110 91 73 113Q109 105 106 63L101 44" fill="#DARK"/>
	<path d="M47 56Q50 41 71 42L50 61Z" fill="#LIGHT" opacity=".45"/>
	<path d="M33 67Q36 47 48 44Q57 55 87 44Q100 47 106 67L107 39 47 27Z" fill="#DARK"/>"""
	if not hat:
		art+="""<path d="M35 66Q32 56 34 49C15 26 50 13 60 18Q79 5 94 20Q119 20 108 57L98 43Q84 49 79 40Q55 54 43 47Z" fill="#HAIR"/>
		<path d="M39 35Q49 20 77 21Q53 26 39 35M55 39Q78 18 95 27Q77 27 55 39" fill="#fff1ca" opacity=".18"/>"""
	else:
		art+="""<path d="M30 49L41 19Q44 12 62 15Q103 5 105 24L113 48Z" fill="url(#brass)" stroke="#744424" stroke-width="2"/>
		<path d="M36 34Q66 39 107 29L111 44 31 49Z" fill="#SHIRT"/>
		<path d="M9 46Q57 44 132 36C147 49 65 59 12 53Z" fill="url(#linen)" stroke="#754724" stroke-width="2"/>
		<circle cx="73" cy="38" r="5" fill="url(#brass)"/>"""
	for mirror in ["","translate(144 0) scale(-1 1)"]:
		art+='<g transform="'+mirror+'">' if mirror else '<g>'
		art+="""<path d="M44 65Q50 55 65 63L64 66Q51 62 44 65" fill="#HAIR"/>
		<path d="M45 73Q53 61 65 72Q54 83 45 73" fill="#fff5dd"/>
		<circle cx="56" cy="72" r="4.7" fill="#3c2624"/><circle cx="55" cy="70.5" r="1.45" fill="#fff"/>
		<path d="M45 73Q53 63 64 72" stroke="#HAIR" stroke-width="1.8" fill="none"/>
		<path d="M46 82Q53 79 61 82Q51 87 46 82" fill="#bf4a24" opacity=".28"/>"""
		if female:art+='<circle cx="34" cy="87" r="4" stroke="#884e22" fill="url(#brass)"/>'
		art+='</g>'
	art+="""<path d="M72 72L66 85Q70 89 78 85L73 84Z" fill="#SHADE"/>
	<path d="M58 92Q71 96 87 92Q72 110 58 92" fill="#823328"/>
	<path d="M61 93Q71 95 84 93Q72 101 61 93" fill="#fff7e6"/>"""
	if not female and (seed_id%3!=0 or person.name=="Esteban Bigote"):
		art+='<path d="M72 90C63 84 54 98 46 86Q52 101 72 93Q92 101 98 86C90 98 81 84 72 90" fill="#HAIR"/>'
	if person.role in ["Scientist","Accountant","Botanist","Doctor"]:
		art+='<g stroke="#HAIR" stroke-width="2.6" fill="none"><circle cx="55" cy="74" r="13"/><circle cx="89" cy="74" r="13"/><path d="M68 73Q72 70 76 73M37 70H42M102 70H107"/></g>'
	art+='<rect x="1" y="1" width="142" height="142" stroke="#93683e" stroke-width="2" fill="none"/>'
	return art.replace("HAIR",hair).replace("DARK",dark).replace("SKIN",skin).replace("SHIRT",shirt).replace("SHADE",shade).replace("LIGHT",light)
