extends CanvasLayer
const Paper=preload("res://scripts/ui/paper.gd")
const GREEN=Color("144639")
const CREAM=Color("fbf1d6")
const GOLD=Color("f9ce59")
const GROUPS=preload("res://scripts/hq/estate_journal.gd").PAGES
var g
var coach=preload("res://scripts/hq/estate_lessons.gd").new()
var view_button
var payment_button
var race_button
var deadline_button
var dispatch_stamp=null
var turn_button
var skip_button
var turn_refresh=0.
var task_button
var task_page=""
var estate_links=[]
var landing_date=Label.new()
var arrival_stamp=-1
var raid_timer=Label.new()
const Diplomacy=preload("res://scripts/hq/diplomacy.gd")
var rivals=VBoxContainer.new()
var sidebar
var lesson_body
var lesson_scroll
var lesson_panel
var lesson_id=[]
var body
var scroll
var header=HBoxContainer.new()
var footer=HBoxContainer.new()
var clock=Label.new()
var stats=Label.new()
var conditions=Label.new()
var needs=[]
var banner=Label.new()
var site_prompt=PanelContainer.new()
var site_title=Paper.label("",18,CREAM)
var alert=Label.new()
var pop=ColorRect.new()
var dialog=VBoxContainer.new()
var current=""
var revision=0
var since=0.
var hover_at=0.
var flash_time=0.
var flash_frame=-1
var healing_popup=false
var working=false
var stamina
var skills
var quickshot
var ammo
var gun_bar
var gun_icons
var inventory
var roster_stamp=0
var ledger_stamp=0
const FORECAST_PAGES=["Ledger","Production","Logistics","Shipping","Fleet"]
var compass
var minimap

func edge(node,anchors,offsets):
	for i in 4:
		node.set_anchor(i,anchors[i])
		node.set_offset(i,offsets[i])

func panel(bg,rect,offsets,child,p=PanelContainer.new()):
	add_child(p)
	p.add_theme_stylebox_override("panel",Paper.sheet(bg,GREEN,1,8))
	edge(p,rect,offsets)
	p.add_child(child)
	return p

