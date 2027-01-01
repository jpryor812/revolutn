extends RefCounted
const Exchange=preload("res://scripts/estate/exchange.gd")
## Journal view models. Use the dispatcher itself for all upcoming loads.
const Paper=preload("res://scripts/ui/paper.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")

static func action(title,callback,on=false,off=false,tip="",preview=[]):
	return {"text":title,"do":callback,"on":on,"off":off,"tip":tip,"preview":preview}

static func compare(opt,request):
	opt.preview=request
	return opt

static func go(g,title):
	return action(title,g.open_tab.bind(title))

static func build(g,id):
	var def=Catalog.get_def(id)
	if g.town.civic.get("profession_perks",{}).has("builder") and def.get("price",0)>0:
		def=def.duplicate(true)
		def.price=roundi(def.price*.9)
	var rank=g.community.rank("Builder")
	var level=g.community.progress().level
	var lock=""
	if id in g.town.Shops.LIST and level<g.town.Shops.LIST[id][1]: lock="Level %d"%g.town.Shops.LIST[id][1]
	elif rank<def.get("rank",0): lock="Builder %d"%def.rank
	var name=("Build " if lock=="" else lock+"   •   ")+def.name+("  $%d"%def.price if def.get("price",0) else "")
	var opt=action(name,g.map_action.bind(id),false,not g.town.plot_owned or lock!="",g.town.stock.format_cost(def.cost)+(" • "+def.benefit if def.get("benefit","") else ""))
	if id in Catalog.STORAGE: opt.preview=["facility",id]
	if id in g.town.Shops.LIST: opt.preview=["shop",id]
	return opt

static func policy(t,key):
	t.civic[key]=not t.civic.get(key,true)

static func route(t,key):
	t.civic.routing=key
	t.civic.replant=key=="plant"
	t.auto_cart=true

static func forecast(t,days=1):
	var tr=t.trade
	var report=[]
	var loads=[]
	var plan=tr.capacity_plan({},tr.fleet(),report,days,loads)
	var ready=report[0] if report.size() else [0,0,0,0]
	var capacity=0
	for i in tr.boats():
		if tr.in_service(i,tr.next_sailing()) and not tr.afloat(i,tr.next_sailing()): capacity+=tr.hold_size(tr.fleet()[i])
	var demand=0
	var shortfall=0
	for o in tr.open_contracts():
		demand+=tr.still_needed(o)
		shortfall+=plan[o.id].left
	return {"report":report,"capacity":capacity,"demand":demand,"risk":shortfall,"ready":ready,"plan":plan,"loads":loads}

static func table(headers,rows,tips={}):
	return {"rates":headers,"data":rows,"tips":tips}

static func exact(at):
	if not is_finite(float(at)) or at<0: return "Paused"
	var stamp=ceili(at)
	var hour=(stamp/60)%24
	return "Day %d, %d:%02d %s"%[1+stamp/1440,1+(hour+11)%12,stamp%60,"am" if hour<12 else "pm"]

static func pending(tr,id):
	return tr.receipts.any(func(v):return v.contract==id)

static func farm_totals(t,sites):
	var rows=[]
	var total=[0,0,0,0,0]
	var arrivals={}
	for lot in Freight.forecast(t,t.trade.now()+1440.,true):
		arrivals[lot.origin]=int(arrivals.get(lot.origin,0))+int(lot.n)
	for key in sites:
		var v=sites[key]
		var row=[v.trees,Freight.District.daily(t,v),int(v.get("grown",0)),int(v.get("received",0)),arrivals.get(key,0)]
		for j in row.size(): total[j]+=row[j]
		rows.append([v.name]+row)
	rows.append(["Total"]+total)
	return table(["Partner","Trees","Max / day","Grown","Received","Potential 24 h"],rows,{"Max / day":"Mature trees at district rates, before warehouse and route limits.","Grown":"Cumulative fruit harvested while this farm worked for you.","Received":"Cumulative fruit delivered to headquarters, including fruit gifts. Supplies use separate inventory.","Potential 24 h":"Route forecast with room to unload. Full headquarters storage and ambushes can delay delivery."})

static func salary(g,t,p):
	if p.get("special",false):
		var league=g.main.company.competition
		if league.active:
			for hero in league.s.heroes:
				if hero.get("uid","")==p.id: return league.salary(hero)
	return t.wage_exact(p)

static func duration(minutes):
	var n=maxi(0,ceili(minutes))
	return "%dh %02dm"%[n/60,n%60] if n>=60 else "%d min"%n

static func section(title,detail="",control={}):
	return {"production_title":title,"detail":detail,"control":control}

