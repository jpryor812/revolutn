extends RefCounted
## Use the Business Journal's existing rows, purchasing actions and controls.
const P = preload("res://scripts/overhead/production.gd")
const Councils = preload("res://scripts/town/councils.gd")
const Pipeline = preload("res://scripts/estate/pipeline.gd")
var game

func supply(items,m,t):
	var g=m.campaign
	items.append({"band":"SUPPLY CHAIN    /    %d open orders"%t.trade.open_contracts().size()})
	var assigned = t.Freight.staffed_routes(t).filter(t.Freight.domestic).size()
	var fleet = t.trade.boats()
	var capacity = t.storage_limit()
	var stops = [
		["GROVE","%d trees"%t.plants().size(),not t.mature_count(),t.growth_label(),P.go(g,"Build")],
		["WAREHOUSE","%d / %d"%[t.storage_used(),capacity],t.storage_free()==0,"Capacity in use, including staged crates. %d inside the warehouse."%t.count("store"),P.go(g,"Build")],
		["TRANSPORT","%d ready"%assigned,not t.Freight.has_home_driver(t),"Vehicles   •   Any available farmer drives the donkey cart.",P.go(g,"Logistics")],
		["DOCK","%d staged"%t.count("ship"),false,"Contracts   •   Sign orders for the next departure.",P.go(g,"Shipping")],
		["FLEET","%d at sea"%t.trade.voyages.size(),fleet==0,"Manifest   •   Check voyages and receipts.",P.go(g,"Manifest")]]
	items.append({"custom":pipeline.bind(stops),"stages":stops})
	items.append({"say":"%.1f crates/day before storage and transport limits   •   Select a stage to manage it."%t.daily_potential(),"size":12})

func pipeline(activate,stops):
	return Pipeline.new().setup(activate,stops)

func accounts(items,m,t,s):
	var g = m.campaign
	items.append({"band":"DAILY ACCOUNTS    /    Settled after defense"})
	items.append({"say":"Running costs include wages, upkeep and materials. Cash change also includes construction, borrowing and other investments."})
	var history = []
	for d in range(t.day,maxi(0,t.day-7),-1):
		var ledger = t.summary(d)
		history.append(["Today" if d==t.day else "Day %d"%d,"$%d"%ledger.earned,"$%d"%ledger.running,"$%d"%ledger.invested,"%+d"%ledger.net])
	items.append({"headers":["Day","Receipts","Running","Invested","Net ($)"],"rows":history})
	items.append({"band":"RESEARCH    /    "+str(game.league.Lab.state(game.league.s).target)})
	if not t.facility("research_bench"):
		items.append({"say":"Build a research bench, then assign a botanist in Hiring."})
		items.append({"buttons":[P.build(g,"research_bench")]})
	items.append({"band":"INDEPENDENCE    /    %d of 25 marks"%game.league.race.count(0)})
	var report = game.league.race.finances(0)
	items.append({"line":"Business value    $%d / $1,000,000"%report.value,"value":"Free cash    $%d / $100,000"%report.cash})

func arrivals(items,t,league):
	for i in league.s.villages.size():
		var v=league.s.villages[i]
		if v.seen[0] and v.get("report_day",-1)==t.day:
			items.append(P.section("Scout report",league.benefit_text(v),P.action("Visit "+v.name,game.visits.enter.bind(i),false,not game.planning())))

func scouts(items,m,t,league,s):
	var crew=t.with_job("scout")
	items.append({"band":"SCOUTS    /    %d assigned"%crew.size()})
	items.append({"say":"Choose a continuing search for each scout. Both take 10 days minus half a day per level. Reports arrive in the morning."})
	if game.initial("Specialist") or game.initial("Village"):
		var early=[]
		if game.initial("Specialist"): early.append("First specialist   •   1 day")
		if game.initial("Village"): early.append("First village   •   2 days")
		items.append({"say":"     /     ".join(early),"color":Color("175446")})
	items.append({"buttons":[P.action("Assign residents",m.campaign.open_tab.bind("Hiring"))]})
	if s.news: items.append({"say":s.news})
	arrivals(items,t,league)
	if crew.is_empty(): items.append({"say":"Choose Scout in a resident’s row in Hiring, then choose their target here."})
	for p in crew:
		var job=game.search(p)
		var lv=t.level(p,"scout")
		var active=game.available(p)
		var status="Choose a target" if active else "Unavailable"
		if job:
			var left=maxi(1,game.duration(p,job.kind)-int(job.worked))
			status="%s   •   %s left   •   Day %d"%[job.kind,"1 day" if left==2 else "%.1f days"%(left*.5),t.day+ceili(left*.5)] if active else job.kind+"   •   Paused"
		items.append({"band":"%s    /    L%d    •    −%s"%[p.name,lv,"1 day" if lv==2 else "%.1f days"%(lv*.5)]})
		items.append({"line":"Regular search   •   "+t.job_output(p,"scout"),"value":status})
		var choices=[]
		for kind in ["Specialist","Village"]:
			var count=game.options(kind).size()
			choices.append(P.action("Find "+kind.to_lower()+" (%d)"%count,game.assign_search.bind(p.id,kind),job.get("kind","")==kind,not active or count==0 or not game.planning()))
		if job: choices.append(P.action("Stop",game.assign_search.bind(p.id,""),false,not active or not game.planning()))
		items.append({"buttons":choices})
	if crew: items.append({"say":"Changing targets or jobs resets that search. A completed search repeats while contacts remain.","size":12})
	items.append({"band":"OPEN NEGOTIATIONS"})
	for h in league.s.heroes:
		if league.open(h):
			items.append({"line":h.name+"   •   "+h.role,"value":"Closes Day %d"%floori(league.closes(h)/1440.)})
	for q in league.s.get("envoys",[]):
		if q.outcome=="":
			var v = league.s.villages[int(q.index)]
			items.append({"line":league.firm(q.firm)+"   •   "+(v.name if v.seen[0] else "Unknown council"),"value":"Day %d"%floori(q.leave/1440.)})

