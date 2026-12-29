extends "res://scripts/overhead/business_panel.gd"
const EstateTime=preload("res://scripts/hq/estate_time.gd")
## The estate uses the original journal's widgets. Only the data and actions
## change here. No open-world town or second simulation runs behind the panel.
const ALIASES={"Tasks in progress":"History","Lab":"Research","Markets":"Market","Missions":"Villages","Specialists":"Recruiting","Revolution":"Republic"}
const SHORT=["Farm","Build","Guard","Scout","Sales","Lab","Radio"]
const UNITS=["Crates/day","Work rate","Def. · aim","Search","Price + qty","Days saved","Each hire"]
# Keep the original Business Journal hierarchy, including its two rows,
# group buttons, icons and notification dots. Translate only estate page IDs.
const PAGES={
	"Company":["Ledger","History"],
	"Operations":["Production"],
	"Research lab":["Research"],
	"Commerce":["Shipping","Fleet"],
	"Settlement":["Hiring","Settlement","Build","Defense"],
	"Republic":["Villages","Recruiting","Competition","Republic"]
}
const TITLES={"History":"Tasks & history","Research":"Research lab","Fleet":"Fleet & chart","Market":"Markets","Settlement":"Needs","Republic":"Revolution"}
var links
var positions={}
var pending_y=-1
var anchor=""
var focus_key=[]
var game
var plan=preload("res://scripts/hq/job_plan.gd").new()
var crew_book=preload("res://scripts/town/crew_book.gd").new()

func connect_estate(journal):
	game=journal.g
	setup(journal)
	set_process(false)
	set_process_input(true)
	anchor_right=.5
	offset_top=60
	offset_bottom=-50
	links=sections.Company.get_parent()
	links.columns=PAGES.size()
	var lab_btn=button(links,"Research lab",open.bind("Research"))
	lab_btn.size_flags_horizontal=SIZE_EXPAND_FILL
	sections["Research lab"]=lab_btn
	links.move_child(lab_btn,2)
	tabs.Logistics.hide()
	# Avoid diagonally jumping into the row below when the tabs differ in width.
	var previous=null
	for tab in links.get_children():
		if previous:
			previous.focus_neighbor_right=previous.get_path_to(tab)
			tab.focus_neighbor_left=tab.get_path_to(previous)
		previous=tab
	for title in ["Build","Defense"]:
		var b=button(navigation,title,open.bind(title))
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		var icon=Symbols.Icon.new()
		icon.kind={"Works":"Crates","Build":"Shelter","Defense":"Defense"}[title]
		b.add_child(icon)
		icon.position=Vector2(6,6)
		tabs[title]=b
	tabs.Manifest.hide()
	tabs.Markets.hide()
	for key in ALIASES:tabs[ALIASES[key]]=tabs[key]
	var index=0
	for group in PAGES:
		for key in PAGES[group]:
			for child in tabs[key].get_children():
				if child is Symbols.Icon:child.kind=key
			navigation.move_child(tabs[key],index)
			tabs[key].custom_minimum_size.y=34
			index+=1
	for b in tabs.Skills.get_parent().get_children():
		if b is Button:
			if b.text=="Journal guide":b.name="Guide"
			b.custom_minimum_size.y=34
	visibility_changed.connect(reset_navigation)
	_resize_tabs()

func reset_navigation():
	if visible:return
	plan.clear()
	positions.clear()
	pending_y=-1
	anchor=""
	focus_key.clear()

func _input(event):
	if not is_visible_in_tree() or game.ui.pop.visible or game.ui.skills or not event is InputEventKey:return
	var key=event.keycode if event.keycode else event.physical_keycode
	# Tab and Space remain gameplay shortcuts even with a focused button.
	if key in [KEY_TAB,KEY_SPACE]:
		get_viewport().set_input_as_handled()
		game._unhandled_input(event)
	elif event.pressed and key in [KEY_PAGEUP,KEY_PAGEDOWN]:
		scroll.scroll_vertical+=roundi((scroll.size.y-32)*(1 if key==KEY_PAGEDOWN else -1))
		get_viewport().set_input_as_handled()
	elif event.pressed and key in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
		var focused=get_viewport().gui_get_focus_owner()
		if focused and is_ancestor_of(focused):return
		if links.visible and not navigation.visible:sections[group_of(page)].grab_focus()
		elif navigation.visible:tabs.get(page,tabs.Ledger).grab_focus()
		else:
			for b in body.find_children("*","Button",true,false):
				if b.is_visible_in_tree() and not b.disabled:
					b.grab_focus()
					break
		get_viewport().set_input_as_handled()