static func outlook(g,t,f,crew,old):
	var tr=t.trade
	var sail=tr.next_sailing()
	var orders=tr.open_contracts()
	orders.sort_custom(func(a,b):return tr.last_sailing(a)<tr.last_sailing(b))
	var risks=[]
	var due=0
	var rows=[]
	for o in orders:
		var plan=f.plan[o.id]
		var need=tr.still_needed(o)
		var last=tr.last_sailing(o)
		var deadline=last
		var quota=need
		var gap=plan.left
		if o.has("daily") and need>0:
			# Identify the first missed installment, even if later loads also fail.
			var sent=o.crates-need
			var day=o.first_day+floori(float(sent)/o.daily)
			deadline=(day-1)*1440.
			quota=mini(need,o.daily-int(sent)%int(o.daily))
			if gap:
				var predicted=o.crates-gap
				deadline=(o.first_day+floori(float(predicted)/o.daily)-1)*1440.
				gap=o.daily-int(predicted)%int(o.daily)
		if need>0 and (last==sail or (o.has("daily") and sail>=((o.first_day-1)*1440.) and sail<=last)):
			due+=maxi(0,quota-int(plan.ships.get(sail,0)))
		if gap: risks.append({"order":o,"gap":gap,"deadline":deadline})
		var outcome="Short %d"%gap if gap else (("On land" if pending(tr,o.id) else "At sea") if not need else "On track")
		rows.append([o.city+"  #"+str(o.id),need,int(plan.ships.get(sail,0)),Paper.when(deadline),outcome])
	risks.sort_custom(func(a,b):return a.deadline<b.deadline)
	var title="All signed orders on track"
	var note="%d crates still to ship across %d orders"%[f.demand,orders.size()]
	if orders.size()==1: note="%d still to ship to %s"%[f.demand,orders[0].city]
	var control=action("Review orders",g.open_tab.bind("Shipping"))
	var tone="ok"
	if not t.plot_owned:
		title="Meet Remedios in the plaza"
		note="Start the village mission to take over the grove."
		control=go(g,"Missions")
		tone="info"
	elif risks:
		var risk=risks[0]
		var o=risk.order
		title="%s   •   %d %s short by %s"%[o.city,risk.gap,"crate" if risk.gap==1 else "crates",Paper.when(risk.deadline)]
		tone="risk"
		note="Open Details on the order to check timing, cargo and fleet options."
		control=action("Review orders",g.open_tab.bind("Shipping"))
		if risk.deadline<sail:
			note="The last sailing has passed. Review this contract."
			control=go(g,"Shipping")
		elif tr.embargo(o,risk.deadline):
			note="The route is closed on the deadline. Look for an earlier departure."
		elif not f.capacity:
			note="No vessel available for the next departure."
		elif not t.auto_cart or t.replanting() or t.civic.get("routing","")=="store":
			note="New harvests are being held back from the pier."
			control=compare(action("Prioritize exports",route.bind(t,"export")),["routing","export"])
		elif crew.is_empty() and f.ready[0]<tr.still_needed(o):
			note="No active farmers to pick and haul fruit."
			control=action("Assign farmers",g.open_tab.bind("Hiring"))
		elif f.ready[1]==f.capacity:
			note="Next sailing full. Review which orders get space."
		elif not f.ready[0]:
			note="No crates expected at the pier. Check harvest timing and reserves."
			control=action("Inspect grove",g.map_action.bind("field"))
		if risks.size()>1: title+="   •   +%d more at risk"%(risks.size()-1)
	elif crew.is_empty():
		title="No farmers working"
		note="Hire a farmer to pick ripe fruit and take the cart to the dock." if t.civic.has("estate") else "Assign a farmer to pick ripe fruit and another to drive."
		control=action("Assign farmers",g.open_tab.bind("Hiring"))
		tone="info"
	elif t.count("store")>=t.storage_limit():
		title="Storage full"
		note="Use stored crates or make room for the next harvest."
		var upgrade="depot" if t.facility("extension") else "extension" if t.facility("warehouse") else "warehouse"
		if t.storage_limit()<120:
			control=build(g,upgrade)
			if control.off: control=go(g,"Skills")
		tone="warn"
	elif old:
		title="%d overripe crates   •   Local use only"%old
		note="Staff a food shop to use aging fruit." if t.civic.get("process_old",true) else "Enable processing to use overripe fruit in shops."
		control=go(g,"Hiring") if t.civic.get("process_old",true) else compare(action("Enable processing",policy.bind(t,"process_old")),["policy","process_old"])
		tone="warn"
	elif not t.civic.get("shipping",false):
		title="Prepare for your first export"
		note=g.current() if g.current()!="" else "Follow the village missions to open shipping."
		control=go(g,"Missions")
		tone="info"
	elif orders.is_empty():
		title="No signed orders"
		note="Review buyers and prices before committing your harvest."
		control=action("Find orders",g.open_tab.bind("Shipping"))
		tone="info"
	elif not f.demand:
		title="Awaiting customer receipt" if tr.receipts else "All orders at sea"
		note="Check arrival times and expected payments."
	return {"production_status":title,"detail":note,"control":control,"tone":tone,"orders":rows,"due":due}

