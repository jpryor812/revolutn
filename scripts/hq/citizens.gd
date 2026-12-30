extends Node
const Surprises=preload("res://scripts/hq/surprises.gd")
const Perks=preload("res://scripts/hq/specialist_perks.gd")
const Posts=preload("res://scripts/hq/guard_posts.gd")
const EstateTime=preload("res://scripts/hq/estate_time.gd")
const Founder=preload("res://scripts/town/founder.gd")
## People are assigned a profession. Sites, vehicles and new construction
## draw from that common pool without per-building job slots.
const Catalog=preload("res://scripts/hq/catalog.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
const SERVICES={
	"cottage":["beds",3],"duplex":["beds",8],"apartment":["beds",20],"barracks":["beds",6],
	"coop":["food",14],"ranch":["food",35],"market":["food",50],
	"well":["water",14],"pump":["water",30],"purifier":["water",80],
	"church":["happy",8],"park":["happy",4],"field":["happy",6],"clinic":["happy",7],
	"statue":["happy",3],"pool":["happy",7]
}
const FORTIFICATIONS={"tower":2,"gatling":4,"auto":6,"mortar":4,"barricade":1,"stone_wall":1,"steel_wall":1}
const REQUESTS={
	"church":"The choir rehearses beside the sawmill. We would love to hear the altos again.",
	"park":"The children play tag among the carts. Can we give them a common green?",
	"school":"Could the night shift learn to read their own contracts?",
	"well":"The cooks carry every bucket uphill. A second well would save their backs.",
	"clinic":"We patch up the injured at a kitchen table. We need a proper clinic.",
	"field":"Our last match ended when the ball rolled into the harbor.",
	"statue":"The square could use a monument. Something yellow and suitably dignified.",
	"pool":"Even the dock hands would enjoy a swim without the smell of diesel.",
	"tower":"We hear marching on the road at night. Could we post a lookout?",
	"restaurant":"Could we buy banana guns close to home?",
	"ranch":"The children would love fresh milk with breakfast.",
	"radio":"Our families on the coast want to hear news from the estate."
}
const SHOPS={"restaurant":[100,25],"rum":[75,15],"stand":[50,10]}
const JOBS={
	"farmer":"Harvest and drive carts. Each level adds 15 crates of weekly field capacity before distance and bonuses.",
	"guard":"Defend the village. Each level adds 1 defense. A watchtower adds 2 to your guard’s level and gives early warning when staffed. Aim starts at 25% and improves by 5 percentage points per level.",
	"builder":"Construct, repair and clear land. Each combined level adds 5% speed. Clearing yields depend on the patch size.",
	"scout":"Search for villages or specialists. Each first search takes 3 weeks. Later searches take 12 weeks at L1, then half a week less per level.",
	"salesperson":"Shipping adds 1% per level to price and quantity, averaged over seven weeks. Click a name for shop duty. A clerk sells up to 5 crates/week at L1, plus 1 more per level.",
	"botanist":"Research varieties in a lab. Each botanist saves 3 weeks per level above L1. Two L3 botanists save 12 weeks. Minimum 1 week.",
	"recruiter":"Each recruiter needs a separate tower powered by a generator. Hires take 7 weeks at L1, then ⅓ week less per level. Each recruiter works independently.",
	"idle":"Keep a place on payroll without a job. You can assign a role later."
}
const GRACE=72.
const FIRST_GRACE=120.
const SHIFT=24.
const MAX_SKILL=10
var g
var desk:Dictionary
var selected=-1
var counts={}
var shortages=[]
var defense=0
var trade_totals={}

func setup(game):
	g=game
	restore()

# Combine retired skills once per save. Keep the best level and its training,
# including for captured workers, specialist candidates and pending arrivals.
func merge_trades():
	for p in g.s.people+g.s.get("passengers",[]):
		var skills=p.skills
		var training=p.get("training",{})
		for job in ["miner","lumberjack"]:
			if p.role==job:
				skills[job]=p.level
				p.role="builder"
			if not skills.has(job):continue
			var best=skills.get("builder",1)
			if skills[job]>best or (skills[job]==best and training.get(job,0.)>training.get("builder",0.)):
				skills.builder=skills[job]
				training.builder=training.get(job,0.)
			skills.erase(job)
			training.erase(job)
		if p.role=="builder":p.level=skills.builder
	for card in g.s.get("race",{}).get("cards",[]):
		if card.role in ["miner","lumberjack"]:card.role="builder"

func restore():
	merge_trades()
	selected=-1
	if not g.s.has("citizens"):
		g.s.citizens={"petition":{},"next":24.,"last":"","honors":{},"missed":0.,"arrears":0,
			"target":"Cavendish","points":{},"celebrated":[],"festival_until":0.,"festival":"",
			"output":{"wood":0.,"metal":0.,"stone":0.},"shops":true,"last_sales":0}
	desk=g.s.citizens
	if not desk.has("sales_staff"):
		desk.sales_staff=[]
		desk.staff_hours=0.
		for p in g.s.people:
			if p.role=="idle":p.erase("shift")
	stats()

func count(kind):
	return int(counts.get(kind,0))

# The growers' old well and henhouse only serve six people each. Capacity
# belongs to those two buildings, so replacements give the full benefit.
func founding_village():
	g.s.founding_needs=true
	for b in g.s.buildings:
		if b.kind in ["well","coop"]:b.service_capacity=6
	stats()

func post_bonus(guards,planned=false):
	return Posts.bonus(guards,g.s.buildings,planned)

func stats():
	var s=g.s
	counts.clear()
	s.beds=0
	s.food=g.council.food_bonus() if g.get("council") and g.council.has_method("food_bonus") else 0
	s.water=0
	s.happy=18 if s.get("founding_needs",false) else 50
	for b in s.buildings:
		if b.progress<1. or b.hp<=0:continue
		counts[b.kind]=count(b.kind)+1
		if SERVICES.has(b.kind):
			var service=SERVICES[b.kind]
			s[service[0]]+=int(b.get("service_capacity",service[1]))
		if desk.honors.has(str(int(b.id))):s.happy+=4
	if desk.missed>g.now():s.happy-=4
	if Founder.owned(s,22):s.happy+=2*mini(3,count("park"))
	if desk.arrears>0:s.happy-=5 if Founder.owned(s,2) else 15
	if desk.festival_until>g.now() and desk.festival=="picnic":s.happy+=8
	s.happy=maxi(s.happy,0)
	var n=g.population()
	defense=g.power("guard")+post_bonus(g.workers("guard"))
	for kind in FORTIFICATIONS:defense+=FORTIFICATIONS[kind]*count(kind)
	shortages.clear()
	if s.get("founding_needs",false) and defense<n:shortages.append("%d defense"%(n-defense))
	for key in ["beds","food","water","happy"]:
		var target=g.need() if key=="happy" else n
		if s[key]<target:shortages.append("%d %s"%[target-s[key],"joy" if key=="happy" else key])
	if desk.arrears:shortages.append("payroll")
	if shortages.is_empty():s.short_since=-1.
	elif s.short_since<0:
		s.short_since=g.now()
		g.note("Short by "+", ".join(shortages)+"   •   %d weeks before a resident leaves"%(departure_grace()/24.))
	s.bonus=1.+minf(.15,maxf(0.,s.happy-g.need())*.003)
	if desk.festival_until>g.now() and desk.festival=="speech":s.bonus+=.1
	if desk.get("petition_boost",0.)>g.now():s.bonus+=.1
	trade_totals=rates()

func departure_grace():
	return GRACE if desk.get("lost_resident",false) else FIRST_GRACE

func next_departure():
	for i in range(g.s.people.size()-1,-1,-1):
		if g.s.people[i].status=="active":return g.s.people[i].name
	return ""

func condition_line():
	if shortages:
		if g.landing.opening:return "Residents stay. The five-week grace period starts at Shipping."
		var left=maxi(0,ceili(g.s.short_since+departure_grace()-g.now()))
		var timing="%d wk until departure (%s)"%[ceili(left/24.),next_departure()]
		if left==0 and g.battle:timing="A resident leaves after battle"
		elif left==0 and g.workers_available()<=1:timing="Last worker stays"
		return "Need %s   •   %s"%[", ".join(shortages),timing]
	if desk.petition:
		var req=desk.petition
		return "%s requested   •   %d wk   •   Settlement"%[Catalog.ITEMS[req.kind].title,ceili((req.by-g.now())/24.)]
	var status="Defense below target" if defense<g.population() else "Services covered"
	return "%s   •   Harvest +%d%%"%[status,roundi((g.s.bonus-1.)*100.)]

func rates():
	# A staffed department activates the sites. Skill affects clearing time only.
	var active=1 if g.power("builder") else 0
	return {"wood":active*8*count("lumber")*(2 if count("mill") else 1),
		"metal":active*4*count("mine")*(2 if count("foundry") else 1),
		"stone":active*6*count("quarry")}

func tick(h):
	stats()
	if not g.battle and shortages and g.now()>=g.s.short_since+departure_grace():
		var people=g.s.people.filter(func(p):return p.status=="active")
		if people.size()>1:
			var person=people.back()
			if person.get("gun",""):g.combat.return_spare(person)
			g.s.people.erase(person)
			desk.lost_resident=true
			if selected==person.id:selected=-1
			g.note("%s left the estate   •   Shortage of %s"%[person.name,", ".join(shortages)])
			g.s.short_since=g.now()
			stats()
			g.economy.recompute()
	for key in trade_totals:
		desk.output[key]+=h*trade_totals[key]/24.
		var n=floori(desk.output[key]+.000001)
		if n>0:
			g.reward(key,n)
			desk.output[key]=maxf(0.,desk.output[key]-n)
	train(h)
	research(h)
	petition()
	if not g.battle and not g.mission and desk.festival_until<=g.now() and desk.celebrated.size()<4:celebrate()

func training_speed():
	return (1.5 if count("school") else 1.)*(1.25 if Founder.owned(g.s,23) else 1.)

func train(h):
	for p in g.s.people:
		if p.status!="active" or p.role=="idle" or p.level>=MAX_SKILL:continue
		if not p.has("training"):p.training={}
		var value=p.training.get(p.role,0.)+h*training_speed()
		while p.level<MAX_SKILL and value+.000001>=120.*p.level:
			value=maxf(0.,value-120.*p.level)
			p.level+=1
			p.skills[p.role]=p.level
			g.note("%s   •   %s level %d"%[p.name,p.role.capitalize(),p.level])
		p.training[p.role]=value

# Runs of equal staffing are stored as [duration, levels]. Unworked hours
# at the beginning of a campaign count as zero in the first 168 hours.
func record_sales_staff(h):
	if h<=0:return
	var levels=0
	for p in g.workers("salesperson"):
		if p.get("focus","shipping")=="shipping":levels+=p.level
	var logbook=desk.sales_staff
	if logbook and logbook.back()[1]==levels:logbook.back()[0]+=h
	else:logbook.append([h,levels])
	desk.staff_hours+=h
	while desk.staff_hours>168.:
		var expired=minf(logbook[0][0],desk.staff_hours-168.)
		logbook[0][0]-=expired
		desk.staff_hours-=expired
		if logbook[0][0]<=0:logbook.pop_front()

func sales_bonus():
	var total=0.
	for span in desk.get("sales_staff",[]):total+=span[0]*span[1]
	return total/168.

# Preview and settlement use the same FIFO stock, including loose bananas
# from a partially sold crate. Each shop category shares one customer pool.
func market_plan(book=null,now=-1.,loose=null):
	if book==null:book=g.s.econ
	if now<0.:now=g.now()
	if loose==null:loose=desk.get("open_fruit",[])
	var supply=[]
	var life=g.economy.shelf_life()
	for part in loose:
		if part.born+life>now:supply.append(part.duplicate())
	# Midnight sales run before the economy posts spoilage for this tick.
	var fresh=0
	for lot in book.lots:
		if lot.born>now-life:fresh+=lot.n-lot.get("ready",0)
	var free=maxi(0,fresh-int(book.reserve))
	for lot in book.lots:
		if free<=0:break
		if lot.born+life<=now:continue
		var crates=mini(free,lot.n-lot.get("ready",0))
		if crates<=0:continue
		supply.append({"n":crates*30,"fruit":lot.fruit,"born":lot.born,"sealed":true})
		free-=crates
	var demand=g.council.market_demand()
	var customers=floori(demand)+(1 if demand>floorf(demand) and floori(now/24.)%2==0 else 0)
	var rows=[]
	var used=0
	var total=0
	for kind in SHOPS:
		var staff=0
		var capacity=0
		for p in g.workers("salesperson"):
			if p.get("focus","shipping")==kind and staff<count(kind):
				staff+=1
				capacity+=30*(4+p.level)
		if not staff or not desk.shops:continue
		var wanted=mini(capacity,customers)
		var sold=0
		var cents=0
		var opened=0
		while supply and sold<wanted:
			var lot=supply.front()
			var units=mini(wanted-sold,lot.n)
			var tier=Lab.VARIETIES.get(lot.fruit,{}).get("row",0)
			cents+=units*(SHOPS[kind][0]+tier*SHOPS[kind][1])
			if lot.get("sealed",false):opened+=floori(lot.n/30.)-floori((lot.n-units)/30.)
			lot.n-=units
			sold+=units
			if lot.n==0:supply.pop_front()
		if Founder.owned(g.s,31):cents=roundi(cents*1.3)
		total+=cents
		used+=opened
		rows.append({"kind":kind,"staff":staff,"capacity":capacity,"demand":customers,"sold":sold,"crates":opened,"income":cents*.01})
	var remaining=[]
	for lot in supply:
		if lot.get("sealed",false):lot.n=int(lot.n)%30
		if lot.n:remaining.append({"n":lot.n,"fruit":lot.fruit,"born":lot.born})
	return {"rows":rows,"crates":used,"cents":total,"remaining":remaining}

func shop_plan():
	return market_plan().rows

func daily():
	stats()
	desk.arrears+=g.wages()
	pay_debt()
	g.economy.open_day(g.s.econ,floori(g.now()/24.),true)
	var plan=market_plan()
	if plan.crates:g.economy.consume_crates(plan.crates,g.now()-g.economy.shelf_life())
	desk.open_fruit=plan.remaining
	desk.last_sales=plan.cents*.01
	# The estate posts whole dollars. Carry every remaining cent into tomorrow.
	var cents=desk.get("till",0)+plan.cents
	desk.till=int(cents)%100
	if cents>=100:
		g.s.econ.today.shops=floori(cents/100.)
		g.reward("cash",g.s.econ.today.shops)
	for sale in plan.rows:
		if sale.sold:g.note("%s   •   %d sold locally   +$%.2f"%[Catalog.ITEMS[sale.kind].title,sale.sold,sale.income])
	stats()

func pay_debt():
	if desk.arrears<=0:return
	if g.pay(desk.arrears):
		desk.arrears=0
		stats()
	else:g.note("Payday missed   •   $%d due in Settlement"%desk.arrears)

func petition():
	if desk.petition:
		var req=desk.petition
		var title=Catalog.ITEMS[req.kind].title
		for b in g.sites(req.kind):
			if b.id in req.existing or g.now()>req.by:continue
			desk.honors[str(int(b.id))]=true
			if Founder.owned(g.s,24):desk.petition_boost=g.now()+24.
			desk.petition={}
			g.earn(10)
			stats()
			if Founder.owned(g.s,24):g.economy.recompute()
			g.note("Petition met   •   %s earns 4 extra happiness while standing"%title)
			return
		if g.now()>=req.by:
			desk.petition={}
			desk.missed=g.now()+168.
			stats()
			g.note("Unanswered petition   •   %s   •   −4 happiness for seven weeks"%title)
		return
	if g.now()<desk.next or g.battle or g.mission or not Surprises.available(g,"petition"):return
	var options=[]
	for key in REQUESTS:
		if key==desk.last or g.s.level<Catalog.ITEMS[key].level:continue
		if g.s.buildings.any(func(b):return b.kind==key and b.progress<1.):continue
		if count(key)==0 or key=="well" and count(key)==1:options.append(key)
	desk.next=g.now()+168.
	if options.is_empty() or not Surprises.claim(g,"petition"):return
	var kind=options[(int(g.s.seed)+int(g.s.week))%options.size()]
	if desk.last=="" and "church" in options:kind="church"
	desk.last=kind
	var existing=[]
	for b in g.s.buildings:
		if b.kind==kind and (b.progress>=1. or b.has("repair")):existing.append(b.id)
	desk.petition={"kind":kind,"by":g.now()+72.,"existing":existing}
	var detail=request_terms(kind)
	g.pause_event("Petition   /   "+Catalog.ITEMS[kind].title,REQUESTS[kind]+"\n\n"+detail,
		[["Plan construction",plan.bind(kind)],["Review later in Settlement",Callable()]])

func request_terms(kind):
	var def=Catalog.ITEMS[kind]
	var bonus=SERVICES[kind][1] if SERVICES.has(kind) and SERVICES[kind][0]=="happy" else 0
	var effect="+%d happiness instead of +%d"%[bonus+4,bonus] if bonus else def.benefit+" plus 4 happiness"
	return "Finish a new %s within %d wk for %s. Missing the deadline costs 4 happiness for seven weeks."%[def.title,ceili((desk.petition.by-g.now())/24.),effect]

func plan(kind):
	var item=Catalog.ITEMS[kind]
	if kind in ["cottage","coop","well","church","tower"] and g.s.level>=item.level and g.build.can_afford(item,1):
		g.build.choose_overhead(kind)
		return
	for group in Catalog.GROUPS:
		if kind in Catalog.GROUPS[group]:
			g.build.select_category(group,kind)
			g.show_page("Build")
			return

func celebrate():
	var scores={"1,000 crates harvested":g.s.econ.picked>=1000,"10 attacks repelled":g.s.wins>=10,
		"100 orders delivered":g.s.orders>=100,"50 residents":g.population()>=50}
	for milestone in scores:
		if not scores[milestone] or milestone in desk.celebrated or desk.festival_until>g.now():continue
		desk.celebrated.append(milestone)
		g.pause_event("Plaza celebration   /   "+milestone,"The crew has gathered outside your office. How will you mark the occasion?",
			[["Give a speech   •   +10% harvest for four weeks",festival.bind("speech")],
			 ["Throw a picnic   •   +8 happiness for four weeks",festival.bind("picnic")]])
		break

func festival(kind):
	desk.festival=kind
	desk.festival_until=g.now()+96.
	stats()
	g.note("Plaza celebration   •   "+("Speech   +10% harvest" if kind=="speech" else "Picnic   +8 happiness"))

func eligible(fruit):
	return Lab.VARIETIES.has(fruit) and fruit not in g.s.varieties and Lab.VARIETIES[fruit].needs.all(func(parent):return parent in g.s.varieties)

func choose(fruit):
	if eligible(fruit):desk.target=fruit

func research_days(fruit,staff=-1,crew_count=1):
	if staff<0:
		staff=g.power("botanist")
		crew_count=g.workers("botanist").size()
	if not staff:return 0
	var tier=Lab.VARIETIES[fruit].row if fruit else 1
	var extra=g.s.villages.filter(func(v):return v.partner).size() if Founder.owned(g.s,28) else 0
	var base=EstateTime.research_days(staff+extra,tier,crew_count)
	var weeks=float(base)
	if Founder.owned(g.s,26):weeks/=1.15
	if Perks.has(g.s,"botanist"):weeks*=.85
	return maxi(1,roundi(weeks))

# Keep the original save units so partial research survives a change of staff.
func remaining_days(fruit):
	return research_days(fruit)*maxf(0.,1.-float(desk.points.get(fruit,0.))/Lab.VARIETIES[fruit].cost)

func research_eta():
	if not desk.target:return "Choose a variety"
	if not count("lab") or not g.power("botanist"):return "Needs a staffed lab"
	return "%.2f weeks left"%remaining_days(desk.target)

func research(h):
	if desk.has("discovery") and not g.battle and not g.mission:
		show_discovery(desk.discovery)
	if not count("lab") or not desk.target:return
	var fruit=desk.target
	if not eligible(fruit):
		desk.target=""
		return
	var days=research_days(fruit)
	if not days:return
	var cost=Lab.VARIETIES[fruit].cost
	desk.points[fruit]=minf(cost,desk.points.get(fruit,0.)+cost*h/(24.*days))
	if desk.points[fruit]+.000001<Lab.VARIETIES[fruit].cost:return
	g.s.varieties.append(fruit)
	desk.target=""
	g.earn(20)
	g.note("New variety   •   "+fruit)
	# Seeds unlock immediately, but the Build and Research pages are unavailable away.
	if g.battle or g.mission:desk.discovery=fruit
	else:show_discovery(fruit)

func show_discovery(fruit):
	desk.erase("discovery")
	var actions=[["Plan a grove   •   "+fruit,plant.bind(fruit)]]
	if g.s.varieties.size()<Lab.VARIETIES.size():actions.append(["Choose new research",g.show_page.bind("Research")])
	actions.append(["Later",Callable()])
	g.pause_event("First harvest awaits   /   "+fruit,"Seeds are ready. Select this fruit under Build → Production to plant a ten-tree grove. Buyers may request it in future orders.",actions)

func plant(fruit):
	g.build.variety=fruit
	plan("farm")

func locked(p):
	var elapsed=g.now()-p.get("shift",-100.)
	return elapsed<SHIFT and not (g.get("turns") and g.turns.preparing(g))

func assign(p,role):
	if p.status!="active" or p.role==role or not p in g.s.people or locked(p):return
	if role not in g.ROLES or (p.get("pledged_role","") and p.pledged_role!=role):return
	if role=="scout":
		var scouts=g.s.people.filter(func(w):return w.role=="scout")
		if scouts.size()>=2:return
		p.scout_focus="specialist" if scouts and scouts[0].get("scout_focus","village")=="village" else "village"
	if role=="salesperson":p.focus="shipping"
	p.shift=g.now()
	p.erase("watch")
	p.erase("post")
	p.role=role
	p.level=int(p.skills.get(role,1))
	stats()
	g.economy.recompute()
	g.note("%s   •   %s level %d"%[p.name,role.capitalize(),p.level])

func select(id):
	selected=id if selected!=id else -1

func toggle_shops():
	desk.shops=not desk.shops

func queued_services():
	var s=g.s
	var queued={"beds":0,"food":0,"water":0,"defense":0,"happy":0}
	var posts_changed=false
	var parks=count("park")
	# New petition rewards count once, only if the queue can finish in time.
	var request=desk.petition
	var budget=g.build.rate("builder")*maxf(0.,request.by-g.now()) if request else 0.
	for b in s.buildings:
		if b.progress>=1. or b.hp<=0:continue
		if request and budget>0.:
			budget-=b.get("hours",g.build.work_hours(b.kind))*(1.-b.progress)
			if budget>=0. and b.kind==request.kind and b.id not in request.existing:
				queued.happy+=4
				request={}
		if SERVICES.has(b.kind):
			var service=SERVICES[b.kind]
			queued[service[0]]+=int(b.get("service_capacity",service[1]))
			if b.kind=="park" and Founder.owned(s,22) and parks<3:
				queued.happy+=2
				parks+=1
		if desk.honors.has(str(int(b.id))):queued.happy+=4
		queued.defense+=FORTIFICATIONS.get(b.kind,0)
		if b.kind in ["tower","gatling"]:posts_changed=true
	if posts_changed:
		var guards=g.workers("guard")
		queued.defense+=post_bonus(guards,true)-post_bonus(guards)
	return queued

func panel(ui,key):
	stats()
	var s=g.s
	if key=="Hiring":ui.sidebar.hiring_chart()
	if s.get("passengers",[]):
		ui.action("Meet at the dock   •   %d waiting"%s.passengers.size(),g.landing.go_to_pier)
	if key=="Hiring":
		ui.action("Settlement   •   "+condition_line(),g.show_page.bind("Settlement"))
		return
	ui.heading("Village needs    /    %d residents"%g.population())
	var chart=g.economy.view
	var widths=[1.4,1.,1.5,1.,1.,1.8]
	chart.line(ui,["Service","Have","Building","Need","Gap left","Add"],widths,"head")
	var n=g.population()
	var queued=queued_services()
	var help=[]
	for service in [["Beds",s.beds,n,"Cottage","beds","cottage"],["Food",s.food,n,"Chicken coop","food","coop"],["Water",s.water,n,"Well","water","well"],["Defense",defense,n,"Guards or tower","defense","tower"],["Happiness",s.happy,g.need(),"Church or park","happy","church"]]:
		var gain=queued[service[4]]
		var gap=maxi(0,service[2]-service[1]-gain)
		var status="Met" if service[1]>=service[2] else "Planned"
		chart.line(ui,[service[0],service[1],"+%d"%gain if gain else "—",service[2],gap if gap else status,service[3] if gap else "—"],widths,"warn" if gap else ("sub" if status=="Planned" else "add"))
		if gap:help.append([Catalog.ITEMS[service[5]].title,plan.bind(service[5])])
	if queued.values().any(func(v):return v>0):ui.text("Gap left includes construction. Residents receive the benefit when work finishes.")
	ui.text(condition_line())
	var room=mini(s.beds,mini(s.food,s.water))-g.population()
	if room>=0:ui.row("Spare beds, food and water","Enough for %d more"%room)
	if shortages:
		if help:
			ui.text("Choose a building to place it from above. Finish work before %s leaves."%next_departure())
			help.append(["Repairs",g.show_page.bind("Works")])
			ui.buttons(help.slice(0,3))
			if help.size()>3:ui.buttons(help.slice(3))
	if desk.petition:
		ui.heading("Citizen request")
		var kind=desk.petition.kind
		ui.text(REQUESTS[kind])
		ui.text(request_terms(kind))
		ui.action("Plan "+Catalog.ITEMS[kind].title,plan.bind(kind))
	if desk.missed>g.now():ui.row("Missed petition   •   −4 happiness","%d wk left"%ceili((desk.missed-g.now())/24.))
	if desk.festival_until>g.now():
		ui.row("Celebration   •   "+("+10% harvest" if desk.festival=="speech" else "+8 happiness"),"%d wk left"%ceili((desk.festival_until-g.now())/24.))
	if desk.arrears>0:ui.action("Settle overdue wages   $%d"%desk.arrears,pay_debt,s.cash<desk.arrears)
	ui.heading("Materials   /   builder sites")
	chart.line(ui,["Resource","In store","Per week","Per 4 weeks"],[],"head")
	for item in ["wood","stone","metal"]:
		chart.line(ui,[item.capitalize(),s[item],"%.1f"%trade_totals[item],"%.1f"%(4.*trade_totals[item])],[],"add" if trade_totals[item] else "sub")
	ui.text("Material sites need a builder. Site count determines weekly supply. Clearing pays once per patch.")
	ui.heading("Local shops   •   $%.2f last week"%desk.last_sales)
	ui.text("One customer per resident at home and in partner villages. Other known residents buy every other week. Each product has its own market.")
	chart.line(ui,["Product","Demand","Can sell","Forecast","Revenue"],[],"head")
	var sales=shop_plan()
	for kind in SHOPS:
		var row={"capacity":0,"demand":floori(g.council.market_demand()),"sold":0,"income":0.}
		for sale in sales:
			if sale.kind==kind:row=sale
		var status="Closed" if not desk.shops else ("Build" if not count(kind) else "Needs staff")
		var out=str(row.capacity) if row.capacity else status
		chart.line(ui,[Catalog.ITEMS[kind].title,row.demand,out,row.sold,"$%.2f"%row.income],[],"sub" if row.sold<row.demand else "add")
	ui.text("Units per week • 30 per crate. Click a salesperson’s name in Hiring to choose a shop. Shops use the oldest stock first.")
	chart.line(ui,["Per banana","Stand","Rum","Gun"],[],"head")
	for fruit in s.varieties:
		var prices=[fruit]
		for kind in ["stand","rum","restaurant"]:
			var price=SHOPS[kind]
			prices.append("$%.2f"%((price[0]+price[1]*Lab.VARIETIES[fruit].row)*.01))
		chart.line(ui,prices)
	ui.text("Base prices. The till carries spare cents into next week’s receipts.")
	ui.buttons([["Local shops   "+("On" if desk.shops else "Off"),toggle_shops,false,"Use a salesperson and stored crates per shop at week’s end."],["Recruit",g.show_page.bind("Recruiting")],["Construction",g.show_page.bind("Build")]])