func setup(game):
	g=game
	layer=8
	panel(GOLD,[0,0,1,0],[0,0,0,60],header)
	for tag in [landing_date,raid_timer]:
		add_child(tag)
		tag.add_theme_font_size_override("font_size",16)
		tag.add_theme_color_override("font_color",CREAM)
		tag.add_theme_stylebox_override("normal",Paper.sheet(GREEN,GOLD,2,11))
		tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
		tag.hide()
	edge(landing_date,[0,0,0,0],[16,14,357,58])
	edge(raid_timer,[1,0,1,0],[-322,70,-12,114])
	raid_timer.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var time_box=VBoxContainer.new()
	header.add_child(time_box)
	time_box.add_child(clock)
	time_box.add_child(stats)
	for l in [clock,stats]:
		l.add_theme_color_override("font_color",GREEN)
		l.add_theme_font_size_override("font_size",15)
	clock.add_theme_font_override("font",Paper.stencil())
	time_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var services=VBoxContainer.new()
	header.add_child(services)
	services.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	services.size_flags_stretch_ratio=1.25
	var levels=HBoxContainer.new()
	services.add_child(levels)
	levels.add_theme_constant_override("separation",7)
	for title in ["People","Beds","Food","Water","Defense","Joy"]:
		var label=Paper.label("",14,GREEN,ThemeDB.fallback_font)
		levels.add_child(label)
		needs.append([title,label])
	services.add_child(conditions)
	conditions.add_theme_font_size_override("font_size",13)
	conditions.clip_text=true
	turn_button=make_button(header,"Next week   T",g.turns.act.bind(g),false,"T reviews the next action or finishes this week.",false,true)
	turn_button.custom_minimum_size.x=156
	turn_button.clip_text=true
	skip_button=make_button(header,"End week",g.turns.act.bind(g,true),false,"Finish this week without reviewing every action.",false)
	make_button(header,"Save",g.save_game,false,"F5",false)
	make_button(header,"Load",g.load_game,false,"F9",false)
	sidebar=load("res://scripts/hq/estate_journal.gd").new()
	add_child(sidebar)
	sidebar.connect_estate(self)
	body=sidebar.body
	scroll=sidebar.scroll
	panel(GREEN,[0,1,1,1],[0,-50,0,0],footer)
	for link in [["Ledger  L","Ledger"],["Build  B","Build"],["Villages  M","Villages"]]:
		estate_links.append(make_button(footer,link[0],g.toggle_page.bind(link[1]),false,"",false))
	view_button=make_button(footer,"Third person   Tab",resume_view,false,"Return to the founder on foot",false)
	payment_button=make_button(footer,"Shipping",g.show_page.bind("Shipping"),false,"View signed orders and payment dates",false)
	race_button=make_button(footer,"Competition",g.show_page.bind("Competition"),false,"Milestones • compare all companies",false)
	deadline_button=make_button(footer,"Recruiting",open_deadline,false,"Open the next competition deadline",false)
	footer.add_child(banner)
	banner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	banner.add_theme_font_size_override("font_size",15)
	banner.add_theme_color_override("font_color",CREAM)
	var prompt_center=CenterContainer.new()
	add_child(prompt_center)
	edge(prompt_center,[0,1,1,1],[0,-192,0,-120])
	prompt_center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	prompt_center.add_child(site_prompt)
	site_prompt.mouse_filter=Control.MOUSE_FILTER_IGNORE
	site_prompt.add_theme_stylebox_override("panel",Paper.sheet(Color("103c33f5"),GOLD,2,14,7))
	var words=HBoxContainer.new()
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation",8)
	site_prompt.add_child(words)
	words.add_child(Paper.label("Press",18,CREAM))
	var key=Paper.label("E",18,GREEN,Paper.stencil())
	key.add_theme_stylebox_override("normal",Paper.sheet(GOLD,GOLD,1,8,4))
	words.add_child(key)
	words.add_child(site_title)
	site_prompt.hide()
	task_button=make_button(self,"",open_task,false,"Review the next outstanding task",false,true)
	edge(task_button,[1,0,1,0],[-376,130,-12,176])
	task_button.hide()
	add_child(alert)
	edge(alert,[1,0,1,0],[-485,74,-14,120])
	alert.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	alert.add_theme_color_override("font_color",CREAM)
	alert.add_theme_stylebox_override("normal",Paper.sheet(GREEN,GOLD,2,12))
	alert.hide()
	compass=preload("res://scripts/ui/compass.gd").new()
	add_child(compass)
	compass.offset_top=62.
	compass.hide()
	minimap=preload("res://scripts/hq/estate_minimap.gd").new()
	add_child(minimap)
	minimap.hide()
	stamina=preload("res://scripts/ui/vitals.gd").new()
	add_child(stamina)
	edge(stamina,[.5,1,.5,1],[-192,-111,192,-53])
	quickshot=preload("res://scripts/ui/focus_overlay.gd").new()
	add_child(quickshot)
	gun_icons=preload("res://scripts/ui/gun_icons.gd").new()
	gun_icons.name="GunIcons"
	add_child(gun_icons)
	gun_bar=preload("res://scripts/ui/gun_bar.gd").new()
	gun_bar.icons=gun_icons
	gun_bar.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	add_child(gun_bar)
	edge(gun_bar,[1,1,1,1],[-372,-134,-28,-56])
	ammo=preload("res://scripts/ui/palette.gd").label("",18)
	add_child(ammo)
	edge(ammo,[1,1,1,1],[-380,-190,-28,-134])
	ammo.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	ammo.mouse_filter=Control.MOUSE_FILTER_IGNORE
	lesson_body=VBoxContainer.new()
	lesson_scroll=ScrollContainer.new()
	lesson_panel=panel(CREAM,[.5,0,1,1],[8,68,-8,-52],lesson_scroll)
	lesson_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	lesson_scroll.follow_focus=true
	lesson_scroll.add_child(lesson_body)
	lesson_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	lesson_body.add_theme_constant_override("separation",6)
	lesson_panel.hide()
	g.build.belt=load("res://scripts/hq/build_belt.gd").new()
	add_child(g.build.belt)
	g.build.belt.setup(g.build)
	add_child(rivals)
	edge(rivals,[1,0,1,0],[-310,70,-12,222])
	for i in g.s.rivals.size():rivals.add_child(Diplomacy.badge(self,i))
	add_child(pop)
	pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pop.color=Color(0.03,.08,.06,.6)
	var center=CenterContainer.new()
	pop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var window=PanelContainer.new()
	center.add_child(window)
	window.custom_minimum_size.x=630
	window.add_theme_stylebox_override("panel",Paper.sheet(CREAM,GREEN,4,23))
	window.add_child(dialog)
	dialog.add_theme_constant_override("separation",14)
	pop.hide()