static func overview(g,t):
	var tr=t.trade
	var f=forecast(t,g.main.management.panel.DAYS_SHOWN)
	var stock=t.storage_used()
	var cap=t.storage_limit()
	var stages=[0,0,0,0]
	var by_location=[]
	var oldest=INF
	for key in ["store","ship","loose","cart","rig","hands","spoiled"]:
		var counts=[0,0,0,0]
		for x in t.crates_at(key):
			var k=tr.stage(x)
			if k<3:
				var remaining=(tr.shelf_for(x)-tr.age(x))/(t.storage_rate() if key in ["store","ship"] else 1.)
				oldest=minf(oldest,remaining)
			counts[k]+=1
			stages[k]+=1
		if counts.max()>0 or key in ["store","ship"]:
			by_location.append([{"store":"Storage","ship":"Pier","loose":"Field","cart":"Cart","rig":"Freight","hands":"Carried","spoiled":"Compost pile"}[key]]+counts)
	by_location.append(["Total"]+stages)
	var crew=t.field_farmers()
	var capacity=0
	for p in crew: capacity+=t.haul_capacity(p)
	var staffed=0
	var plants=t.plants()
	var tended=t.minded_plants().filter(func(q):return t.person(q.minder).get("state","")!="bonked")
	var crew_rows=[]
	var next_crop=INF
	for p in crew:
		var trees=tended.filter(func(q):return q.minder==p.id)
		var output=0
		for q in trees:
			output+=t.yield_next_day(q,1440.-t.minute)
			next_crop=minf(next_crop,t.minutes_left(q))
		staffed+=output
		crew_rows.append([p.name,trees.size(),output,t.haul_capacity(p),t.wage_text(salary(g,t,p))])
	var status=outlook(g,t,f,crew,stages[2])
	var rows=[status]
	var next=tr.next_sailing()
	var invoices=0
	var payment=INF
	for o in tr.open_contracts():
		var fit=f.plan[o.id]
		if fit.left or fit.eta<=0: continue
		if fit.eta<payment:
			payment=fit.eta
			invoices=0
		if fit.eta==payment:
			var gross=roundi(o.crates*Exchange.expected(t,o)/100.) if Exchange.ranged(o) else tr.total(o)
			invoices+=gross-o.get("paid",0)
	var picked=int(t.civic.get("harvest_today",0))
	var today=picked+staffed
	var panel=g.main.management.panel
	var book=panel.yield_plan(t,f.plan,f.report)
	var today_book=book.balance[0]
	var tomorrow_book=book.balance[1]
	var blocked=today_book.blocked+today_book.waiting
	var tomorrow_stop=tomorrow_book.blocked+tomorrow_book.waiting
	if blocked or tomorrow_stop or stock>=cap:
		var d=today_book if blocked or stock>=cap else tomorrow_book
		var when="today" if blocked or stock>=cap else "tomorrow"
		var impacts=[]
		if d.blocked: impacts.append("%d unpicked"%d.blocked)
		if d.waiting: impacts.append("%d partner crates held back"%d.waiting)
		var change="warehouse" if not t.facility("warehouse") else ("extension" if not t.facility("extension") else ("depot" if not t.facility("depot") else "rack"))
		var upgrade=build(g,change)
		var warning={"production_status":"Storage full %s   •   %d spaces"%[when,cap],
			"tone":"warn","control":upgrade,
			"detail":(" • ".join(impacts)+". Add storage or free space." if impacts else "No free space now. Loading can free space before the next crop.")}
		if status.production_status=="Storage full":
			status.merge(warning,true)
		else: rows.append(warning)
	if tr.charter():
		rows=export_steps(g,t)+panel.SupplyBook.capacity(panel)+panel.SupplyBook.forecast(panel)
		if cap and stock>=cap: rows.append({"band":"Warehouse full • expand storage or dispatch an order","alert":true})
	else: rows.append(book)
	rows.append(section("Shipping","Full orders sail the day after signing" if t.civic.has("estate") else "Full convoys leave when ready",go(g,"Shipping")))
	if status.orders: rows.append(table(["Order","Still to ship","This sailing","Ship by","Forecast"],status.orders))
	rows.append({"line":"Next payment   •   "+Paper.when(payment) if invoices else "Next payment","value":"Est. $%d gross"%invoices if invoices else "No full delivery forecast"})
	rows.append({"line":"In transit","value":"%d at sea   /   %d awaiting payment"%[t.count("sea"),t.count("transit")]})
	var price=t.yield_price()
	rows.append(section("Harvest • %d per tree"%t.yield_size(),"General plots %d / %d"%[t.general_capacity(),t.Industrial.GENERAL_LIMIT],action("Increase yield   $%d"%price,t.upgrade_yield,false,not t.plot_owned or t.money<price+t.wages_due(),"Leave enough for payroll.",["yield",0]) if price>0 else {}))
	var farms=Freight.active(t)
	if farms:
		rows.append(section("Partner crops","Vehicles share space with supplies",go(g,"Logistics")))
		rows.append(farm_totals(t,farms))
	rows.append(section("Farm crew","%s per crop   •   +%d%% from happiness"%[duration(t.grow_minutes()),t.productivity()],go(g,"Hiring")))
	if crew_rows:
		crew_rows.append(["Total",tended.size(),staffed,capacity,t.wage_text(crew.reduce(func(n,p):return n+salary(g,t,p),0.))])
		rows.append(table(["Farmer","Trees","Potential left","Carry / trip","Wage / day"],crew_rows))
	var next_text="No active crew" if not crew else "No tended trees"
	if not is_inf(next_crop): next_text="Ready now" if next_crop<=0 else "In "+duration(next_crop)
	rows.append(section("Grove","Next harvest   •   "+next_text,action("Inspect grove",g.map_action.bind("field"))))
	rows.append({"line":"%d / %d trees planted   •   %d ripe"%[plants.size(),t.capacity(),plants.filter(func(q):return q.stage==3).size()],"value":"%d of %d trees tended"%[tended.size(),plants.size()]})
	var manual=0
	for q in plants:
		if q not in tended: manual+=t.yield_next_day(q,1440.-t.minute)
	if manual:
		rows.append({"line":"Untended trees • extra by hand","value":"Up to %d crates today"%manual})
	var actual=t.civic.get("dispatch",{})
	var shipped="%d shipped"%actual.out if actual.get("day",0)==t.day else "Awaiting departure"
	rows.append({"line":"Today so far   •   Crates","value":"%d picked    /    %s    /    %d galley sales"%[t.civic.get("harvest_today",0),shipped,tr.spot_today]})
	var midnight=(t.day-1)*1440.
	var yesterday=0
	for stamp in t.civic.get("pick_times",[]):
		if stamp>=midnight-1440. and stamp<midnight: yesterday+=1
	var full_day=float(t.civic.get("tracking_start",0.))<=midnight-1440.
	rows.append(table(["Harvest","Crates","Per hour","vs. yesterday"],[
		["Yesterday",yesterday if full_day else "—","%.2f"%(yesterday/24.) if full_day else "—","—"],
		["Today so far",picked,"%.2f"%(picked*60./maxf(1.,t.minute)),"—"],
		["Today • before storage limits",today,"%.2f"%(today/24.),"%+d crates  /  %+.2f per hour"%[today-yesterday,(today-yesterday)/24.] if full_day else "—"]]))

	if t.expansion_price()>0:
		rows.append({"row":"Farm   •   %d plots"%t.capacity(),"buttons":[action("Add 4 plots   $%d"%t.expansion_price(),t.expand,false,not t.plot_owned or t.money<t.expansion_price()+t.wages_due(),"Keep enough cash for payroll.",["expand",0])]})
	var field_rows=rows
	rows=[]
	var choices=[]
	for id in Catalog.STORAGE:
		if id=="ice_hold" and tr.owned.has("ice"): continue
		if id=="industrial" and not t.facility("icehouse"): continue
		if id in ["rack","vents","icehouse"] and not t.storage_limit(): continue
		if id=="icehouse" and not t.facility("vents"): continue
		choices.append(build(g,id))
	var cooling="No cooling" if t.storage_rate()==1. else "%d%% slower aging"%roundi(100.*(1.-t.storage_rate()))
	rows.append({"row":"Storage   •   "+cooling+"   /   Staged fruit still occupies space","buttons":choices})
	var storage_rows=rows
	rows=[]
	rows.append(section("Loading","%d fleet spaces   •   %d at pier"%[f.capacity,t.count("ship")],action("View manifest",g.open_tab.bind("Manifest"))))
	if status.due and not tr.charter():
		rows.append({"band":"%d crates due on this sailing will miss the boat"%status.due,"alert":true})
	if t.civic.get("fleet_due",0)>0: rows.append({"band":("Unpaid fleet costs   •   $%d due at day close" if t.civic.has("estate") else "Unpaid fleet costs   •   $%d due at 11:59 pm")%t.civic.fleet_due,"alert":true})
	rows.append(section("Harvest priority","Choose where spare crates go first"))
	var selected="plant" if t.replanting() else t.civic.get("routing","shops")
	var buttons=[]
	var modes={"shops":["Shops first","Keep stock for staffed shops, then send extras to the pier."],"export":["Exports first","Ship for signed orders first. Shops can use overripe fruit."],"plant":["Replant","Plant spare crates until all plots are full."],"store":["Hold in storage","Pause automatic deliveries from the grove to the pier."]}
	for key in modes:
		buttons.append(compare(action(modes[key][0],route.bind(t,key),selected==key,false,modes[key][1]),["routing",key]))
	rows.append({"buttons":buttons})
	var mode_note=modes.get(selected,modes.shops)[1]
	if selected=="plant" and not t.replanting(): mode_note="No open plots. Shops get priority until space opens."
	if not t.auto_cart: mode_note="Automatic hauling off. Select a priority to resume."
	rows.append({"say":mode_note,"color":Paper.INK})
	var food=maxi(0,t.civic.get("ration",0)-t.civic.get("meals",0))
	rows.append({"row":"Crates   •   %d for meals still needed   /   %d requested by shops   /   Reserve target %d"%[food,t.Shops.wanted(t),t.reserve],"buttons":[compare(action("− Reserve",t.set_reserve.bind(t.reserve-1),false,t.reserve<=0,"Release one crate from the reserve target."),["reserve",t.reserve-1]),compare(action("+ Reserve",t.set_reserve.bind(t.reserve+1),false,t.reserve>=mini(20,cap),"Keep one more crate for planting or ammunition."),["reserve",t.reserve+1])]})
	rows=field_rows+rows+storage_rows
	rows.append({"say":panel.freshness_note(t),"size":12})
	rows.append(section("Fruit on hand","First spoilage in "+duration(oldest)+" if unmoved" if not is_inf(oldest) else "No perishable stock"))
	rows.append(table(["Location","Fresh","Ripe","Overripe","Spoiled"],by_location))
	rows.append({"line":"Base ages   •   Cooling and varieties extend shelf life","value":"Fresh 0–24h   /   Ripe 24–48h   /   Overripe 48–72h"})
	rows.append(section("Automatic actions","Select to switch on or off"))
	buttons=[]
	for pair in [["process_old","Process aging fruit","Use overripe crates in staffed food shops."],["auto_compost","Auto compost","Spend four spoiled crates to fertilize up to eight trees."],["sell_extra","Galley sales","Sell surplus pier stock for immediate cash, up to four crates daily."]]:
		if pair[0]=="auto_compost" and not t.facility("compost"): continue
		var on=t.civic.get(pair[0],true)
		buttons.append(compare(action(pair[1]+("   On" if on else "   Off"),policy.bind(t,pair[0]),on,false,pair[2]),["policy",pair[0]]))
	rows.append({"buttons":buttons})
	if t.facility("compost"):
		rows.append({"row":"%d fertilized trees   •   4 spoiled crates → up to 8 trees   /   +15%% for 24h"%plants.filter(func(q):return q.get("fed_until",0)>tr.now()).size(),"buttons":[action("Fertilize",t.fertilize,false,stages[3]<4,"",["fertilize",0])]})
	rows.append(section("Local businesses","Today   •   8 am – 8 pm",go(g,"Ledger")))
	var business=[]
	var available=[]
	for id in t.Shops.LIST:
		var def=t.Shops.LIST[id]
		if not t.civic.get("shops",{}).has(id):
			available.append(build(g,id))
			continue
		var staff=t.with_job(id)
		var sales=t.civic.get("shop_sales",{}).get(id,{})
		if sales.get("day",0)!=t.day: sales={}
		var wage=salary(g,t,staff[0]) if staff else 0.
		var gross=sales.get("income",0)
		var spend=wage+sales.get("fine",0)
		business.append([def[0],staff[0].name+" • L%d"%t.level(staff[0],id) if staff else "Unstaffed","%d/%d"%[sales.get("sales",0),t.Shops.visitors(t,id)],sales.get("used",0),"$%d"%gross,t.wage_text(spend),t.wage_text(gross-spend)])
	if business:
		rows.append(table(["Business","Staff","Visits","Crates","Sales","Costs","Net"],business))
		rows.append({"line":"Visits served / expected","value":"Net = sales − daily wage − fines"})
	else: rows.append({"say":"Build a shop and assign a seller in Hiring to earn local sales."})
	if available:
		available.sort_custom(func(a,b):return not a.off and b.off)
		rows.append({"buttons":available})
	return rows

