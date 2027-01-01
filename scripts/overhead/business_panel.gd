extends PanelContainer

signal page_built(title: String, usec: int)

const Town=preload("res://scripts/town/town.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const Symbols=preload("res://scripts/ui/settlement_bar.gd")
const GREEN=Color("175446")
const CREAM=Color("fff7e2")
const Production=preload("res://scripts/overhead/production.gd")
const TradeMeeting=preload("res://scripts/overhead/trade_meeting.gd")

func meet_firm(i):
	if estate_journal:
		if not office.active: office.main.campaign.open_tab("Trade")
		if not TradeMeeting.Trade.available(office.town,i): return
		var screen=preload("res://scripts/estate/diplomacy.gd").new()
		screen.setup(self,i)
		office.main.story.card.open(func():return {"screen":screen},func():
			if office.active:
				Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
				refresh())
		return
	TradeMeeting.select(self,i)
	office.main.campaign.open_tab("Trade")

const CharterOffice=preload("res://scripts/town/charter_office.gd")
var risk_confirm=-1
var office_confirm=-1

func confirm_era(era):
	office_confirm=era

const SupplyBook=preload("res://scripts/overhead/supply_book.gd")
var include_bids=false
var outlook_start=0

func change_projection(bids,offset):
	include_bids=bids
	outlook_start=offset

const AuctionBook=preload("res://scripts/overhead/auction_book.gd")
const GROUPS={
	"Company":["Ledger","Office","Tasks in progress"],
	"Operations":["Production","Logistics","Lab"],
	"Commerce":["Shipping","Sealed bids","Manifest","Fleet","Markets"],
	"Settlement":["Hiring","Settlement"],
	"Republic":["Missions","Specialists","Competition","Trade","Revolution"]}
var groups=GROUPS
var estate_journal
var cell_width=110
const CAPTIONS={"Sealed bids":"Competitive bids","Tasks in progress":"Tasks & history","Settlement":"Buildings","Lab":"Research lab","Shipping":"Shipping","Fleet":"Fleet & chart"}
var sections={}
var tour=-1
var expanded_orders={}
const Options=preload("res://scripts/overhead/order_options.gd")

func show_options(column,i):
	label(column,"What could change this forecast?",14,GREEN)
	for line in Options.test(office.town,i.contract,i.active,i.fit):
		label(column,"•  "+line,13,Paper.INK)
	var links=HFlowContainer.new()
	column.add_child(links)
	for title in ["Fleet","Production","Manifest","Hiring"]:
		button(links,title,act.bind(Production.go(office.main.campaign,title)),false,false,"",[],true).size_flags_horizontal=SIZE_EXPAND_FILL

const TABS={"Trade":"Money","Office":"Money","Sealed bids":"Money","Specialists":"Crew","Fleet":"Crates","Production":"Plants","Hiring":"Crew","Shipping":"Crates","Manifest":"Crates","Logistics":"Crates","Markets":"Money","Ledger":"Money","Settlement":"Shelter","Skills":"Happiness","Lab":"Plants","Tasks in progress":"Crates","Missions":"Defense","Revolution":"Defense","Competition":"Crew"}
var office
var page="Ledger"
var worker=""
var plot=-1
var details=[]
var scroll=ScrollContainer.new()
var body=VBoxContainer.new()
var tabs={}
var navigation=GridContainer.new()
var revision=0
var timer=0.
var signature=0
var timers=[]
const COLUMNS=7            # jobs across one hiring chart
const CELL=110
const ROW_HEAD=62
const ROW_CELL=46
const ROW_TOTAL=24

var journal_heading
var village_heading

func village_popup():
	return estate_journal and not office.overhead and page=="Villages"

func setup(m):
	mouse_force_pass_scroll_events=false
	office=m
	if m.main.standalone:
		estate_journal=preload("res://scripts/estate/journal.gd").new()
		groups=estate_journal.PAGES
		m.town.ledger_changed.connect(changed_stock)
		m.town.crate_changed.connect(changed_stock)
		m.town.person_changed.connect(changed_stock)
		m.town.plot_changed.connect(changed_stock)
		m.town.trade.changed.connect(changed_stock)
		cell_width=64
	anchor_left=0
	anchor_right=1
	anchor_bottom=1
	offset_top=64
	offset_bottom=-68
	grow_horizontal=GROW_DIRECTION_END
	add_theme_stylebox_override("panel",Paper.sheet(Color("f4ecd6"),Paper.INK,2,11))
	var stack=VBoxContainer.new()
	add_child(stack)
	var top=HBoxContainer.new()
	stack.add_child(top)
	journal_heading=top
	if estate_journal:
		village_heading=HBoxContainer.new()
		stack.add_child(village_heading)
		label(village_heading,"VILLAGES",22,GREEN,true).add_theme_font_override("font",Paper.stencil())
		button(village_heading,"Close   Esc",hide).custom_minimum_size=Vector2(116,36)
		village_heading.hide()
	label(top,"BUSINESS JOURNAL",16,GREEN,true).add_theme_font_override("font",Paper.stencil())
	button(top,"Journal guide",start_guide)
	tabs.Skills=button(top,"Skills   U",open.bind("Skills"),false,false,"",[],true)
	button(top,"Hide   L",hide)
	if estate_journal: top.custom_minimum_size.y=34
	var grid=navigation
	var main_tabs=GridContainer.new()
	main_tabs.columns=groups.size()
	main_tabs.add_theme_constant_override("h_separation",2)
	grid.add_theme_constant_override("h_separation",2)
	grid.add_theme_constant_override("v_separation",2)
	stack.add_child(main_tabs)
	for group in groups:
		var tab=button(main_tabs,group,open.bind(groups[group][0]))
		tab.size_flags_horizontal=SIZE_EXPAND_FILL
		sections[group]=tab
	grid.columns=4
	resized.connect(_resize_tabs)
	stack.add_child(grid)
	var ordered=[]
	for pages in groups.values(): ordered.append_array(pages)
	for title in ordered:
		var b=button(grid,title,open.bind(title))
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		var icon=Symbols.Icon.new()
		icon.kind=TABS.get(title,{"Build":"Shelter","Villages":"Defense","Defense":"Defense"}.get(title,"Crates"))
		if estate_journal: icon.kind={"Tasks in progress":"History","Specialists":"Recruiting","Revolution":"Republic"}.get(title,title)
		b.add_child(icon)
		icon.position=Vector2(6,8)
		b.custom_minimum_size.y=36 if estate_journal else 34
		b.add_theme_constant_override("outline_size",0)
		b.text="     "+("Tasks" if title=="Tasks in progress" else title)
		b.add_theme_font_size_override("font_size",12)
		tabs[title]=b
	stack.add_child(scroll)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus=true
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	var inset=MarginContainer.new()
	inset.add_theme_constant_override("margin_right",18)
	inset.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(inset)
	inset.add_child(body)
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",7)
	hide()

func _exit_tree():
	# Generated plates are cached across tabs, but should not outlive the game.
	preload("res://scripts/ui/journal_art.gd").plates.clear()

func label(parent,words,pt=14,color=Paper.INK,expand=true):
	var l=Paper.label(str(words),pt,color,ThemeDB.fallback_font,expand)
	if expand: l.size_flags_horizontal=SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

const Controls=preload("res://scripts/ui/journal_controls.gd")

const Investment=preload("res://scripts/overhead/investment_preview.gd")

func button(parent,words,action,selected=false,locked=false,tip="",preview=[],tab=false):
	var b=Button.new() if preview.is_empty() else Investment.new()
	b.text=words
	b.focus_mode=FOCUS_ALL
	b.disabled=locked
	b.tooltip_text=tip
	if not preview.is_empty(): b.configure(self,preview)
	b.add_theme_font_size_override("font_size",13)
	Controls.setup(b,tab or parent is GridContainer or "\n" in words,selected)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _resize_tabs():
	var pages=groups[group_of(page)]
	if estate_journal and pages.size()>4:
		navigation.columns=5 if pages.size()==5 and size.x>=620 else 3
	else:
		navigation.columns=pages.size() if size.x>=530 else 2
	navigation.visible=not village_popup() and (not estate_journal or pages.size()>1)
	for tab in sections.values(): tab.add_theme_font_size_override("font_size",13 if size.x>=580 else 11)

func _input(event):
	if not is_visible_in_tree() or not office or not office.active or office.building or office.main.story.card.is_open: return
	if not event is InputEventKey or not event.pressed or event.is_command_or_control_pressed() or event.alt_pressed: return
	var key=event.keycode if event.keycode else event.physical_keycode
	var directions={KEY_UP:SIDE_TOP,KEY_DOWN:SIDE_BOTTOM,KEY_LEFT:SIDE_LEFT,KEY_RIGHT:SIDE_RIGHT}
	var view=get_viewport()
	var focused=view.gui_get_focus_owner()
	if key in [KEY_PAGEUP,KEY_PAGEDOWN]:
		if focused and body.is_ancestor_of(focused): focused.release_focus()
		scroll.scroll_vertical+=roundi((scroll.size.y-32)*(1 if key==KEY_PAGEDOWN else -1))
	elif directions.has(key):
		var next=tabs.get(page)
		if village_popup():
			var available=body.find_children("*","Button",true,false).filter(func(b):return b.is_visible_in_tree() and not b.disabled)
			next=available.front() if available else village_heading.get_child(1)
		if focused and is_ancestor_of(focused): next=focused.find_valid_focus_neighbor(directions[key])
		if focused and key in [KEY_LEFT,KEY_RIGHT]:
			for container in [navigation,sections.Company.get_parent()]:
				if focused.get_parent()!=container: continue
				var visible_tabs=container.get_children().filter(func(tab):return tab.visible)
				var at=visible_tabs.find(focused)
				next=visible_tabs[posmod(at+(1 if key==KEY_RIGHT else -1),visible_tabs.size())]
		if next and is_ancestor_of(next):
			next.grab_focus()
			if body.is_ancestor_of(next): scroll.ensure_control_visible(next)
	elif key in [KEY_ENTER,KEY_KP_ENTER] and focused is Button and is_ancestor_of(focused):
		if not event.echo and not focused.disabled: focused.pressed.emit()
	else: return
	view.set_input_as_handled()

# Keep the same action selected during live updates. Only restore an exact
# match, so Enter cannot suddenly trigger a different action as rows change.
func restore_focus(version,button_index,caption,x,y):
	if revision!=version or not is_visible_in_tree(): return
	if button_index>=0:
		var buttons=body.find_children("*","Button",true,false)
		if button_index<buttons.size():
			var b=buttons[button_index]
			if b.text==caption and not b.disabled: b.grab_focus()
	scroll.scroll_horizontal=x
	scroll.scroll_vertical=y

func open(title,history:=false):
	if estate_journal and title=="Missions": title="Scouts"
	if title=="Overview": title="Ledger"
	if estate_journal and title in ["Build","Field","Materials"]:
		if title!="Materials" and office.town.plot_owned and office.main.estate.planning():
			if title=="Field": office.field.open("Production","tree")
			elif not office.town.storage_limit(): office.field.open("Storage","warehouse")
			else: office.field.open()
			return
		title="Build"
	if title=="Happiness" or (title=="Defense" and not estate_journal): title="Settlement"
	if title=="Skills":
		office.main.story.card.open(office.main.campaign.community.level_card)
		return
	if office.building: office.set_build(false)
	if title!=page:
		risk_confirm=-1
		office_confirm=-1
		expanded_orders.clear()
	tour=-1
	page=title
	if title=="Sealed bids":
		set_meta("bid_history_open",history)
		set_meta("bid_round",0)
	if estate_journal and not (title=="Sealed bids" and history):
		var game=office.main.estate
		game.Turn.visited(game,title)
	show()
	scroll.scroll_vertical=0
	scroll.scroll_horizontal=0
	if title in TABS or title in ["Defense","Build","Villages","Scouts","Accounts","Banking","Newspaper","Meteorology"]: office.main.campaign.switch_tab(title)
	refresh()

## Rebuild the page where it stands, after something new went up.
func recount():
	var at=scroll.scroll_vertical
	refresh()
	await get_tree().process_frame
	scroll.scroll_vertical=at

func property(title,desc):
	details=[{"band":title},{"say":desc},{"text":"Settlement summary","do":open.bind("Settlement")}]
	open("Property")

func field(index):
	plot=index
	open("Field")

var comparing:Button

var dirty_revision=-1
func changed_stock(_id=null):
	if not visible or not office.active or page not in ["Production","Ledger","Shipping","Sealed bids","Manifest","Fleet","Logistics","Build","Trade"]: return
	if dirty_revision==revision: return
	dirty_revision=revision
	redraw_stock.call_deferred()

func redraw_stock():
	var dirty=dirty_revision
	dirty_revision=-1
	if visible and office.active and revision==dirty and not office.building: refresh()

func _process(dt):
	if estate_journal: return # Planning is frozen. Commands explicitly refresh the journal.
	if not visible or not office.active or office.main.story.card.is_open: return
	timer-=dt/maxf(.01,Engine.time_scale)
	if timer<=0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		timer=1.5 if office.town.crates.size()>750 and page in ["Shipping","Manifest","Production","Ledger"] else .45
		if not is_instance_valid(comparing):
			refresh(false)
		elif is_instance_valid(comparing.popup) and absf(office.town.trade.now()-comparing.as_of)>=5.:
			# Let the underlying journal and the preview catch up as time passes.
			var hovered=comparing
			hovered.dismiss()
			refresh(false)
			if is_instance_valid(hovered) and hovered.is_inside_tree(): hovered.schedule()
		update_countdowns()

## The journal occupies the left 65% of the map. What you clicked on the map (a mound,
## a house, the radio) sits beside it instead.
func wide():
	return not estate_journal and page in TABS

func refresh(force=true):
	var started = Time.get_ticks_usec()
	anchor_left=0.
	anchor_right=.65 if wide() else .5
	offset_top=86 if wide() else 64
	offset_bottom=-90 if wide() else -68
	anchor_top=0.
	anchor_bottom=1.
	if estate_journal:
		offset_top=60
		offset_bottom=-50
		var popup=village_popup()
		journal_heading.visible=not popup
		sections.Company.get_parent().visible=not popup
		village_heading.visible=popup
		if office.active and not office.overhead: office.desk.visible=not popup
		if popup:
			anchor_left=.18
			anchor_right=.82
			var contacts=office.main.estate.league.s.villages.filter(func(v):return v.seen[0]).size()
			anchor_top=.5
			anchor_bottom=.5
			var half=mini(340,132+contacts*115)
			offset_top=-half
			offset_bottom=half
	var g=office.main.campaign
	var t=office.town
	var items=[]
	if estate_journal and page in estate_journal.CUSTOM:
		items=estate_journal.rows(self,g,t)
	elif page=="Property": items=details
	elif page=="Fleet": items=fleet_page(g,t)
	elif page=="Specialists": items=specialist_rows(t)
	elif page in ["Defense","Happiness"]: items=g.settlement_rows(page)
	elif page=="Field":
		var field_info=office.desk.field(plot)
		items=field_info.items
		items.push_front({"band":field_info.who})
	elif page=="Hiring":
		if not t.plot_owned: items.append({"say":"Meet Remedios in the plaza before hiring."})
		else: roster(items,t)
	elif page=="Shipping" and t.civic.get("shipping",false):
		items=dashboard(g,t)
	else:
		g.section=page
		match page:
			"Trade": items=TradeMeeting.rows(self)
			"Office": items=CharterOffice.rows(self)
			"Sealed bids":
				if estate_journal and not get_meta("bid_history_open",false):
					g.main.estate.Turn.visited(g.main.estate,page)
				items=AuctionBook.rows(self)
			"Markets": items=market_rows(t)
			"Logistics": items=Production.logistics(g,t)
			"Production": items=Production.overview(g,t)
			"Manifest": items=SupplyBook.manifest(t) if t.trade.charter() else Production.manifest(t,Production.forecast(t))
			"Ledger":
				var crop=yield_plan(t,{})
				items=[ledger(t,crop.plan)]+SupplyBook.forecast(self) if t.trade.charter() else [ledger(t,crop.plan),crop]
				if not t.plot_owned: items.push_front({"band":"Meet Remedios in the plaza to open the farm."})
			"Tasks in progress","Missions","Competition","Revolution": items=extra_page(page)
			"Settlement": items=g.settlement_rows()
			"Skills": g.skills(items)
			"Lab": items=g.lab_rows()
			"Radio": items=g.community.radio_rows()
			"Shipping": g.shipping(items)
	if estate_journal and page=="Competition": items.append(Production.go(g,"Revolution"))
	if tour>=0: items=guide_rows(t)+items
	elif not estate_journal and page in ["Ledger","Production","Shipping"] and not t.civic.get("journal_guide",false):
		items.push_front({"buttons":[{"text":"New here? Follow a crate from tree to payday","do":start_guide},{"text":"Dismiss","do":finish_guide}]})
	var key=hash([items,page,tour,expanded_orders])
	if page=="Shipping" and expanded_orders:
		key=hash([key,t.money,t.reserve,t.civic.get("routing",""),t.plants().size(),floori(t.trade.now()/15.)])
	if not force and signature==key:
		update_badges()
		return
	signature=key
	revision+=1
	var focused=get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var index=-1
	var caption=""
	if focused is Button and body.is_ancestor_of(focused):
		index=body.find_children("*","Button",true,false).find(focused)
		caption=focused.text
	var x=scroll.scroll_horizontal
	var y=scroll.scroll_vertical
	timers.clear()
	var selected=group_of(page)
	_resize_tabs()
	for title in tabs:
		tabs[title].visible=title=="Skills" or group_of(title)==selected
	update_badges()
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	for item in items: render(item)
	if estate_journal and office.active and visible: office.desk.refresh()
	update_countdowns()
	if is_inside_tree() and (x or y or index>=0): restore_focus.call_deferred(revision,index,caption,x,y)
	page_built.emit(page,Time.get_ticks_usec()-started)

## Render journal items into a fresh column (for the on-foot journal card, which has no panel).
func embed(_act,items):
	var keep=body
	var box=VBoxContainer.new()
	box.add_theme_constant_override("separation",7)
	box.custom_minimum_size.x=560
	box.size_flags_horizontal=SIZE_EXPAND_FILL
	body=box
	for item in items: render(item)
	body=keep
	return box

func village_header(i):
	var bar=PanelContainer.new()
	bar.add_theme_stylebox_override("panel",Paper.sheet(Paper.LABEL_RED if i.get("alert",false) else GREEN,Color.TRANSPARENT,0,7,5))
	body.add_child(bar)
	var line=HBoxContainer.new()
	bar.add_child(line)
	var words=VBoxContainer.new()
	words.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(words)
	label(words,String(i.village).to_upper(),16,CREAM).add_theme_font_override("font",Paper.stencil())
	if i.get("note","")!="": label(words,i.note,12,Color("e8dcc0"))
	var word=i.get("button","Build")
	var b=button(line,word,act.bind({"text":word,"do":i.build}),false,false,("Open the map over "+i.village+" and place buildings") if word=="Build" else "Open "+word)
	b.custom_minimum_size=Vector2(86,34)
	b.size_flags_vertical=SIZE_SHRINK_CENTER

## Hiring: one staff table per village you control, each under its name with a rule between.
func roster(items,t):
	var story=office.main.story
	var co=office.main.company
	var jobs=story.crew_book.job_list()
	if estate_journal:
		var free=t.present().filter(func(p):return not p.hired or p.job=="idle").size()
		items.append({"band":"Workforce    /    %d employed    •    %d free    •    $%d per day"%[t.present().size()-free,free,t.daily_wages()]})
		items.append({"say":t.growth_label(),"color":GREEN})
		var role=estate_journal.job_detail
		if role and t.present():
			var sample=t.present()[0]
			var levels=[]
			for grade in range(1,Town.MAX_LEVEL+1): levels.append(["L%d"%grade,t.job_output(sample,role,grade),Town.wage_text(Town.wage_at(grade))])
			items.append(Production.table([Town.JOB_NAMES[role],"Effect","Daily wage"],levels))
		items.append({"say":"Click a job to assign or release it. Click a scout’s name to switch targets.","size":12,"color":GREEN})
	else:
		items.append_array(office.main.campaign.community.caller_rows())
		items.append({"heading":"Puerto Platanera","note":"%d employed   •   $%d a day"%[t.hired().size(),t.daily_wages()]})
		items.append({"say":"Each cell shows output, skill level and daily pay. Hover or focus to compare before assigning.","size":12})
	# Split the roster before a job cell would overflow the journal.
	var cols=clampi(floori((size.x-165)/(cell_width+3)),2,8 if estate_journal else COLUMNS)
	for at in range(0,jobs.size(),cols):
		if at>0: items.append({"heading":"More jobs","note":"" if estate_journal else "Shops open 8 am to 8 pm"})
		items.append({"grid":jobs.slice(at,at+cols),"people":t.present(),"shift_times":t.present().map(func(p):return t.shift_left(p)),"productivity":t.productivity(),"skills":t.civic.xp,"specialists":t.civic.get("specialists",{}),"radios":t.civic.get("radios",0)})
	if estate_journal: items.append_array(office.main.campaign.community.caller_rows())
	if co.s.signed and not co.front.occupied:
		var people=[]
		for k in co.north.people.size():
			if not co.north.people[k].has("away"): people.append(k)
		items.append({"heading":"San Plátano","note":"%d of %d jobs filled   •   $%d per worker a day"%[co.north.hired().size(),int(co.s.offer.jobs),int(co.s.offer.wage)]})
		items.append({"north_grid":people})
	if estate_journal:
		items.append({"say":"★ Talent   •   Select a guard’s name to choose a post. Select a scout’s name to switch searches. Farmers add 1% yield per level, including drivers.","size":12})
		items.append(Production.action("Open scout office",office.main.estate.open_desk.bind("Scouts")))
	else:
		items.append({"say":"★ Talent   •   Green = current job   •   Select again to idle. Select a guard’s name to choose a post. Shifts last 24 hours with 15 minutes for changes. Sales bonuses start after that window.","size":12})
	if not worker.is_empty() and t.present().has(t.person(worker)):
		var p=t.person(worker)
		items.append({"band":p.name+"   /   "+story._doing(p)})
		if p.hired and p.job=="guard": items.append(office.main.campaign.posts(p))
		if p.hired: items.append({"text":"Dismiss "+p.name,"preview":["dismiss",p.id],"off":p.state=="driving","do":story.crew_book.release.bind(p.id)})

func heading(i):
	body.add_child(HSeparator.new())
	var line=HBoxContainer.new()
	body.add_child(line)
	label(line,String(i.heading).to_upper(),17,GREEN).add_theme_font_override("font",Paper.stencil())
	label(line,i.get("note",""),12,Color("655942"),false)

func north_grid(i):
	var co=office.main.company
	var n=co.north
	var jobs=["farmer","shipper","guard"]
	var grid=GridContainer.new()
	grid.columns=1+jobs.size()
	body.add_child(grid)
	label(grid,"Resident / job",13,GREEN,false).custom_minimum_size.x=126
	for job in jobs:
		var h=label(grid,Town.JOB_NAMES[job]+" · "+str(n.with_job(job).size()),12,GREEN)
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for k in i.north_grid:
		var p=n.people[k]
		var name=label(grid,p.name+"\n"+(Town.JOB_NAMES[p.job] if p.hired else "Available"),12,Paper.INK,false)
		name.custom_minimum_size.x=126
		for job in jobs:
			var lv=n.level(p,job)
			var on=p.hired and p.job==job
			var b=button(grid,"%s\n%sL%d"%["Drives" if job=="shipper" else n.job_output(p,job),"★ " if p.talent==job else "",lv],act.bind({"text":job,"do":co.assign.bind(k,"idle" if on else job)}),on)
			b.add_theme_font_size_override("font_size",12)
			b.size_flags_horizontal=SIZE_EXPAND_FILL

func select_worker(id):
	worker=id
	if estate_journal and not office.main.story.card.is_open:
		refresh()
		office.main.estate.Milestones.profile(office,id)
		return
	if office.main.story.card.is_open: office.main.story.card.refresh()
	else: refresh()

## What each job is for, under its title on the hiring chart.
const MEANS={
	"scout":"Search time drops by half a day per level.",
	"farmer":"Fruit comes sooner. Farmers add up.",
	"shipper":"New contracts pay more. They add up.",
	"guard":"Throws that hit, and village defense.",
	"logger":"How often 10 wood comes in.",
	"miner":"How often 2 stone and 4 metal come in.",
	"botanist":"Daily research. Needs bench.",
	"recruiter":"Settlers come sooner. Needs a radio."}

func staff_grid(i):
	var t=office.town
	var story=office.main.story
	var crew=story.crew_book
	# Names on the left, jobs beside them, row for row. It all fits: nothing scrolls sideways.
	var both=HBoxContainer.new()
	both.add_theme_constant_override("separation",3)
	body.add_child(both)
	var names=VBoxContainer.new()
	names.add_theme_constant_override("separation",4)
	names.custom_minimum_size.x=124 if estate_journal else 112
	both.add_child(names)
	var grid=GridContainer.new()
	grid.columns=i.grid.size()
	grid.add_theme_constant_override("v_separation",4)
	grid.add_theme_constant_override("h_separation",3)
	grid.size_flags_horizontal=SIZE_EXPAND_FILL
	both.add_child(grid)
	var short={"logger":"Timber","shipper":"Sales","botanist":"Botany","recruiter":"Recruit"}
	var corner=label(names,"Resident / job",13,GREEN,false)
	corner.custom_minimum_size.y=40 if estate_journal else ROW_HEAD
	if estate_journal:
		corner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		corner.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		corner.add_theme_font_size_override("font_size",11)
	for job in i.grid:
		if estate_journal:
			estate_journal.job_header(self,grid,t,job)
			continue
		var h=VBoxContainer.new()
		h.custom_minimum_size=Vector2(cell_width,ROW_HEAD)
		h.size_flags_horizontal=SIZE_EXPAND_FILL
		h.add_theme_constant_override("separation",0)
		grid.add_child(h)
		h.resized.connect(func(): corner.custom_minimum_size.y=maxf(ROW_HEAD,h.size.y))   # keep names beside their rows
		for words in [[short.get(job,Town.JOB_NAMES[job])+" · "+str(t.with_job(job).size()),13,GREEN],[MEANS.get(job,"Customers who stop by each day"),11,Color("655942")]]:
			var l=label(h,words[0],words[1]-1 if estate_journal else words[1],words[2])
			l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for p in i.people:
		var role=Town.JOB_NAMES[p.job] if p.hired else "Available"
		if estate_journal and p.job=="scout": role="↔ "+office.main.estate.search(p).get("kind","Scout")
		elif t.shift_left(p)>0: role+=" • Tomorrow" if estate_journal else " • "+Town.span(t.shift_left(p))
		if t.civic.get("drivers",{}).has(p.id): role="Farmer • cart" if estate_journal and t.Freight.automatic(t,t.Freight.routes(t)[t.civic.drivers[p.id]]) else "Driving "+t.civic.drivers[p.id]
		if estate_journal: role=role.replace(" hours"," h").replace(" min","m")
		var name_button=button(names,p.name+"\n"+role,office.main.estate.toggle_scout.bind(p.id) if estate_journal and p.job=="scout" else select_worker.bind(p.id),worker==p.id)
		name_button.add_theme_font_size_override("font_size",11 if estate_journal else 12)
		name_button.clip_text=true
		name_button.custom_minimum_size.y=40 if estate_journal else ROW_CELL
		name_button.tooltip_text="Switch search • resets progress" if estate_journal and p.job=="scout" else p.name+" • "+story._doing(p)
		for job in i.grid:
			var lv=t.level(p,job)
			var pay=Town.wage_at(t.own_level(p,job))
			var active=p.hired and p.job==job
			var title="%s\n%sL%d%s"%[t.job_output(p,job),"★ " if p.talent==job else "",lv,"" if p.get("special",false) else " · "+Town.wage_text(pay)]
			if estate_journal:
				title=title.replace("Every ","").replace(" hours"," h").replace(" aim  •  "," / ").replace(" days"," d")
			var why=crew.job_block(p,job)
			var opt={"text":title,"do":crew.assign.bind(p.id,job)}
			var b=button(grid,title,act.bind(opt),active,why!="",(why+"\n" if why!="" else "")+story._job_tip(p,job)+("" if p.get("special",false) else "\n\nLevel %d   •   %s a day."%[lv,Town.wage_text(pay)]),["job",p.id,job] if why=="" else [])
			b.add_theme_font_size_override("font_size",11 if estate_journal else 12)
			b.custom_minimum_size=Vector2(cell_width,40 if estate_journal else ROW_CELL)
			if estate_journal:
				b.clip_text=true
				b.set_meta("person",p.id)
				b.set_meta("job",job)
			b.size_flags_horizontal=SIZE_EXPAND_FILL

	var totals=crew.staffing_totals(i.grid)
	for k in 2:
		for col in totals[k].size():
			var into=names if col==0 else grid
			crew.total_cell(into,totals[k][col],totals[2][col] if k==0 or col==0 else "Daily wages for this job",k==0,col==0)
			into.get_child(-1).custom_minimum_size.y=40 if k==0 else ROW_TOTAL
			into.get_child(-1).vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			if estate_journal:
				var cell=into.get_child(-1)
				cell.add_theme_font_size_override("font_size",11)
				cell.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				cell.custom_minimum_size.y=60 if k==0 else 26

func meter(data):
	var n=int(data[1])
	var goal=int(data[2])
	var color=GREEN if n>=goal else Paper.LABEL_RED
	var line=HBoxContainer.new()
	body.add_child(line)
	label(line,data[0],14,color)
	if goal>0:
		var bar=ProgressBar.new()
		bar.show_percentage=false
		bar.max_value=goal
		bar.value=n
		bar.custom_minimum_size=Vector2(132,8)
		bar.size_flags_vertical=SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background",Paper.sheet(Color("d7caaa"),Color.TRANSPARENT,0,0,4))
		bar.add_theme_stylebox_override("fill",Paper.sheet(color,Color.TRANSPARENT,0,0,4))
		line.add_child(bar)
	label(line,str(n)+(" / "+str(goal) if goal>0 else ""),14,color,false).custom_minimum_size.x=72
	if data.size()>3: label(body,data[3],12,Color("655942"))

func rates(item):
	var headings=item.rates
	var grid=GridContainer.new()
	grid.columns=headings.size()
	grid.add_theme_constant_override("h_separation",0)
	grid.add_theme_constant_override("v_separation",1)
	body.add_child(grid)
	var rows=[headings]+item.data
	for n in rows.size():
		for j in headings.size():
			var words=str(rows[n][j])
			var strong=n==0 or str(rows[n][0])=="Total"
			var color=GREEN if strong else Paper.INK
			if rows[n][0]=="Exports if bids win": color=Color("205eaa")
			if rows[n][0] in ["Closing inventory","Est. after shares"]: color=GREEN
			if n>0 and (words=="Unstaffed" or words.begins_with("Short ") or words.begins_with("$-") or (headings[j] in ["Spoiled","Overripe"] and words!="0")): color=Paper.LABEL_RED
			var cell=label(grid,words,13 if n else 12,color)
			cell.size_flags_stretch_ratio=1.4 if j==0 else 1.
			if headings[0]=="Crates" and headings.size()==7 and j==0:
				cell.custom_minimum_size.x=152
				cell.size_flags_horizontal=SIZE_SHRINK_BEGIN
			cell.tooltip_text=item.get("tips",{}).get(headings[j],str(headings[j]))+("  •  "+words if n else "")
			cell.mouse_filter=MOUSE_FILTER_PASS
			cell.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if j==0 else HORIZONTAL_ALIGNMENT_RIGHT
			cell.add_theme_stylebox_override("normal",Paper.sheet(Color("dfd2ad") if strong else Color("fff8e6") if n%2 else Color("eee5ce"),Color.TRANSPARENT,0,6,0))

func production_strip(i):
	var status=i.has("production_status")
	var tone=i.get("tone","info")
	var accent={"ok":GREEN,"risk":Paper.LABEL_RED,"warn":Color("88500b"),"info":Color("285563")}[tone]
	var fill={"ok":Color("dcebd8"),"risk":Color("f7dcd2"),"warn":Color("ffe6a8"),"info":Color("ddebed")}[tone] if status else GREEN
	var panel=PanelContainer.new()
	var style=Paper.sheet(fill,accent,0,9,4)
	if status: style.border_width_left=5
	panel.add_theme_stylebox_override("panel",style)
	body.add_child(panel)
	var line=HBoxContainer.new()
	panel.add_child(line)
	var words=VBoxContainer.new() if status else HBoxContainer.new()
	words.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(words)
	var title=label(words,i.get("production_status",i.get("production_title","")),17 if status else 14,accent if status else CREAM)
	title.add_theme_font_override("font",Paper.stencil())
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if i.detail!="":
		var detail=label(words,i.detail,13,Paper.INK if status else Color("f9eabe"))
		detail.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if not status: detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if not i.control.is_empty():
		var opt=i.control
		var b=button(line,opt.text,act.bind(opt),false,opt.off,opt.tip,opt.get("preview",[]),not status)
		b.size_flags_vertical=SIZE_SHRINK_CENTER

func render(i):
	if i.has("estate_capacity"): estate_journal.capacity(self,i.estate_capacity)
	elif i.has("estate_projection"): estate_journal.projection(self,i.estate_projection)
	elif i.has("improvement"): estate_journal.fold(self,i.improvement)
	elif i.has("production_title") or i.has("production_status"): production_strip(i)
	elif i.has("rates"): rates(i)
	elif i.has("custom"):
		var made=i.custom.call(act)
		if made is Control: body.add_child(made)
	elif i.has("chart") or i.has("sea"):
		var chart=preload("res://scripts/ui/sea_chart.gd").new()
		chart.trade=office.town.trade
		chart.custom_minimum_size=Vector2(0,270)
		body.add_child(chart)
	elif i.has("bid_options"): show_options(body,i)
	elif i.has("days"): days_table(i)
	elif i.has("yield"): yield_table(i)
	elif i.has("village"): village_header(i)
	elif i.has("heading"): heading(i)
	elif i.has("north_grid"): north_grid(i)
	elif i.has("ledger"): ledger_table(i)
	elif i.has("order"): order_card(i)
	elif i.has("band"):
		var l=label(body,i.band,14,CREAM)
		l.add_theme_stylebox_override("normal",Paper.sheet(Paper.LABEL_RED if i.get("alert",false) else GREEN,Color.TRANSPARENT,0,7,2))
	elif i.has("meter"): meter(i.meter)
	elif i.has("grid"): staff_grid(i)
	elif i.has("headers"):
		for idx in i.rows.size():
			var row=i.rows[idx]
			if i.headers[0]=="Service":
				meter(row)
				continue
			var line=HBoxContainer.new()
			body.add_child(line)
			for j in row.size():
				var cell=VBoxContainer.new()
				cell.size_flags_horizontal=SIZE_EXPAND_FILL
				line.add_child(cell)
				if idx==0: label(cell,i.headers[j],12,Color("756343"))
				label(cell,row[j],13,Paper.LABEL_RED if str(row[j]).begins_with("−") else GREEN)
	elif i.has("say"): label(body,i.say,i.get("size",14),i.get("color",Paper.INK))
	elif i.has("line"):
		var line=HBoxContainer.new()
		body.add_child(line)
		label(line,i.line,13)
		var l=label(line,i.get("value",""),13,i.get("color",GREEN))
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		city_news(line,body,i)
		line.tooltip_text=i.get("tip","")
		line.mouse_filter=MOUSE_FILTER_PASS
	elif i.has("row") or i.has("text") or i.has("buttons"):
		if i.get("row","")!="": label(body,i.row+"   "+i.get("tag",""),14,GREEN)
		if i.get("note","")!="": label(body,i.note,13)
		var flow=HFlowContainer.new()
		body.add_child(flow)
		var options=i.get("buttons",[i] if i.has("text") else [])
		flow.add_theme_constant_override("h_separation",2)
		flow.add_theme_constant_override("v_separation",3)
		for opt in options:
			if not opt.has("text"): continue
			var off=opt.get("off",false)
			var locked=off!="" if off is String else off
			var b=button(flow,opt.text,act.bind(opt),opt.get("on",false),locked,off if off is String and locked else opt.get("tip",""),opt.get("preview",[]),options.size()>1)
			b.size_flags_horizontal=SIZE_EXPAND_FILL
			if b.get_combined_minimum_size().x>375:
				b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.x=365

func act(opt):
	if opt.text=="Assign farmers":
		open("Hiring")
		return
	var previous=revision
	if opt.has("do"): opt["do"].call()
	if office.main.story.card.is_open:   # the same pages embedded in the on-foot journal
		office.main.story.card.refresh()
		return
	if not visible or previous!=revision: return
	if page in TABS and office.main.campaign.section!=page: open(office.main.campaign.section)
	else: refresh()

const DAYS_SHOWN=SupplyBook.DAYS

func fleet_row(run,tr,kind):
	var line=HBoxContainer.new()
	var icon=preload("res://scripts/ui/boat_icon.gd").new()
	icon.kind=kind
	icon.custom_minimum_size=Vector2(88,54)
	line.add_child(icon)
	var info=VBoxContainer.new()
	info.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(info)
	var titles={"schooner":"Wooden cargo schooner","coaster":"Coastal steamer","freighter":"Steel tramp freighter","liner":"Great White liner"}
	var routes={"schooner":"Havana & New Orleans","coaster":"Adds Miami & Houston","freighter":"Adds New York & Boston","liner":"Adds Liverpool"}
	var count=tr.fleet().count(kind)
	var live=tr.data().fleet.has(kind)
	label(info,titles[kind]+("   × %d"%count if live else "   /   Preview"),14,GREEN)
	label(info,routes[kind],12)
	if kind=="schooner" and tr.town.civic.get("free_starter",false):
		label(info,"Your first schooner is free and already in your fleet.",12,GREEN)
	if live:
		label(info,"%d crates  •  %s  •  +%d prestige"%[tr.hold_size(kind),"$%d/day"%tr.data().fleet[kind].upkeep+(" • Liverpool 32 h" if kind=="liner" else ""),tr.data().fleet[kind].prestige],12)
		var actions=HFlowContainer.new()
		info.add_child(actions)
		var price=tr.boat_price(kind)
		if price:
			var buy={"text":("Buy another $%d" if kind=="schooner" and count else "Buy $%d")%price,"do":tr.buy_boat.bind(kind)}
			var problem=tr.boat_problem(kind)
			button(actions,buy.text,run.bind(buy),false,problem!="",problem,["boat",kind])
			if problem!="": label(info,problem,12,Paper.LABEL_RED)
		if count and tr.boats()>1:
			var i=tr.fleet().rfind(kind)
			var reason=tr.sale_problem(i)
			var sell={"text":"Sell $%d"%tr.resale(i) if tr.resale(i) else "Retire free starter","do":tr.sell_boat.bind(i)}
			button(actions,sell.text,run.bind(sell),false,reason!="",reason,["sell",i])
	return line

func dashboard(g,t):
	var tr=t.trade
	var active=tr.open_contracts()
	var occupied=tr.planned().size()
	var crop=tr.project(DAYS_SHOWN) if estate_journal else yield_plan(t,{})
	var plan=crop.plan
	var rows=[Production.section("Departures   •   %d of %d planned"%[occupied,tr.slots()],"%d queued   /   %d hulls at sea"%[tr.waiting().size(),tr.voyages.size()],Production.go(g,"Manifest"))]
	if tr.charter() and not estate_journal:
		rows=SupplyBook.capacity(self)+SupplyBook.forecast(self)+rows
	var cut=tr.next_sailing()
	var next_load=0
	for o in active: next_load+=int(plan[o.id].ships.get(cut,0))
	var potential=crop.daily[0].picked if estate_journal else crop.balance[0].picked
	if not tr.charter(): rows.append(Production.table(["Home crop today","Stored now","Next shipment","Free slots"],[["Up to %d crates"%potential,"%d crates"%t.count("store"),"%d crates"%next_load,str(maxi(0,tr.slots()-occupied))]],{"Next shipment":"Only signed orders due to load next. The manifest shows each hull and its assigned cargo.","Free slots":"How many additional contracts you can hold, regardless of cargo capacity."}))
	if occupied>=tr.slots() and not estate_journal: rows.append({"say":tr.berth_problem({}),"color":Paper.LABEL_RED})
	if active.is_empty(): rows.append({"say":"No signed contracts."})
	var total_ship=[]
	var total_pay=[]
	for k in DAYS_SHOWN:
		total_ship.append(0)
		total_pay.append(0)
	for o in active:
		var table=contract_table(o,plan[o.id],true,crop)
		for k in DAYS_SHOWN:
			total_ship[k]+=table.ship[k]
			total_pay[k]+=table.pay[k]
		rows.append(table)
	if active.size()>1:
		rows.append({"days":true,"title":"Total","estimate":active.any(func(o):return SupplyBook.Exchange.ranged(o)),"sub":"All signed contracts","ship":total_ship,"pay":total_pay,"good":true,"total":true})
	if tr.charter() and not estate_journal and not tr.contracts.any(func(x):return x.state=="done"):
		rows.append_array(Production.export_steps(g,t))
	rows.append({"band":"Open offers   /   Each forecast includes your signed orders"})
	if t.civic.has("estate"):
		rows.append({"say":"More sellers on payment day push the price down. Open (i) for city news. Pass an offer to let rivals bid. Emergency orders expire today."})
	else:
		rows.append({"say":"Unclaimed private orders go to the other three companies at day’s end. Open Details to compare changes."})
	var lesson=g.c.get("briefed",false) and (not t.civic.get("charter",false) or tr.offers.any(func(o):return o.get("starter",false))) and active.is_empty() and not tr.contracts.any(func(o):return o.state=="done")
	var offers=tr.offers.filter(func(o):return not o.get("urgent",false) and not o.get("emergency",false))
	for urgent in tr.offers:
		if urgent.get("emergency",false):
			rows.append({"band":"Emergency order   /   Sign today   •   Fixed price, paid Day %d"%urgent.pay_day,"alert":true})
		elif urgent.get("urgent",false):
			rows.append({"band":"Urgent order   /   Sign today" if estate_journal else "Urgent order   /   %d minutes left to sign"%ceili(urgent.expires-tr.now()),"alert":true})
		else: continue
		rows.append(contract_table(urgent,tr.capacity_plan(urgent)[urgent.id],false,crop))
		if urgent.get("emergency",false):
			rows.append({"buttons":[Production.action("Decline emergency order",tr.Auction.pass_offer.bind(t,urgent.id),false,t.minute>=1439.,"Remove this order. Emergency orders never go to auction.")]})
	if lesson:
		offers=offers.filter(func(o):return not o.get("starter",false))
		offers.push_front(g.starter_preview())
	for o in offers:
		var fit
		if o.id==-1 and g.staffed() and (t.reserve or t.replanting() or not t.auto_cart or t.civic.get("routing","shops")!="shops"):
			if tr.charter(): fit=tr.project(0,[o],tr.fleet(),[],true).plan[o.id]
			else:
				var preview=Investment.snapshot(t)
				preview.route_harvest(false)
				fit=preview.trade.capacity_plan(o)[o.id]
		else: fit=tr.capacity_plan(o)[o.id]
		if o.id==-1 and not g.staffed(): fit.reason=t.Freight.instruction(t) if t.Freight.instruction(t)!="" else "Need a farmer and two guards"
		if o.id==-1:
			rows.append({"band":"First export   /   20 crates to Havana"})
			rows.append({"say":"Sign and load clears the reserve and sends packed crates to the dock by cart. Track tomorrow’s sailing and your estimated payment below." if o.has("sail_day") else "Sign and load sends packed fruit by vehicle and clears the reserve. Payment follows delivery at the daily close. Check Manifest to track the shipment.","size":12})
			rows.append(contract_table(o,fit,false,crop))
		else: rows.append(contract_table(o,fit,false,crop))
		if o.get("private_order",false):
			var offer_id=o.id
			if offer_id==-1:
				for original in tr.offers:
					if original.get("starter",false): offer_id=original.id
			rows.append({"buttons":[Production.action("Pass to competitive bids",pass_order.bind(offer_id),false,t.minute>=1439.,"Other companies can bid. You cannot bid on your own pass.")]})
	if tr.offers.is_empty() and offers.is_empty(): rows.append({"say":"No offers on the board. A new telegram arrives each morning."})
	if not t.civic.get("charter",false) and office.main.company.competition.active:
		var race=office.main.company.competition.race
		for row in race.bid_rows():
			rows.append(row)
			if not row.has("bid_issue"): continue
			var o=row.bid_issue
			var key="bid-"+str(o.id)
			var selected=expanded_orders.has(key)
			rows.append({"text":"Hide bid requirements" if selected else "Check bid requirements","do":toggle_order.bind(key)})
			if selected:
				rows.append({"bid_options":true,"contract":o,"active":false,"fit":tr.capacity_plan(o)[o.id]})
	if not tr.charter(): rows.append(crop)
	if t.civic.has("estate"): rows.append_array(SupplyBook.recent(t))
	return rows

func fleet_page(g,t):
	var tr=t.trade
	if not t.civic.get("shipping",false): return [{"say":"Fleet purchases open with shipping."}]
	var rows=[]
	rows.append({"band":"Boats   /   %d of 6   •   %d fleet prestige   •   %d village partners"%[tr.boats(),tr.prestige(),t.civic.get("partners",0)]})
	var schedule="One convoy per order. Ships leave together when loaded. You get paid when they return."
	if t.civic.has("estate"):
		schedule="A full order sails the day after signing. Payment follows 2–5 days later. Emergency cargo normally pays on sailing day. Closed ports delay payment."
	rows.append({"say":schedule+" Two planning slots per hull, up to four. Partner share %d%%."%int(t.civic.get("dividend_pct",tr.partner_percent()*tr.sharing()))})
	for kind in tr.CLASSES: rows.append({"custom":fleet_row.bind(tr,kind)})
	rows.append({"band":"Improvements"})
	for u in tr.upgrades():
		var have=tr.owned.has(u.id)
		if u.id=="ice" and not have:
			if not t.facility("ice_hold"): rows.append({"buttons":[Production.build(g,"ice_hold")]})
			continue
		var why=tr.upgrade_problem(u.id)
		rows.append({"row":"%s   $%d"%[u.name,int(u.cost)],"note":String(u.text),"buttons":[{"text":"Owned" if have else "Buy","on":have,"off":why if not have and why!="" else have,"preview":["upgrade",u.id] if not have else [],"do":tr.buy_upgrade.bind(u.id)}]})
	rows.append({"sea":true})
	return rows

const CrateBook=preload("res://scripts/overhead/crate_book.gd")
## Retain the six-day contract outlook. Physical stock is a two-day running balance.
func yield_plan(t,plan,report=[]):
	var grown=t.trade.daily_yield(DAYS_SHOWN)
	var tr=t.trade
	if not report: plan=tr.capacity_plan({},tr.fleet(),report,DAYS_SHOWN)
	return {"yield":true,"balance":CrateBook.forecast(t,report,plan,grown),"plan":plan,"grown":grown,"report":report,"out":report.map(func(x):return x[1]),"left":report.map(func(x):return x[2]),"carried":report.map(func(x):return x[0])}

func freshness_note(t):
	var tr=t.trade
	var ends=INF
	var spoils=INF
	var local=0
	for x in t.crates:
		if x.at not in ["store","ship","loose","cart","hands"] or tr.rotten(x): continue
		var rate=t.storage_rate() if x.at in ["store","ship"] else 1.
		var remaining=tr.export_age(x)-tr.age(x)
		if remaining>0: ends=minf(ends,remaining/rate)
		else: local+=1
		spoils=minf(spoils,(tr.shelf_for(x)-tr.age(x))/rate)
	var base=tr.shelf_minutes()/t.storage_rate()
	var text="New standard crate in storage   •   Export before %s   /   Spoils after %s"%[Production.duration(tr.export_age({})/t.storage_rate()),Production.duration(base)]
	if not is_inf(spoils):
		text+="\nIf unmoved   •   %d local only   /   Next export cutoff %s   /   First spoilage in %s"%[local,"in "+Production.duration(ends) if not is_inf(ends) else "—",Production.duration(spoils)]
	return text

func crate_line(grid,title,a,b,kind:="",tip:=""):
	var bold=kind in ["head","sum","end"]
	var small=kind=="note"
	var dark=kind in ["head","end"]
	for j in 3:
		var ink=CREAM if dark else (GREEN if bold else (Color("655538") if small else Paper.INK))
		var bg=GREEN if dark else (Color("e0e9ce") if bold else Color("fbf4df"))
		if kind=="carry" and j==2: bg=Color("fbe69e")
		if kind=="end" and j>0: ink=Color("ffdf78")
		var word=str([title,a,b][j])
		if j>0 and ("short" in word or "full" in word or kind=="loss" and word!="0"): ink=Paper.LABEL_RED
		var l=label(grid,word,15 if bold else (12 if small else 14),ink)
		if j==0: l.custom_minimum_size.x=clampf(scroll.size.x*.47,245.,530.)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if j==0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if bold: l.add_theme_font_override("font",Paper.stencil())
		l.add_theme_stylebox_override("normal",Paper.sheet(bg,Color.TRANSPARENT,0,22 if j==0 and small else 9,4 if bold else 2))
		if tip!="":
			l.mouse_filter=MOUSE_FILTER_PASS
			l.tooltip_text=tip

func expected_crates(today,stock,note,freshness,lines):
	var box=PanelContainer.new()
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("fbf1cf"),Color("b8862b"),2,6,6))
	body.add_child(box)
	var column=VBoxContainer.new()
	box.add_child(column)
	label(column,"Expected banana crates",15,Color("6b4a0c")).add_theme_font_override("font",Paper.stencil())
	label(column,stock,12,GREEN)
	label(column,note,11,Color("756343"))
	label(column,freshness,12,GREEN)
	var grid=GridContainer.new()
	grid.name="CrateLedger"
	grid.columns=1+DAYS_SHOWN
	grid.add_theme_constant_override("h_separation",4)
	column.add_child(grid)
	label(grid,"",11,GREEN,false).custom_minimum_size.x=128
	for k in DAYS_SHOWN:
		var h=label(grid,"Day %d"%(today+k),12,Color("756343"))
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for line in lines:
		var total=line[0] in ["Exportable left","Closing inventory"]
		label(grid,line[0],13 if total else 12,line[2],false)
		for value in line[1]:
			var words=str(value)
			var ink=Paper.LABEL_RED if "(" in words else line[2]
			var cell=label(grid,words,14 if total else 12,ink if total or words not in ["—","0"] else Color("a39577"))
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func yield_table(i):
	var t=office.town
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",1)
	grid.add_theme_constant_override("v_separation",1)
	body.add_child(grid)
	var a=i.balance[0]
	var b=i.balance[1]
	crate_line(grid,"Farm to port   •   crates","Today","Tomorrow","head","Full calendar days. The midnight sailing closes each column.")
	crate_line(grid,"Home harvest   •   %d picked so far"%a.already,"+%d"%a.picked,"+%d"%b.picked,"","Picked so far plus the remaining tended crop that fits in storage or aboard a ship.")
	if a.blocked or b.blocked: crate_line(grid,"Unpicked   •   warehouse full",a.blocked,b.blocked,"loss","Already excluded from the home harvest.")
	crate_line(grid,"Delivered from partners","+%d"%a.partners,"+%d"%b.partners,"","Crates unloaded at home. Supplies and fruit waiting at a partner village are excluded.")
	if a.waiting or b.waiting: crate_line(grid,"Waiting for warehouse space",a.waiting,b.waiting,"loss")
	crate_line(grid,"Warehouse at start","+"+str(a.opening) if t.civic.has("crate_opening") else "Unknown","+%d"%b.opening,"carry","Tomorrow starts with tonight’s closing balance.")
	if a.transit or b.transit: crate_line(grid,"Outside storage at start","+%d"%a.transit,"+%d"%b.transit,"","Unshipped fruit already on the pier, carried or waiting on the ground.")
	if a.adjust or not t.civic.has("crate_opening"):
		crate_line(grid,"Other stock changes" if t.civic.has("crate_opening") else "Opening stock and other changes","%+d"%a.adjust,"0","","Purchases, finds and returns. For older saves, includes the unrecorded opening balance.")
	if a.galley or b.galley: crate_line(grid,"Galley sales",debit(a.galley),debit(b.galley),"","Sold locally at the dock, outside export contracts.")
	crate_line(grid,"Local use and other withdrawals",debit(a.used),debit(b.used),"","Includes food, shops, planted or opened crates and losses. Future use is estimated.")
	if a.waste or b.waste: crate_line(grid,"Spoilage",debit(a.waste),debit(b.waste),"loss")
	crate_line(grid,"Available before shipping",a.available,b.available,"sum")
	if a.aged or b.aged: crate_line(grid,"Becoming local use only",a.aged,b.aged,"note","Overripe fruit stays in inventory until used or spoiled.")
	crate_line(grid,"Can reach the pier by midnight",a.dock,b.dock,"note","Fresh cargo at the pier plus exportable stock the crew can haul by midnight. Reserves stay at home.")
	crate_line(grid,"Midnight shipment",debit(a.shipped),debit(b.shipped),"","Only cargo assigned to a boat. The buyer pays after delivery.")
	var routes={}
	for k in 2:
		for route in i.balance[k].loads:
			var title=route.city+"   •   "+(route.fruit if route.fruit!="" else "any variety")
			if not routes.has(title): routes[title]=[[0,0],[0,0]]
			var load_row=routes[title][k]
			load_row[0]+=route.load
			load_row[1]+=route.gap
	for title in routes:
		var amounts=[]
		for load_row in routes[title]:
			amounts.append("%d   •   %d short"%load_row if load_row[1] else str(load_row[0]))
		crate_line(grid,title,amounts[0],amounts[1],"note","Included in the midnight shipment. Short counts crates missing at their deadline.")
	if a.outside or b.outside: crate_line(grid,"Still outside the warehouse",debit(a.outside),debit(b.outside))
	crate_line(grid,"Left in warehouse   •   %d spaces"%a.cap,str(a.closing)+("   FULL" if a.closing==a.cap else ""),str(b.closing)+("   FULL" if b.closing==b.cap else ""),"end")
	label(body,"Tomorrow starts with %d crates in storage.   •   Ships load from 2 pm to midnight."%a.closing,12,GREEN)

