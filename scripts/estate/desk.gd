extends RefCounted
## Use the Business Journal's existing rows, purchasing actions and controls.
const P = preload("res://scripts/overhead/production.gd")
const Councils = preload("res://scripts/town/councils.gd")
const Pipeline = preload("res://scripts/estate/pipeline.gd")
var game
var page = "Today"

func show(tab):
	page = tab
	game.m.management.panel.scroll.scroll_vertical = 0

func rows():
	var m = game.m
	var t = game.t
	var league = game.league
	var s = game.state
	var nav = []
	for tab in ["Today","Scouts","Partners","Watch","Accounts"]:
		nav.append(P.action(tab,show.bind(tab),tab==page))
	var items = [{"buttons":nav}]
	match page:
		"Today": today(items,m,t,s)
		"Scouts": scouts(items,m,t,league,s)
		"Partners": partners(items,m,t,league,s)
		"Watch": watch(items,m,t,s)
		"Accounts": accounts(items,m,t,s)
	return items

func today(items,m,t,s):
	var g = m.campaign
	var idle = m.management.speed==0
	var speed = "Resume" if idle else "Pause"
	var night = m.town_world.raid.active or m.day.warned
	items.append({"band":"DAY %d    /    %s"%[t.day,"Planning paused" if idle else "Village operations"]})
	items.append({"line":"Available cash   •   $%d"%t.money,"value":"Payroll due   $%d"%(t.wages_due()+game.league.due())})
	if s.closed:
		items.append({"line":"Day %d   •   Cash change"%s.closed,"value":"$%+d"%s.net})
	elif t.plants().size()<16:
		items.append({"say":"Field purchased for $100. Farmers will replant the two empty plots."})
	else:
		items.append({"say":"Grove restored   •   16 trees produce 64 crates per day before farmer bonuses."})
	items.append({"buttons":[P.action(speed,m.management.set_speed.bind(1 if idle else 0)),P.action("Stop" if m.day.waiting else game.fast_target().name,m.day.toggle_sim,false,m.town_world.raid.active or m.management.building),P.action("On foot   Tab",m.management.leave)]})
	items.append({"band":"NIGHT WATCH    /    "+game.forecast(),"alert":night})
	items.append({"row":"Protect the flag with %d guards. A larger force attacks every third night."%t.with_job("guard").size(),"buttons":[P.action("Prepare defenses",show.bind("Watch")),P.action("Scout reports" if s.sent==t.day else "Send a scout",show.bind("Scouts")),P.action("Research lab",g.open_tab.bind("Lab"))]})
	items.append({"band":"SUPPLY CHAIN    /    %d open orders"%t.trade.open_contracts().size()})
	var assigned = t.Freight.routes(t).values().filter(func(r):return r.driver!="").size()
	var fleet = t.trade.boats()
	var capacity = t.storage_limit()
	var stops = [
		["GROVE","%d trees"%t.plants().size(),not t.field_farmers(),"Production   •   %d min per crate"%t.grow_minutes(),P.go(g,"Production")],
		["WAREHOUSE","%d / %d"%[t.storage_used(),capacity],t.storage_free()==0,"Capacity in use, including staged crates. %d inside the warehouse."%t.count("store"),P.go(g,"Production")],
		["TRANSPORT","%d drivers"%assigned if assigned!=1 else "1 driver",not t.Freight.has_home_driver(t),"Logistics   •   Assign a farmer to a dock cart.",P.go(g,"Logistics")],
		["DOCK","%d staged"%t.count("ship"),false,"Shipping   •   Sign contracts for the next departure.",P.go(g,"Shipping")],
		["FLEET","%d at sea"%t.trade.voyages.size(),fleet==0,"Manifest   •   Check voyages and receipts.",P.go(g,"Manifest")]]
	items.append({"custom":pipeline.bind(stops),"stages":stops})
	items.append({"say":"%.1f crates/day before storage and transport limits   •   Select a stage to manage it."%t.daily_potential(),"size":12})
	if t.Freight.instruction(t)!="":
		items.append_array(P.export_steps(g,t))
	else:
		items.append({"say":game.hint()})
		items.append({"buttons":[P.go(g,"Shipping"),P.action("Competitive bids",g.open_tab.bind("Sealed bids")),P.go(g,"Ledger")]})
	items.append({"say":"M   Village desk     /     L   Journal     /     Space   Pause     /     T   Advance","size":12})
	if s.history: items.append({"line":s.history[0][0],"value":s.history[0][1]})