static func manifest(t,f):
	var tr=t.trade
	var sail=tr.next_sailing()
	var rows=[{"band":"Manifest   /   "+Paper.when(sail)+"   •   $%d daily fleet costs"%tr.daily_cost(sail)}]
	if t.civic.get("fleet_due",0)>0: rows.append({"band":"Unpaid operating costs   /   $%d due next sailing"%t.civic.fleet_due})
	var cargo=[]
	for v in tr.voyages+tr.receipts:
		var o=tr.contract(v.contract)
		var stage="At sea • #%d"%(int(v.hull)+1) if v.get("hull",-1)>=0 else ("Rail" if o.has("inland") else "At port")
		cargo.append(["#%d • %s"%[v.contract,v.city],stage,v.good,exact(v.arrive) if v.get("hull",-1)>=0 else "Unloaded",exact(v.get("receipt",v.arrive))])
	if cargo:
		rows.append({"band":"Cargo already shipped"})
		rows.append(table(["Customer","Now","Crates","Gateway","Last receipt"],cargo,{"Gateway":"Your vessel can depart again when it unloads at this port.","Last receipt":"Last booked customer date for this load. An order pays when all loads arrive."}))
	var summary=[]
	for i in tr.boats():
		var kind=tr.fleet()[i]
		var label="#%d  %s"%[i+1,kind.capitalize()]
		var rule=tr.orders_for(i)
		var batches=f.loads.filter(func(x):return x.hull==i)
		var loadout=batches.front() if batches else {}
		var rest=not tr.in_service(i,sail)
		var away=tr.afloat(i,sail)
		var status="At sea" if away else "Mothballed" if rest else "Docked"
		var n=batches.reduce(func(total,b):return total+b.take.size(),0)
		summary.append([label,tr.port(loadout.order.port).city if batches else status,"%d/%d"%[n,tr.hold_size(kind)],exact(loadout.arrive) if batches else "—","$%d"%tr.hull_cost(i,sail),"$%d"%loadout.get("fuel",0)])
		var work=[compare(action("Auto",tr.assign_load.bind(i,0),rule.is_empty()),["manifest",i,0]),compare(action("Hold",tr.assign_load.bind(i,-1),rule.get("id",0)==-1),["manifest",i,-1])]
		for o in tr.open_contracts():
			if tr.still_needed(o)<=0 or not tr.can_serve(kind,o): continue
			work.append(compare(action("%s #%d"%[o.city,o.id],tr.assign_load.bind(i,o.id),rule.get("id")==o.id,rest or away),["manifest",i,o.id]))
		var choice=tr.contract(int(rule.get("id",0)))
		if choice.get("state","")=="open" and tr.still_needed(choice)>0:
			var limit=mini(tr.hold_size(kind),mini(tr.still_needed(choice),choice.get("daily",choice.crates)))
			var qty=mini(limit,int(rule.amount)) if rule.amount else limit
			work.append(compare(action("−1",tr.assign_load.bind(i,choice.id,qty-1,rule.fast),false,qty<=1),["manifest",i,choice.id,qty-1,rule.fast]))
			work.append(compare(action("%d  +1"%qty,tr.assign_load.bind(i,choice.id,qty+1,rule.fast),false,qty>=limit),["manifest",i,choice.id,qty+1,rule.fast]))
			if kind=="coaster" and tr.voyage_minutes(tr.port(choice.port),true,kind)>1440:
				work.append(compare(action("Express $20",tr.assign_load.bind(i,choice.id,qty,not rule.fast),rule.fast),["manifest",i,choice.id,qty,not rule.fast]))
		var wake=tr.docked_until(i)
		var warming=wake>tr.now() and wake<1e9
		work.append(compare(action("Ready "+Paper.when(wake) if warming else "Reactivate • 24h" if wake>=1e9 else "Mothball",tr.toggle_layup.bind(i),false,warming or tr.afloat(i,tr.now())),["layup",i]))
		rows.append({"row":label+"   /   "+("Automatic" if not rule else "Hold at pier" if rule.id<0 else "Reserved for #"+str(rule.id)),"buttons":work})
	rows.insert(1,table(["Vessel","Route","Load","Arrival","Daily","Fuel + rush"],summary))
	return rows

