extends RefCounted
## The roster and the money lesson read the same live town and shipping ledger.
const P=preload("res://scripts/ui/paper.gd")
const Town=preload("res://scripts/town/town.gd")
const GREEN=P.LABEL_GREEN
const RED=P.LABEL_RED
const LIGHT=Color("fffaeb")
const ROW=Color("efe5cc")
var story:Node
var t:RefCounted
var trade:RefCounted
var page:="Jobs"
var notice:=""
var selected:=""
var heading:Label
var detail:Label
var action:Callable

func prepare(owner:Node, section:="Jobs") -> void:
	story=owner
	t=story.town
	trade=t.trade
	selected=""
	notice=""
	page=section

func open(owner:Node, section:="Jobs") -> void:
	prepare(owner,section)
	story.card.open(spec)

func spec() -> Dictionary:
	return {"title":"Jobs & earnings","who":"PUERTO PLATANERA    /    DAY %d    /    %d OF %d HIRED"%[t.day,t.hired().size(),t.present().size()],"corner":"$%d cash"%t.money,"width":minf(990.,story.get_viewport().get_visible_rect().size.x-128.),"items":[{"custom":build}],"close":"Back to town"}

func daily() -> int:
	return t.daily_wages()

# Both staffing screens summarize assignments, never the unselected previews.
func staffing_totals(jobs:Array) -> Array:
	var idle:int=t.with_job("idle").size()*Town.price("wage")
	var wages=["Wages  $%d/day"%daily()]
	var outputs=["Totals"]
	var tips=["Daily capital payroll includes $%d for idle staff. Prepayments affect the amount due tonight."%idle]
	for job in jobs:
		var people:Array=t.with_job(job)
		var cost:=0
		var amount:=0
		var aim:=0.
		for person in people:
			cost+=t.wage(person)
			match job:
				"shipper": amount+=t.sales_cut(person)
				"logger": amount+=int(t.data().work.lumber_yield)
				"miner": amount+=int(t.data().work.mine_stone)+int(t.data().work.mine_metal)
				"guard":
					aim+=t.guard_accuracy(person)
					amount+=t.guard_defense(person)
		wages.append("$%d"%cost)
		var output:=""
		var tip:=""
		match job:
			"farmer":
				output="Every "+Town.span(t.grow_minutes()).replace("min","m").replace(" hours"," h")
				tip="Each farmer level trims ten minutes from the six-hour harvest cycle. Driving preserves the full growth bonus."
			"shipper":
				output="+%d%% pay"%t.sales_bonus()
				tip="How much more new contracts pay with this team."
			"miner","logger":
				var rate:=0.
				for p in people:
					if p.state!="bonked": rate+=1./t.load_minutes(p)
				var load_name="4 metal + 2 stone" if job=="miner" else "%d wood"%t.data().work.lumber_yield
				output=load_name+"\n"+("Every "+Town.span(1./rate) if rate>0 else "Paused" if people else "No crew")
				tip="Average time between team loads. Tasks shows each worker’s next delivery."
			"guard":
				output="+%d defense"%amount
				tip="Average aim %d%% within 25 m. A guard needs a gun to count."%roundi(100.*aim/maxi(1,people.size()))
			"botanist":
				var pts:=0
				for b in people: pts+=t.level(b,"botanist")
				output="%d points"%pts if t.facility("research_bench") or t.civic.get("legacy_lab",false) else "Needs bench"
				tip="Research points each morning for the banana lab (L → Lab)."
			"scout":
				var ready=story.main.estate.ready_scouts().size()
				output="%d ready"%ready
				tip="Assign a continuing search with M. Each level saves half a day."
			"recruiter":
				var gap:int=story.main.campaign.community.gap()
				output="Every %d h"%gap if gap>0 else "—"
				tip="How often a new settler comes. Broadcasts pause during raids."
		if job in Town.Shops.LIST: output="%d %s"%[Town.Shops.visitors(t,job)*people.size(),"people" if job=="stand" else "visits"]
		outputs.append(output)
		tips.append(tip)
	return [outputs,wages,tips]

