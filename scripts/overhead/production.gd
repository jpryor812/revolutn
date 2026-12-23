extends RefCounted
## Journal view models. Use the dispatcher itself for all upcoming loads.
const Paper=preload("res://scripts/ui/paper.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")

static func action(title,callback,on=false,off=false,tip=""):
	return {"text":title,"do":callback,"on":on,"off":off,"tip":tip}

static func go(g,title):
	return action(title,g.open_tab.bind(title))

static func build(g,id):
	var def=Catalog.get_def(id)
	var rank=g.community.rank("Builder")
	var level=g.community.progress().level
	var lock=""
	if id in g.town.Shops.LIST and level<g.town.Shops.LIST[id][1]: lock="Level %d"%g.town.Shops.LIST[id][1]
	elif rank<def.rank: lock="Builder %d"%def.rank
	var name=("Build " if lock=="" else lock+"   •   ")+def.name+"  $%d"%def.price
	var opt=action(name,g.map_action.bind(id),false,not g.town.plot_owned or lock!="",g.town.stock.format_cost(def.cost)+" • "+def.benefit)
	if id in Catalog.STORAGE and id!="compost": opt.preview=["facility",id]
	return opt

static func policy(t,key):
	t.civic[key]=not t.civic.get(key,true)

static func route(t,key):
	t.civic.routing=key
	t.civic.replant=key=="plant"
	t.auto_cart=true

static func forecast(t):
	var tr=t.trade
	var report=[]
	var loads=[]
	var plan=tr.capacity_plan({},tr.fleet(),report,1,loads)
	var ready=report[0] if report.size() else [0,0,0,0]
	var capacity=0
	for i in tr.boats():
		if tr.in_service(i,tr.next_sailing()) and not tr.afloat(i,tr.next_sailing()): capacity+=tr.hold_size(tr.fleet()[i])
	var demand=0
	var shortfall=0
	for o in tr.open_contracts():
		demand+=tr.still_needed(o)
		shortfall+=plan[o.id].left
	return {"capacity":capacity,"demand":demand,"risk":shortfall,"ready":ready,"plan":plan,"loads":loads}

static func table(headers,rows):
	return {"rates":headers,"data":rows}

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
			deadline=(day-1)*1440.+600.
			quota=mini(need,o.daily-int(sent)%int(o.daily))
			if gap:
				var predicted=o.crates-gap
				deadline=(o.first_day+floori(float(predicted)/o.daily)-1)*1440.+600.
				gap=o.daily-int(predicted)%int(o.daily)
		if need>0 and (last==sail or (o.has("daily") and sail>=((o.first_day-1)*1440.+600.) and sail<=last)):
			due+=maxi(0,quota-int(plan.ships.get(sail,0)))
		if gap: risks.append({"order":o,"gap":gap,"deadline":deadline})
		var outcome="Short %d"%gap if gap else ("At sea" if not need else "On track")
		rows.append([o.city+"  #"+str(o.id),need,int(plan.ships.get(sail,0)),Paper.when(deadline),outcome])
	risks.sort_custom(func(a,b):return a.deadline<b.deadline)
	var title="All signed orders on track"
	var note="%d crates still to ship across %d orders"%[f.demand,orders.size()]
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
		note="Check cargo age, variety and vessel assignments."
		control=action("Review loads",g.open_tab.bind("Manifest"))
		if risk.deadline<sail:
			note="The last sailing has passed. Review this contract."
			control=go(g,"Shipping")
		elif tr.embargo(o,risk.deadline):
			note="The route is closed on the deadline. Look for an earlier departure."
		elif not f.capacity:
			note="No vessel available for the next departure."
		elif not t.auto_cart or t.replanting() or t.civic.get("routing","")=="store":
			note="New harvests are being held back from the pier."
			control=action("Prioritize exports",route.bind(t,"export"))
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
		note="Assign a farmer to pick ripe fruit and carry crates."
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
		control=go(g,"Hiring") if t.civic.get("process_old",true) else action("Enable processing",policy.bind(t,"process_old"))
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
		title="All orders at sea"
		note="Check arrival times and expected payments."
	return {"production_status":title,"detail":note,"control":control,"tone":tone,"orders":rows,"due":due}