const Freight=preload("res://scripts/town/freight.gd")
static func export_steps(g,t,in_build:=false):
	var rows=[]
	var step=Freight.instruction(t)
	if not step: return [section("Export route ready","Warehouse → dock",go(g,"Shipping"))]
	rows.append({"band":"First export   /   "+step,"alert":true})
	if not t.storage_limit():
		rows.append({"buttons":[build(g,"warehouse")] if in_build else [build(g,"warehouse"),go(g,"Production")]})
		var needed=[]
		for key in Catalog.get_def("warehouse").cost:
			var n=maxi(0,Catalog.get_def("warehouse").cost[key]-(t.stock.count(key) if t.stock else 0))
			if n: needed.append(action("Buy %d %s   $%d"%[n,key,t.material_bill(key,n)],t.buy_material.bind(key,n),false,not t.stock or not t.can_pay(t.material_bill(key,n))))
		if needed: rows.append({"buttons":needed})
	elif not Freight.home_cart(t) and not Freight.has_home_driver(t):
		var cost=Freight.price(t,"small")
		rows.append({"buttons":[action("Buy donkey cart   $%d"%cost,Freight.buy_cart.bind(t),false,not t.can_pay(cost),"16 crates per trip • starts on Warehouse → Dock"),go(g,"Logistics")]})
	else:
		var buttons=[]
		for id in Freight.routes(t):
			var r=Freight.routes(t)[id]
			if not Freight.domestic(r) or r.driver!="" or Freight.automatic(t,r): continue
			for p in t.field_farmers():
				if p.carrying or p.state in ["bonked","driving"]: continue
				buttons.append(action("Drive • "+p.name,Freight.assign.bind(t,id,p.id),false,t.field_farmers().size()<=1))
				if buttons.size()==2: break
			break
		buttons.append(go(g,"Hiring"))
		rows.append({"buttons":buttons})
	return rows