func close_journal():
	game.close_page()

func open(title):
	game.show_page(ALIASES.get(title,title))

func start_guide():
	game.ui.coach.guide(game)

func group_of(title):
	if title=="Logistics":return "Operations"
	for group in PAGES:
		if title in PAGES[group]:return group
	return "Settlement" if title in ["Inspect","Works"] else "Company"

func _resize_tabs():
	if not links:return
	var count=PAGES[group_of(page)].size()
	links.columns=6 if size.x>=610 else 3
	navigation.columns=count if size.x>=count*111 else ceili(count/2.)
	for b in sections.values():b.add_theme_font_size_override("font_size",13 if size.x>=585 else 11)
	for b in navigation.get_children():b.add_theme_font_size_override("font_size",13 if size.x>=630 else 11)

func select_page(key):
	if key!="Hiring":plan.clear()
	focus_key.clear()
	if page!=key:positions[page]=scroll.scroll_vertical
	pending_y=0 if key in ["Production","Logistics"] else positions.get(key,0)
	page=key
	anchor="op_Logistics" if key=="Logistics" else "Offers" if key=="Shipping" and game.s.get("trade_intro","")=="contracts" else ""
	navigation.visible=not game.landing.opening
	links.visible=navigation.visible
	navigation.visible=links.visible and PAGES[group_of(key)].size()>1
	tabs.Skills.visible=links.visible
	tabs.Skills.get_parent().get_node("Guide").visible=links.visible and key!="Inspect"
	for group in PAGES:
		var active=group==group_of(key)
		paint(sections[group],active)
		sections[group].add_theme_color_override("font_focus_color",CREAM if active else Paper.INK)
		for title in PAGES[group]:
			var b=tabs[title]
			b.visible=active
			paint(b,key==title)
			b.add_theme_color_override("font_focus_color",CREAM if key==title else Paper.INK)
	_resize_tabs()

func update_badges():
	if not links.visible:return
	var s=game.s
	var alerts={
		"Shipping":s.econ.offers.map(func(o):return o.id),
		"Hiring":game.workers("idle").map(func(p):return p.id),
		"Villages":s.villages.filter(func(v):return v.seen and not v.partner).map(func(v):return v.name),
		"Defense":[s.defense.due] if s.defense.get("warned",false) or s.defense.get("orders",false) else [],
		"Settlement":game.town.shortages,
		"Research":s.varieties if not game.town.desk.target and game.sites("lab") and s.varieties.size()<game.town.Lab.VARIETIES.size() else []
	}
	if not s.has("journal_read"):s.journal_read={}
	for group in PAGES:
		var marked=false
		for title in PAGES[group]:
			var value=alerts.get(title,[])
			var stamp=str(value)
			if page==title or not value:s.journal_read[title]=stamp
			var unread=s.journal_read.get(title,"")!=stamp
			marked=marked or unread
			var b=tabs[title]
			b.text="     "+TITLES.get(title,title)+("  ●" if unread else "")
			b.tooltip_text="New activity • Open to review" if unread else ""
			b.add_theme_color_override("font_color",Paper.LABEL_RED if unread else (CREAM if page==title else Paper.INK))
		sections[group].text=group+("  ●" if marked else "")

# The original card calls act for both its Details button and its signature.
func act(opt):
	if opt.has("do"):game.ui.invoke(opt["do"])

func show_options(column,i):
	game.economy.view.order_options(game.economy,self,column,i)

func jump_to_section(section):
	anchor=section
	focus_key.clear()

func remember_focus():
	focus_key.clear()
	var b=get_viewport().gui_get_focus_owner()
	if anchor or pending_y>=0 or not b is Button or not body.is_ancestor_of(b):return
	if b.has_meta("person"):focus_key=[b.get_meta("person"),b.get_meta("job")]
	else:focus_key=[body.find_children("*","Button",true,false).find(b),b.text,"action"]

