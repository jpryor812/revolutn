extends Control
const Art=preload("res://scripts/ui/journal_art.gd")
var kind:String

func _init(resource_kind:String):
	kind=resource_kind
	custom_minimum_size=Vector2(42,34)
	mouse_filter=MOUSE_FILTER_IGNORE
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw():
	Art.fit(self,Art.plate("stock/"+kind,illustrate.bind(kind),56,44,3))

static func illustrate(id:String)->String:
	var art="""<ellipse cx="28" cy="37" rx="23" ry="3.3" fill="#c7b388"/>
	<g stroke="#473a2f" stroke-width="1.5">"""
	match id:
		"wood":
			for p in [[10,28],[25,32],[18,19]]:
				art+='''<g transform="translate(%d %d)">
				<path d="M-2 -7L18 -14C27 -17 30 -4 23 0L2 7Z" fill="url(#oak)"/>
				<path d="M4 -7L19 -12M9 -3L22 -7" stroke="#fbb363"/>
				<ellipse rx="7" ry="7.5" fill="#f9cf87"/>
				<path d="M-3 3C-8 -4 4 -7 4 0Q4 5 -1 4M0 0L2 -1" stroke="#a55b30" fill="none"/></g>'''%p
		"stone":
			art+='''<path d="M10 27L17 9 32 4 43 13 46 27 34 32Z" fill="#67757b"/>
			<path d="M17 10L31 5 39 12 25 15 22 23 11 26Z" fill="#bcc5bc" stroke="none"/>
			<path d="M17 10L24 15 38 12M32 6L27 11" stroke="#fff6db" fill="none"/>
			<path d="M3 34L7 24 18 18 29 24 31 34 17 39Z" fill="#829394"/>
			<path d="M8 25L18 19 27 24 15 29Z" fill="#d4d9c6" stroke="none"/>
			<path d="M17 38L16 30 28 25 30 33Z" fill="#475967" stroke="none"/>
			<path d="M28 34L34 23 46 20 53 28 49 36 37 39Z" fill="#68797f"/>
			<path d="M30 33L35 24 46 21 50 27 41 29Z" fill="#c8cfbf" stroke="none"/>'''
		"metal":
			for p in [[3,24],[22,30],[12,17]]:
				art+='''<g transform="translate(%d %d)">
				<path d="M0 7L2 -2 15 -10 26 -10 29 -2 15 8Z" fill="url(#steel)"/>
				<path d="M2 -2H13L26 -10M13 -2L15 8" fill="none"/>
				<path d="M6 -4L16 -9H24L13 -4Z" fill="#e3ffff" stroke="none"/>
				<path d="M18 3L25 -2" stroke="#96b7c4"/></g>'''%p
		"crates":
			art+='''<path d="M4 17L33 11 51 17 51 34 21 40 5 34Z" fill="url(#oak)"/>
			<path d="M29 14Q23 1 7 4Q12 17 29 14M29 14Q35 1 49 4Q46 14 29 14" fill="#318358"/>
			<path d="M8 11Q22 23 24 6L28 5Q31 18 41 8L46 10Q41 26 19 23Q9 21 8 11Z" fill="url(#brass)"/>
			<path d="M25 11Q24 20 16 20M30 12Q32 20 39 17" fill="none" stroke="#ba7224"/>
			<path d="M4 17L21 22 52 16 51 34 21 40 5 34Z" fill="#cf7830"/>
			<path d="M5 23L21 28 51 22M5 29L21 34 51 28M21 22V39" fill="none"/>
			<path d="M5 19L20 23M23 23L49 18M26 36L46 20" stroke="#ffd586" stroke-width="3"/>'''
		"farm":
			art+='''<path d="M5 35Q24 27 50 35L45 39H12Z" fill="url(#oak)"/>
			<path d="M25 35L29 14 33 14 31 35Z" fill="#ac8930"/>
			<path d="M29 15Q27 2 6 8Q12 13 21 14L25 14Q11 13 4 28Q17 26 28 17Q12 26 14 34Q27 32 30 17Q39 29 51 25Q46 13 32 14Q44 15 51 5Q34 2 29 15Z" fill="#368352" stroke="#194e3d"/>
			<path d="M28 13Q20 8 11 9M32 12L45 7M24 17L10 25M35 17L45 22" stroke="#abd152" fill="none"/>
			<path d="M33 16Q33 25 44 20Q43 26 38 26Q42 28 46 26Q41 35 33 29Q29 23 33 16Z" fill="url(#brass)"/>'''
		"packing":
			art+='''<path d="M8 16H48V37H8Z" fill="#8c5328"/><path d="M12 19H44V29H12Z" fill="#224548"/>
			<path d="M4 17L11 6H45L52 17V20Q48 25 44 20Q40 25 36 20Q32 25 28 20Q24 25 20 20Q16 25 12 20Q8 25 4 20Z" fill="url(#linen)"/>
			<path d="M16 7H22L20 20Q16 25 12 20ZM28 7H34L36 20Q32 25 28 20ZM40 7H45L51 17V20Q48 25 44 20Z" stroke="none" fill="#1c827b"/>
			<path d="M5 29H51V34H5Z" fill="url(#oak)"/><path d="M20 25H36V38H20ZM21 36L34 26" fill="url(#brass)"/>'''
		"small_warehouse":
			art+='''<path d="M7 17L20 7 48 16V34L34 39 7 35Z" fill="url(#oak)"/>
			<path d="M7 17L20 7 34 18V39L7 35Z" fill="url(#linen)"/>
			<path d="M3 18L20 4 42 6 54 18 33 20 20 9 7 20Z" fill="#c85329"/>
			<path d="M21 6L41 8M29 8L38 17M35 9L43 17" stroke="#ffa957"/>
			<path d="M12 20H29V37L12 35Z" fill="url(#hull)"/>
			<path d="M14 22L27 35M27 22L14 34" stroke="#81bc9b"/>
			<path d="M38 24L45 23V29L38 30Z" fill="#ffce58"/>'''
		"soldiers":
			for point in [[13,28,.76],[43,28,.76],[28,32,1.05]]:
				art+='''<g transform="translate(%d %d) scale(%.2f)">
				<path d="M-13 6Q-11 -3 0 -3Q11 -3 13 6Z" fill="#38605c"/>
				<path fill="#c9824f" d="M-8 -11A8 9 0 1 0 8 -11V-18H-8Z"/>
				<path fill="#587269" d="M-8 -13L-11 -19Q-10 -25 0 -25Q10 -25 11 -19L8 -13Z"/>
				<path d="M-10 -13Q0 -8 10 -13L9 -16H-9Z" fill="#233337"/>
				<path d="M-8 -18H8" stroke="#da542c" stroke-width="3"/>
				<circle cy="-19" r="2.6" fill="url(#brass)"/>
				<path d="M-6 5L4 -1" stroke="#edbe78" stroke-width="3"/></g>'''%point
		"Hiring":
			art+='''<path d="M3 29Q9 21 16 19L19 8Q33 -2 41 12L43 22Q58 30 49 34Q23 44 4 33Z" fill="url(#brass)"/>
			<path d="M15 18Q26 25 42 17L44 23Q30 32 13 24Z" fill="url(#hull)"/>
			<path d="M8 29Q22 39 47 29M21 10Q28 6 35 11" stroke="#fff2b6" stroke-width="2" fill="none"/>
			<path d="M36 22Q37 7 53 5Q50 18 36 22Z" fill="#468353"/>'''
		"Shipping":
			art+='''<path d="M12 8L44 3Q50 2 51 11L44 12 45 32 14 38Z" fill="#ce923b"/>
			<path d="M5 31L12 30 10 13Q9 8 15 7L45 3Q39 5 40 11L42 28Q43 34 38 35L12 39Q6 39 5 31Z" fill="url(#linen)"/>
			<path d="M17 14L33 11M18 19L33 16M19 24L26 23M10 31L28 28" stroke="#784626" fill="none"/>
			<path d="M34 29L32 41 39 37 45 40 42 28" fill="#ab3922"/>
			<circle cx="38" cy="27" r="7.5" fill="#bf4025"/><circle cx="38" cy="27" r="4" fill="url(#brass)" stroke="none"/>'''
	return art+"</g>"