func total_cell(parent:Control,words:String,tip:String,heading:bool,first:bool,width:=0.) -> void:
	var cell=P.label(words,12 if width==0 else 14,LIGHT if heading else GREEN,ThemeDB.fallback_font)
	cell.add_theme_stylebox_override("normal",P.sheet(GREEN if heading else Color("f7df9c"),Color.TRANSPARENT,0,5,2))
	cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if first else HORIZONTAL_ALIGNMENT_CENTER
	cell.tooltip_text=tip
	cell.mouse_filter=Control.MOUSE_FILTER_STOP
	if width>0 and not first: cell.custom_minimum_size.x=width
	else: cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if first and width==0: cell.size_flags_horizontal=Control.SIZE_FILL
	parent.add_child(cell)

func selling() -> bool:
	return t.civic.get("shipping",true)

func quota() -> int:
	return int(trade.data().spot.per_day)

func balance() -> int:
	return quota()*trade.spot_price()-daily()

func next_step() -> Array:
	var guards:int=t.with_job("guard").size()
	var quests:Node=story.main.campaign.quests
	if not t.plot_owned: return ["Start with Doña Remedios","Talk to her in the plaza with E. Your 12 employees are already on payroll. Keep $100 for the field. Later, banana sales fund wages, a donkey and farm upgrades."]
	if not story.has("raid_1"):
		if guards<2: return ["First defense   •   %d / 2 guards"%guards,"Choose Guard for Lupe and Beto. Each draws one collector away from you. Wait until after the raid to expand payroll."]
		return ["Defense staffed   •   %d guards"%guards,"Close this book and defend the road. Afterwards, speak to Don Chencho to open trade. Save the first two crates for planting."]
	if not selling():
		if not quests.heard("chencho"): return ["Speak to Don Chencho","Press E beside him to start restoring the grove."]
		return ["Grove   •   %d / 2 planted"%quests.planted(),"Make Chencho and Tomás farmers. They will plant both crates automatically."]
	if t.alarm: return ["Raid in progress","Workers take cover until the all clear. Keep two guards on duty to protect the harvest."]
	if t.with_job("farmer").is_empty(): return ["Start harvesting","Assign a farmer to pick fruit for your warehouse."]
	if t.civic.get("briefed",false) and guards<2:
		return ["Staff the village   •   %d / 2 guards"%guards,"Keep a farmer working. Assign two guards to protect the grove, then open Shipping in L."]
	if not t.auto_cart: return ["Delivery paused","Open Sales & profit and turn automatic delivery on to move surplus crates to the pier."]
	if t.reserve>0 and t.count("store")<=t.reserve: return ["Holding %d crates in reserve"%t.reserve,"Only surplus leaves the warehouse. Lower the reserve in Sales & profit to sell sooner, or keep it for planting and guards."]
	if trade.loading!=0:
		var c:Dictionary=trade.contract(trade.loading)
		if not c.is_empty():
			var n:int=trade.still_needed(c)
			if n==0: return ["%s   •   Order in transit"%c.city,"Enough fruit is on the way. Check arrival in O. Choose Resume galley in Sales & profit to sell new deliveries for cash."]
			return ["%s   •   %d more needed"%[c.city,n],"Only surplus crates go to the galley. Last useful sailing %s. See Sales & profit for cargo and payout."%P.when(trade.last_sailing(c))]
	if trade.spot_today>=quota(): return ["Galley full   •   Use the pier stock","Extra crates wait at the pier. Open Sales & profit to compare contracts before the fruit spoils."]
	if balance()<=0: return ["Galley sales alone leave %s after daily wages"%P.dollars(balance()),"Use Sales & profit to compare export orders. Hire another worker only when ripe fruit or loose crates keep piling up."]
	return ["Ready to sell   •   %d galley sales left today"%(quota()-trade.spot_today),"Farmers deliver surplus automatically. Sell for quick cash or check Sales & profit for higher prices and later payouts."]

func tab(name:String) -> void:
	page=name
	notice=""
	selected=""

func assign(id:String,job:String) -> void:
	var p:Dictionary=t.person(id)
	var cost:int=t.money
	var old:=daily()
	story._set_job(id,job)
	var paid:int=cost-t.money
	notice="%s   •   %s   /   %s   /   Daily wages $%d → $%d"%[p.name,Town.JOB_NAMES[job] if p.job!="idle" else "Idle",("$%d paid now"%paid if paid else "No charge now"),old,daily()]