func restore_position(old):
	revision+=1
	scroll.set_deferred("scroll_vertical",pending_y if pending_y>=0 else old)
	if not anchor and not focus_key and pending_y<=0:
		pending_y=-1
		return
	var version=revision
	# Wait until the new heading and the scroll range have been laid out.
	await get_tree().process_frame
	if version!=revision or not visible:return
	if pending_y>0:scroll.scroll_vertical=pending_y
	pending_y=-1
	if anchor:
		for row in body.get_children():
			if row.get_meta("anchor","")==anchor:
				scroll.scroll_vertical=roundi(row.position.y)
				break
		anchor=""
	if focus_key:
		var buttons=body.find_children("*","Button",true,false)
		for i in buttons.size():
			var b=buttons[i]
			if b.disabled:continue
			if (focus_key.size()==2 and b.get_meta("person",-1)==focus_key[0] and b.get_meta("job","")==focus_key[1]) or focus_key==[i,b.text,"action"]:
				b.grab_focus()
				break
		focus_key.clear()

func research_tree():
	var ui=game.ui
	var t=game.town
	var crew=game.workers("botanist")
	var row=HBoxContainer.new()
	body.add_child(row)
	label(row,"Research lab   •   %d botanists   •   %d of %d varieties"%[crew.size(),game.s.varieties.size(),t.Lab.VARIETIES.size()],14,GREEN)
	button(row,"Hire more botanists",game.show_page.bind("Hiring"))
	if not t.count("lab"):label(body,"Research requires a lab. Level 2 • Build → Production.",12,Paper.LABEL_RED)
	if t.desk.target:
		var target=t.desk.target
		ui.row(target,t.research_eta())
	ui.text("Choose a gold fruit to research it. Green varieties can be planted. Gray varieties need the parents above them. Changing projects preserves progress.")
	var tree=preload("res://scripts/hq/estate_lab.gd").new()
	tree.s={"tree":{"known":game.s.varieties,"target":t.desk.target,"progress":t.desk.points},"strain":game.build.variety}
	tree.town=t
	tree.on_target=func(fruit):
		t.choose(fruit)
		ui.refresh.call_deferred()
	tree.on_grow=t.plant
	body.add_child(tree)
	tree.custom_minimum_size=Vector2(360,526)

func job_output(role,lv,p):
	match role:
		"farmer":return "%d/day"%(65+15*lv)
		"builder":return "+%d%%"%(5*lv)
		"guard":return "+%d · %d%%"%[lv,20+5*lv]
		"salesperson":
			if p.role==role and plan.focus(p)!="shipping":return "%d cr/d"%(4+lv)
			return "+%d%%"%lv
		"scout":return EstateTime.days(game.council.survey_hours(plan.focus(p) if p.role==role else "village",lv))
		"recruiter":return EstateTime.days(game.race.recruit_hours(lv))
		_:return "−%d d"%EstateTime.research_bonus(lv) if lv>1 else "0 d"

func projected_defense(roster):
	var guards=plan.workers(roster,"guard")
	return game.town.defense+plan.power(guards)-game.power("guard")+game.town.post_bonus(guards)-game.town.post_bonus(game.workers("guard"))

func move_effect(p,target):
	var roster=plan.people(game)
	var farmers=plan.workers(roster,"farmer")
	var base=65*farmers.size()+15*plan.power(farmers)
	if p.role=="farmer":base-=65+15*p.level
	if target=="farmer":base+=65+15*p.skills.farmer
	var next=p.duplicate()
	plan.apply_row(next,[target,""])
	var defense=projected_defense(roster.map(func(person):return next if person.id==p.id else person))
	var pay=plan.wages(roster)-p.get("salary",2+p.level)+p.get("salary",2+p.skills.get(target,1))
	return {"base":base,"picking":floori(base*game.economy.insights.pick_factor),"defense":defense,"pay":pay}

func builder_rate(level):
	if level<=0:return 0.
	return (1.+level*.05)*(1.15 if game.build.Founder.owned(game.s,10) else 1.)*(1.25 if game.build.Founder.owned(game.s,12) else 1.)

