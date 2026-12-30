extends RefCounted
## The council stays at the flag. A signature is the only point at which
## contract shares change hands and the selected volunteers move.
const Print=preload("res://scripts/hq/company_print.gd")
const Poster=preload("res://scripts/hq/village_poster.gd")
const Portrait=preload("res://scripts/town/recruit_portrait.gd")
const Payroll=preload("res://scripts/hq/payroll.gd")
const Paper=Print.Paper

static func present(c,i,choices):
	var g=c.g
	var v=c.villages[i]
	var win=v.get("defended",false)
	# The large world-space interaction prompt would show through the art.
	if g.combat.site:g.combat.site.council_sign.hide()
	var d=c.DISTRICTS[v.kind]
	var page=Print.box(null,true,10)
	page.custom_minimum_size.x=1040
	var header=Print.box(page,false,0)
	var poster=Poster.new(v.kind,i,win)
	header.add_child(poster)
	var title=Print.box(poster,true,6)
	title.position=Vector2(28,28)
	title.size.x=331
	Print.text(title,"◆    ROAD SECURED" if win else "◆    VILLAGE UNDER ATTACK",15,Print.GOLD,Paper.typed_bold())
	Print.text(title,v.name,34,Print.LIGHT,Paper.stencil())
	Print.text(title,c.MATRIARCHS[i%c.MATRIARCHS.size()]+"   /   Matriarch",18,Print.GOLD)
	var speech="You held the road. Thank you. Some of our people want work in Platanera. Will you share your earnings with the families here?" if win else d[3]
	title.add_child(Paper.label("“"+speech+"”",17,Print.LIGHT,ThemeDB.fallback_font,true))
	var perks=Print.box(Print.pad(header,Print.FOREST,18),true,7)
	perks.alignment=BoxContainer.ALIGNMENT_CENTER
	var district=Print.box(perks,false,10)
	district.add_child(Print.Stock.new({"farm":"farm","fish":"crates","stone":"stone","military":"soldiers","industrial":"packing","mine":"metal","timber":"wood","commercial":"Shipping"}[v.kind]))
	Print.text(district,d[0],20,Print.GOLD,Paper.stencil()).size_flags_vertical=Control.SIZE_SHRINK_CENTER
	Print.text(perks,"%d residents   •   %d m away"%[v.population,v.distance],15,Print.LIGHT)
	perks.add_child(HSeparator.new())
	Print.text(perks,"PARTNER BENEFITS",14,Print.GOLD,Paper.typed_bold())
	perks.add_child(Paper.label("%d crates a week for pickup"%c.production(v),16,Print.LIGHT,ThemeDB.fallback_font,true))
	if v.kind!="farm":perks.add_child(Paper.label(d[2],15,Print.LIGHT,ThemeDB.fallback_font,true))
	Print.text(perks,"%d workers available"%c.invitation_limit(i),15,Print.GOLD)
	if win:
		c.prepare_picks(i)
		volunteers(c,i,page)
	else:briefing(c,i,page)
	g.ui.modal("","",choices,false,page)
	g.cursor()
	if win:
		var sign=g.ui.dialog.get_child(1)
		sign.name="OfferRevenue"
		update(c,i,page)
		var items=page.find_children("*","Button",true,false)
		if items:sign.focus_neighbor_top=sign.get_path_to(items[0])
	page.modulate.a=0.
	page.create_tween().tween_property(page,"modulate:a",1.,.18)