# Shared by the council card and the freight yard. A pact can earn
# money before a route exists, but neither cash nor crops teleport.
static func partner_road(t,key):
	var site=t.civic.estates.get(key,{})
	if not site or site.get("inactive",false): return []
	var link=Freight.road_quote(t,key)
	var paid=int(site.get("paid_out",0))
	var held=int(site.get("funded",0))-paid
	var rows=[{"line":"Village share   •   %d%% of exports"%site.get("share_pct",0),
		"value":"$%d held   •   $%d delivered"%[held,paid],
		"tip":"The ledger reserves this share at sale. A vehicle carries it on the next departure. The village receives it on arrival, even if no fruit is ready."}]
	if not Freight.road_open(t,key):
		rows.append(section("Home → "+site.name,"%d m   •   Payments and fruit await a road"%link.meters,
			action("Build road   $%d"%link.cost,Freight.build_road.bind(t,key),false,t.money<link.cost,"$50 plus $25 per 100 metres, rounded up")))
		return rows
	var service=Freight.service(t,key)
	if not service:
		var cost=Freight.price(t,"small")
		rows.append(section("Road open   •   %d m"%link.meters,"Use a vehicle in Logistics or buy a dedicated cart",
			action("Buy & route cart   $%d"%cost,Freight.buy.bind(t,"small",key),false,t.money<cost,"A new donkey cart carries payments out and up to 16 crates home. Any available farmer drives.")))
	else:
		var status="%d crates received"%site.get("received",0)
		if not service.any(func(id):return Freight.driver_for(t,t.civic.routes[id])):
			if service.any(func(id):return Freight.automatic(t,t.civic.routes[id])):
				status="Waiting for a free farmer • Settlement → Hiring"
			else: status="Needs a driver in Logistics"
		elif not t.storage_limit(): status="Build home storage for fruit"
		elif not t.storage_free(): status="Home storage full"
		rows.append({"line":"Road open   •   %d m   •   "%link.meters+", ".join(service),"value":status})
	return rows

