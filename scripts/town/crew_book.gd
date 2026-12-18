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
	var cost:=0
	for p in t.hired(): cost+=t.wage(p)
	return cost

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
				"farmer": amount+=t.tree_capacity(person)
				"shipper": amount+=t.carry_capacity(person)
				"logger": amount+=int(t.data().work.lumber_yield)
				"guard": aim+=t.guard_accuracy(person)
		wages.append("$%d"%cost)
		var output:=""
		var tip:=""
		match job:
			"farmer":
				output="%d trees"%amount
				tip="Combined tree capacity. Actual harvest depends on planted and mature trees."
			"shipper":
				output="%d crate%s"%[amount,"" if amount==1 else "s"]
				tip="Combined carrying capacity for one trip each, before cart limits."
			"logger":
				output="%d wood"%amount
				tip="Wood per %d working hours."%(t.data().work.lumber_minutes/60)
			"guard":
				output="%d%% avg"%roundi(100.*aim/people.size()) if people.size()>0 else "—"
				tip="Average aim within 25 m. These guards add %d defense."%people.reduce(func(n,p):return n+int(t.level(p,"guard")),0)
			"botanist":
				var pts:=0
				for b in people: pts+=t.level(b,"botanist")
				output="%d research"%pts
				tip="Research points each morning for the banana lab (L → Lab)."
			"recruiter":
				output="%d pts"%story.main.campaign.community.rate()
				tip="Effective daily radio points, including specialist bonuses. Maximum 3. Broadcasts pause during raids."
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
	if not t.plot_owned: return ["Start with Doña Remedios","Talk to her in the plaza with E. Keep money for the field and two guards. Later, banana sales fund wages, a donkey and farm upgrades."]
	if not story.has("raid_1"):
		if guards<2: return ["First defense   •   %d / 2 guards"%guards,"Choose Guard for Lupe and Beto. Each draws one collector away from you. Wait until after the raid to expand payroll."]
		return ["Defense staffed   •   %d guards"%guards,"Close this book and defend the road. Afterwards, speak to Don Chencho to open trade. Save the first two crates for planting."]
	if not selling():
		if not quests.heard("chencho"): return ["Unlock sales   •   Speak to Don Chencho","Press E beside him to accept the grove request. You need two new trees and two specific farmers before Captain Hale buys fruit."]
		if quests.planted()<2: return ["Restore the grove   •   %d / 2 planted"%quests.planted(),"Hold E at a ripe tree, then at a green circle. Plant both crates to unlock farmer jobs."]
		var missing:=PackedStringArray()
		for id in quests.FARMERS:
			if not quests.farming(id): missing.append(t.person(id).name)
		if missing.size()>0: return ["Unlock sales   •   Assign Farmer","Choose Farmer for "+" and ".join(missing)+". The dock opens when both tasks are done."]
		if t.plants().size()>=4: return ["Grove ready","Return to town for Chencho to open trading. Keep a shipper on duty for the next harvest."]
		return ["Restore the grove   •   %d / 2 planted"%quests.planted(),"Carry each crate to a green circle and hold E. Or reserve stored crates in L for farmers to plant. A shipper brings loose crates into storage."]
	if t.alarm: return ["Raid in progress","Workers take cover until the all clear. Keep two guards on duty to protect the harvest."]
	if t.with_job("farmer").is_empty(): return ["Start harvesting","Hire one farmer to cut ripe fruit. You can also hold E at a green check. One mature tree produces a crate every four hours."]
	if t.with_job("shipper").is_empty() and quests.farming("tomas") and quests.farming("chencho"):
		return ["First sale   •   Switch Tomás to Shipper","Keep Don Chencho farming and your guards on duty. Tomás will carry surplus to the dock for $%d a crate. No cart needed."%trade.spot_price()]
	if t.with_job("shipper").is_empty(): return ["Move fruit to the dock","Assign one shipper. You can also carry a crate to the dock with E. A cart is optional. Stored fruit earns nothing."]
	if t.civic.get("briefed",false) and guards<2:
		return ["Staff the village   •   %d / 2 guards"%guards,"Keep a farmer and a shipper. Assign two guards to protect the grove, then open Shipping in L."]
	if not t.auto_cart: return ["Delivery paused","Open Sales & profit and turn automatic delivery on to move surplus crates to the pier."]
	if t.reserve>0 and t.count("store")<=t.reserve: return ["Holding %d crates in reserve"%t.reserve,"Only surplus leaves the warehouse. Lower the reserve in Sales & profit to sell sooner, or keep it for planting and guards."]
	if trade.loading!=0:
		var c:Dictionary=trade.contract(trade.loading)
		if not c.is_empty():
			var n:int=trade.still_needed(c)
			if n==0: return ["%s   •   Order in transit"%c.city,"Enough fruit is on the way. Check arrival in O. Choose Resume galley in Sales & profit to sell new deliveries for cash."]
			return ["%s   •   %d more needed"%[c.city,n],"Galley sales pause during loading. Last useful sailing %s. See Sales & profit for cargo and payout."%P.when(trade.last_sailing(c))]
	if t.with_job("shipper").size()>2 and t.count("loose")==0:
		return ["Review delivery costs","Nico and Nena can handle deliveries. If the ground stays clear, switch a spare shipper to an uncovered job or click their name to release them."]
	if trade.spot_today>=quota(): return ["Galley full   •   Use the pier stock","Extra crates wait at the pier. Open Sales & profit to compare contracts before the fruit spoils."]
	if balance()<=0: return ["Galley sales alone leave %s after daily wages"%P.dollars(balance()),"Use Sales & profit to compare export orders. Hire another worker only when ripe fruit or loose crates keep piling up."]
	return ["Ready to sell   •   %d galley sales left today"%(quota()-trade.spot_today),"Shippers deliver surplus automatically. Sell for quick cash or check Sales & profit for higher prices and later payouts."]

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
	if not quests.done("alcazar") and not quests._house_ready() and quests.bill()>0:
		var cost:int=quests.bill()
		return "Family cottage  •  Hale sells the missing supplies for $%d. %s"%[cost,"Covered after wages." if available>=cost else "$%d still needed."%(cost-available)]
	if not story.main.company.s.horse: return "Next goal  •  Save $%d after wages to buy Canela from Remedios and travel faster."%Town.price("donkey")
	if t.capacity()<48: return "When the grove fills up, spend $%d in L to expand the field."%t.expansion_price()
	return "Use profit to reach more buyers with shipping upgrades in O, or share it through dividends in L."