func inspect(id:String) -> void:
	selected=id
	notice=""

func release(id:String) -> void:
	var p:Dictionary=t.person(id)
	if p.state=="driving": return
	if t.shift_left(p)>0:
		notice=t.lock_reason(p)
		return
	t.dismiss(id)
	selected=""
	notice=p.name+" released. Pay already earned stays on the books."

func build(act:Callable) -> Control:
	action=act
	var box:=column(7)
	var tabs:=line(box,6)
	for name in ["Jobs","Sales & profit","Payroll"]:
		button(tabs,name,tab.bind(name),page==name,158)
	var status:=label(tabs,"Paused   /   Esc to close",15,P.PENCIL)
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var due:int=t.wages_due()+story.main.company.competition.due()
	if story.main.company.s.signed: due+=story.main.company.payroll_due()
	var figures:=line(box,3)
	metric(figures,"Village pay / day",P.dollars(daily()))
	metric(figures,"Wages due",P.dollars(due),RED if due>t.money else GREEN)
	metric(figures,"Sales today",P.dollars(t.summary().sales))
	metric(figures,"Cash after wages",P.dollars(t.money-due),RED if t.money<due else GREEN)
	var tip:=next_step()
	var callout:=panel(box,P.FORM,12)
	label(callout,tip[0],18,GREEN,true)
	callout.tooltip_text=tip[1]
	if page=="Jobs":
		if selected=="":
			label(box,savings(t.money-due),16,GREEN,true,true)
			roster(box)
		else: person(box)
	elif page=="Sales & profit": sales(box)
	else: payroll(box)
	return box

func savings(available:int) -> String:
	var quests:Node=story.main.campaign.quests
	if available<0: return "Payroll short by $%d. Prioritize quick sales before spending on upgrades."%(-available)
	if story.main.standalone:
		var step = t.Freight.instruction(t)
		return step if step!="" else "Check Settlement → Defense before the raid. Assign extra guards or invest in fortifications."
	if not quests.done("alcazar") and not quests._house_ready() and quests.bill()>0:
		var cost:int=quests.bill()
		return "Family cottage  •  Hale sells the missing supplies for $%d. %s"%[cost,"Covered after wages." if available>=cost else "$%d still needed."%(cost-available)]
	if not story.main.company.s.horse: return "Next goal  •  Save $%d after wages to buy Canela from Remedios and travel faster."%Town.price("donkey")
	if t.expansion_price()>0: return "When the grove fills up, spend $%d in L to expand the field."%t.expansion_price()
	return "Use profit to reach more buyers with shipping upgrades in O, or share it through dividends in L."

func job_block(p:Dictionary,job:String) -> String:
	if t.shift_left(p)>0: return t.lock_reason(p)
	if job in Town.Shops.LIST and p.job!=job and not t.with_job(job).is_empty(): return "Shop staffed"
	if p.state=="driving": return "Wait for the cart"
	if t.kept_to(p) not in ["",Town.craft_of(job)]: return "Promised only %s work"%Town.JOB_NAMES[p.only].to_lower()
	if job=="botanist" and p.job!=job and not story.lab_open(): return "The lab opens in Chapter 2"
	if job=="recruiter" and p.job!=job and not t.radio_free(): return "Build another radio tower" if t.civic.get("radios",0)>0 else "Build a radio tower first"
	var fee:int=0 if p.get("special",false) else ceili(Town.wage_at(t.own_level(p,job)))
	if not p.hired and fee>t.money: return "Need $%d to hire"%fee
	return ""

## Every job on one chart. Shops join it once they're built.
func job_list() -> Array:
	var jobs:=["farmer","shipper","guard","logger","miner","botanist","recruiter"]
	if t.civic.has("estate"): jobs.insert(1,"scout")
	for id in Town.Shops.LIST:
		if id in t.civic.get("shops",{}) or not t.with_job(id).is_empty(): jobs.append(id)
	return jobs