func pipeline(activate,stops):
	return Pipeline.new().setup(activate,stops)

func accounts(items,m,t,s):
	var g = m.campaign
	items.append({"band":"DAILY ACCOUNTS    /    Settlement at 11:59 pm"})
	items.append({"say":"Running costs include wages, upkeep and materials. Cash change also includes construction, borrowing and other investments."})
	var history = []
	for d in range(t.day,maxi(0,t.day-7),-1):
		var ledger = t.summary(d)
		history.append(["Today" if d==t.day else "Day %d"%d,"$%d"%ledger.earned,"$%d"%ledger.running,"$%d"%ledger.invested,"%+d"%ledger.net])
	items.append({"headers":["Day","Receipts","Running","Invested","Net ($)"],"rows":history})
	items.append({"buttons":[P.go(g,"Ledger"),P.go(g,"Manifest"),P.go(g,"Office")]})
	items.append({"band":"RESEARCH    /    "+str(game.league.Lab.state(game.league.s).target)})
	if not t.facility("research_bench"):
		items.append({"say":"Build a research bench, then assign a botanist in Hiring."})
		items.append({"buttons":[P.build(g,"research_bench")]})
	items.append({"buttons":[P.action("Research lab",g.open_tab.bind("Lab")),P.go(g,"Hiring")]})
	items.append({"band":"INDEPENDENCE    /    %d of 25 marks"%game.league.race.count(0)})
	var report = game.league.race.finances(0)
	items.append({"line":"Business value    $%d / $1,000,000"%report.value,"value":"Free cash    $%d / $100,000"%report.cash})
	items.append({"buttons":[P.go(g,"Competition"),P.go(g,"Revolution")]})

func scouts(items,m,t,league,s):
	var fee = game.PATROL_COST
	items.append({"band":"SCOUT OFFICE    /    One trip per day"})
	items.append({"say":"A local guide costs $%d and returns in %d hours. Send them early enough to return before the watch."%[fee,game.SCOUT_HOURS]})
	if s.scout:
		items.append({"line":s.news,"value":"Due "+league.ui.when(s.scout.due)})
		items.append({"buttons":[P.action("Stop" if m.day.waiting else "Advance to report",m.day.toggle_sim)]})
	else:
		if s.news: items.append({"say":s.news})
		if s.sent==t.day: items.append({"say":"Your guide is resting. The next trip opens tomorrow."})
		elif not game.can_send(): items.append({"say":"Too late to depart today." if t.money>=fee else "Need $%d for a guide."%fee})
		for kind in ["Village","Specialist"]:
			var count = game.options(kind).size()
			items.append({"row":("Find a new supply partner" if kind=="Village" else "Meet a candidate and pitch your company")+"   •   %d left"%count,"buttons":[P.action("Find "+kind.to_lower()+"    $%d"%fee,game.send.bind(kind),false,not game.can_send() or count==0)]})
	items.append({"band":"OPEN NEGOTIATIONS"})
	items.append({"buttons":[P.action("Partners",show.bind("Partners")),P.go(m.campaign,"Specialists"),P.go(m.campaign,"Competition")]})
	for h in league.s.heroes:
		if league.open(h):
			items.append({"line":h.name+"   •   "+h.role,"value":"Closes "+league.ui.when(league.closes(h))})
	for q in league.s.get("envoys",[]):
		if q.outcome=="":
			var v = league.s.villages[int(q.index)]
			items.append({"line":league.firm(q.firm)+"   •   "+(v.name if v.seen[0] else "Unknown council"),"value":league.ui.when(q.leave)})