func job_block(p:Dictionary,job:String) -> String:
	if p.state=="driving": return "Wait for the cart"
	if job=="recruiter" and p.job!=job and t.with_job(job).size()>=t.civic.get("radios",0): return "Build another radio tower"
	if job=="farmer" and not selling() and t.plants().size()<4: return "Plant two new trees first"
	var fee:int=t.level(p,job)*Town.price("wage")
	if not p.hired and fee>t.money: return "Need $%d to hire"%fee
	return ""

func roster(box:VBoxContainer) -> void:
	label(box,notice if notice!="" else "Click a job to hire or switch. First day paid now. Click a green job to idle, or a name for details.",16,P.INK,false,true)
	var jobs:=["farmer","shipper","guard"]
	if story.lumber_open() or t.with_job("logger").size()>0: jobs.append("logger")
	if t.civic.get("radios",0)>0 or t.with_job("recruiter").size()>0: jobs.append("recruiter")
	if story.lab_open() or t.with_job("botanist").size()>0: jobs.append("botanist")
	var roles:={"botanist":"Per morning","recruiter":"Per day","farmer":"Tree limit","shipper":"Per trip","guard":"Within 25 m","logger":"Per %d hours"%(t.data().work.lumber_minutes/60)}
	var header:=line(box,6)
	label(header,"RESIDENT   /   CURRENT JOB",14,P.PENCIL,true)
	var width:=clampf((float(spec().width)-290.)/jobs.size(),100.,188.)
	for job in jobs:
		var title:=label(header,"%s  ·  %d\n%s"%[Town.JOB_NAMES[job],t.with_job(job).size(),roles[job]],15,GREEN,true)
		title.custom_minimum_size.x=width
		title.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var rows:=column(4)
	box.add_child(rows)
	for p in t.present():
		var row:=line(rows,6)
		var role:String=Town.JOB_NAMES[p.job] if p.hired and p.job!="idle" else ("Idle" if p.hired else "Available")
		var name:=button(row,p.name+"   ›   "+role,inspect.bind(p.id),false,0)
		name.alignment=HORIZONTAL_ALIGNMENT_LEFT
		name.tooltip_text="View work, guard posts and dismissal"
		for job in jobs:
			var level:int=t.level(p,job)
			var fee:int=level*Town.price("wage")
			var chosen:bool=p.hired and p.job==job
			var mark:="✓ " if chosen else ("★ " if p.talent==job else "")
			var words:="%s%s\nLv %d   $%d/day"%[mark,t.job_output(p,job),level,fee]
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
	label(box,"★ Natural talent      ✓ Assigned      Gold = suggested job      •      Idle workers still earn $1/day.",15,P.PENCIL)
	var preview_box:=panel(box,ROW,10)
	heading=label(preview_box,"",16,GREEN,true)
	detail=label(preview_box,"",15,P.INK,false,true)
	detail.custom_minimum_size.y=42
	reset_hint()
	if not story.lumber_open(): label(box,"Lumberjacks unlock in Chapter 2. Select a guard’s name to assign a tower.",15,P.PENCIL)