func roster(box:VBoxContainer) -> void:
	label(box,notice if notice!="" else "Click a job to hire or switch. First day paid now. Click a green job to idle, or a name for details.",16,P.INK,false,true)
	var jobs:=job_list()
	var chart:=ScrollContainer.new()
	chart.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	chart.mouse_filter=Control.MOUSE_FILTER_IGNORE   # the wheel still scrolls the page
	chart.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	box.add_child(chart)
	var table:=column(4)
	table.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	chart.add_child(table)
	var roles:={"miner":"Per load","botanist":"Per morning","recruiter":"Settlers sooner","farmer":"Every tree","shipper":"Contract pay","guard":"Within 25 m","logger":"Per load"}
	var header:=line(table,6)
	label(header,"RESIDENT   /   CURRENT JOB",14,P.PENCIL,true)
	header.get_child(0).custom_minimum_size.x=190
	var width:=clampf((float(spec().width)-290.)/jobs.size(),88.,188.)
	for job in jobs:
		var title:=label(header,"%s  ·  %d\n%s"%[Town.JOB_NAMES[job],t.with_job(job).size(),roles.get(job,"Per day")],15,GREEN,true)
		title.custom_minimum_size.x=width
		title.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var rows:=column(4)
	table.add_child(rows)
	for p in t.present():
		var row:=line(rows,6)
		var role:String=Town.JOB_NAMES[p.job] if p.hired and p.job!="idle" else ("Idle" if p.hired else "Available")
		var name:=button(row,p.name+"   ›   "+role,inspect.bind(p.id),false,0)
		name.custom_minimum_size.x=190
		name.alignment=HORIZONTAL_ALIGNMENT_LEFT
		name.tooltip_text="View work, guard posts and dismissal"
		for job in jobs:
			var level:int=t.level(p,job)
			var fee:int=0 if p.get("special",false) else ceili(Town.wage_at(t.own_level(p,job)))
			var chosen:bool=p.hired and p.job==job
			var mark:="✓ " if chosen else ("★ " if p.talent==job else "")
			var words:="%s%s\nLv %d   %s"%[mark,t.job_output(p,job),level,"salaried" if p.get("special",false) else Town.wage_text(Town.wage_at(t.own_level(p,job)))+"/day"]
			var b:=button(row,words,assign.bind(p.id,job),chosen,width)
			b.add_theme_font_size_override("font_size",13)
			b.set_meta("words","%s: %s"%[p.name,Town.JOB_NAMES[job]])
			var block:=job_block(p,job)
			b.disabled=block!=""
			var info:String=story._job_tip(p,job)
			b.tooltip_text=(block+"\n" if block!="" else "")+info
			var change:int=fee-(t.wage(p) if p.hired else 0)
			var preview:="Hire for $%d now"%fee if not p.hired else "Switch at no charge"
			if chosen:
				change=Town.price("wage")-fee
				preview="Idle for $%d/day"%Town.price("wage")
			if b.disabled: preview=block
			if not chosen and not b.disabled and recommended(p,job):
				b.add_theme_stylebox_override("normal",P.sheet(P.FORM,GREEN,2,6,4))
			var title:="%s   /   %s   •   %s"%[p.name,Town.JOB_NAMES[job],preview]
			var explain:="Daily crew cost $%d → $%d. "%[daily(),daily()+change]+info
			for event in [b.mouse_entered,b.focus_entered]: event.connect(preview_job.bind(title,explain))
			for event in [b.mouse_exited,b.focus_exited]: event.connect(reset_hint)
	var totals=staffing_totals(jobs)
	for k in 2:
		var footer=line(rows,6)
		for col in totals[k].size():
			total_cell(footer,totals[k][col],totals[2][col] if k==0 or col==0 else "Daily wages for this job",k==0,col==0,width)
	label(box,"★ Natural talent      ✓ Assigned      Gold = suggested job      •      Idle workers still earn $6/day.",15,P.PENCIL)
	var preview_box:=panel(box,ROW,10)
	heading=label(preview_box,"",16,GREEN,true)
	detail=label(preview_box,"",15,P.INK,false,true)
	detail.custom_minimum_size.y=42
	reset_hint()
	label(box,"Click a guard’s name to post them on the front path, the dock, a tower or a turret. You can also just talk to them.",15,P.PENCIL)