func estate_preview(request):
	if request[0] is String:return game.economy.view.comparison(game.economy,request)
	var p=request[0]
	var target=request[1]
	if plan.frozen(game,p):return {}
	var rows=[]
	var effect=move_effect(p,target)
	var r=game.economy.insights
	var roster=plan.people(game)
	var farmers=plan.workers(roster,"farmer")
	var base=65*farmers.size()+15*plan.power(farmers)
	for job in [p.role,target]:
		if job=="idle":continue
		var delta=-1 if job==p.role else 1
		var level=int(p.skills[job])
		var crew=plan.workers(roster,job)
		var n=crew.size()
		var power=plan.power(crew)
		if job=="farmer":
			rows.append(["Picking base / day",base,effect.base])
		elif job=="guard":
			rows.append(["Defense",projected_defense(roster),effect.defense])
		elif job=="salesperson":
			if p.role==job and plan.focus(p)!="shipping":
				rows.append(["Shop crates / day",4+level,0])
			else:
				var sales=plan.power(crew.filter(func(w):return plan.focus(w)=="shipping"))
				rows.append(["Price & volume after 7 days","+%d%%"%sales,"+%d%%"%(sales+delta*level)])
		elif job=="builder":
			rows.append(["Build hours / hour","%.2f"%builder_rate(power),"%.2f"%builder_rate(power+delta*level)])
		elif job=="botanist":
			var fruit=game.town.desk.target
			rows.append(["Research days",game.town.research_days(fruit,power,n) if power else "—",game.town.research_days(fruit,power+delta*level,n+delta) if power+delta*level else "—"])
		else:
			rows.append([job.capitalize()+" crew",n,n+delta])
			rows.append(["Days per search" if job=="scout" else "Days per hire",job_output(job,level,p) if delta<0 else "—",job_output(job,level,p) if delta>0 else "—"])
	if "farmer" in [p.role,target]:
		rows.append(["After travel / day",floori(base*r.pick_factor),effect.picking])
		rows.append(["Reachable crop / day",floori(r.crop),floori(r.crop)])
	rows.append(["Staff wages / day",plan.wages(roster),effect.pay])
	return {"title":p.name+"   →   "+target.capitalize(),"cost":0,"rows":rows,"note":game.town.JOBS[target],"footnote":"Signed orders keep their original price." if "salesperson" in [p.role,target] else ""}

func suggest_guard(people,arrivals):
	# The arriving farmer can help cover a shortage if the remaining crew
	# can still pick every reachable crate. Never suggest taking the last driver.
	if plan.edits or game.town.defense>=game.population() or game.workers("farmer").size()<=maxi(1,game.s.vehicles.size()):return
	var r=game.economy.insights
	for p in people:
		if p.id not in arrivals or p.role!="farmer" or p.status!="active" or game.town.locked(p):continue
		var after=move_effect(p,"guard")
		if after.base*r.pick_factor<r.crop:continue
		var ui=game.ui
		ui.text("The remaining farmers can pick the full crop. You can keep these jobs or add a guard.")
		game.economy.view.line(ui,["After travel  %d → %d"%[floori(r.farm),after.picking],"Defense  %d → %d"%[game.town.defense,after.defense],"Pay / day  $%d → $%d"%[game.wages(),after.pay]],[1.25,1.,1.2],"add")
		ui.action("Optional   •   Move %s from Farm to Guard"%p.name,assign_job.bind(p,"guard"))
		return

func assign_job(p,job):
	plan.assign(game,p,job)

func confirm_jobs(shortcut=false):
	if game.landing.stage=="hiring" and (game.s.get("job_lesson",0)<7 or plan.workers(plan.people(game),"idle")):return
	if not plan.commit(game):return
	if game.landing.stage=="hiring":game.landing.brief(shortcut)
	elif game.s.get("trade_intro","")=="scout":game.show_page("Villages")

func total_box(parent,words,tip,heading,first,highlight=false):
	crew_book.total_cell(parent,words,tip,heading,first)
	var l=parent.get_child(-1)
	l.add_theme_font_size_override("font_size",11)
	l.custom_minimum_size.y=60 if heading else 26
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if highlight:
		l.add_theme_stylebox_override("normal",Paper.sheet(GREEN if heading else Color("ffecb3"),Color("df9610"),2,2,3))
	l.clip_text=true