func recommended(p:Dictionary,job:String) -> bool:
	if not t.plot_owned: return false
	if not story.has("raid_1"):
		return job=="guard" and p.id in ["lupe","beto"] and t.with_job("guard").size()<2
	if not selling(): return job=="farmer" and p.id in ["chencho","tomas"] and t.plants().size()>=4
	if t.with_job("farmer").is_empty(): return job=="farmer" and p.id=="chencho"
	return job=="shipper" and p.id=="tomas" and t.with_job("shipper").is_empty()

func preview_job(title:String,text:String) -> void:
	if is_instance_valid(heading):
		heading.text=title
		detail.text=text

func reset_hint() -> void:
	preview_job("Compare a job   •   Point at a job to preview its cost","Farmers cut fruit. Shippers sell it. The galley pays up to $%d/day. After village wages that leaves %s. Use Sales & profit for bigger orders and Payroll to plan upgrades."%[quota()*trade.spot_price(),P.dollars(balance())])

func person(box:VBoxContainer) -> void:
	var p:Dictionary=t.person(selected)
	if p.is_empty(): return
	var card:=panel(box,LIGHT,14)
	label(card,p.name+"   /   "+story._talent(p),21,GREEN,true)
	label(card,p.about,16,P.INK,false,true)
	if p.hired: label(card,story._doing(p).capitalize()+"   •   $%d/day"%t.wage(p),17,P.PENCIL)
	for spot in story._job_buttons(p): label(card,spot.text+"    "+story._job_tip(p,spot.job),16,P.INK,false,true)
	if t.civic.get("radios",0)>0:
		label(card,"Recruiter %d    "%t.level(p,"recruiter")+story._job_tip(p,"recruiter"),16,P.INK,false,true)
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
	first.tooltip_text="Farmers harvest ripe trees. Shippers collect crates and walk surplus to the dock or drive a cart. Keep reserves for planting or guards."
	var spot:=panel(box,LIGHT,12)
	var rate:int=trade.spot_price()
	label(spot,"2    Quick cash   /   $%d per crate   •   %d of %d sold today"%[rate,trade.spot_today,quota()],18,GREEN,true)
	label(spot,"With no contract loading, the galley pays on delivery. After %d crates the rest wait for export. Daily maximum $%d for regular fruit. After village wages, %s before other costs."%[quota(),rate*quota(),P.dollars(balance())],16,P.INK,false,true)
	var export_box:=panel(box,LIGHT,12)
	var head:=line(export_box)
	label(head,"3    Export contracts   /   Ships leave at 6 pm",18,GREEN,true)
	if trade.loading: button(head,"Resume galley",trade.set_loading.bind(0),false,150)
	button(head,"Cable Office   O",story.main.cables.open.bind("board" if trade.loading else "cables"),true,175).disabled=not selling()
	label(export_box,"Choose a source and sign in O. Check which order is loading. Galley sales pause. Get the full order there fresh and on time for full pay. Miss it and delivered fruit earns only a quarter.",16,P.INK,false,true)
	var orders:Array=trade.open_contracts().duplicate()
	var offers:Array=trade.offers.duplicate()
	offers.sort_custom(func(a,b):
		var left:=maxi(0,int(a.crates)-ready(a))
		var right:=maxi(0,int(b.crates)-ready(b))
		return left<right if left!=right else int(a.price)>int(b.price))
	for c in offers:
		if trade.last_sailing(c)<trade.next_sailing() or orders.size()>=3: continue
		if orders.is_empty() and selling() and int(c.price)>rate:
			var missing:=maxi(0,int(c.crates)-ready(c))
			var advice:="Ready to sign" if missing==0 else "Get %d more fresh crates to the pier"%missing
			var arrival:float=trade.next_sailing()+trade.voyage_minutes(trade.port(c.port))
			arrival+=1440.*(ceili(float(c.crates)/trade.hold_size())-1)
			label(export_box,"%s for %s. Earn $%d more per crate than the galley. Earliest payment %s. Keep wages covered until then."%[advice,c.city,int(c.price)-rate,P.when(arrival)],16,GREEN,true,true)
		orders.append(c)
	for c in orders:
		var needed:int=trade.still_needed(c) if c.has("signed") else int(c.crates)
		var cargo:=ready(c)
		var state:="Loading" if trade.loading==c.id else ("Signed" if c.has("signed") else "Offer")
		var goal:="In transit" if needed<=0 else ("%d/%d ready"%[mini(cargo,needed),needed] if trade.next_sailing()<=trade.last_sailing(c) else "Too late")
		var row:=line(export_box)
		label(row,"%s   •   %s"%[state,c.city],15,GREEN,true)
		label(row,"%d × $%d = $%d"%[c.crates,c.price,c.crates*c.price],15,P.INK,true)
		label(row,goal,15,GREEN if cargo>=needed else RED)
		label(row,"Last ship "+P.when(trade.last_sailing(c)),14,P.PENCIL)
	if not orders.is_empty(): label(export_box,"Ready counts matching pier fruit that will land fresh. Offers assume Puerto Platanera. Each row uses the same stock.",14,P.PENCIL,false,true)

