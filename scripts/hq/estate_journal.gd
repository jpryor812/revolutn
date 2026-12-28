extends "res://scripts/overhead/business_panel.gd"
## The estate uses the original journal's widgets. Only the data and actions
## change here. No open-world town or second simulation runs behind the panel.
const ALIASES={"Tasks in progress":"History","Lab":"Research","Markets":"Market","Missions":"Villages","Specialists":"Recruiting","Revolution":"Republic"}
const MORE={"Operations":["Works"],"Settlement":["Build","Defense"]}
const SHORT=["Farm","Build","Guard","Scout","Mine","Timber","Sales","Lab","Radio"]
var game
var crew_book=preload("res://scripts/town/crew_book.gd").new()

func connect_estate(journal):
	game=journal.g
	setup(journal)
	set_process(false)
	set_process_input(false)
	anchor_right=.5
	offset_top=60
	offset_bottom=-50
	for group in MORE:
		for title in MORE[group]:
			tabs[title]=button(navigation,title,open.bind(title))
			tabs[title].size_flags_horizontal=SIZE_EXPAND_FILL
	for title in CAPTIONS:
		tabs[title].text="     "+CAPTIONS[title]
	tabs.Fleet.text="     Fleet"
	for b in find_children("*","Button",true,false):
		b.focus_mode=FOCUS_NONE
		if b.text=="Hide   L":b.text="Hide   Esc"

func close_journal():
	game.close_page()

func open(title):
	game.show_page(ALIASES.get(title,title))

func start_guide():
	game.ui.modal("Business Journal","Company     Check cash, payroll and upcoming payments.\nOperations     Follow fruit from the grove to the dock.\nCommerce     Compare orders, ships and supplies.\nSettlement     Assign jobs, build and prepare for raids.\nRepublic     Review contacts, candidates and rival progress.\n\nL opens the ledger. Esc returns to the village.",[["Back to journal",Callable()]])

func _resize_tabs():
	var count=0
	for b in navigation.get_children():
		if b.visible:count+=1
	navigation.columns=maxi(1,count) if size.x>=530 else 2

func select_page(key):
	page=ALIASES.find_key(key) if key in ALIASES.values() else key
	var intro=game.landing.opening
	var visible_pages=[]
	for group in GROUPS:
		var pages=GROUPS[group]+MORE.get(group,[])
		if page in pages:visible_pages=pages
		paint(sections[group],page in pages)
		sections[group].disabled=intro and page not in pages
	sections.Company.get_parent().visible=not intro
	navigation.visible=not intro
	for title in tabs:
		tabs[title].visible=title in visible_pages or (title=="Skills" and not intro)
		paint(tabs[title],title==page)
	_resize_tabs()

func job_output(role,lv):
	match role:
		"farmer":return "%d/day"%(65+15*lv)
		"builder":return "%.2f×"%(.65+.35*lv)
		"guard":return "%d%% aim"%mini(94,35+7*lv)
		"lumberjack":return "%d wood"%(8*lv*(2 if game.town.count("mill") else 1))
		"miner":
			var iron=4*lv*(2 if game.town.count("foundry") else 1)
			if game.town.count("quarry"):
				return "%dM %dS"%[iron/2,3*lv] if game.town.count("mine") else "%d stone"%(6*lv)
			return "%d metal"%iron if game.town.count("mine") else "Clear"
		"salesperson":return "+%.1f%%"%(2.5*lv)
		"recruiter":return "+%d%%"%(20*lv)
		_:return "+%d pts"%lv