func debit(n):
	return "−%d"%n if n else "0"

## The Ledger: a profit-and-loss sheet for today and the next four days. Today mixes what has
## happened with what is still due before midnight; later days are the forecast.
var ledger_days: int:
	get: return DAYS_SHOWN if estate_journal else 5

func ledger(t,forecast=null,horizon=0):
	var span=ledger_days if not horizon else int(horizon)
	var tr=t.trade
	var co=office.main.company
	var league=co.competition
	var today=t.day
	var books=t.summary()
	var paid_today=t.paid_day==today
	var zero=func():
		var a=[]
		for k in span: a.append(0)
		return a
	var day_of=func(minute): return floori(float(minute)/1440.)+1-today
	var coming_in=0     # still to arrive before midnight
	var going_out=0     # still to pay before midnight
	var revenue=[]
	var rail_fees=zero.call()
	var landing=zero.call()   # contract money by day, for the partners' 3%
	var sold=zero.call()
	sold[0]=int(books.sales)
	var plan=tr.capacity_plan() if forecast==null else forecast
	var Shops=Town.Shops
	var tills={}
	var products={}
	for id in Shops.LIST:
		var name=Shops.LIST[id][0]
		var till=zero.call()
		for entry in t.ledger:
			if entry.day==today and entry.kind=="sales" and entry.label.begins_with(name+" • "): till[0]+=int(entry.amount)
		if till[0] or t.civic.get("shops",{}).has(id):
			sold[0]-=till[0]
			tills[id]=till
			products[id]=int(t.civic.get("shop_sales",{}).get(id,{}).get("left",0))
			revenue.append([("Banana stand" if id=="stand" else name)+" • est.",till])
	# One shared supply for all shops. Unopened crates go to food and reserves first.
	var stock=t.count("store")
	var exports=t.civic.get("routing","shops")=="export" and not tr.open_contracts().is_empty()
	var local=tr.project(span).daily if tr.charter() and tills else []
	var grown=tr.daily_yield(span)
	grown[0]=maxi(0,grown[0]-int(t.civic.get("harvest_today",0)))
	for k in span:
		if tills.is_empty(): break
		if local:
			for id in tills:
				var estimated=int(local[k].shops.get(id,0))
				tills[id][k]+=estimated
				if k==0: coming_in+=estimated
			continue
		var food=maxi(0,t.civic.get("ration",0)-(t.civic.get("meals",0) if k==0 else 0))
		stock=maxi(0,stock+grown[k]-food)
		for id in t.civic.get("shops",{}):
			if not tills.has(id) or t.with_job(id).is_empty() or (k==0 and t.minute>=Shops.CLOSE): continue
			var history=t.civic.get("shop_sales",{}).get(id,{})
			var visits=Shops.visitors(t,id)-(int(history.get("sales",0)) if k==0 and history.get("day",0)==today else 0)
			var units=Shops.units_per_customer(id)
			var spec=Shops.LIST[id]
			var crates=clampi(ceili((visits*units-products[id])/float(spec[4])),0,0 if exports else maxi(0,stock-t.reserve))
			stock-=crates
			products[id]+=crates*spec[4]
			var used=mini(maxi(0,visits)*units,products[id])
			products[id]-=used
			var income=int(used*spec[3]/2)
			tills[id][k]+=income
			if k==0: coming_in+=income
		if t.delivering(): stock=mini(stock,t.reserve)
		stock=mini(stock,t.storage_limit())
	revenue.append(["Banana sales",sold])
	for o in tr.open_contracts():
		var row=plan[o.id]
		var cells=zero.call()
		if row.reason=="" and row.eta>0:
			var k=day_of.call(row.eta)
			if k>=0 and k<span:
				cells[k]=SupplyBook.gross(t,o)-int(o.get("paid",0))
				landing[k]+=cells[k]
				var toll=tr.US.toll(t,o.get("inland",""),0,maxi(0,o.crates-o.get("landed",0)))
				rail_fees[k]+=toll
				if k==0: going_out+=toll
				sold[k]+=cells[k]
				if k==0: coming_in+=cells[0]
		# Already counted in the line above: these show where the money comes from.
		revenue.append(["%s%s"%[o.city," contract, expected" if row.reason=="" else " contract, will miss"],cells,true])
	var loot=zero.call()
	loot[0]=int(books.finds)
	revenue.append(["Loot",loot])
	var expenses=[]
	var fleet_cost=zero.call()
	fleet_cost[0]=books.fleet_cost
	for entry in t.ledger:
		if entry.day==today and entry.kind=="fleet_cost" and entry.label=="US freight tolls":
			fleet_cost[0]+=entry.amount
			rail_fees[0]-=entry.amount
	for key in t.civic.get("routes",{}):
		var rig=t.civic.routes[key]
		for k in span:
			if today+k<=rig.bought: continue
			# Freight.tick books each debit separately. Include only unpaid
			# charges in projected cash, since receipts are in books.fleet_cost.
			var due=0
			if k or not t.civic.transactions.has("rig:%s:%d"%[key,today]): due+=t.Freight.upkeep(rig)
			if rig.get("escort",false) and (k or not t.civic.transactions.has("escort:%s:%d"%[key,today])): due+=6
			fleet_cost[k]+=due
			if k==0: going_out+=due
	if rail_fees.max()>0: expenses.append(["US freight tolls",rail_fees])
	for k in span:
		if k==0 and t.civic.get("fleet_paid",0)==today: continue
		var rate=tr.daily_cost((today-1+k)*1440.)
		fleet_cost[k]+=rate
		if k==0: going_out+=rate
	for row in plan.values():
		for sail in row.get("fees",{}):
			var ix=day_of.call(sail)
			if ix>=0 and ix<span:
				fleet_cost[ix]+=row.fees[sail]
				if ix==0: going_out+=row.fees[sail]
	fleet_cost[0 if t.civic.get("fleet_paid",0)!=today else 1]+=int(t.civic.get("fleet_due",0))
	if t.civic.get("fleet_paid",0)!=today: going_out+=int(t.civic.get("fleet_due",0))
	expenses.append(["Fleet • crew, upkeep, fuel",fleet_cost])
	var distributions=0
	for spec in [["Revenue shares","Villages and specialists",int(t.civic.get("dividend_pct",tr.partner_percent()*tr.sharing()))+int(t.civic.get("shares",0))],["Export tax","Export tax",10],["Worker dividend","Worker dividends",3 if t.civic.get("union","")=="dividends" else 0]]:
		var cut=zero.call()
		for entry in t.ledger:
			if entry.day==today and entry.kind=="dividends" and entry.label.begins_with(spec[0]):
				cut[0]-=int(entry.amount)
				distributions-=int(entry.amount)
		for o in tr.open_contracts():
			var row=plan[o.id]
			if row.reason!="" or row.eta<=0: continue
			var k=day_of.call(row.eta)
			if k<0 or k>=span: continue
			if spec[0]=="Export tax" and not tr.tax(today+k): continue
			var raw=SupplyBook.gross(t,o)*spec[2]/100.
			var share=ceili(raw) if spec[0]=="Specialist shares" else roundi(raw)
			cut[k]+=share
			if k==0: going_out+=share
		if cut.max()>0 or (spec[2] and spec[0]!="Export tax"): expenses.append(["%s (%d%%)"%[spec[1],spec[2]],cut])
	var payroll=zero.call()
	var crew=t.daily_wages()
	for k in span: payroll[k]=crew
	if not paid_today:
		payroll[0]=t.wages_due()
		going_out+=payroll[0]
	expenses.append(["Payroll  (%d workers)"%t.hired().size(),payroll])
	if co.s.signed:
		var north=zero.call()
		for k in span: north[k]=co.north.hired().size()*int(co.s.offer.wage)
		if not paid_today:
			north[0]=co.payroll_due()
			going_out+=north[0]
		expenses.append(["San Plátano payroll",north])
	if league.active:
		var heroes=zero.call()
		for k in span: heroes[k]=league.upkeep()
		heroes[0]=league.upkeep(0,true)
		if league.s.paid==today:
			heroes[0]=0
			for entry in t.ledger:
				if entry.day==today and entry.kind=="wages" and "specialist" in entry.label.to_lower(): heroes[0]-=int(entry.amount)
		if league.s.paid!=league.co.clock.day: going_out+=heroes[0]
		for k in span: payroll[k]+=heroes[k]
		expenses.append(["Includes specialists",heroes,true])
		if int(league.s.back)>0:
			var back=zero.call()
			back[0]=int(league.s.back)
			going_out+=back[0]
			expenses.append(["Unpaid specialist salaries",back])
	var paid_wages=0
	for entry in t.ledger:
		if entry.day==today and entry.kind=="wages" and entry.label!="San Plátano payroll": paid_wages-=int(entry.amount)
	payroll[0]=paid_wages+(0 if paid_today else t.wages_due())+(league.upkeep(0,true) if league.active and league.s.paid!=today else 0)
	var bought=zero.call()
	bought[0]=int(books.invested)+int(books.materials)+int(books.suckers)+int(books.mishap)+int(books.dividends)-distributions
	expenses.append(["Settlement purchases",bought])
	var income=zero.call()
	var spend=zero.call()
	for row in revenue:
		if row.size()>2: continue
		for k in span: income[k]+=row[1][k]
	for row in expenses:
		if row.size()>2: continue
		for k in span: spend[k]+=row[1][k]
	var profit=zero.call()
	var cash=zero.call()
	# Today: cash in hand, plus what still arrives before midnight, less what is still to be paid.
	var finance=zero.call()
	var today_due=t.CompanyTrade.projected(t,today)
	finance[0]=books.finance+today_due
	for k in range(1,span): finance[k]=t.CompanyTrade.projected(t,today+k)
	var running=t.money+coming_in-going_out+today_due
	for k in span:
		profit[k]=income[k]-spend[k]
		if k>0: running+=profit[k]+finance[k]
		cash[k]=running
	return {"ledger":true,"today":today,"revenue":revenue,"expenses":expenses,"income":income,"spend":spend,"profit":profit,"cash":cash,"finance":finance,"goods":goods(t)}