func review_assignments(idle,people,arrivals):
	var ui=game.ui
	ui.heading("Hiring   /   Review assignments")
	ui.text("Click a job in a resident’s row to switch their assignment. Click the green job again to leave them free. Compare the team output and daily wages at the bottom. Select a column heading to revisit its level tables.")
	if idle:
		ui.text("Choose a job for "+", ".join(idle.map(func(p):return p.name))+" before confirming.")
		return
	suggest_guard(people,arrivals)
	ui.text("Everyone has a job. Confirm on the left to walk to the office or go straight there to begin shipping.")

func hiring_chart():
	var s=game.s
	var ui=game.ui
	var jobs=game.ROLES.slice(1)
	var arrivals=s.get("arrivals",[])
	var roster=plan.people(game)
	var people=roster.duplicate()
	if arrivals:
		people=roster.filter(func(p):return p.id in arrivals)+roster.filter(func(p):return p.id not in arrivals)
	elif game.workers("idle"):
		var idle_ids=game.workers("idle").map(func(p):return p.id)
		people=roster.filter(func(p):return p.id in idle_ids)+roster.filter(func(p):return p.id not in idle_ids)
	var intro=game.landing.stage=="hiring"
	var idle=plan.workers(roster,"idle")
	ui.heading("Workforce    /    %d employed    •    %d free    •    $%d per day"%[game.workers_available()-idle.size(),idle.size(),plan.wages(roster)])
	var lesson=s.get("job_lesson",0) if intro and s.get("job_lesson",0)<7 else ui.coach.review
	var teaching=lesson>=0 and lesson<jobs.size()
	if teaching:ui.teach(ui.coach.lesson.bind(game,ui))
	var r=game.economy.insights
	var crew=plan.workers(roster,"farmer")
	var base=crew.size()*65+15*plan.power(crew)
	game.economy.view.line(ui,["Picking  %d / day"%floori(base*r.pick_factor),"Defense  %d"%projected_defense(roster),"Wages  $%d / day"%plan.wages(roster)],[1.,1.,1.],"head")
	if not teaching:
		label(body,"Click a job to plan a change. Click a scout or salesperson’s name to switch duties. Confirm locks changed rows for 24 hours. Leaving discards edits.",12,GREEN)
		if plan.message:ui.text(plan.message)
		if plan.edits:
			ui.text("Previewing %d changes   •   Pay $%d → $%d/day   •   Defense %d → %d"%[plan.edits.size(),game.wages(),plan.wages(roster),game.town.defense,projected_defense(roster)])
	if intro and not teaching:
		ui.teach(review_assignments.bind(idle,people,arrivals))
		ui.buttons([["Confirm jobs   •   Walk to office",confirm_jobs,not idle.is_empty(),"",true],["Confirm and go straight to the office",confirm_jobs.bind(true),not idle.is_empty()]])
	if intro and plan.edits and not teaching:ui.action("Discard changes",plan.clear)
	if not intro:ui.buttons([["Confirm assignments",confirm_jobs,plan.edits.is_empty(),"",true],["Discard changes",plan.clear,plan.edits.is_empty()]])
	var layout=staff_layout(jobs.size(),94)
	var names=layout[0]
	var grid=layout[1]
	var titles=["Resident / job"]
	for i in jobs.size():titles.append("%s · %d\n%s"%[SHORT[i],plan.workers(roster,jobs[i]).size(),UNITS[i]])
	for i in titles.size():
		if i:
			var tip=jobs[i-1].capitalize()+"\n"+game.town.JOBS[jobs[i-1]]
			var header=button(grid,titles[i],ui.invoke.bind(ui.coach.step_job.bind(game,i-1)),i-1==lesson,intro and teaching,tip)
			header.add_theme_font_size_override("font_size",11)
			header.custom_minimum_size.y=40
			header.clip_text=true
			if i-1==lesson:
				for style in ["normal","disabled"]:
					header.add_theme_stylebox_override(style,Paper.sheet(Color("fac744"),GREEN,2,2,3))
					header.add_theme_color_override("font_"+("disabled_" if style=="disabled" else "")+"color",GREEN)
			header.size_flags_horizontal=SIZE_EXPAND_FILL
		else:
			var l=label(names,titles[i],11,GREEN)
			l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			l.custom_minimum_size.y=40
	for p in people:
		var locked=p.status!="active" or game.town.locked(p)
		var wage=p.get("salary",2+int(p.level)) if p.status!="captured" else 0
		var state=p.role.capitalize() if p.status=="active" else p.status.capitalize()
		var info="%s   •   %s   •   $%d/day"%[p.name,state,wage]
		if game.town.locked(p):info+="\nShift ends in %.1f h"%(game.town.SHIFT-game.now()+p.shift)
		if p.role!="idle" and p.level<game.town.MAX_SKILL:
			info+="\nNext level in %d work hours"%ceili((120.*p.level-p.get("training",{}).get(p.role,0.))/game.town.training_speed())
		var toggle=p.role in ["salesperson","scout"] and p.status=="active"
		if toggle:
			state=plan.SHOP_NAMES[plan.focus(p)] if p.role=="salesperson" else plan.focus(p).capitalize()
			info+="\nClick the name to cycle duties. Each shop needs a separate salesperson." if p.role=="salesperson" else "\nClick the name to swap searches. Search progress stays with the assignment."
		if p.get("pledged_role",""):info+="\nPromised job • "+p.pledged_role.capitalize()
		var words=("★ " if p.special else "")+p.name+(" ↻" if toggle else "")+"\n"+state
		var person
		if toggle:
			person=button(names,words,ui.invoke.bind(plan.toggle.bind(game,p)),false,locked and not (p.role=="scout" and plan.guided_scout(game,p)),info)
			person.add_theme_font_size_override("font_size",11)
		else:
			person=label(names,words,11,Paper.INK)
			person.autowrap_mode=TextServer.AUTOWRAP_OFF
			person.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			person.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			person.mouse_filter=MOUSE_FILTER_PASS
		person.add_theme_stylebox_override("normal",Paper.sheet(Color("fac744") if plan.edits.has(p.id) else Color("ead8ab"),Color("b19c73"),1,2,3))
		person.clip_text=true
		person.custom_minimum_size.y=40
		person.tooltip_text=info
		locked=locked or p.get("pledged_role","")!=""
		for job in jobs:
			var active=p.role==job
			var target="idle" if active else job
			var blocked=locked and not (target=="scout" and plan.guided_scout(game,p))
			var lv=int(p.skills.get(job,1))
			var price=p.get("salary",2+lv)
			var tip=info+"\n"+job.capitalize()+"   •   "+game.town.JOBS[job] if blocked else info
			var benefit=job_output(job,lv,p)
			if job=="guard":benefit="+%d defense   •   %d%% aim"%[lv,20+5*lv]
			tip+="\n%s L%d   •   %s   •   $%d/day"%[job.capitalize(),lv,benefit,price]
			var b=staff_cell(grid,"%s\n%sL%d · $%d"%[job_output(job,lv,p),"✓ " if active else "",lv,price],ui.invoke.bind(assign_job.bind(p,target)),active,blocked,tip,[] if blocked or teaching else [p,target],0,40,11)
			if teaching and job==jobs[lesson]:
				for style in ["normal","disabled"]:
					b.add_theme_stylebox_override(style,Paper.sheet(GREEN if active else Color("fff0bf"),Color("df9610"),2,1,3))
				b.add_theme_color_override("font_disabled_color",CREAM if active else Paper.INK)
			b.add_theme_color_override("font_focus_color",CREAM if active else Paper.INK)
			if blocked:b.mouse_default_cursor_shape=Control.CURSOR_FORBIDDEN
			b.clip_text=true
			b.set_meta("person",p.id)
			b.set_meta("job",job)
	total_box(names,"Team\noutput","Active residents in each role",true,true)
	total_box(names,"Wages $%d"%plan.wages(roster),"All daily wages, including unassigned residents",false,true)
	for job in jobs:
		var team=plan.workers(roster,job)
		var n=team.size()
		var level=plan.power(team)
		var total="—"
		if n:
			match job:
				"farmer":total="%d crates\nper day\nbase harvest"%base
				"guard":total="+%d defense\n%d%% avg.\naccuracy"%[level,roundi(20.+5.*level/n)]
				"builder":total="%.2f×\nbuild speed"%builder_rate(level)
				"salesperson":
					var shops=0
					for w in team:
						if plan.focus(w)!="shipping":shops+=4+w.level
					total="+%d%% price\n& quantity"%plan.shipping(team)+("\n%d shop cr/d"%shops if shops else "")
				"botanist":total="−%d days\nresearch%s"%[EstateTime.research_bonus(level,n),"\nNeeds lab" if not game.town.count("lab") else ""]
				"scout":
					var times=[]
					for worker in team:
						var focus=plan.focus(worker)
						var days=EstateTime.days(game.council.survey_hours(focus,worker.level))
						times.append(("Village" if focus=="village" else "Specialist")+"\n"+days)
					total="\n".join(times)
				"recruiter":total="%d / %d\nstaffed"%[mini(n,game.race.powered_towers()),n]
		total_box(grid,total,job.capitalize()+"   •   "+game.town.JOBS[job],true,false,teaching and job==jobs[lesson])
	for job in jobs:
		var due=0
		for p in people:
			if p.role==job and p.status!="captured":due+=p.get("salary",2+p.level)
		total_box(grid,"$%d"%due,job.capitalize()+" wages per day",false,false,teaching and job==jobs[lesson])
	var salescrew=plan.workers(roster,"salesperson")
	ui.text("Shipping • +%.1f%% rolling average → +%d%% after 7 days at this staffing. Shop cells show maximum crates sold per day before demand and stock limits."%[game.town.sales_bonus(),plan.shipping(salescrew)])
	var summary=[]
	for job in jobs:
		var note=game.town.JOBS[job]
		if job=="farmer":note+=" After travel and bonuses the team can pick %d crates/day. The reachable crop supplies %d."%[floori(base*r.pick_factor),floori(r.crop)]
		summary.append([job.capitalize(),note])
	ui.heading("Jobs   /   What each level adds")
	for item in summary:
		var line=HBoxContainer.new()
		body.add_child(line)
		var role=label(line,item[0],13,GREEN,false)
		role.custom_minimum_size.x=145
		label(line,item[1],13,Paper.INK)
	label(body,"Gold names mark planned changes. Free residents stay on payroll. Click a selected job to leave someone free.",12,Paper.INK)