func partners(items,m,t,league,s):
	var seen = league.s.villages.filter(func(v):return v.seen[0])
	items.append({"band":"PARTNER NETWORK    /    %d %s   •   %d%% of exports"%[seen.size(),"contact" if seen.size()==1 else "contacts",t.civic.get("dividend_pct",0)]})
	if not seen:
		var searching=false
		for scout in t.with_job("scout"):
			var job=game.search(scout)
			if job.get("kind","")!="Village": continue
			searching=true
			var days=maxi(1,ceili((game.duration(scout,"Village")-job.worked)*.5))
			items.append({"line":scout.name+"   ·   Village scout","value":"Report on Day %d"%(t.day+days) if game.available(scout) else "Paused"})
		items.append({"say":"When the scout returns, visit the council here to earn a partnership." if searching else "Assign a scout to villages in Hiring. The first report takes two days."})
		items.append({"buttons":[P.go(m.campaign,"Hiring"),P.go(m.campaign,"Scouts")]})
		return
	items.append({"say":"Visit the council and defend the village. A road and a cart exchange payments for crates."})
	for v in seen:
		var owner = "Independent" if v.owner<0 else league.firm(v.owner)
		items.append({"band":v.name+"    /    "+owner})
		items.append({"say":league.benefit_text(v)})
		var village_id=league.s.villages.find(v)
		var info=game.visits.request_title(v)+"   •   %d soldiers"%league.defense_size(v) if v.owner<0 else "Meet the council"
		items.append({"row":info,"buttons":[P.action("Visit "+v.name,game.visits.enter.bind(village_id),false,not game.planning())]})
		if v.owner==-1:
			if s.pact==village_id: items.append({"say":"Supplies delivered. Hold the plaza on night %d."%s.pact_day})
			continue
		var farm = t.civic.estates[v.site]
		items.append({"line":"Loyalty %d   •   Your support %d"%[farm.loyalty,v.support[0]],"value":"%d trees   •   %d in stock"%[farm.trees,t.Freight.count(farm.stock)]})
		if v.owner==0:
			if not v.trouble: items.append_array(P.partner_road(t,v.site))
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
			items.append({"row":"Vote closes Day %d"%floori(v.vote.until/1440.) if v.has("vote") else "Challenge the incumbent with an export share","buttons":offers})
			if v.has("vote"):
				for i in 4:
					if v.vote.offers[i]>0: items.append({"line":league.firm(i),"value":"%d%%   •   %d votes"%[v.vote.offers[i],Councils.score(v,i)]})
		elif v.owner>0: items.append({"say":"Protected for five days. Against a loyal incumbent, build 80 support first."})

func watch(items,m,t,s):
	var g = m.campaign
	var front = m.company.front
	var day=int(s.night) if s.night else m.day.garrison_day()
	items.append({"band":"WATCH    /    "+game.forecast(),"alert":game.damage.has_damage()})
	items.append({"line":game.Watch.coverage(game),"value":"Government pressure   +%d"%s.get("pressure",0),"tip":"Range only. A turret needs ammunition, a clear shot, and either power or a gunner. Company value raises pressure after the first three nights."})
	if s.night: items.append_array(game.workshop.briefing(day))
	items.append_array(game.damage.rows())
	var rating=g.community.levels()[3]
	var guard_points=g.community.Stats.guard_points(t)
	items.append({"line":"Defense %d   •   %d required"%[rating[1],rating[2]],"value":"Guards %d   •   Other %d"%[guard_points,rating[1]-guard_points],"tip":"One point per six residents. Armed guards and working fortifications contribute."})
	items.append({"say":"Red lanterns mark each threatened front. Hold the flag and revive downed guards before raiders carry them off."})
	items.append({"line":"Guards   •   %d"%t.with_job("guard").size(),"value":"Bananas   •   %d"%[m.survivor.mag+m.survivor.reserve]})
	items.append({"buttons":[P.action("Open one crate   +%d ammo"%t.shots_per_crate(),m.story.take_ammo,false,t.count("store")==0)]})
	g.build_options(items,"Fortifications",["barricade","guard_tower"])
	g.build_options(items,"Heavy weapons",["hand_peel","mortar"])
	items.append({"row":"Reinforcement and coastal weapons","buttons":[P.go(g,"Lab")]})
	items.append({"say":"E mans a turret. With empty hands, R beside the gun transfers six rounds. Mortars fire five at a time. H eats one banana to heal."})
	for guard in t.home_guards():
		var post = g.posts(guard)
		post.row = guard.name+"   /   Guard post"
		items.append(post)
	for uid in front.state.held:
		var fee = int(front.rules.rescue_fee)
		items.append({"row":"Captured   •   "+front.state.held[uid].name,"buttons":[P.action("No exchanges on Hard" if front.mode=="Hard" else "Exchange   $%d"%fee,front.rescue.bind(uid),false,t.money<fee or front.mode=="Hard")]})
	items.append({"band":"DEFENSE LOG    /    %d consecutive wins"%s.streak})
	for row in s.history:
		items.append({"say":row[0]+"\n"+row[1]})
	if not s.history: items.append({"say":"Main approach   •   Road 50%   •   Dock 25%   •   Forest 25%\nEvery fifth night adds more attackers and extra fronts."})