## What you own besides cash, each priced at what it would fetch or cost to replace.
func goods(t):
	var rows=[]
	var stock=t.stock
	var prices=Town.data().money
	if stock:
		for id in ["wood","stone","scrap_metal","cloth","leather"]:
			var n=stock.count(id)
			if n>0: rows.append([stock.display_name(id),n,n*int(prices.get(id,1))])
	var crate=t.trade.spot_price()
	var crates=t.count("store")+t.count("loose")+t.count("cart")
	if crates>0: rows.append(["Banana crates",crates,crates*crate])
	var player=office.main.survivor
	if player:
		var shots=int(player.ammo.get("bananas",0))
		if shots>0: rows.append(["Loose bananas",shots,roundi(float(shots)*crate/float(t.shots_per_crate()))])
		for w in player.weapons:
			var recipe=Town.data().recipes.get(String(w.id),{})
			var value=0
			for m in recipe.get("cost",{}): value+=int(recipe.cost[m])*int(prices.get(m,1))
			rows.append([String(w.id).capitalize().replace("38 ",".38 "),1,value if value>0 else 10])
	var c=office.main.campaign.c
	for item in [["watch","Pocket watches",4],["necklace","Necklaces",4],["gear","Gears",4]]:
		var n=int(c.get(item[0],0))
		if n>0: rows.append([item[1],n,n*item[2]])
	return rows