static func logistics(g,t):
	var sites=Freight.active(t)
	var modern=t.civic.get("charter",false)
	var rows=[section("Freight yard","Cash $%d  •  Home space %d"%[t.money,t.storage_free()],go(g,"Hiring"))]
	if t.civic.has("estate"): rows=[]
	elif modern:
		rows.append_array(export_steps(g,t))
		rows.append({"say":"Donkey carts use any available farmer automatically. Assign drivers for larger vehicles. Drivers keep their tree growth bonuses." if t.civic.has("estate") else "Your yard includes a donkey stable. Buy a vehicle, select the dock or partner stops and assign one farmer. Drivers leave field work while on the route."})
		if t.civic.get("freight_ammo",0)>0:
			rows.append(section("Mountain deliveries","Ready at the yard",action("Collect %d rounds"%t.civic.freight_ammo,Freight.District.claim_ammo.bind(g,t))))
	if not sites and not t.civic.has("estate"):
		rows.append({"say":"Press M to find a council, then open Republic → Villages to earn a route." if t.civic.has("estate") else "Finish the fishing village rescue to open your first partner route."})
		if not modern and not Freight.routes(t): return rows
	var data=[]
	for key in sites:
		var v=sites[key]
		data.append([v.name,v.trees,"%d / %d"%[Freight.count(v.stock),v.capacity],t.trade.sailing_date(v.next),"%d m"%roundi(2.*Freight.map().meters(t,"",key))])
	if data:
		rows.append(table(["Warehouse","Trees","Slots used","Next crop","Round trip"],data,{"Round trip":"Road distance through the junctions and crossings used by each wagon.","Slots used":"Fruit and material gifts waiting for collection."}))
		rows.append(farm_totals(t,sites))
	for key in sites:
		var v=sites[key]
		rows.append(section(v.name,"Loyalty %d  •  Defense %d / %d"%[v.get("loyalty",75),v.defense,mini(12,2+int(t.day/4)+int(v.trees/8))],action("+3 defense $100",Freight.Safety.reinforce.bind(t,v),false,t.money<100 or v.defense>=12,"",["defense",key])))
		if v.has("district"):
			rows.append({"say":Freight.District.benefit(v)+"   •   %d collected"%v.get("collected",0)})
		if t.civic.has("estate"):
			rows.append_array(partner_road(t,key))
			if not Freight.road_open(t,key): continue
		var speed=Freight.road_speed(t,key)
		var next=Freight.ROADS.find(speed)+1
		var link=t.civic.get("track",{}).get(key,{})
		var fare=100 if link else Freight.Track.quote(t,key).cost
		var connected=not Freight.Track.path(t,key).is_empty()
		var rail="Rail connected" if connected else (("Repair $200" if link.get("broken",false) else "Check upstream line") if link else "Lay rail $%d"%fare)
		if not link and v.get("rail_owner",0)>0 and v.get("public",false):
			var fee=ceili(.25*fare)
			var owner=preload("res://scripts/town/us_network.gd").FIRMS[int(v.rail_owner)]
			rows.append(section(owner+" line","One-time access • no asset credit",compare(action("Lease $%d"%fee,Freight.Track.lease.bind(t,key),false,t.money<fee),["lease",key])))
		if connected and link.owner!=0: rail="Leased rail"
		var road="Road ×%.2f"%speed
		if next>0 and next<4: road+=" → ×%.2f  $%d"%[Freight.ROADS[next],200*(next+1)]
		rows.append({"buttons":[compare(action(road,Freight.road.bind(t,key),false,next==0 or next>=4 or t.money<200*(next+1)),["road",key]),compare(action(rail,Freight.connect_site.bind(t,key),connected,connected or t.money<fare or (not link.is_empty() and not link.get("broken",false)),"$12 per metre from the nearest connected junction"),["rail",key]) ]})
		var field="%d / %d trees • "%[v.trees,v.get("plots",4)]
		for crop in v.get("rows",[]): field+="%s × %d %s  "%[crop.strain,crop.n,"ready "+t.trade.sailing_date(crop.ready) if crop.ready>t.trade.now() else ""]
		rows.append({"line":field,"value":"%d crates/day at maturity"%Freight.District.daily(t,v)})
		rows.append({"buttons":[compare(action("+4 plots $200",Freight.improve.bind(t,key,"plots"),false,v.get("plots",4)>=32 or t.money<200),["estate",key,"plots"]),compare(action("+80 storage $160",Freight.improve.bind(t,key,"storage"),false,t.money<160),["estate",key,"storage"]),action(v.get("select","Gros Michel")+" ›",Freight.select_fruit.bind(t,key)),compare(action("Plant 4 $50",Freight.improve.bind(t,key,"plant"),false,t.money<50 or v.trees>=v.get("plots",4),"First harvest after 6h"),["estate",key,"plant"]),compare(action("Replace oldest $50",Freight.improve.bind(t,key,"replace"),false,t.money<50,"Remove the first row and wait 6h for the new trees."),["estate",key,"replace"])]})
	for k in t.civic.get("track",{}):
		if sites.has(k) or not t.civic.track[k].get("broken",false) or not t.civic.estates.get(k,{}).get("public",false): continue
		rows.append(section("Transit line • "+t.civic.estates[k].name,"No local pickups",compare(action("Repair $200",Freight.connect_site.bind(t,k),false,t.money<200),["rail",k])))
	if not t.civic.has("estate"): rows.append(section("Vehicles","A driver can serve one route at a time"))
	for kind in Freight.RIGS:
		var s=Freight.RIGS[kind] if modern else Freight.LEGACY[kind]
		var cost=Freight.price(t,kind)
		var reason=""
		if kind=="train" and not (modern and Freight.has(t,"station")) and not sites.keys().any(func(k):return not Freight.Track.path(t,k).is_empty()): reason="Connect a station first"
		elif modern and kind=="truck" and not Freight.has(t,"garage"): reason="Build a garage first"
		elif not sites and (not modern or kind=="pack"): reason="Partner required"
		elif kind=="pack" and not sites.keys().any(func(k):return Freight.road_open(t,k)): reason="Build a partner road first"
		if t.civic.has("estate"):
			var opt=compare(action("Buy "+s[0],Freight.buy.bind(t,kind),false,t.money<cost or reason!="",reason),["vehicle",kind])
			rows.append({"vehicle":kind,"spec":s,"control":opt,"reason":reason,"cost":cost})
			continue
		var detail="%d crates  •  $%d/day + farmer wage"%[s[3],s[2]]
		if reason: detail+="  •  "+reason
		rows.append(section(s[0],detail,compare(action("Buy $%d"%cost,Freight.buy.bind(t,kind),false,t.money<cost or reason!="",reason),["vehicle",kind])))
	if modern:
		rows.append({"band":"Roads and equipment"})
		for key in Freight.PROJECTS:
			var spec=Freight.PROJECTS[key]
			var reason=Freight.project_problem(t,key)
			var label=spec[0]+"   •   "+spec[3]
			if Freight.has(t,key):
				rows.append({"line":label,"value":"In service"})
				continue
			var parts=[]
			for material in spec[2]: parts.append("%d %s"%[spec[2][material],"metal" if material=="scrap_metal" else material])
			if reason: parts.append(reason)
			var opt=action("Build $%d"%spec[1],Freight.project.bind(t,key),false,reason!="",reason)
			rows.append({"project":spec[0],"requirements":", ".join(parts),"control":opt,"tip":spec[3]} if t.civic.has("estate") else section(label,", ".join(parts),opt))
	for id in Freight.routes(t):
		var r=Freight.routes(t)[id]
		var driver=Freight.driver_for(t,r)
		var auto_crew=Freight.automatic(t,r)
		var buttons=[]
		var note="Hire a farmer or wait until their hands are free."
		if driver:
			var home=r.step>=r.stops.size()
			var place="Home" if home else "Dock" if Freight.domestic(r) else sites.get(r.stops[int(r.step)],{}).get("name","Skipped stop")
			note="%s • %s"%[place,t.trade.sailing_date(r.next)] if is_finite(r.next) else "Paused"
			if home and r.cargo and t.storage_free()==0 and r.next<=t.trade.now(): note="Waiting for home storage"
			if r.has("paused") or driver.state=="bonked" or driver.has("away"): note="Paused"
			if not is_finite(Freight.cycle(t,r)): note="Paused • dock closed" if Freight.domestic(r) else "Paused • rail line interrupted"
			elif Freight.domestic(r) and r.next<0: note="At warehouse • awaiting a load for a signed order"
			elif r.next<0: note="Ready for next departure"
			if r.get("charter",false) and t.money<0: note="Paused • cover unpaid expenses"
			if r.has("threat"): note="Ambush • respond by "+t.trade.sailing_date(r.threat.until)
			if not r.cargo and not Freight.domestic(r) and not Freight.operational(t,r): note="No active stops • choose another partner"
			if auto_crew: note="Auto   •   "+(driver.name+"   •   " if r.driver else "")+note
			else: buttons.append(compare(action("Release "+driver.name,Freight.assign.bind(t,id,""),false,r.step>0 or not r.cargo.is_empty()),["driver",id,""]))
		elif not auto_crew:
			for p in t.field_farmers():
				if p.carrying: continue
				var trial=r.duplicate()
				trial.driver=p.id
				var minutes=Freight.cycle(t,trial)
				if not is_finite(minutes): continue
				var hint="Up to %d crates/day. Driver keeps their harvest bonus."%floori(1440./minutes*Freight.capacity(r))
				buttons.append(compare(action(p.name+" • L%d"%t.level(p,"farmer"),Freight.assign.bind(t,id,p.id),false,false,hint),["driver",id,p.id]))
		rows.append(section("%s  •  %s  •  %d aboard"%[id,Freight.RIGS[r.kind][0],Freight.count(r.cargo)],note))
		var order=["Home"]
		for k in r.stops: order.append("Dock" if k==Freight.DOCK else sites.get(k,{}).get("name","Inactive stop"))
		order.append("Home")
		var time=Freight.cycle(t,r)
		var active=driver and not r.has("paused") and not r.has("threat") and driver.state!="bonked" and not driver.has("away") and is_finite(time) and Freight.operational(t,r) and (not r.get("charter",false) or t.money>=0)
		var per_day=floori(1440./time*Freight.capacity(r)) if active and time>0 else 0
		rows.append({"line":" → ".join(order),"value":"%.1f trips/day"%(1440./time) if is_finite(time) and time>0 else "Line blocked","tip":"The full cycle includes every leg and the return to headquarters."})
		rows.append({"line":"Up to %d slots/day   •   %d crates delivered"%[per_day,r.get("delivered",0)],"value":"%d lost loads"%r.get("lost",0),"tip":"Capacity × trips per day. Paused rigs have no current throughput."})
		if t.civic.has("estate") and not Freight.domestic(r):
			rows.append({"line":"Village payments delivered","value":"$%d"%r.get("payments",0)})
		if r.cargo:
			var cargo={}
			for lot in r.cargo:
				var title=lot.get("strain",str(lot.get("goods","")).capitalize())
				cargo[title]=cargo.get(title,0)+lot.n
			var labels=[]
			for name in cargo: labels.append("%s × %d"%[name,cargo[name]])
			rows.append({"say":"Aboard   •   "+"   /   ".join(labels)})
		rows.append({"say":"%d capacity  •  $%d/day upkeep  •  "%[Freight.capacity(r),Freight.upkeep(r)]+("Automatic driver" if auto_crew else "Driver "+driver.name+" "+t.wage_text(t.wage_exact(driver))+"/day" if driver else "Choose one farmer")})
		if buttons: rows.append({"buttons":buttons})
		if r.step==0 and not r.cargo:
			var stops=[]
			if r.get("charter",false):
				var locked=r.kind=="train" and not Freight.has(t,"station")
				stops.append(action("Harbor station required" if locked else "Warehouse → Dock",Freight.set_stops.bind(t,id,[Freight.DOCK]),Freight.domestic(r),locked or Freight.domestic(r),"Replaces partner collection. Uses packed stock above your reserve."))
			for k in sites:
				if not Freight.road_open(t,k): continue
				var idx=r.stops.find(k)
				stops.append(compare(action(("%d. "%(idx+1) if idx>=0 else "+ ")+sites[k].name,Freight.toggle_stop.bind(t,id,k),idx>=0,(idx>=0 and r.stops.size()==1) or (idx<0 and r.kind=="train" and not Freight.Track.path(t,k)),"Click stops in visiting order. Editing restarts the trip."),["stop",id,k]))
				if stops.size()==3:
					rows.append({"buttons":stops})
					stops=[]
			for k in r.stops:
				if k!=Freight.DOCK and not sites.has(k) and r.stops.size()>1: stops.append(compare(action("Remove inactive stop",Freight.toggle_stop.bind(t,id,k)),["stop",id,k]))
			if stops: rows.append({"buttons":stops})
			var controls=[compare(action("Optimize stops",Freight.optimize.bind(t,id),false,r.stops.size()<2),["optimize",id]),compare(action("Retire • no refund",Freight.retire.bind(t,id),false,r.driver!="","Release driver first"),["retire",id])]
			if r.kind=="train" and not r.get("charter",false): controls.append(compare(action("+150 car $5000",Freight.add_car.bind(t,id),false,r.cars>=4 or t.money<5000),["car",id]))
			rows.append({"buttons":controls})
		else: rows.append({"say":"Edit the route after unloading."})
		if Freight.domestic(r): continue
		if r.has("threat"):
			rows.append(section("Ambush • "+t.trade.sailing_date(r.threat.until),"Escort responds at deadline" if r.get("escort",false) else "Entire cargo at risk",action("Rescue $30",Freight.Safety.resolve.bind(t,r,"rescue"),false,t.money<30)))
			rows.append({"buttons":[action("Accept loss",Freight.Safety.resolve.bind(t,r,"abandon"))]})
		else:
			rows.append({"buttons":[action("Release escort" if r.get("escort",false) else "Hire escort $6/day",Freight.Safety.provision.bind(t,r),r.get("escort",false),not r.get("escort",false) and t.money<6)]})
	return rows