func payroll(box:VBoxContainer) -> void:
	var books:Dictionary=t.summary()
	var league:Node=story.main.company.competition
	if league.active: label(box,"Specialists and satellite villages   •   $%d/day, $%d due. Included in wages due. K → Heroes for details."%[league.upkeep(),league.due()],16,GREEN,true,true)
	var strip:=line(box,3)
	metric(strip,"Wages paid today",P.dollars(books.wages))
	metric(strip,"Past due",P.dollars(t.owed),RED if t.owed>0 else GREEN)
	metric(strip,"Sales less wages",P.dollars(books.sales-books.wages))
	metric(strip,"Total cash change",P.dollars(books.net))
	var pay:=panel(box,LIGHT,14)
	label(pay,"How wages work",19,GREEN,true)
	label(pay,"Hiring pays the first day immediately. From tomorrow, wages come out at 6 pm. Each job level costs $1 a day. Switching jobs changes the rate. Idling still costs $1. Select a name to release a worker. Unpaid wages carry over and cost 20 happiness.",16,P.INK,false,true)
	var cap:int=quota()*trade.spot_price()
	var cost:=daily()
	label(pay,"Can today's crew pay for itself?",19,GREEN,true)
	var estimate:="You need %d galley sales to cover $%d in daily wages."%[ceili(float(cost)/trade.spot_price()),cost] if cost<=cap else "Even a full galley leaves a $%d daily shortfall. Reduce payroll or pursue contracts."%(cost-cap)
	label(pay,estimate+" Galley sales top out at $%d per day. Keep cash for wages until exports land. Cash change also includes supplies, projects and loot."%cap,16,P.INK,false,true)
	var guide:=panel(box,P.FORM,14)
	label(guide,"Where the next dollar helps",19,GREEN,true)
	label(guide,"Farmers cover %d of %d trees. Add a farmer if ripe fruit waits on trees, or a shipper if crates sit on the ground. Guards protect stock. Check for idle staff after Nico and Nena join. Four work actions raise skill until level 5."%[t.plants_minded(),t.plants().size()],16,P.INK,false,true)
	label(guide,"Save $12 for Canela to travel faster, $30 for a larger field when space runs out, or buy shipping upgrades in O to reach distant buyers. Spend spare cash on dividends in L to boost happiness.",16,P.INK,false,true)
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