static func briefing(c,i,page):
	var site=c.SITES[i]
	var v=c.villages[i]
	var row=Print.box(page,false,9)
	for stat in [["soldiers","Army on the road","%d soldiers"%c.strength(i)],[site[5],"Contribution","Paid" if v.pledged else "$%d and %d %s"%[site[7],site[6],site[5]]],["Shipping","After victory","%d%% of contract revenue"%c.partner_rate()]]:
		var item=Print.box(Print.pad(row,Color("ebdfbd"),12),false,12)
		item.add_child(Print.Stock.new(stat[0]))
		var words=Print.box(item,true,2)
		Print.text(words,stat[1],14,Print.MUTED)
		Print.text(words,stat[2],18,Print.RED if stat[0]=="soldiers" else Print.FOREST,Paper.typed_bold())
	var explanation="Hold the %s road with your guards. Meet the matriarch at the flag after the fight to discuss hiring."%("south" if v.kind=="fish" else "north")
	if not c.can_pay(i):
		explanation="You still need $%d and %d %s. Get supplies at headquarters before committing."%[maxi(0,site[7]-c.g.s.cash),maxi(0,site[6]-c.g.s[site[5]]),site[5]]
	page.add_child(Paper.label(explanation,16,Print.FOREST if c.can_pay(i) else Print.RED,ThemeDB.fallback_font,true))

static func volunteers(c,i,page):
	var v=c.villages[i]
	var g=c.g
	if not c.invitation_limit(i) or not v.picks:
		Print.text(page,"All available workers have already joined your company.")
		return
	var summary=Print.box(page,false,12)
	Print.text(summary,"Invite workers",20,Print.FOREST,Paper.stencil())
	Print.text(summary,"Choose one expert at most. You can fill unused places later.",15,Print.MUTED).size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y=mini(2,ceili(v.picks.size()/4.))*119
	scroll.follow_focus=true
	page.add_child(scroll)
	var grid=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for j in v.picks.size():
		var p=v.picks[j]
		var main=p.levels.keys()[0]
		var card=Print.box(Print.pad(grid,Color("fff9e7"),8),true,4)
		var bio=Print.box(card,false,10)
		var face=Portrait.new()
		face.person={"name":p.name,"role":main.to_lower()}
		face.custom_minimum_size=Vector2(56,56)
		face.mouse_filter=Control.MOUSE_FILTER_IGNORE
		bio.add_child(face)
		var skills=Print.box(bio,true,0)
		for role in p.levels:
			Print.text(skills,"%s  L%d"%[role.capitalize(),p.levels[role]],15,Print.FOREST,Paper.typed_bold() if role==main else Paper.typed())
		Print.text(skills,"$%d/week as %s"%[Payroll.regular(p.levels[main]),main],13,Print.MUTED)
		var b=g.ui.make_button(card,"",pick.bind(c,i,p,page),false,"Invite or remove "+p.name)
		b.focus_mode=Control.FOCUS_ALL
		b.name="Volunteer%d"%j
		b.custom_minimum_size.y=34
	Print.text(page,"",15,Print.FOREST,Paper.typed_bold()).name="Forecast"

static func pick(c,i,p,page):
	if not c.villages[i].get("defended",false):return
	c.toggle_pick(i,p)
	update(c,i,page)

static func update(c,i,page):
	var v=c.villages[i]
	if not c.invitation_limit(i) or not v.picks:return
	var n=v.picks.filter(func(p):return p.on).size()
	for j in v.picks.size():
		var p=v.picks[j]
		var button=page.find_child("Volunteer%d"%j,true,false)
		button.text=("✓  " if p.on else "")+("Expert  •  " if p.star else "")+p.name
		button.disabled=not c.can_pick(v,p)
		button.add_theme_stylebox_override("normal",Paper.sheet(Print.FOREST if p.on else Color("ead8ab"),Color("ac935e"),1,6,3))
		button.add_theme_color_override("font_color",Print.LIGHT if p.on else Print.FOREST)
	var beds=c.g.s.beds-c.g.population()-n
	var projected=v.duplicate()
	projected.population-=n
	var line=page.find_child("Forecast",true,false)
	line.text="%d of %d invited    •    %s    •    Village harvest   %d → %d crates/week"%[n,c.invitation_limit(i),"%d free beds after move"%beds if beds>=0 else "Short by %d beds after move"%(-beds),c.production(v),c.production(projected)]
	line.add_theme_color_override("font_color",Print.RED if beds<0 else Print.FOREST)
	c.g.ui.dialog.get_child(1).text="Offer %d%% of contract revenue   •   "%c.partner_rate()+("Welcome %d"%n if n else "Choose in journal")