func open_trade(index):
	if pop.visible or g.third or g.turns.blocked(g) or skills:
		g.note("Finish the current task to meet a rival.")
		return
	healing_popup=false
	pop.get_child(0).hide()
	pop.show()
	var room=Diplomacy.new()
	room.name="Diplomacy"
	pop.add_child(room)
	room.setup(g,index)
	g.cursor()

func rival_bar():
	rivals.visible=not g.third and not pop.visible and not skills and not g.workbench and not g.race.specialists.card.is_open
	if not rivals.visible:return 0
	for i in 3:
		var f=g.s.rivals[i]
		var b=rivals.get_child(i)
		b.get_node("Score").text="%d / 25"%f.score
		var offer=Diplomacy.Trade.proposal(g.s,i)
		b.get_node("Offer").visible=not offer.is_empty()
		var info=Diplomacy.Trade.briefing(f)
		b.get_node("Intel").text=info if info else (Diplomacy.Firms.CITIES[i]+"    ·    "+offer.kind if offer else Diplomacy.Firms.LEADERS[i]+"    ·    Trade")
	return 158

func open_inventory():
	site_prompt.hide()
	if not inventory:
		inventory=load("res://scripts/hq/estate_inventory.gd").new()
		add_child(inventory)
		inventory.setup(g.combat.shooter,null,null,gun_icons)
	inventory.open()

func open_skills():
	if skills:return
	skills=preload("res://scripts/hq/estate_skills.gd").new()
	skills.attach(g)
	add_child(skills)
	g.cursor()

func close_skills():
	if not skills:return
	skills.hide()
	skills.queue_free()
	skills=null
	if g.page:refresh()
	g.cursor()

func open_deadline():
	g.show_page(g.race.race_alert()[1])

func payment_text():
	var signed=g.s.econ.signed
	if not signed:return "Shipping   •   Find buyers"
	var pay=g.economy.next_payment()
	if pay:
		return "%s   •   %d crates   •   $%d net on Week %d"%[pay.port,pay.crates,pay.net,1+floori(pay.at/24.)]
	var order=signed[0]
	var reason="At risk"
	if g.s.econ.get("arrears",0)>0:reason="Upkeep due"
	elif not g.economy.road.docks:reason="Needs dock"
	elif not g.s.vehicles:reason="Needs a cart"
	elif g.economy.insights.haul<=0:reason="Check drivers & route"
	return "%s   •   %d due   •   %s"%[order.city,order.n-order.delivered,reason]

# One action at a time. Viewing the relevant page acknowledges that
# occurrence. A later delivery or arrival gets a fresh reminder.
func next_task():
	var s=g.s
	var e=s.econ
	var expired=e.get("missed_order",false)
	if (expired or s.orders>s.get("reviewed_orders",0)) and g.economy.outstanding(e).size()<g.economy.slots() and g.economy.road.docks and e.get("arrears",0)<=0:
		for offer in e.offers:
			if e.fleet.any(func(ship):return g.economy.suitable(ship,offer)):
				return ["Shipping","Order expired   •   Find a buyer" if expired else "Order filled   •   Sign another contract"]
	var idle=g.workers("idle")
	if idle and idle.any(func(p):return p.id>s.get("reviewed_worker",0)):
		return ["Hiring","%d unassigned   •   Choose jobs"%idle.size()]
	if not g.town.desk.target and g.sites("lab") and g.power("botanist") and s.varieties.size()>s.get("reviewed_varieties",0) and s.varieties.size()<g.town.Lab.VARIETIES.size():
		return ["Research","Lab idle   •   Choose a variety"]
	return []