func recommended(p:Dictionary,job:String) -> bool:
	if not t.plot_owned: return false
	if not story.has("raid_1"):
		return job=="guard" and p.id in ["lupe","beto"] and t.with_job("guard").size()<2
	if not selling(): return job=="farmer" and p.id in ["chencho","tomas"]
	if t.with_job("farmer").is_empty(): return job=="farmer" and p.id=="chencho"
	return job=="shipper" and p.id=="nico" and t.with_job("shipper").is_empty()

func preview_job(title:String,text:String) -> void:
	if is_instance_valid(heading):
		heading.text=title
		detail.text=text

func reset_hint() -> void:
	preview_job("Compare a job   •   Point at a job to preview its cost","Farmers harvest, or drive vehicles to the dock. Salespeople get better pay on contracts. The galley pays up to $%d/day. After village wages that leaves %s. Use Sales & profit for bigger orders and Payroll to plan upgrades."%[quota()*trade.spot_price(),P.dollars(balance())])

func person(box:VBoxContainer) -> void:
	var p:Dictionary=t.person(selected)
	if p.is_empty(): return
	var card:=panel(box,LIGHT,14)
	label(card,p.name+"   /   "+story._talent(p),21,GREEN,true)
	label(card,p.about,16,P.INK,false,true)
	if p.hired: label(card,story._doing(p).capitalize()+"   •   %s/day"%t.wage_text(t.wage_exact(p)),17,P.PENCIL)
	for spot in story._job_buttons(p): label(card,spot.text+"    "+story._job_tip(p,spot.job),16,P.INK,false,true)
	if p.hired and p.job=="guard":
		var posts:Dictionary=story.main.campaign.posts(p)
		var row:=line(card)
		label(row,"Guard post",16,GREEN,true)
		for spot in posts.buttons:
			var b:=button(row,spot.text,spot.do,spot.on,160)
			b.disabled=spot.get("off",false)
	if selling():
		var route:=line(box)
		label(route,"Harvest destination",16,P.INK,true)
		for option in ["Dock","Replant"]:
			button(route,option,t.route_harvest.bind(option=="Replant"),t.civic.get("replant",false)==(option=="Replant"),128).tooltip_text="Replant sends fruit to storage for farmers until the field fills. Both routes enable delivery and clear manual reserves."
	var controls:=line(box)
	button(controls,"Back to jobs",inspect.bind(""),true,180)
	if p.hired:
		var b:=button(controls,"Release worker",release.bind(p.id),false,190)
		b.disabled=p.state=="driving"
		b.tooltip_text="Stop future wages. No refund for today."

func reserve(change:int) -> void:
	t.set_reserve(t.reserve+change)

func ready(c:Dictionary) -> int:
	var port:Dictionary=trade.port(c.port)
	var origin:String=c.get("source","port")
	if trade.next_sailing()>trade.last_sailing(c): return 0
	var count:=0
	for x in t.crates_at("ship"):
		if trade.matches(x,c) and trade.origin(x)==origin and not trade.rotten(x) and trade.would_land(x,port): count+=1
	return mini(count,trade.hold_size())