func ledger_table(i):
	var grid=GridContainer.new()
	grid.columns=1+ledger_days
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",3)
	body.add_child(grid)
	var head=label(grid,"Forecast" if estate_journal else "",12,GREEN,false)
	head.custom_minimum_size.x=165 if estate_journal else 185
	for k in ledger_days:
		var h=label(grid,("Today" if k==0 else "Day %d"%(i.today+k)),12,GREEN)
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var money=func(v,sign_it=false):
		if v==0: return "—"
		return Paper.dollars(v) if sign_it else "$%d"%v
	var section=func(title,rows,total,ink):
		var t=label(grid,title,14,ink,false)
		t.add_theme_font_override("font",Paper.stencil())
		for k in ledger_days:
			var c=label(grid,money.call(total[k]),14,ink)
			c.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		for row in rows:
			var part=row.size()>2
			var name=label(grid,("        " if part else "    ")+row[0],11 if part else 12,Color("84785c") if part else Color("4d4535"),false)
			name.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			name.custom_minimum_size.x=165 if estate_journal else 185
			name.tooltip_text=row[0]
			name.mouse_filter=MOUSE_FILTER_PASS
			for k in ledger_days:
				var c=label(grid,money.call(row[1][k]),11 if part else 12,Color("84785c") if part and row[1][k]!=0 else (Color("4d4535") if row[1][k]!=0 else Color("b0a283")))
				c.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	section.call("REVENUE",i.revenue,i.income,GREEN)
	section.call("EXPENSES",i.expenses,i.spend,Color("8a3a1c"))
	if i.has("finance") and i.finance.any(func(value):return value!=0):
		label(grid,"Financing",13,GREEN,false)
		for j in ledger_days:
			label(grid,Paper.dollars(i.finance[j]) if i.finance[j] else "—",13,GREEN).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for k in 2:
		var title=["PROFIT","CASH"][k]
		var values=[i.profit,i.cash][k]
		var t=label(grid,title,15,Paper.INK,false)
		t.add_theme_font_override("font",Paper.stencil())
		for v in values:
			var c=label(grid,Paper.dollars(v) if k==0 else "$%d"%v,15,Paper.LABEL_RED if v<0 else GREEN)
			c.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	assets_table(i)