func reviewed(page):
	match page:
		"Shipping":
			g.s.reviewed_orders=g.s.orders
			g.s.econ.erase("missed_order")
		"Hiring":g.s.reviewed_worker=g.s.next_id-1
		"Research":g.s.reviewed_varieties=g.s.varieties.size()
	dispatch_stamp=null

func open_task():
	if task_button.visible and task_page:g.show_page(task_page)
	elif not g.turns.blocked(g) and g.turns.task(g):g.turns.act(g)

func dispatch_bar():
	var managing=not g.landing.opening and not g.battle and not g.mission and not g.build.selected
	for button in estate_links:button.visible=managing and not g.page
	payment_button.visible=managing
	race_button.visible=managing and (not g.third or g.paused)
	deadline_button.visible=race_button.visible and g.page!="" and get_viewport().get_visible_rect().size.x>=1230 and not g.s.get("trade_intro","")
	if not managing:
		task_button.hide()
		return
	var race=g.s.race
	var stamp=hash([g.now(),g.s.econ.signed,g.s.vehicles,g.s.econ.get("arrears",0),g.economy.insights,
		g.s.orders,g.s.next_id,g.s.varieties.size(),g.town.desk.target,race.marks.size(),race.threat,race.win,g.page,g.s.cash,race.count,race.cards[0].daily if race.cards else 0,g.s.rivals.map(func(f):return f.score)])
	if stamp!=dispatch_stamp:
		dispatch_stamp=stamp
		var task=next_task()
		task_page=task[0] if task else ""
		task_button.text="J   •   "+task[1] if task else ""
		payment_button.text=payment_text()
		race_button.text="Milestones   •   "+g.race.standings()
		deadline_button.text=g.race.race_alert()[0]
	task_button.visible=turn_button.disabled and task_page!="" and not g.page and not pop.visible and not skills and not g.workbench and not g.s.get("trade_intro","") and not alert.visible

func resume_view():
	if g.third and (g.paused or g.page):
		g.paused=false
		g.close_page()
	elif not g.third or not g.landing.opening:g.switch_view()
	g.cursor()

func empty(node):
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func make_button(parent,title,cb,disabled=false,tip="",expand=true,active=false):
	var b=Button.new()
	b.text=str(title)
	if parent!=header and parent!=footer:
		b.custom_minimum_size.y=40
		if parent==body or parent==dialog:b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	b.tooltip_text=str(tip)
	b.disabled=bool(disabled)
	if parent==dialog or (is_instance_valid(body) and (parent==body or body.is_ancestor_of(parent))):
		b.focus_mode=Control.FOCUS_ALL
		b.add_theme_stylebox_override("focus",Paper.sheet(Color.TRANSPARENT,Color("c87314"),3,0,3))
	else:b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",14)
	b.add_theme_stylebox_override("normal",Paper.sheet(GREEN if active else Color("ead8ab"),Color("ac935e"),1,8,3))
	b.add_theme_stylebox_override("hover",Paper.sheet(GOLD,GREEN,1,8,3))
	b.add_theme_stylebox_override("pressed",Paper.sheet(Paper.KRAFT_DARK,GREEN,1,8,3))
	b.add_theme_stylebox_override("disabled",Paper.sheet(Color("e4decb"),Color("cbc1a8"),1,8,3))
	for style in ["font_color","font_hover_color","font_pressed_color","font_disabled_color"]:
		b.add_theme_color_override(style,CREAM if active and style=="font_color" else (Color("766e5e") if style=="font_disabled_color" else GREEN))
	if expand:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	b.pressed.connect(invoke.bind(cb))
	return b