func sales(box:VBoxContainer) -> void:
	var flow:=line(box,3)
	metric(flow,"Ripe trees",str(t.plants().filter(func(q):return q.stage==3).size()))
	for item in [["loose","On ground"],["store","Stored"],["cart","In cart"],["ship","At pier"],["sea","At sea"]]:
		metric(flow,item[1],str(t.count(item[0])))
	if selling():
		var route:=line(box)
		label(route,"Harvest destination",16,P.INK,true)
		for option in ["Dock","Replant"]:
			button(route,option,t.route_harvest.bind(option=="Replant"),t.civic.get("replant",false)==(option=="Replant"),128).tooltip_text="Replant sends fruit to storage for farmers until the field fills. Both routes enable delivery and clear manual reserves."
	var controls:=line(box)
	button(controls,"Auto delivery   "+("ON" if t.auto_cart else "OFF"),story._toggle_shipping,t.auto_cart,190)
	label(controls,"Keep %d crates in storage"%t.reserve,16,P.INK,true)
	button(controls,"− 1",reserve.bind(-1),false,60).disabled=t.reserve==0 or not selling()
	button(controls,"+ 1",reserve.bind(1),false,60).disabled=t.reserve>=20 or not selling()
	button(controls,"Keep none",t.set_reserve.bind(0),false,150).disabled=t.reserve==0 or not selling()
	var first:=panel(box,LIGHT,12)
	label(first,"1    Grow and move the fruit" if selling() else "Preview    /    Dock closed until Chencho’s grove is restored",18,GREEN,true)
	first.tooltip_text="Farmers harvest and store crates. Cart trips supply the dock. Salespeople talk up the price. Keep reserves for planting or guards."
	var spot:=panel(box,LIGHT,12)
	var rate:int=trade.spot_price()
	label(spot,"2    Quick cash   /   $%d per crate   •   %d of %d sold today"%[rate,trade.spot_today,quota()],18,GREEN,true)
	label(spot,"With no contract loading, the galley pays on delivery. After %d crates the rest wait for export. Daily maximum $%d for regular fruit. After village wages, %s before other costs."%[quota(),rate*quota(),P.dollars(balance())],16,P.INK,false,true)
	var export_box:=panel(box,LIGHT,12)
	var head:=line(export_box)
	label(head,"3    Export contracts   /   Full convoys sail when ready",18,GREEN,true)
	if trade.loading: button(head,"Resume galley",trade.set_loading.bind(0),false,150)
	button(head,"Cable Office   O",story.main.cables.open.bind("board" if trade.loading else "cables"),true,175).disabled=not selling()
	label(export_box,"Choose a source and sign in O. Check which order is loading. The galley can buy surplus crates. Get the full order there fresh and on time for full pay. Miss it and delivered fruit earns only a quarter.",16,P.INK,false,true)
	var orders:Array=trade.open_contracts().duplicate()
	var offers:Array=trade.offers.duplicate()
	offers.sort_custom(func(a,b):
		var left:=maxi(0,int(a.crates)-ready(a))
		var right:=maxi(0,int(b.crates)-ready(b))
		return left<right if left!=right else int(a.price)>int(b.price))
	for c in offers:
		if trade.sign_problem(c.id)!="" or trade.last_sailing(c)<trade.next_sailing() or orders.size()>=3: continue
		if orders.is_empty() and selling() and int(c.price)>rate:
			var missing:=maxi(0,int(c.crates)-ready(c))
			var advice:="Ready to sign" if missing==0 else "Get %d more fresh crates to the pier"%missing
			var arrival:float=trade.next_sailing()+trade.voyage_minutes(trade.port(c.port))-1.
			arrival+=1440.*(ceili(float(c.crates)/trade.hold_size())-1)
			label(export_box,"%s for %s. Earn $%d more per crate than the galley. Earliest payment %s. Keep wages covered until then."%[advice,c.city,int(c.price)-rate,P.when(arrival)],16,GREEN,true,true)
		orders.append(c)
	for c in orders:
		var needed:int=trade.still_needed(c) if c.has("signed") else int(c.crates)
		var cargo:=ready(c)
		var state:="Loading" if trade.loading==c.id else ("Signed" if c.has("signed") else "Offer")
		var goal:="In transit" if needed<=0 else ("%d/%d ready"%[mini(cargo,needed),needed] if trade.next_sailing()<=trade.last_sailing(c) else "Too late")
		var row:=line(export_box)
		label(row,"%s   •   %s\n%s"%[state,c.city,trade.requirement(c)],15,GREEN,true)
		label(row,trade.sum_text(c),15,P.INK,true)
		label(row,goal,15,GREEN if cargo>=needed else RED)
		label(row,"Last ship "+P.when(trade.last_sailing(c)),14,P.PENCIL)
	if not orders.is_empty(): label(export_box,"Ready counts matching pier fruit that will land fresh. Offers assume Puerto Platanera. Each row uses the same stock.",14,P.PENCIL,false,true)