## Below the income statement: goods on hand and their value, then cash + goods = total assets.
func assets_table(i):
	body.add_child(HSeparator.new())
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",3)
	body.add_child(grid)
	var cell=func(words,pt,ink,right=false,font=false):
		var l=label(grid,words,pt,ink,right)
		if right: l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		else: l.custom_minimum_size.x=168
		if font: l.add_theme_font_override("font",Paper.stencil())
		return l
	var ink=Color("4d4535")
	cell.call("WHAT YOU OWN",14,GREEN,false,true)
	cell.call("Count",12,GREEN,true)
	cell.call("Value",12,GREEN,true)
	var cash=office.town.money
	cell.call("    Cash on hand",12,ink)
	cell.call("",12,ink,true)
	cell.call("$%d"%cash,12,ink,true)
	var worth=0
	for row in i.goods:
		worth+=int(row[2])
		cell.call("    "+row[0],12,ink)
		cell.call(str(row[1]),12,ink,true)
		cell.call("$%d"%row[2],12,ink,true)
	cell.call("GOODS",14,Paper.INK,false,true)
	cell.call("",12,Paper.INK,true)
	cell.call("$%d"%worth,14,GREEN,true)
	cell.call("TOTAL ASSETS",15,Paper.INK,false,true)
	cell.call("",12,Paper.INK,true)
	cell.call("$%d"%(cash+worth),15,GREEN if cash+worth>=0 else Paper.LABEL_RED,true)