func partners(items,m,t,league,s):
	var seen = league.s.villages.filter(func(v):return v.seen[0])
	items.append({"band":"PARTNER NETWORK    /    %d contacts   •   %d%% of exports"%[seen.size(),t.civic.get("dividend_pct",0)]})
	items.append({"say":"Supply one council before the warning, then defeat the attackers at home. A pact adds a farm to Logistics and pays the village a share of every export."})
	items.append({"buttons":[P.action("Scouts",show.bind("Scouts")),P.go(m.campaign,"Logistics"),P.go(m.campaign,"Hiring")]})
	for v in seen:
		var owner = "Independent" if v.owner<0 else league.firm(v.owner)
		items.append({"band":v.name+"    /    "+owner})
		items.append({"say":league.benefit_text(v)})
		if v.owner==-1:
			var job = game.request(v)
			var count = t.stock.count(job[1])
			if s.pact==league.s.villages.find(v):
				items.append({"say":"Supplies delivered. Hold the plaza on night %d."%s.pact_day})
			else:
				var cost = "%d %s"%[job[2],"metal" if job[1]=="scrap_metal" else job[1]]
				items.append({"row":job[0]+"   •   %d on hand   •   %d%% share"%[count,v.rate if v.rate else t.trade.partner_percent()],"buttons":[P.action("Send "+cost,game.pledge.bind(v),false,count<job[2] or not game.possible(v))]})
				if not game.possible(v): items.append({"say":"One pledge before each watch. Return tomorrow."})
			continue
		var farm = t.civic.estates[v.site]
		items.append({"line":"Loyalty %d   •   Your support %d"%[farm.loyalty,v.support[0]],"value":"%d trees   •   %d in stock"%[farm.trees,t.Freight.count(farm.stock)]})
		if v.owner==0:
			if v.trouble: items.append({"row":"Shipments paused   •   Help by day %d"%(v.since+3),"buttons":[P.action(v.trouble+"   $70",league.resolve.bind(v),false,t.money<70)]})
			if not v.trouble and v.has("recruits") and v.residents.size()<v.seats:
				var choices = []
				for i in v.recruits.size():
					var person = v.recruits[i]
					if not person.get("home",false):
						choices.append(P.action("%s   •   %s %d"%[person.name,t.JOB_NAMES[person.talent],person.levels[person.talent]],game.recruit.bind(v,i)))
				items.append({"row":"Invite workers   •   %d places left"%[v.seats-v.residents.size()],"buttons":choices})
		else:
			items.append({"buttons":[P.action("Local works   +10 support   $500",Councils.relief.bind(league,v),false,t.money<500 or v.support[0]>=90 or v.get("relief_day",-1)==t.day)]})
		if v.has("vote") or (v.owner>0 and not Councils.protected(league,v)):
			var offers = []
			for pct in [4,6,8,10]:
				offers.append(P.action("Offer %d%%"%pct,Councils.offer.bind(league,v,0,pct),false,v.has("vote") and v.vote.offers[0]>=pct))
			items.append({"row":"Vote closes "+league.ui.when(v.vote.until) if v.has("vote") else "Challenge the incumbent with an export share","buttons":offers})
			if v.has("vote"):
				for i in 4:
					if v.vote.offers[i]>0: items.append({"line":league.firm(i),"value":"%d%%   •   %d votes"%[v.vote.offers[i],Councils.score(v,i)]})
		elif v.owner>0: items.append({"say":"Protected for five days. Against a loyal incumbent, build 80 support first."})

func watch(items,m,t,s):
	var g = m.campaign
	var front = m.company.front
	items.append({"band":"WATCH    /    "+game.forecast()})
	items.append({"say":game.intel(int(s.night) if s.night else m.day.garrison_day())})
	items.append({"say":"Red lanterns mark the approach under attack. Cover the farm boulder or the uphill bend from the dock. Keep a defender by the plaza flag. If it falls, you lose trees and tonight’s pledge."})
	items.append({"line":"Guards   •   %d"%t.with_job("guard").size(),"value":"Bananas   •   %d"%[m.survivor.mag+m.survivor.reserve]})
	items.append({"buttons":[P.go(g,"Hiring"),P.go(g,"Settlement"),P.action("Open one crate   +%d ammo"%t.shots_per_crate(),m.story.take_ammo,false,t.count("store")==0)]})
	g.build_options(items,"Fortifications",["barricade","guard_tower","hand_peel"])
	items.append({"say":"E mans a turret. With empty hands, R beside the gun transfers six rounds. H eats one banana to heal."})
	for guard in t.home_guards():
		var post = g.posts(guard)
		post.row = guard.name+"   /   Guard post"
		items.append(post)
	for uid in front.state.held:
		var fee = int(front.rules.rescue_fee)
		items.append({"row":"Captured   •   "+front.state.held[uid].name,"buttons":[P.action("No exchanges on Hard" if front.mode=="Hard" else "Exchange   $%d"%fee,front.rescue.bind(uid),false,t.money<fee or front.mode=="Hard")]})
	items.append({"band":"DEFENSE LOG    /    %d consecutive wins"%s.streak})
	for row in s.history: items.append({"line":row[0],"value":row[1]})
	if not s.history: items.append({"say":"The first attack comes down the north road."})