func invoke(cb):
	if cb.is_valid():cb.call()
	if sidebar.visible: refresh.call_deferred()

func modal(title,words,actions,healing=false,insert=null):
	healing_popup=healing
	pop.get_child(0).anchor_right=1.
	pop.color=Color(.03,.08,.06,.60)
	empty(dialog)
	if insert:dialog.add_child(insert)
	else:
		dialog.add_child(Paper.label(str(title),26,GREEN,Paper.stencil(),true))
		var speakers=[]
		if str(title).begins_with("Doña Remedios"):speakers=[{"costume":"elder"}]
		elif str(title).begins_with("Bruno & Emilio"):speakers=g.s.passengers.slice(0,2)
		elif str(title).begins_with("Lupe & Beto"):speakers=g.workers("guard").slice(0,2)
		else:
			for passenger in g.s.passengers:
				if str(title).begins_with(passenger.name+"   /"):speakers.append(passenger)
		var line=dialog
		if speakers:
			line=HBoxContainer.new()
			dialog.add_child(line)
			for who in speakers:
				var face=Diplomacy.Face.new()
				face.person=who
				face.live=true
				face.custom_minimum_size=Vector2(90,90)
				face.size_flags_vertical=Control.SIZE_SHRINK_CENTER
				line.add_child(face)
		line.add_child(Paper.label(str(words),17,Paper.INK,ThemeDB.fallback_font,true))
	for i in actions.size():
		var a=actions[i]
		var option=make_button(dialog,a[0],choose.bind(a[1]),a[2] if a.size()>2 else false,"",true,i==0)
		if insert:
			option.autowrap_mode=TextServer.AUTOWRAP_OFF
			option.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
			option.custom_minimum_size.x=220
		option.custom_minimum_size.y=42 if insert else 46
		option.add_theme_font_size_override("font_size",16)
	pop.show()
	var enabled=dialog.get_children().filter(func(node):return node is Button and not node.disabled)
	for i in enabled.size():
		var button=enabled[i]
		var prev=button.get_path_to(enabled[posmod(i-1,enabled.size())])
		var following=button.get_path_to(enabled[(i+1)%enabled.size()])
		button.focus_previous=prev
		button.focus_next=following
		button.focus_neighbor_top=prev
		button.focus_neighbor_bottom=following
		button.focus_neighbor_left=prev
		button.focus_neighbor_right=following
	if enabled:enabled.front().grab_focus()

func reveal_site():
	pop.get_child(0).anchor_right=.5
	pop.color=Color(.03,.08,.06,.12)

func choose(cb):
	if healing_popup:
		# Returning focus while the lesson was open also paused the game.
		healing_popup=false
		g.paused=false
	pop.hide()
	pop.get_child(0).anchor_right=1.
	pop.color=Color(.03,.08,.06,.60)
	if cb.is_valid():cb.call()
	g.next_event()

func flash(words):
	# Combine simultaneous notices, including a fresh contract list or pitch week.
	var frame_id=Engine.get_process_frames()
	if frame_id==flash_frame and flash_time>0. and not g.landing.opening:
		var lines=alert.text.split("\n")
		if not str(words) in lines:alert.text="\n".join(lines.slice(maxi(0,lines.size()-2)))+"\n"+str(words)
	else:alert.text=str(words)
	flash_frame=frame_id
	flash_time=4.8
	alert.show()

func heading(title):
	var l=Paper.label(str(title),17,CREAM,Paper.stencil(),true)
	l.add_theme_stylebox_override("normal",Paper.sheet(GREEN,Color.TRANSPARENT,0,7))
	body.add_child(l)

func text(words):
	body.add_child(Paper.label(str(words),15,Paper.INK,ThemeDB.fallback_font,true))

func row(title,value="",hint=""):
	var h=HBoxContainer.new()
	body.add_child(h)
	var a=Paper.label(str(title),15,Paper.INK,ThemeDB.fallback_font,true)
	h.add_child(a)
	var b=Paper.label(str(value),15,GREEN,ThemeDB.fallback_font,true)
	b.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(b)
	if hint!="":
		h.tooltip_text=str(hint)
		h.mouse_filter=Control.MOUSE_FILTER_PASS