func contract_table(o,plan,active,crop={}):
	var tr=office.town.trade
	var today=office.town.day
	var schedule=SupplyBook.calendar(office.town,o,plan)
	var ship=schedule.ship
	var pay=schedule.pay
	var good=schedule.good
	# Use the actual planned allocation for this order, after variety and vessel checks.
	var short={}
	var last=floori(tr.last_sailing(o)/1440.)+1-today
	if not good and last>=0 and last<DAYS_SHOWN and tr.next_sailing()<=tr.last_sailing(o)+1. and not crop.is_empty():
		var need=tr.still_needed(o) if active else int(o.crates)
		for k in last: need-=ship[k]
		var have=int(ship[last])
		if have<need: short[last]=[need,have]
	var at_sea=0
	for v in tr.voyages:
		if int(v.contract)==int(o.id): at_sea+=int(v.good)
	var market=SupplyBook.quoted(o)
	var gross=SupplyBook.gross(office.town,o)
	var sub=("%d crates required daily\n"%o.daily if o.has("daily") else "")+tr.sum_text(o)
	if schedule.estimate:
		var unit=SupplyBook.Exchange.expected(office.town,o)
		sub="Current estimate   •   %d crates × $%.2f = $%d   •   Final rate set on Day %d"%[o.crates,.01*unit,gross,SupplyBook.Exchange.payday(o)]
	if good and not market: sub+="   •   "+tr.terms(o,plan)
	if not good:
		sub+="\nAt risk • missing cargo costs 10% of its midpoint value." if schedule.estimate else "\nAt risk • missing cargo costs 10% of its agreed value."
	if o.get("standing",false): sub+="   •   %d days to ship, counted from the day you sign"%tr.STANDING_DAYS
	if o.get("urgent",false) and not market and not active: sub+="\nSign by "+tr.sign_by(o.expires)+"   •   Must sail today"
	if o.has("inland"): sub+="\nRail via "+tr.port(o.port).city+" • Allow one day after unloading"
	if active:
		var waiting=0
		for v in tr.receipts:
			if int(v.contract)==int(o.id): waiting+=int(v.good)
		sub+="   •   %d landed, %d at sea, %d awaiting receipt"%[o.landed,at_sea,waiting]
		var dates=office.town.civic.get("orders_booked",{}).get(o.get("booking",""),{}).get("slots",{})
		var calendar=[]
		var keys=dates.keys()
		keys.sort_custom(func(a,b):return int(a.get_slice("/",2))<int(b.get_slice("/",2)))
		for slot in keys:
			if dates[slot]: calendar.append("Day %d × %d"%[int(slot.get_slice("/",2)),dates[slot]])
		if calendar: sub+="\nReserved receipts   •   "+"   /   ".join(calendar)
	var status=("Expected payment • " if active else "If signed • Payment ")+tr.sailing_date(plan.eta) if good and plan.eta>0 else plan.reason
	var button={}
	if active:
		if not good and tr.loading!=0 and not o.get("sealed",false) and not o.has("departure") and not office.town.civic.get("charter",false): button={"text":"Cancel order","do":tr.cancel.bind(o.id),"preview":["cancel",o.id],"tip":"Cancel this contract. The buyer pays for what already landed, and your reputation drops."}
		elif tr.still_needed(o)>0: button={"text":"Loading" if tr.loading==o.id else "Load first","on":tr.loading==o.id,"do":tr.set_loading.bind(o.id),"preview":["loading",o.id]}
	else:
		var starter=o.id==-1
		var problem="" if starter else tr.sign_problem(o.id)
		button={"text":"Sign and load" if starter else "Sign","off":(not office.main.campaign.staffed()) if starter else problem!="","tip":problem,"do":office.main.campaign.sign_lesson if starter else tr.accept.bind(o.id)}
		if problem!="":
			status="Signing blocked • "+problem
			good=false
			# A projection can fill a rush load with tomorrow’s fruit even
			# when the buyer requires spare crates in hand this morning.
			if o.get("emergency",false):
				ship.fill(0)
				pay.fill(0)
		elif not starter: button.preview=["sign",o.id]
		else: button.preview=["starter",-1]
		if problem.begins_with("Research"): button={"text":"Open the Lab","do":office.main.campaign.switch_tab.bind("Lab")}
	if market:
		var dates=SupplyBook.terms(o)
		status=dates if good else dates+"   •   "+status
	var crew=office.town.with_job("farmer")+office.town.with_job("shipper")
	var labor=roundi(crew.reduce(func(amount,p):return amount+Production.salary(office.main.campaign,office.town,p),0.)*o.crates/maxf(1.,office.town.forecast()))
	var fuel=o.get("fuel",0)+plan.get("fuel",0)
	var upkeep=o.get("overhead",0)+plan.get("overhead",0)
	var share=roundi(gross*.01*int(tr.town.civic.get("dividend_pct",tr.partner_percent()*tr.sharing())))
	var specialists=roundi(gross*.01*(int(tr.town.civic.get("dividend_pct",tr.partner_percent()*tr.sharing()))+int(office.town.civic.get("shares",0))))-share
	var cuts=(roundi(gross*.03) if office.town.civic.get("union","")=="dividends" else 0)+(roundi(.1*gross) if tr.tax(floori(plan.eta/1440.)+1) else 0)
	var rail_fee=tr.US.toll(office.town,o.get("inland",""),0,o.crates)
	var net=gross-labor-fuel-upkeep-share-specialists-cuts-rail_fee
	if good:
		sub+=("\nAt the estimated price, net $%d   •   $%.2f/crate   •   %.0f%% margin" if schedule.estimate else "\nEst. net $%d   •   $%.2f/crate   •   %.0f%% margin")%[net,float(net)/maxi(1,o.crates),net*100./maxi(1,gross)]
		sub+="\nLabor $%d   /   Vessel $%d   /   Fuel & rush $%d   /   Villages $%d   /   Specialists $%d   /   Tax & dividends $%d"%[labor,upkeep,fuel,share,specialists,cuts]
		if rail_fee: sub+="   /   US freight tolls $%d"%rail_fee
	var strain="Gros Michel or Cavendish" if o.get("bulk",false) else o.get("strain","")
	if strain=="": strain="Gros Michel" if o.get("market",false) or o.get("competitive",false) else "Any variety"
	var covered=o.crates-plan.get("short",plan.left)
	if o.get("emergency",false) and not active:
		covered=mini(covered,SupplyBook.Exchange.spare(office.town,o))
	var stats=[["Crates",str(o.crates)],["Covered",str(covered)],["Est. gross" if schedule.estimate else "Gross","$%d"%gross],["Est. net","$%d"%net if good else "—"],["Ship by",tr.sailing_date(tr.last_sailing(o))]]
	if o.has("sail_day") and not good and plan.get("blocked",""):
		stats[1]=["Can ship",str(o.crates-plan.left)]
		if active: button={"text":"Fleet","do":open.bind("Fleet")}
	if schedule.estimate:
		var rate=int(tr.town.civic.get("dividend_pct",tr.partner_percent()*tr.sharing()))+int(office.town.civic.get("shares",0))
		var amounts=[]
		var profits=[]
		for cents in [o.low_cents,o.high_cents]:
			var amount=roundi(cents*o.crates*.01)
			var fees=roundi(amount*rate*.01)+(roundi(amount*.03) if office.town.civic.get("union","")=="dividends" else 0)+(roundi(amount*.1) if tr.tax(floori(plan.eta/1440.)+1) else 0)
			amounts.append(Paper.dollars(amount))
			profits.append(Paper.dollars(amount-fees-labor-fuel-upkeep-rail_fee))
		stats[2][1]="–".join(amounts)
		stats[3][1]="–".join(profits)
	if not active and not good and button.text=="Sign" and not button.off:
		if risk_confirm==o.id:
			button.text="Confirm risk"
			button["do"]=sign_risky.bind(o.id)
			sub+="\nConfirm only if you can fix this shortage. Close Details to back out."
		else:
			button.text="Sign at risk"
			button["do"]=review_risk.bind(o.id)
	if not good:
		var penalty=ceili(int(o.crates)*int(o.price_cents)/1000.) if market else ceili(.1*gross)
		sub+="\nPotential payment %s before shares   •   Penalty if none delivered $%d"%[stats[2][1],penalty]
	if active and o.has("departure"):
		stats[4]=["Departed",tr.sailing_date(o.departure)]
	elif active and o in tr.waiting():
		sub+="\nBinding award • waiting for a planning slot. The original deadline still applies."
	if market:
		stats[4]=["Sailed" if o.has("departure") else "Sails","Day %d"%SupplyBook.Exchange.departure(o)]
		if good: status=("Rate set and paid" if schedule.estimate else "Fixed payment")+" on Day %d"%SupplyBook.Exchange.payday(o)
		if o.has("original_day"): status+="   •   Delayed from Day %d"%o.original_day
		if o.get("emergency",false) and not active: status+="   •   %d spare crates now"%SupplyBook.Exchange.spare(office.town,o)
	if not active and plan.left>0 and "Your signed" in status:
		status+="   •   This order is also %d short"%plan.left
	var caption="%s   •   %s   •   $%.2f / crate"%[strain,tr.requirement(o),float(gross)/maxi(o.crates,1)]
	var heading=("URGENT   /   " if o.get("urgent",false) else "")+("SPECIAL ORDER   /   " if o.get("strain","")!="" else "")
	if market:
		heading="EMERGENCY   /   " if o.get("emergency",false) else ("AUCTION   /   " if o.get("competitive",false) else "EXCLUSIVE   /   ")
		caption=SupplyBook.Exchange.caption(o)+" / crate   •   "+strain+"   •   "+tr.requirement(o)
		if o.get("premium_pct",0)>0: caption+="   •   +%d%% risk premium included"%o.premium_pct
		if o.get("emergency",false): caption="FIXED "+caption
		if not active: caption+="   •   Sign today"
	elif not active and not o.get("standing",false) and is_finite(o.get("expires",INF)): caption+="   •   Sign by "+tr.sign_by(o.expires)
	return {"summary":stats,"caption":caption,"news":schedule.news,"estimate":schedule.estimate,"contract":o,"active":active,"fit":plan,"days":true,"title":heading+"Platanera → %s   /   %s"%[o.city,o.buyer],"sub":sub,"status":status,"good":good,"ship":ship,"pay":pay,"short":short,"button":button}