func payroll(box:VBoxContainer) -> void:
	var books:Dictionary=t.summary()
	var league:Node=story.main.company.competition
	if league.active: label(box,"Specialists   •   $%d/day, $%d due. Included in wages due. K for details."%[league.upkeep(),league.due()],16,GREEN,true,true)
	var strip:=line(box,3)
	metric(strip,"Wages paid today",P.dollars(books.wages))
	metric(strip,"Past due",P.dollars(t.owed),RED if t.owed>0 else GREEN)
	metric(strip,"Sales less wages",P.dollars(books.sales-books.wages))
	metric(strip,"Total cash change",P.dollars(books.net))
	var pay:=panel(box,LIGHT,14)
	label(pay,"How wages work",19,GREEN,true)
	label(pay,"Pay day one on hiring, then at day close. Each worker earns $4 plus $2 per job level. Idle workers cost $6. Select a name to release them. After three missed paydays, partner harvests pause and a worker may leave. Clear arrears to recover.",16,P.INK,false,true)
	var cap:int=quota()*trade.spot_price()
	var cost:=daily()
	label(pay,"Can today's crew pay for itself?",19,GREEN,true)
	var estimate:="You need %d galley sales to cover $%d in daily wages."%[ceili(float(cost)/trade.spot_price()),cost] if cost<=cap else "Even a full galley leaves a $%d daily shortfall. Reduce payroll or pursue contracts."%(cost-cap)
	label(pay,estimate+" Galley sales top out at $%d per day. Keep cash for wages until exports land. Cash change also includes supplies, projects and loot."%cap,16,P.INK,false,true)
	var guide:=panel(box,P.FORM,14)
	label(guide,"Where the next dollar helps",19,GREEN,true)
	label(guide,"Trees bear every %s. Add a farmer if ripe fruit waits on trees or crates sit on the ground. Guards protect stock. Check for idle staff after new residents join. Workers train on the job. Changing roles preserves their progress in each trade."%Town.span(t.grow_minutes()),16,P.INK,false,true)
	label(guide,"A farmer takes each donkey cart trip automatically. Buy ships in Fleet to serve more ports. Press M to choose a search for each scout." if story.main.standalone else "Save $100 for Canela to travel faster, expand the field when space runs out, or buy ships in L → Fleet to reach distant buyers. Spend spare cash on dividends in L to boost happiness.",16,P.INK,false,true)
	if story.main.company.s.signed: label(guide,"Capital crew rates shown. San Plátano separately owes $%d from the same cash box. K opens its payroll."%story.main.company.payroll_due(),15,RED,false,true)

func column(gap:int) -> VBoxContainer:
	var node:=VBoxContainer.new()
	node.add_theme_constant_override("separation",gap)
	return node

func line(parent:Control,gap:=8) -> HBoxContainer:
	var node:=HBoxContainer.new()
	node.add_theme_constant_override("separation",gap)
	parent.add_child(node)
	return node

func panel(parent:Control,color:Color,pad:int) -> VBoxContainer:
	var background:=PanelContainer.new()
	background.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	background.add_theme_stylebox_override("panel",P.sheet(color,Color.TRANSPARENT,0,pad,3))
	parent.add_child(background)
	var content:=column(4)
	background.add_child(content)
	return content

func label(parent:Control,text:String,size:int,ink:Color,bold:=false,wrap:=false) -> Label:
	var l:=P.label(text,size,ink,P.typed_bold() if bold else P.typed(),wrap)
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	l.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	parent.add_child(l)
	return l

func metric(parent:Control,title:String,value:String,ink:=GREEN) -> void:
	var cell:=panel(parent,ROW,10)
	cell.add_theme_constant_override("separation",0)
	label(cell,title,14,P.PENCIL)
	label(cell,value,22,ink,true)

func button(parent:Control,text:String,fn:Callable,on:bool,width:float) -> Button:
	var b:=Button.new()
	b.text=text
	b.custom_minimum_size=Vector2(width,38)
	if width==0: b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font",P.typed_bold() if on else P.typed())
	b.add_theme_font_size_override("font_size",15)
	for state in ["normal","hover","pressed","disabled","focus"]:
		var bg:=GREEN if on else LIGHT
		if state=="hover" or state=="pressed": bg=Color("307653") if on else P.FORM
		if state=="disabled": bg=ROW
		b.add_theme_stylebox_override(state,P.sheet(Color.TRANSPARENT if state=="focus" else bg,P.BANANA if state=="focus" else (GREEN if on else P.KRAFT_DARK),2 if state=="focus" else 1,6,4))
		b.add_theme_color_override("font_"+state+"_color",P.PENCIL if state=="disabled" else (LIGHT if on else P.INK))
	b.add_theme_color_override("font_color",LIGHT if on else P.INK)
	b.pressed.connect(action.bind(fn))
	parent.add_child(b)
	return b