func action(title,cb,disabled=false,tip=""):
	return make_button(body,title,cb,disabled,tip)

func primary(title,cb,disabled=false):
	var button=make_button(body,title,cb,disabled,"",true,true)
	button.custom_minimum_size.y=44
	button.add_theme_font_size_override("font_size",16)
	return button

func buttons(options):
	if options.is_empty():return
	var line=GridContainer.new()
	line.columns=mini(options.size(),3)
	for a in options:
		if str(a[0]).length()>38:line.columns=1
		elif str(a[0]).length()>19:line.columns=mini(line.columns,2)
	body.add_child(line)
	for a in options:
		var btn=make_button(line,a[0],a[1],a[2] if a.size()>2 else false,a[3] if a.size()>3 else "",true,a[4] if a.size()>4 else false)
		btn.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func table(headers,rows):
	var grid=GridContainer.new()
	body.add_child(grid)
	grid.columns=headers.size()
	grid.add_theme_constant_override("h_separation",1)
	grid.add_theme_constant_override("v_separation",1)
	var i=0
	for data in [headers]+rows:
		for j in headers.size():
			var l=Paper.label(str(data[j]) if j<data.size() else "",14,GREEN if i==0 else Paper.INK,ThemeDB.fallback_font,true)
			l.add_theme_stylebox_override("normal",Paper.sheet(Color("edd59c") if not i else (Color("fff8e5") if i%2 else Color("eee4ca")),Color.TRANSPARENT,0,5))
			l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if not j else HORIZONTAL_ALIGNMENT_RIGHT
			if not j and headers.size()>=3:l.custom_minimum_size.x=132 if headers.size()<=4 else 88
			grid.add_child(l)
		i+=1

func roster_version():
	# Training fractions tick constantly. The visible grid changes only on
	# promotions, shift boundaries, assignments, changes in staff or services.
	var rows=[]
	for p in g.s.people:
		rows.append([p.id,p.status,p.role,p.level,g.town.locked(p)])
	return hash([rows,g.s.passengers.size(),g.town.shortages,g.town.desk.petition,g.land.revision,g.town.desk.arrears,g.town.desk.last_sales,g.economy.e.today,g.economy.insights])

# Reuse the journal widgets on the map side. Controls retain their callbacks
# and the two pages can scroll independently.
func teach(draw_lesson):
	var left=body
	body=lesson_body
	draw_lesson.call()
	body=left

# Refresh the visible ledgers on transactions, even while reading a
# paused tutorial. Exclude animation and vehicle progress between loads.
func ledger_version():
	var s=g.s
	var e=s.econ
	return hash([s.cash,s.wood,s.stone,s.metal,s.bonus,s.revenue,s.expenses,
		g.land.revision,g.economy.insights,g.economy.road.signature,g.economy.route_data,
		e.today,e.lots,e.fleet,e.signed,e.offers,e.auctions,e.blooms,e.get("arrears",0),
		g.economy.local_market_stamp(),g.economy.shares()])

func refresh():
	if working:return
	working=true
	lesson_panel.hide()
	empty(lesson_body)
	sidebar.visible=g.page!=""
	if not sidebar.visible:
		lesson_id=[]
		coach.guiding=false
		current=""
		working=false
		return
	var old=scroll.scroll_vertical
	sidebar.remember_focus()
	if current!=g.page or sidebar.links.visible==g.landing.opening:
		old=0
		current=g.page
		sidebar.select_page(current)
	empty(body)
	if current in FORECAST_PAGES:g.economy.recompute()
	g.draw_panel(self,current)
	if current in FORECAST_PAGES:ledger_stamp=ledger_version()
	sidebar.update_badges()
	if lesson_body.get_child_count():
		lesson_panel.show()
		var id=[current,g.s.get("job_lesson",-1),coach.review,g.s.get("trade_intro",""),coach.guiding]
		if id!=lesson_id:lesson_scroll.scroll_vertical=0
		lesson_id=id
	else:lesson_id=[]
	if current=="Hiring":roster_stamp=roster_version()
	sidebar.restore_position(old)
	working=false
	since=0.
	turn_refresh=0.