func pass_order(id):
	if office.town.trade.Auction.pass_offer(office.town,id):
		office.main.campaign.open_tab("Sealed bids")

func review_risk(id):
	risk_confirm=id

func sign_risky(id):
	if risk_confirm!=id: return
	risk_confirm=-1
	office.town.trade.accept(id)

func toggle_order(id):
	risk_confirm=-1
	var closing=expanded_orders.has(id)
	expanded_orders.clear()
	if not closing: expanded_orders[id]=true

func city_news(top,column,i):
	if i.get("news",""):
		# Hover uses the native tooltip. Keyboard focus and touch reveal a
		# wrapped copy inside the card so city news remains accessible.
		var briefing=label(column,i.news,12,GREEN)
		briefing.hide()
		var info=button(top,"(i)",briefing.show,false,false,i.news,[],true)
		info.name="CityNews"
		info.custom_minimum_size.x=34
		info.focus_entered.connect(briefing.show)
		info.focus_exited.connect(briefing.hide)

func days_table(i):
	var box=PanelContainer.new()
	if i.has("contract"): box.set_meta("contract_id",i.contract.id)
	var good=i.get("good",true)
	var ink=GREEN if good else Color("982e22")
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("efe6cc") if i.get("total",false) else (Color("e9f1e2") if good else Color("fbe5da")),ink,1,6,6))
	body.add_child(box)
	var column=VBoxContainer.new()
	box.add_child(column)
	var top=HBoxContainer.new()
	column.add_child(top)
	label(top,i.title,14,ink)
	city_news(top,column,i)
	var expanded=not i.has("contract") or expanded_orders.has(i.contract.id)
	if i.has("contract"):
		var toggle={"text":"Less" if expanded else "Details","do":toggle_order.bind(i.contract.id)}
		button(top,toggle.text,act.bind(toggle),expanded,false,"",[],true)
	if not i.get("button",{}).is_empty() and (expanded or i.button.text not in ["Cancel order","Sign at risk","Confirm risk"]):
		var opt=i.button
		var b=button(top,opt.text,act.bind(opt),opt.get("on",false),opt.get("off",false),opt.get("tip",""),opt.get("preview",[]))
		b.size_flags_horizontal=SIZE_SHRINK_END
	if i.has("contract"):
		label(column,i.caption,12,Paper.INK)
		var stats=HBoxContainer.new()
		column.add_child(stats)
		for pair in i.summary:
			var cell=VBoxContainer.new()
			cell.tooltip_text={"Crates":"Total promised to this buyer.","Covered":"Fruit available after earlier commitments, including crates already sent. Check the forecast for dock access and vessel timing.","Est. gross":"Expected revenue before costs. The number of sellers on payment day sets the final price.","Gross":"Full payment before costs, if the entire order arrives.","Est. net":"Gross less estimated wages, vessel time, fuel, dividends, taxes and rail tolls.","Ship by":"Last departure allowed by the order. Daily quotas may come earlier."}.get(pair[0],"")
			cell.mouse_filter=MOUSE_FILTER_PASS
			cell.size_flags_horizontal=SIZE_EXPAND_FILL
			if pair[0]=="Ship by": cell.size_flags_stretch_ratio=1.55
			cell.add_theme_constant_override("separation",0)
			stats.add_child(cell)
			label(cell,pair[0],11,Color("655942")).mouse_filter=MOUSE_FILTER_IGNORE
			label(cell,pair[1],14,ink).mouse_filter=MOUSE_FILTER_IGNORE
		label(column,i.status,13,ink)
		if expanded and not good: show_options(column,i)
	if expanded and i.sub!="": label(column,i.sub,12,Color("4d4535"))
	var grid=GridContainer.new()
	grid.name="ContractCalendar"
	grid.columns=1+DAYS_SHOWN
	grid.add_theme_constant_override("h_separation",4)
	column.add_child(grid)
	label(grid,"",11,ink,false).custom_minimum_size.x=128
	var today=office.town.day
	for k in DAYS_SHOWN:
		var h=label(grid,"Today" if k==0 else "Day %d"%(today+k),12,Color("756343"))
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for line in [["Ships • crates",i.ship,false],["Est. payout" if i.get("estimate",false) else "Gross payout",i.pay,true]]:
		var caption="Sailing / needed" if not line[2] and i.get("short",{}) else line[0]
		label(grid,caption,12,ink,false)
		for k in line[1].size():
			var v=line[1][k]
			var words=("$%d"%v if line[2] else str(v)) if v>0 else "0"
			var lack=[] if line[2] else i.get("short",{}).get(k,[])
			if not lack.is_empty(): words="%d / %d"%[lack[1],lack[0]]
			var loud=v>0 or not lack.is_empty()
			var cell=label(grid,words,13 if loud else 12,ink if loud else Color("a39577"))
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			if not lack.is_empty():
				cell.tooltip_text="%d crates still needed. You should have %d by then."%lack
				cell.mouse_filter=MOUSE_FILTER_STOP
	if i.has("status") and not i.has("contract"): label(column,i.status,12,ink)

func order_card(i):
	var o=i.order
	var row=i.plan
	var tr=office.town.trade
	var good=row.reason==""
	var ink=GREEN if good else Color("982e22")
	var box=PanelContainer.new()
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("e2efdc") if good else Color("fbe1d6"),ink,1,8,3))
	body.add_child(box)
	var column=VBoxContainer.new()
	box.add_child(column)
	var top=HBoxContainer.new()
	column.add_child(top)
	label(top,o.city+"   /   "+o.buyer,14,ink)
	label(top,"$%d"%tr.total(o),17,ink,false)
	var facts="%d crates × $%d   •   %s"%[o.crates,o.price,o.get("strain","Standard fruit")]
	if i.active: facts+="   •   %d delivered   •   %d still to ship"%[o.landed,tr.still_needed(o)]
	label(column,facts,13)
	var bottom=HBoxContainer.new()
	column.add_child(bottom)
	var desc=VBoxContainer.new()
	desc.size_flags_horizontal=SIZE_EXPAND_FILL
	bottom.add_child(desc)
	var message=label(desc,row.reason,13,ink)
	if good:
		timers.append({"label":message,"eta":row.eta,"active":i.active})
	var timeline=tr.terms(o,row)+"   /   Last ship "+tr.sailing_date(tr.last_sailing(o))
	if not i.active and o.has("expires"): timeline+="   /   Sign by "+tr.sailing_date(minf(o.expires,tr.last_sailing(o)))
	label(desc,timeline,12)
	if i.active:
		if tr.still_needed(o)>0:
			button(bottom,"Loading" if tr.loading==o.id else "Load",act.bind({"text":"Load","do":tr.set_loading.bind(o.id)}),tr.loading==o.id)
		else: label(bottom,"At sea",13,ink,false)
	else:
		var starter=o.id==-1
		var disabled=not office.main.campaign.staffed() if starter else tr.sign_problem(o.id)!=""
		var action=office.main.campaign.sign_lesson if starter else tr.accept.bind(o.id)
		button(bottom,"Sign and load" if starter else "Sign",act.bind({"text":"Sign","do":action}),false,disabled)

func update_countdowns():
	for entry in timers:
		if estate_journal:
			entry.label.text="Estimated payment   •   "+office.town.trade.sailing_date(entry.eta)
			continue
		var remaining=ceili(maxf(0,entry.eta-office.town.trade.now()))
		entry.label.text=("On track" if entry.active else "Fits") + "   •   Est. pay in %dh %02dm   •   "%[remaining/60,remaining%60]+Paper.when(entry.eta)

func due_in(minutes):
	if minutes<=0: return "Ready"
	if estate_journal: return office.town.trade.sailing_date(office.town.trade.now()+minutes)
	var n=ceili(minutes)
	return "%s  •  %dh %02dm"%[Paper.when(office.town.trade.now()+n),n/60,n%60]

var history_visible=false
func toggle_history():
	history_visible=not history_visible