func estate_ledger():
	var s=game.s
	var sim=game.economy
	var forecast=sim.project(LEDGER_DAYS)
	var i={"today":1+floori(game.now()/24.),"cash_now":s.cash,"goods":[],"income":[],"spend":[],"profit":[],"cash":[]}
	var exports=[]
	var storefronts=[]
	var other=[]
	var shares=[]
	var payroll=[]
	var fleet=[]
	var costs=[]
	var fees=[]
	var balance=s.cash-s.revenue+s.expenses
	for k in LEDGER_DAYS:
		var day=forecast[k]
		var cut=day.get("partner",0)
		var gross=day.paid+cut
		var penalty=day.get("fees",0)
		exports.append(gross)
		storefronts.append(day.get("shops",0))
		other.append(s.revenue-s.econ.today.paid-s.econ.today.get("partner",0)-storefronts[k] if k==0 else 0)
		shares.append(cut)
		payroll.append(game.wages() if k else 0)
		fleet.append(sim.bill() if k else 0)
		fees.append(penalty)
		costs.append(s.expenses-s.econ.today.get("partner",0)-s.econ.today.get("fees",0) if k==0 else 0)
		i.income.append(gross+storefronts[k]+other[k])
		i.spend.append(payroll[k]+fleet[k]+cut+penalty+costs[k])
		i.profit.append(i.income[k]-i.spend[k])
		balance+=i.profit[k]
		i.cash.append(balance)
	i.revenue=[["Signed deliveries",exports],["Local shops",storefronts],["Other receipts",other]]
	i.expenses=[["Paid today incl. wages",costs],["Upcoming wages",payroll],["Fleet upkeep",fleet],["Partner villages",shares],["Late deliveries",fees]]
	for kind in sim.SUPPLIES:
		var units=sim.stock(sim.e) if kind=="crates" else s[kind]
		i.goods.append(["Banana crates" if kind=="crates" else kind.capitalize(),units,sim.lot_price(kind,units)])
	ledger_table(i)
	label(body,"End of day estimates at current staffing and signed orders. Includes projected shop sales. Excludes raids. Goods valued at dock prices.",12,Paper.INK)