func frame(dt):
	var motion=g.combat.motion
	var gun=g.combat.shooter
	var menu=g.build.walk_menu()
	site_prompt.visible=not menu.is_empty()
	if site_prompt.visible:site_title.text="to open the %s menu"%menu.title
	stamina.visible=g.third and not g.build.belt.visible and not pop.visible and not g.page
	quickshot.visible=stamina.visible
	var on_foot=stamina.visible and not skills and not g.combat.mount and not g.paused
	if on_foot or minimap.ground_seed!=g.land.seed_used:minimap.sync(g)
	minimap.visible=on_foot and g.landing.stage!="landing" and (g.landing.stage!="hale" or minimap.ground_seed==g.land.seed_used)
	compass.visible=minimap.visible
	if minimap.visible:
		minimap.objective=minimap.destination(g)
		compass.player=gun
		compass.director=g.combat
		compass.objective=minimap.objective
		alert.offset_top=130.
		alert.offset_bottom=178.
	else:
		alert.offset_top=74.
		alert.offset_bottom=120.
	quickshot.show_state(gun.focus)
	if stamina.visible:
		stamina.hp=g.combat.hp
		stamina.stamina=motion.stamina*.01
		stamina.winded=motion.exhausted
		stamina.focus=quickshot.energy
		stamina.focus_ready=quickshot.ready_to_use
		stamina.queue_redraw()
	ammo.visible=stamina.visible and g.combat.player.armed and not g.combat.mount and not g.build.selected and not skills
	gun_bar.visible=ammo.visible
	if ammo.visible:
		gun_bar.show_guns(gun.favorites,gun.weapon.id,g.combat.loaded_rounds)
		var lift=64 if get_viewport().get_visible_rect().size.x<1150 else 0
		gun_bar.position.y=get_viewport().get_visible_rect().size.y-134-lift
		ammo.position.y=gun_bar.position.y-56
		var count="RELOADING" if gun.reloading() else "%d  /  %d"%[gun.mag,maxi(0,g.s.ammo-gun.mag)]
		ammo.text="%s\n%s"%[gun.weapon.name.to_upper(),count]
	since+=dt
	if not pop.visible:flash_time-=dt
	alert.visible=flash_time>0.
	var s=g.s
	var arrival=g.intro and (not s.get("charter",true) or (g.landing.stage=="" and not s.has("charter") and not g.sites("farm")))
	footer.get_parent().visible=not pop.visible
	header.get_parent().visible=not arrival
	landing_date.visible=arrival
	if arrival:
		alert.hide()
		flash_time=0.
		if arrival_stamp!=int(g.now()*60):
			arrival_stamp=int(g.now()*60)
			# The first campaign morning is Monday, 3 January 1910.
			var d=Time.get_datetime_dict_from_unix_time(-1893283200+arrival_stamp*60)
			var month=["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"][d.month-1]
			landing_date.text="$%s     •     %s   %d %s %d"%["8,000" if s.cash==8000 else str(s.cash),g.clock_text(),d.day,month,d.year]
	var raid=s.defense
	var notices=[]
	if not g.battle and not g.mission and g.landing.stage!="investigate":
		if raid.get("warned",false):
			var minutes=ceili(maxf(0.,s.get("prep",raid.due-g.now()-g.carry))*60.)
			notices.append("%d troops    •    %02dh %02dm"%[raid["size"],(minutes/60)%24,minutes%60])
		if s.econ.signed:
			var sailing=INF
			g.economy.next_payment()
			for trip in g.economy.cached_trips:
				if trip.departure>g.now():sailing=minf(sailing,trip.departure)
			if is_finite(sailing):notices.append("Next shipment   •   Week %d"%(1+floori(sailing/24.)))
			elif s.econ.signed.any(func(o):return o.sent<o.n):notices.append("Shipment blocked   •   Check Shipping")
	raid_timer.visible=not notices.is_empty()
	raid_timer.text="\n".join(notices)
	var shift=rival_bar()
	raid_timer.offset_top=70+shift
	raid_timer.offset_bottom=114+shift+22*maxi(0,notices.size()-1)
	var top=raid_timer.offset_bottom+6 if raid_timer.visible else 68+shift
	task_button.position.y=maxf(130.,top)
	if shift or raid_timer.visible:alert.position.y=top
	if lesson_panel.visible:
		if alert.visible:top=maxf(top,alert.position.y+alert.size.y+5.)
		var height=get_viewport().get_visible_rect().size.y
		var bottom=minf(height-52.,top+lesson_body.get_combined_minimum_size().y+22.)
		lesson_panel.offset_top=top
		lesson_panel.offset_bottom=bottom-height
	dispatch_bar()
	view_button.visible=(not g.third or g.paused or g.page!="" or not g.landing.opening) and g.landing.stage!="landing"
	if view_button.visible:
		view_button.text=("Resume on foot" if g.paused or g.page else "Overhead   Tab") if g.third else "Third person   Tab"
		view_button.disabled=(g.battle or g.mission!="") and not g.paused and not g.page
	var n=g.population()
	turn_refresh-=dt
	var prep=g.turns.preparing(g)
	var disabled=bool(g.turns.blocked(g)) and not prep
	if turn_refresh<=0. or turn_button.disabled!=disabled:
		turn_refresh=.2
		turn_button.disabled=disabled
		var task=[] if disabled or prep else g.turns.task(g)
		turn_button.text=task[1] if task else ("Fight now   T" if prep else "Next week   T")
		turn_button.tooltip_text=turn_button.text+"   •   T" if task else ("End preparations and face the attack." if prep else "Finish all work and advance one week.")
		skip_button.visible=not task.is_empty()
	clock.text=g.turns.date(s.week)+("   •   Paused" if g.paused else "")
	stats.text="$%d    Wood %d    Stone %d    Metal %d    •    Lv %d    %d / %d XP"%[s.cash,s.wood,s.stone,s.metal,s.level,s.xp,g.goal()]
	var values=[n,s.beds,s.food,s.water,g.town.defense,s.happy]
	var planned=g.town.queued_services()
	var gains=[0,planned.beds,planned.food,planned.water,planned.defense,planned.happy]
	for i in needs.size():
		var label=needs[i][1]
		var target=g.need() if i==5 else n
		var value="%s %d"%[needs[i][0],values[i]]+("/%d"%target if i>0 else "")
		if gains[i]:value+=" (%d)"%(values[i]+gains[i])
		if value!=label.text:
			label.text=value
			label.tooltip_text="%d now, %d after construction. Residents need %d."%[values[i],values[i]+gains[i],target] if gains[i] else ""
		var ink=Color("862314") if values[i]<target else GREEN
		if label.get_theme_color("font_color")!=ink:label.add_theme_color_override("font_color",ink)
	conditions.text=g.condition_line()
	conditions.tooltip_text=conditions.text
	conditions.add_theme_color_override("font_color",Color("782411") if s.short_since>=0 and not g.landing.opening else GREEN)
	if g.page=="Ledger":
		banner.text="This week   •   Net $%d"%(s.revenue-s.expenses)
	elif g.page and not g.landing.opening and not s.get("trade_intro","") and not g.battle:
		banner.text="Esc   Close journal"
	else:banner.text=g.status()
	if sidebar.visible and not pop.visible and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not is_instance_valid(sidebar.comparing):
		var changed=current in FORECAST_PAGES and ledger_stamp!=ledger_version()
		# In weekly planning, shipping changes only on transactions. Leave
		# the controls alive while the player scrolls to an offer or bids.
		if changed or (current!="Shipping" and not g.landing.opening and not g.frozen() and since>1.5):
			since=0.
			if current!="Hiring" or roster_stamp!=roster_version():refresh()