func extra_page(title):
	var m=office.main
	var g=m.campaign
	var t=office.town
	var c=t.civic
	var league=m.company.competition
	var trail=m.expedition.trail
	var items=[]
	if title=="Tasks in progress":
		items.append({"buttons":[{"text":"Back to work shifts" if history_visible else "Telegram history   •   %d"%c.get("wire_history",[]).size(),"do":toggle_history}]})
		if history_visible:
			for msg in c.get("wire_history",[]):
				items.append({"band":msg[0]+"   /   "+msg[1]})
				items.append({"say":msg[2]})
			if items.size()==1: items.append({"say":"No telegrams yet."})
			return items
		if c.has("pack_eta"): items.append({"line":"Canela   •   Crates to warehouse","value":due_in(c.pack_eta-t.trade.now()) if c.pack_eta>t.trade.now() else "Waiting at home"})
		items.append({"band":"Work shifts   /   Next delivery"})
		for p in t.with_job("miner")+t.with_job("logger"):
			var goods="4 metal + 2 stone" if p.job=="miner" else "%d wood"%t.data().work.lumber_yield
			items.append({"line":p.name+"   •   "+goods,"value":"Paused" if t.alarm or p.state=="bonked" else due_in(t.lumber_left(p))})
		for p in t.hired():
			var wait=int(c.get("recovery",{}).get(p.id,0))
			if wait>0: items.append({"line":p.name+" • Full recovery","value":"%d working paydays"%wait})
		var radio=g.community.minutes_to_settler()
		items.append({"line":"Next radio recruit","value":due_in(radio) if radio>=0 else "No active broadcast"})
		for p in t.hired():
			if not estate_journal and p.job not in ["miner","logger"] and p.task.has("left") and p.task.left>0:
				items.append({"line":p.name+"   •   "+str(p.task.kind).capitalize(),"value":"Traveling" if p.moving else "%d sec"%ceili(p.task.left)})
		if c.has("freight"): items.append({"line":"Recovered fruit to storage","value":due_in(c.freight.due-t.trade.now())})
		if league.active:
			var tree=league.Lab.state(league.s)
			if tree.target!="" and not league.Lab.known(league.s,tree.target):
				var points=league.research_points()
				items.append({"line":"Lab   •   "+tree.target,"value":"%d days"%(league.Lab.remaining(t,league.s,tree.target) if t.civic.get("charter",false) else league.Lab.days_left(league.s,tree.target,points)) if points else "Needs a staffed bench"})
		var trees=t.plants()
		trees.sort_custom(func(a,b):return t.minutes_left(a)<t.minutes_left(b))
		items.append({"band":"Grove   /   %d of %d planted   •   Next ripe bunch"%[trees.size(),t.capacity()]})
		var tended=t.minded_plants()
		for q in trees:
			var strain=q.get("strain","")
			items.append({"line":"Plot %d   •   "%(q.i+1)+(strain if strain!="" else "Gros Michel")+("   •   Unstaffed" if not q in tended else ""),"value":due_in(t.minutes_left(q))})
	elif title=="Missions":
		items.append({"band":"Defense and deadlines","alert":t.alarm})
		if t.alarm: items.append({"say":"Attack underway • Return to the village flag."})
		for timer in g.community.timers():
			items.append({"line":timer.title+"  "+timer.get("why",""),"value":due_in(timer.left)})
		if not t.alarm and g.community.timers().is_empty(): items.append({"say":"No attack announced."})
		if c.get("union","")=="pending": items.append({"line":"Union vote   •   Next reminder","value":due_in(c.get("union_prompt_after",0)-t.trade.now())})
		g.requests(items)
		if league.active:
			for q in league.race.state.get("scouts",[]):
				items.append({"line":league.firm(int(q.firm))+" scout • M to race","value":league.ui.when(q.end)})
			for v in league.s.villages:
				if not v.seen[0]: continue
				if v.owner==0 and v.get("trouble","")!="":
					items.append({"line":v.name,"value":v.trouble+" • M to help"})
				if v.owner!=-1: continue
				if v.get("paid",false):
					items.append({"line":v.name+"   /   Defend the flag","value":"%d soldiers • %s"%[league.defense_size(v),league.ui.when(v.defense_at)]})
					continue
				if v.has("mine"):
					items.append({"band":"Piedra Alta   /   The Missing Shift   /   M → View"})
					items.append({"line":league.mine.objective(v),"value":league.mine.deadline(v)})
					continue
				items.append({"band":"%s   /   %d of %d completed   /   M → View"%[v.name,league.completed(v),v.get("tasks",[]).size()]})
				if league.requests_done(v):
					items.append({"line":"Ready for defense","value":"%d soldiers • 1 hour to prepare"%league.defense_size(v),"buttons":[league.ui.btn("We’re ready",league.buy_village.bind(v))]})
				for q in v.get("tasks",[]):
					if not q.done:
						items.append({"row":league.REQUESTS.get(q.key,q.key),"note":league.needs(v,q),"buttons":[league.ui.request_action(v,q)]})
		items.append({"band":"On the road   /   M for search areas"})
		for q in c.get("trails",[]):
			if q.stage in [1,2]: items.append({"line":trail.JOBS[q.job]+" • "+trail.reward(q.job),"value":"Return for reward" if q.stage==2 else trail.BRIEF[q.job]})
		var cart=c.get("convoy",{})
		if cart.get("intel",false) and not cart.done: items.append({"line":trail.LOADS[cart.kind]+" wagon","value":"Secured • Collect cargo" if not cart.left else "Orange route • 2–9 pm"})
		for seed in c.get("seed_packages",{}):
			if c.seed_packages[seed]: items.append({"line":"New variety • "+seed,"value":"E at the office desk • Free seed"})
	else:
		if not league.active: return [{"band":title},{"say":"Meet the rival companies after the opening village requests."}]
		if title=="Revolution": return league.race.campaign()
		items=league.race.standings()
		var meetings=[]
		for i in range(1,4): meetings.append({"text":"Meet "+league.firm(i),"do":meet_firm.bind(i)})
		items.push_front({"row":"Company meetings","buttons":meetings})
		items.append({"band":"Contested councils   /   Favor points"})
		for v in league.s.villages:
			if not v.seen[0]: continue
			var rivals=[]
			for i in range(1,4):
				if v.seen[i]: rivals.append("%s %d"%[league.firm(i),league.favor(v,i)])
			items.append({"line":v.name,"value":league.firm(v.owner) if v.owner>=0 else (" • ".join(rivals) if rivals else "No rival present")})
		items.append({"band":"Recent news"})
		for line in league.s.news.slice(0,8): items.append({"say":line})
	return items

var marked_actions={}
func action_badges(pending):
	marked_actions=pending
	var groups_due={}
	for title in tabs:
		var due=title in pending or (title=="Shipping" and "Sealed bids" in pending)
		if due and title!="Skills": groups_due[group_of(title)]=true
		var caption=estate_journal.TITLES.get(title,CAPTIONS.get(title,title))
		tabs[title].text=("Skills   U" if title=="Skills" else "     "+caption)+("  ●" if due else "")
		tabs[title].tooltip_text=pending.get(title,"")
		mark_action(tabs[title],due,page==title)
	for group in sections:
		sections[group].text=group+("  ●" if group in groups_due else "")
		mark_action(sections[group],group in groups_due,group==group_of(page))

func mark_action(tab,due,selected):
	Controls.select(tab,selected,due)
	var tint=CREAM if selected else (Controls.ALERT if due else GREEN)
	for icon in tab.get_children():
		if icon.color!=tint:
			icon.color=tint
			icon.queue_redraw()

func update_badges():
	if estate_journal:
		var game=office.main.estate
		action_badges(game.Turn.actions(game))
		return
	var t=office.town
	var c=t.civic
	var com=office.main.campaign.community
	var league=office.main.company.competition
	var alerts={}
	alerts.Production=["full"] if t.storage_free()==0 else []
	if t.crates.any(func(x):return x.at in ["ship","store"] and t.trade.stage(x)>=2): alerts.Production.append("aging")
	alerts.Manifest=t.trade.open_contracts().map(func(o):return o.id)
	alerts.Hiring=t.present().filter(func(p):return not p.hired or p.job=="idle").map(func(p):return p.id)
	if com.arrival()!="": alerts.Hiring.append(com.arrival())
	alerts["Sealed bids"]=c.get("auctions",[]).map(func(o):return o.id)
	alerts.Shipping=t.trade.offers.map(func(o):return o.id)
	alerts.Settlement=com.shortages()
	alerts.Skills=range(com.points())
	alerts.Lab=c.get("seed_packages",{}).keys().filter(func(k):return c.seed_packages[k])
	alerts.Ledger=t.ledger.filter(func(entry):return entry.day==t.day).map(func(entry):return entry.label)
	alerts["Tasks in progress"]=t.plants().filter(func(q):return q.stage==3).map(func(q):return q.i)
	alerts.Missions=c.get("trails",[]).filter(func(q):return q.stage in [1,2]).map(func(q):return str(q.job,"/",q.stage))
	if c.get("union","")=="pending": alerts.Missions.append("Union vote")
	for timer in com.timers(): alerts.Missions.append(timer.title+timer.get("why",""))
	if office.main.campaign.current()!="": alerts.Missions.append(office.main.campaign.current())
	alerts.Markets=c.get("us_links",{}).keys()
	alerts.Logistics=c.get("routes",{}).values().filter(func(r):return r.driver=="" and not t.Freight.automatic(t,r)).map(func(r):return r.kind)
	if c.get("routes",{}).values().any(func(r):return r.has("threat")): alerts.Logistics.append("Ambush")
	alerts.Trade=[c.proposal.day] if c.get("proposal",{}) and not c.proposal.seen else []
	alerts.Competition=[]
	alerts.Revolution=[]
	if league.active:
		var race=league.race.state
		for q in race.get("scouts",[]): alerts.Missions.append(q.key)
		alerts.Revolution=[race.marks[0].size(),race.attempt.get("who",-1),race.attempt.get("wave",false),race.last]
		alerts.Shipping.append_array(race.deals.map(func(b):return b.order.id))
		alerts.Competition=league.s.news.slice(0,1)
		for v in league.s.villages:
			if v.seen[0] and (v.owner==-1 or v.get("trouble","")!=""): alerts.Missions.append(str(v.name,v.get("paid",false),v.get("trouble","")))
	if not c.has("read_tabs"): c.read_tabs={}
	var marked={}
	for title in tabs:
		if not alerts.has(title): alerts[title]=[]
		var signature_now=JSON.stringify(alerts[title])
		if page==title or alerts[title].is_empty(): c.read_tabs[title]=signature_now
		var unread=c.read_tabs.get(title,"")!=signature_now
		if unread: marked[group_of(title)]=true
		tabs[title].text=("Skills   U" if title=="Skills" else "     "+(estate_journal.TITLES.get(title,CAPTIONS.get(title,title)) if estate_journal else CAPTIONS.get(title,title)))+("  ●" if unread else "")
		tabs[title].tooltip_text="New activity • Open to review" if unread else ""
		mark_action(tabs[title],unread,page==title)

	for group in sections:
		sections[group].text=group+("  ●" if marked.has(group) else "")
		mark_action(sections[group],marked.has(group),group==group_of(page))

func group_of(title):
	for group in groups:
		if title in groups[group]: return group
	if estate_journal: return estate_journal.DEEP.get(title,"Company")
	return "Company"

func start_guide():
	guide_step(0)

func finish_guide():
	office.town.civic.journal_guide=true
	tour=-1
	refresh()

const TOUR=["Hiring","Production","Logistics","Shipping","Ledger"]
func guide_step(n):
	# Touring the shipping screen must never start a story event or accept a job.
	tour=n
	page=TOUR[n]
	if page=="Hiring": office.main.campaign.switch_tab(page)
	else: office.main.campaign.section=page
	expanded_orders.clear()
	scroll.scroll_vertical=0
	scroll.scroll_horizontal=0
	refresh()

func guide_rows(t):
	var steps=[
		["Meet the crew","Read across one resident’s row. Green shows their job. Hover or focus a different job to compare output and daily wages before assigning."],
		["Count the crop","Read down each day. Add harvest, deliveries and opening stock. Subtract local use, spoilage and departing shipments. What stays in storage starts the next day."],
		["Bring fruit home","A partner’s harvest waits at their warehouse. A driver leaves field work to collect it. Round trip includes the ride back. A crate still on the road cannot ship."],
		["Read an order","Each offer is tested separately alongside signed orders. Open Details to check the last sailing, possible changes and estimated net. Signing commits crates. Payment waits for delivery."],
		["Follow the money","Cash is spendable now. Profit subtracts expenses from revenue. The ledger mixes recorded sales with estimates for signed orders. Payroll and fleet bills continue between deliveries."]]
	if t.civic.has("estate"): steps[3][1]="Each accepted order sails once. Check (i) for city news and Markets for forecasts. A crowded port on payment day lowers your rate. Only emergency orders lock in a price."
	if not t.plot_owned: steps[0][1]="Hiring opens after meeting Remedios. Each row is a resident. Each column shows their potential output and daily pay in a different job."
	if not t.civic.has("estate") and not t.civic.get("shipping",false): steps[3][1]="When the dock opens, each offer shows the buyer’s full price and what remains after costs. Signing commits crates. The buyer pays after delivery."
	var buttons=[]
	if tour>0: buttons.append({"text":"Previous","do":guide_step.bind(tour-1)})
	if tour+1<TOUR.size(): buttons.append({"text":"Next   ›   "+TOUR[tour+1],"do":guide_step.bind(tour+1)})
	buttons.append({"text":"Finish" if tour==TOUR.size()-1 else "End guide","do":finish_guide})
	return [{"band":"Journal guide   /   %d of %d     %s   •   %s"%[tour+1,TOUR.size(),steps[tour][0],"Planning" if estate_journal else ("Paused" if get_tree().paused or Engine.time_scale==0 else "Use Pause to stop time")]},{"note":steps[tour][1],"buttons":buttons}]

func market_rows(t):
	var rows=[]
	preload("res://scripts/town/us_network.gd").rows(t,rows)
	return rows

func specialist_rows(t):
	var items=[]
	var league=office.main.company.competition
	if league.active:
		items=[{"band":"Specialist recruiting"},{"row":"%d deciding   •   %d employed"%[league.s.heroes.filter(league.open).size(),t.present().filter(func(p):return p.get("special",false)).size()],"buttons":[{"text":"View candidates & results   K","do":league.ui.show.bind("Specialists")}]}]
	else: items=[{"say":"Specialist recruiting opens with company competition."}]
	return items