static func overview(g,t):
	var tr=t.trade
	var f=forecast(t)
	var stock=t.count("store")
	var cap=t.storage_limit()
	var stages=[0,0,0,0]
	var by_location=[]
	var oldest=INF
	for key in ["store","ship","loose","cart","hands","spoiled"]:
		var counts=[0,0,0,0]
		for x in t.crates_at(key):
			var k=tr.stage(x)
			if k<3:
				var remaining=(tr.shelf_for(x)-tr.age(x))/(t.storage_rate() if key=="store" else 1.)
				oldest=minf(oldest,remaining)
			counts[k]+=1
			stages[k]+=1
		if counts.max()>0 or key in ["store","ship"]:
			by_location.append([{"store":"Storage","ship":"Pier","loose":"Field","cart":"Cart","hands":"Carried","spoiled":"Compost pile"}[key]]+counts)
	by_location.append(["Total"]+stages)
	var crew=t.with_job("farmer").filter(func(p):return p.state!="bonked")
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
			output+=t.yield_next_day(q)
			next_crop=minf(next_crop,t.minutes_left(q))
		staffed+=output
		crew_rows.append([p.name,trees.size(),output,t.haul_capacity(p),t.wage_text(salary(g,t,p))])
	var status=outlook(g,t,f,crew,stages[2])
	var rows=[status]
	rows.append(section("Farm crew","%s per crop   •   +%d%% from happiness"%[duration(t.grow_minutes()),t.productivity()],go(g,"Hiring")))
	if crew_rows:
		crew_rows.append(["Total",tended.size(),staffed,capacity,t.wage_text(crew.reduce(func(n,p):return n+salary(g,t,p),0.))])
		rows.append(table(["Farmer","Trees","Crates / 24h","Carry / trip","Wage / day"],crew_rows))
	var next_text="No active crew" if not crew else "No tended trees"
	if not is_inf(next_crop): next_text="Ready now" if next_crop<=0 else "In "+duration(next_crop)
	rows.append(section("Grove","Next harvest   •   "+next_text,action("Inspect grove",g.map_action.bind("field"))))
	rows.append({"production_flow":[
		["Trees planted","%d / %d"%[plants.size(),t.capacity()],"%d ripe now"%plants.filter(func(q):return q.stage==3).size(),"Planted trees out of available plots."],
		["Next 24 hours",staffed,"Est. harvest (crates)","Potential harvest from trees with an active farmer. Assumes picking on time and room for fruit."],
		["Farmers",crew.size(),"%d trees tended"%tended.size(),"Active farmers only. Unassigned trees can still be harvested by hand."],
		["Storage","%d / %d"%[stock,cap],"Crates stored","Farmers load departing boats from midnight to 10 am. The warehouse holds the rest.",stock>=cap]]})
	if t.forecast()>staffed:
		rows.append({"line":"Additional potential from untended trees","value":"Up to %d crates in 24 h"%(t.forecast()-staffed)})
	var actual=t.civic.get("dispatch",{})
	var shipped="%d shipped"%actual.out if actual.get("day",0)==t.day else "Awaiting departure"
	rows.append({"line":"Today so far   •   Crates","value":"%d picked    /    %s    /    %d galley sales"%[t.civic.get("harvest_today",0),shipped,tr.spot_today]})
	var recent=0
	var prior=0
	for stamp in t.civic.get("pick_times",[]):
		if stamp>tr.now()-1440.: recent+=1
		elif stamp>tr.now()-2880.: prior+=1
	var elapsed=tr.now()-float(t.civic.get("tracking_start",0.))
	var rate=recent*60./clampf(elapsed,1.,1440.)
	var prev=prior/24.
	rows.append(table(["Harvest","Crates","Change","Per hour","Change / h"],[
		["Previous 24 h",prior if elapsed>=2880 else "—","—","%.2f"%prev if elapsed>=2880 else "—","—"],
		["Last 24 h" if elapsed>=1440 else "So far",recent,"%+d"%(recent-prior) if elapsed>=2880 else "—","%.2f"%rate,"%+.2f"%(rate-prev) if elapsed>=2880 else "—"],
		["Next 24 h potential",staffed,"%+d"%(staffed-recent) if elapsed>=1440 else "—","%.2f"%(staffed/24.),"%+.2f"%(staffed/24.-rate) if elapsed>=1440 else "—"]]))
	rows.append(g.main.management.panel.yield_plan(t,f.plan))
	if t.capacity()<t.plots.size():
		rows.append({"row":"Farm   •   %d plots"%t.capacity(),"buttons":[action("Add 4 plots   $%d"%t.expansion_price(),t.expand,false,not t.plot_owned or t.money<t.expansion_price()+t.wages_due(),"Keep enough cash for payroll.")]})
	var choices=[]
	for id in Catalog.STORAGE:
		if t.facility(id) or (id=="ice_hold" and tr.owned.has("ice")): continue
		if id in ["extension","vents","icehouse"] and not t.facility("warehouse"): continue
		if id=="depot" and not t.facility("extension"): continue
		if id=="icehouse" and not t.facility("vents"): continue
		choices.append(build(g,id))
	var cooling="No cooling" if t.storage_rate()==1. else "%d%% slower aging"%roundi(100.*(1.-t.storage_rate()))
	rows.append({"row":"Storage   •   "+cooling+"   /   Loading 12 am – 10 am","buttons":choices})
	var sail=tr.next_sailing()
	var now_pier=t.crates_at("ship").filter(func(x):return tr.stage(x)<2).size()
	var sail_label="Next sailing   •   "+Paper.when(sail)
	rows.append(section(sail_label,"In "+duration(sail-tr.now()),action("Edit manifest",g.open_tab.bind("Manifest"))))
	rows.append({"production_flow":[
		["At pier now",now_pier,"Exportable crates","Fresh and ripe crates. Long voyages may need fresher fruit."],
		["Exportable",f.ready[0],"Est. crates","Includes existing stock and forecast arrivals before departure. Excludes overripe and spoiled crates."],
		["Shipping out",f.ready[1],"Of %d fleet spaces"%f.capacity,"Estimated load after vessel assignments, route rules and freshness checks."],
		["Back in storage",f.ready[2],"Est. crates","At departure minus shipping out. Counts only fresh and ripe crates, including varieties without a matching buyer."]]})
	if status.due:
		rows.append({"band":"%d crates due on this sailing will miss the boat"%status.due,"alert":true})
	if status.orders:
		rows.append(table(["Order","Still to ship","This sailing","Ship by","Forecast"],status.orders))
	if t.civic.get("fleet_due",0)>0: rows.append({"band":"Unpaid fleet costs   •   $%d due at 10 am"%t.civic.fleet_due,"alert":true})
	rows.append(section("Harvest priority","Choose where spare crates go first"))
	var selected="plant" if t.replanting() else t.civic.get("routing","shops")
	var buttons=[]
	var modes={"shops":["Shops first","Keep stock for staffed shops, then send extras to the pier."],"export":["Exports first","Ship for signed orders first. Shops can use overripe fruit."],"plant":["Replant","Plant spare crates until all plots are full."],"store":["Hold in storage","Pause automatic deliveries from the grove to the pier."]}
	for key in modes:
		buttons.append(action(modes[key][0],route.bind(t,key),selected==key,false,modes[key][1]))
	rows.append({"buttons":buttons})
	var mode_note=modes.get(selected,modes.shops)[1]
	if selected=="plant" and not t.replanting(): mode_note="No open plots. Shops get priority until space opens."
	if not t.auto_cart: mode_note="Automatic hauling off. Select a priority to resume."
	rows.append({"say":mode_note,"color":Paper.INK})
	var food=maxi(0,t.civic.get("ration",0)-t.civic.get("meals",0))
	rows.append({"row":"Crates   •   %d for meals still needed   /   %d requested by shops   /   Reserve target %d"%[food,t.Shops.wanted(t),t.reserve],"buttons":[action("− Reserve",t.set_reserve.bind(t.reserve-1),false,t.reserve<=0,"Release one crate from the reserve target."),action("+ Reserve",t.set_reserve.bind(t.reserve+1),false,t.reserve>=mini(20,cap),"Keep one more crate for planting or ammunition.")]})
	rows.append(section("Fruit on hand","First spoilage in "+duration(oldest)+" if unmoved" if not is_inf(oldest) else "No perishable stock"))
	rows.append(table(["Location","Fresh","Ripe","Overripe","Spoiled"],by_location))
	rows.append({"line":"Base ages   •   Cooling and varieties extend shelf life","value":"Fresh 0–24h   /   Ripe 24–48h   /   Overripe 48–72h"})
	rows.append(section("Automatic actions","Select to switch on or off"))
	buttons=[]
	for pair in [["process_old","Process aging fruit","Use overripe crates in staffed food shops."],["auto_compost","Auto compost","Spend four spoiled crates to fertilize up to eight trees."],["sell_extra","Galley sales","Sell surplus pier stock for immediate cash, up to four crates daily."]]:
		if pair[0]=="auto_compost" and not t.facility("compost"): continue
		var on=t.civic.get(pair[0],true)
		buttons.append(action(pair[1]+("   On" if on else "   Off"),policy.bind(t,pair[0]),on,false,pair[2]))
	rows.append({"buttons":buttons})
	if t.facility("compost"):
		rows.append({"row":"%d fertilized trees   •   4 spoiled crates → up to 8 trees   /   +15%% for 24h"%plants.filter(func(q):return q.get("fed_until",0)>tr.now()).size(),"buttons":[action("Fertilize",t.fertilize,false,stages[3]<4)]})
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
		var n=loadout.take.size() if batches else 0
		summary.append([label,loadout.order.city if batches else status,"%d/%d"%[n,tr.hold_size(kind)],Paper.when(loadout.arrive) if batches else "—","$%d"%tr.hull_cost(i,sail),"$%d"%loadout.get("fuel",0)])
		var work=[action("Auto",tr.assign_load.bind(i,0),rule.is_empty()),action("Hold",tr.assign_load.bind(i,-1),rule.get("id",0)==-1)]
		for o in tr.open_contracts():
			if tr.still_needed(o)<=0 or (kind=="schooner" and tr.tier(o.port)>0): continue
			work.append(action("%s #%d"%[o.city,o.id],tr.assign_load.bind(i,o.id),rule.get("id")==o.id,rest or away))
		var choice=tr.contract(int(rule.get("id",0)))
		if choice.get("state","")=="open" and tr.still_needed(choice)>0:
			var limit=mini(tr.hold_size(kind),mini(tr.still_needed(choice),choice.get("daily",choice.crates)))
			var qty=mini(limit,int(rule.amount)) if rule.amount else limit
			work.append(action("−1",tr.assign_load.bind(i,choice.id,qty-1,rule.fast),false,qty<=1))
			work.append(action("%d  +1"%qty,tr.assign_load.bind(i,choice.id,qty+1,rule.fast),false,qty>=limit))
			if kind=="coaster" and tr.voyage_minutes(tr.port(choice.port),true,kind)>1440:
				work.append(action("Express $20",tr.assign_load.bind(i,choice.id,qty,not rule.fast),rule.fast))
		var wake=tr.docked_until(i)
		var warming=wake>tr.now() and wake<1e9
		work.append(action("Ready "+Paper.when(wake) if warming else "Reactivate • 24h" if wake>=1e9 else "Mothball",tr.toggle_layup.bind(i),false,warming or tr.afloat(i,tr.now())))
		rows.append({"row":label+"   /   "+("Automatic" if not rule else "Hold at pier" if rule.id<0 else "Reserved for #"+str(rule.id)),"buttons":work})
	rows.insert(1,table(["Vessel","Route","Load","Arrival","Daily","Fuel + rush"],summary))
	return rows