func estate_preview(request):
	var p=request[0]
	var target=request[1]
	if p.status!="active" or game.town.locked(p):return {}
	var rows=[]
	for job in [p.role,target]:
		if job=="idle":continue
		var delta=-1 if job==p.role else 1
		var level=int(p.skills[job])
		var n=game.workers(job).size()
		var power=game.power(job)
		if job=="farmer":
			var capacity=n*65+power*15
			rows.append(["Picking capacity / day",capacity,capacity+delta*(65+level*15)])
		elif job=="salesperson":
			rows.append(["New contract quotes","+%.1f%%"%minf(50,power*2.5),"+%.1f%%"%minf(50,(power+delta*level)*2.5)])
		elif job=="builder":
			var rate=game.build.rate(job)
			var base=n*.65+power*.35
			var scale=rate/base if base else (1.15 if game.build.Founder.owned(game.s,10) else 1.)*(1.25 if game.build.Founder.owned(game.s,12) else 1.)
			rows.append(["Build hours / hour","%.2f"%rate,"%.2f"%maxf(0.,rate+delta*scale*(.65+.35*level))])
		else:
			rows.append([job.capitalize()+" crew",n,n+delta])
			rows.append([job.capitalize()+" levels",power,power+delta*level])
	var wages=game.wages()
	var after=p.get("salary",2+int(p.skills.get(target,1)))
	rows.append(["Staff wages / day",wages,wages-p.get("salary",2+p.level)+after])
	return {"title":p.name+"   →   "+target.capitalize(),"cost":0,"rows":rows,"note":game.town.JOBS[target],"footnote":"Field capacity is before travel and bonuses. Signed orders keep their original price." if p.role in ["farmer","salesperson"] or target in ["farmer","salesperson"] else ""}

func assign_job(p,job):
	game.town.assign(p,job)
	game.land.refresh()
	game.ui.refresh.call_deferred()

func total_box(parent,words,tip,heading,first):
	crew_book.total_cell(parent,words,tip,heading,first)
	var l=parent.get_child(-1)
	l.add_theme_font_size_override("font_size",11)
	l.custom_minimum_size.y=25
	l.clip_text=true

func hiring_chart():
	var s=game.s
	var ui=game.ui
	var jobs=game.ROLES.slice(1)
	var arrivals=s.get("arrivals",[])
	var people=s.people.duplicate()
	if arrivals:
		people=s.people.filter(func(p):return p.id in arrivals)+s.people.filter(func(p):return p.id not in arrivals)
	elif game.workers("idle"):
		people=game.workers("idle")+s.people.filter(func(p):return p.role!="idle" or p.status!="active")
	var intro=game.landing.stage=="hiring"
	var idle=game.workers("idle")
	ui.heading("Workforce    /    %d employed    •    %d free    •    $%d per day"%[game.workers_available()-idle.size(),idle.size(),game.wages()])
	if intro:
		var pending=idle.filter(func(p):return p.id in arrivals)
		ui.action("Confirm jobs   •   Speak with Doña Remedios",game.landing.brief,not pending.is_empty())
	label(body,("★ New arrivals first. Assign both.  " if intro else "")+"Click a job to assign. Click green to unassign. Hover for output and daily pay.",13,GREEN)
	var layout=staff_layout(jobs.size(),92)
	var names=layout[0]
	var grid=layout[1]
	var titles=["Resident / job"]
	for i in jobs.size():titles.append("%s · %d"%[SHORT[i],game.workers(jobs[i]).size()])
	for i in titles.size():
		var l=label(grid if i else names,titles[i],11,GREEN)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		l.clip_text=true
		l.custom_minimum_size.y=24
		if i:
			l.mouse_filter=MOUSE_FILTER_PASS
			l.tooltip_text=jobs[i-1].capitalize()+"\n"+game.town.JOBS[jobs[i-1]]
	for p in people:
		var locked=p.status!="active" or game.town.locked(p)
		var wage=p.get("salary",2+int(p.level)) if p.status!="captured" else 0
		var state=p.role.capitalize() if p.status=="active" else p.status.capitalize()
		var info="%s   •   %s   •   $%d/day"%[p.name,state,wage]
		if game.town.locked(p):info+="\nShift ends in %.1f h"%(game.town.SHIFT-game.now()+p.shift)
		if p.role!="idle" and p.level<game.town.MAX_SKILL:
			info+="\nNext level in %d work hours"%ceili((120.*p.level-p.get("training",{}).get(p.role,0.))/game.town.training_speed())
		var person=label(names,("★ " if p.id in arrivals or p.special else "")+p.name+"\n"+state,11,Paper.INK)
		person.add_theme_stylebox_override("normal",Paper.sheet(Color("ead8ab"),Color("b19c73"),1,2,3))
		person.clip_text=true
		person.autowrap_mode=TextServer.AUTOWRAP_OFF
		person.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		person.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		person.custom_minimum_size.y=40
		person.tooltip_text=info
		person.mouse_filter=MOUSE_FILTER_PASS
		for job in jobs:
			var active=p.role==job
			var target="idle" if active else job
			var lv=int(p.skills.get(job,1))
			var price=p.get("salary",2+lv)
			var tip=info+"\n"+job.capitalize()+"   •   "+game.town.JOBS[job] if locked else info
			var b=staff_cell(grid,"%s\nL%d · $%d"%[job_output(job,lv),lv,price],assign_job.bind(p,target),active,locked and not active,tip,[] if locked else [p,target],0,40,10)
			if locked:b.mouse_default_cursor_shape=Control.CURSOR_FORBIDDEN
			b.clip_text=true
			b.focus_mode=FOCUS_NONE
			b.set_meta("person",p.id)
			b.set_meta("job",job)
	total_box(names,"Totals","Active residents in each role",true,true)
	total_box(names,"Wages $%d"%game.wages(),"All daily wages, including unassigned residents",false,true)
	for job in jobs:
		var n=game.workers(job).size()
		var level=game.power(job)
		var total="—"
		if n:
			match job:
				"farmer":total="%d/day"%(65*n+level*15)
				"guard":total="%d%% avg"%roundi(35.+7.*level/n)
				"builder":total="%.2f×"%game.build.rate(job)
				"salesperson":total="+%.1f%%"%minf(50.,2.5*level)
				"lumberjack":total="%d wood"%game.town.trade_totals.wood
				"miner":total="%dM %dS"%[game.town.trade_totals.metal,game.town.trade_totals.stone]
				"botanist":total="%.1f pts"%game.town.lab_rate()
				_:total=job_output(job,level)
		total_box(grid,total,job.capitalize()+"   •   "+game.town.JOBS[job],true,false)
	for job in jobs:
		var due=0
		for p in people:
			if p.role==job and p.status!="captured":due+=p.get("salary",2+p.level)
		total_box(grid,"$%d"%due,job.capitalize()+" wages per day",false,false)
	label(body,"Shifts last a day. You have 15 game minutes to change an assignment. Free residents stay on payroll.",12,Paper.INK)

func estate_ledger():
	var s=game.s
	var sim=game.economy
	var forecast=sim.project(LEDGER_DAYS)
	var i={"today":1+floori(game.now()/24.),"cash_now":s.cash,"goods":[],"income":[],"spend":[],"profit":[],"cash":[]}
	var exports=[]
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
		other.append(s.revenue-s.econ.today.paid-s.econ.today.get("partner",0) if k==0 else 0)
		shares.append(cut)
		payroll.append(game.wages() if k else 0)
		fleet.append(sim.bill() if k else 0)
		fees.append(penalty)
		costs.append(s.expenses-s.econ.today.get("partner",0)-s.econ.today.get("fees",0) if k==0 else 0)
		i.income.append(gross+other[k])
		i.spend.append(payroll[k]+fleet[k]+cut+penalty+costs[k])
		i.profit.append(i.income[k]-i.spend[k])
		balance+=i.profit[k]
		i.cash.append(balance)
	i.revenue=[["Signed deliveries",exports],["Other receipts",other]]
	i.expenses=[["Paid today incl. wages",costs],["Upcoming wages",payroll],["Fleet upkeep",fleet],["Partner villages",shares],["Late deliveries",fees]]
	for kind in sim.SUPPLIES:
		var units=sim.stock(sim.e) if kind=="crates" else s[kind]
		i.goods.append(["Banana crates" if kind=="crates" else kind.capitalize(),units,sim.lot_price(kind,units)])
	ledger_table(i)
	label(body,"End of day estimates at current staffing and signed orders. Excludes future shop sales and raids. Goods valued at dock prices.",12,Paper.INK)
