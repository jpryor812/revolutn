extends Node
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
	"restaurant":"It would be nice to eat somewhere that serves more than one course.",
	"ranch":"The children would love fresh milk with breakfast.",
	"radio":"Our families on the coast want to hear news from the estate."
}
const SHOPS={"restaurant":[3,8],"rum":[3,7],"stand":[2,5]}
const JOBS={
	"farmer":"Harvest and drive carts. Each level adds 15 crates of daily field capacity before distance and bonuses.",
	"guard":"Defend citizens, staff towers and join village missions. Better guards aim more accurately.",
	"builder":"Finish construction and repairs. Each builder supplies 0.65 plus 0.35 per level in building hours per hour.",
	"scout":"Search for new partners from a scouting office. Better scouts find contacts sooner.",
	"miner":"Clear rock. Work a quarry for stone or an iron mine for metal.",
	"lumberjack":"Clear jungle and cut timber at a lumber camp. A sawmill doubles regular output.",
	"salesperson":"Each level adds 2.5% to new order quotes, up to 50%. Staff local shops automatically.",
	"botanist":"Earn one point of research per level each day at a botany lab.",
	"recruiter":"Bring in new settlers through the radio tower and compete for specialists.",
	"idle":"Keep a place on payroll without a job. You can assign a role later."
}
const GRACE=72.
const SHIFT=24.
const CHANGE_WINDOW=.25
const MAX_SKILL=8
var g
var desk:Dictionary
var selected=-1
var counts={}
var shortages=[]
var trade_totals={}

func setup(game):
	g=game
	restore()

func restore():
	selected=-1
	if not g.s.has("citizens"):
		g.s.citizens={"petition":{},"next":24.,"last":"","honors":{},"missed":0.,"arrears":0,
			"target":"Cavendish","points":{},"celebrated":[],"festival_until":0.,"festival":"",
			"output":{"wood":0.,"metal":0.,"stone":0.},"shops":true,"last_sales":0}
	desk=g.s.citizens
	stats()

func count(kind):
	return int(counts.get(kind,0))

func stats():
	var s=g.s
	counts.clear()
	s.beds=0
	s.food=0
	s.water=0
	s.happy=50
	for b in s.buildings:
		if b.progress<1. or b.hp<=0:continue
		counts[b.kind]=count(b.kind)+1
		if SERVICES.has(b.kind):
			var service=SERVICES[b.kind]
			s[service[0]]+=service[1]
		if desk.honors.has(str(int(b.id))):s.happy+=4
	if desk.missed>g.now():s.happy-=4
	if desk.arrears>0:s.happy-=15
	if desk.festival_until>g.now() and desk.festival=="picnic":s.happy+=8
	s.happy=clampi(s.happy,0,100)
	var n=g.population()
	shortages.clear()
	for key in ["beds","food","water","happy"]:
		var target=g.need() if key=="happy" else n
		if s[key]<target:shortages.append("%d %s"%[target-s[key],"joy" if key=="happy" else key])
	if desk.arrears:shortages.append("payroll")
	if shortages.is_empty():s.short_since=-1.
	elif s.short_since<0:
		s.short_since=g.now()
		g.note("Short by "+", ".join(shortages)+"   •   %d hours to prevent a departure"%GRACE)
	s.bonus=1.+minf(.15,maxf(0.,s.happy-g.need())*.003)
	if desk.festival_until>g.now() and desk.festival=="speech":s.bonus+=.1
	trade_totals=rates()

func condition_line():
	if shortages:
		var left=maxi(0,ceili(g.s.short_since+GRACE-g.now()))
		var timing="%d h until departure"%left
		if left==0 and g.battle:timing="Departure after battle"
		elif left==0 and g.workers_available()<=1:timing="Last worker stays"
		return "Need %s   •   %s"%[", ".join(shortages),timing]
	if desk.petition:
		var req=desk.petition
		return "%s requested   •   %d h   •   Hiring"%[Catalog.ITEMS[req.kind].title,ceili(req.by-g.now())]
	return "Services covered   •   Harvest +%d%%"%roundi((g.s.bonus-1.)*100.)

func rates():
	var wood=g.power("lumberjack") if count("lumber") else 0
	var mining=g.power("miner")
	# Quarries and iron workings share miners when both exist.
	var split=2. if count("mine") and count("quarry") else 1.
	return {"wood":wood*8.*(2 if count("mill") else 1),
		"metal":mining*4./split*(2 if count("foundry") else 1) if count("mine") else 0.,
		"stone":mining*6./split if count("quarry") else 0.}

func tick(h):
	stats()
	if not g.battle and shortages and g.now()>=g.s.short_since+GRACE:
		var people=g.s.people.filter(func(p):return p.status=="active")
		if people.size()>1:
			var person=people.back()
			g.s.people.erase(person)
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

func train(h):
	for p in g.s.people:
		if p.status!="active" or p.role=="idle" or p.level>=MAX_SKILL:continue
		if not p.has("training"):p.training={}
		var value=p.training.get(p.role,0.)+h*(1.5 if count("school") else 1.)
		while p.level<MAX_SKILL and value+.000001>=120.*p.level:
			value=maxf(0.,value-120.*p.level)
			p.level+=1
			p.skills[p.role]=p.level
			g.note("%s   •   %s level %d"%[p.name,p.role.capitalize(),p.level])
		p.training[p.role]=value

# Give the most productive clerks first choice of the highest-paying shops.
# The Hiring preview and midnight settlement use the same available stock.
func shop_plan():
	var plan=[]
	if not desk.shops:return plan
	var clerks=g.workers("salesperson")
	clerks.sort_custom(func(a,b):return a.level>b.level)
	var free=maxi(0,g.economy.summary().stock-int(g.s.econ.reserve))
	for kind in SHOPS:
		for i in count(kind):
			if plan.size()>=clerks.size():return plan
			var clerk=clerks[plan.size()]
			var crates=mini(free,SHOPS[kind][0]+int(clerk.level))
			plan.append({"kind":kind,"crates":crates,"price":SHOPS[kind][1]})
			free-=crates
	return plan

func daily():
	stats()
	# Pay the entire accumulated balance once. Never erase a missed payroll.
	desk.arrears+=g.wages()
	pay_debt()
	desk.last_sales=0
	for sale in shop_plan():
		if not sale.crates:break
		var n=g.economy.consume_crates(sale.crates)
		var income=n*sale.price
		desk.last_sales+=income
		g.reward("cash",income)
		g.note("%s   •   %d crates sold locally   +$%d"%[Catalog.ITEMS[sale.kind].title,n,income])
	stats()

func pay_debt():
	if desk.arrears<=0:return
	if g.pay(desk.arrears):
		desk.arrears=0
		stats()
	else:g.note("Payday missed   •   $%d due in Hiring"%desk.arrears)

func petition():
	if desk.petition:
		var req=desk.petition
		var title=Catalog.ITEMS[req.kind].title
		for b in g.sites(req.kind):
			if b.id in req.existing or g.now()>req.by:continue
			desk.honors[str(int(b.id))]=true
			desk.petition={}
			g.earn(10)
			stats()
			g.note("Petition met   •   %s earns 4 extra happiness while standing"%title)
			return
		if g.now()>=req.by:
			desk.petition={}
			desk.missed=g.now()+168.
			stats()
			g.note("Unanswered petition   •   %s   •   −4 happiness for a week"%title)
		return
	if g.now()<desk.next or g.battle or g.mission:return
	var options=[]
	for key in REQUESTS:
		if key==desk.last or g.s.level<Catalog.ITEMS[key].level:continue
		if count(key)==0 or key=="well" and count(key)==1:options.append(key)
	desk.next=g.now()+168.
	if options.is_empty():return
	var kind=options[(int(g.s.seed)+int(g.s.week))%options.size()]
	if desk.last=="" and "church" in options:kind="church"
	desk.last=kind
	var existing=[]
	for b in g.s.buildings:
		if b.kind==kind and (b.progress>=1. or b.has("repair")):existing.append(b.id)
	desk.petition={"kind":kind,"by":g.now()+72.,"existing":existing}
	var detail=request_terms(kind)
	g.pause_event("Petition   /   "+Catalog.ITEMS[kind].title,REQUESTS[kind]+"\n\n"+detail,
		[["Plan construction",plan.bind(kind)],["Review later in Hiring",Callable()]])

func request_terms(kind):
	var def=Catalog.ITEMS[kind]
	var bonus=SERVICES[kind][1] if SERVICES.has(kind) and SERVICES[kind][0]=="happy" else 0
	var effect="+%d happiness instead of +%d"%[bonus+4,bonus] if bonus else def.benefit+" plus 4 happiness"
	return "Finish a new %s within %d h for %s. Missing the deadline costs 4 happiness for a week."%[def.title,ceili(desk.petition.by-g.now()),effect]

func plan(kind):
	for group in Catalog.GROUPS:
		if kind in Catalog.GROUPS[group]:
			g.build.select_category(group)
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
	desk.festival_until=g.now()+672.
	stats()
	g.note("Plaza celebration   •   "+("Speech   +10% harvest" if kind=="speech" else "Picnic   +8 happiness"))

func eligible(fruit):
	return Lab.VARIETIES.has(fruit) and fruit not in g.s.varieties and Lab.VARIETIES[fruit].needs.all(func(parent):return parent in g.s.varieties)

func choose(fruit):
	if eligible(fruit):desk.target=fruit

func research(h):
	if desk.has("discovery") and not g.battle and not g.mission:
		show_discovery(desk.discovery)
	if not count("lab") or not desk.target:return
	var fruit=desk.target
	if not eligible(fruit):
		desk.target=""
		return
	var rate=g.power("botanist")
	if not rate:return
	desk.points[fruit]=minf(Lab.VARIETIES[fruit].cost,desk.points.get(fruit,0.)+rate*h/24.)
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
	return elapsed>CHANGE_WINDOW and elapsed<SHIFT and p.role!="idle"

func assign(p,role):
	if p.status!="active" or p.role==role or not p in g.s.people or locked(p):return
	if role not in g.ROLES:return
	# Corrections during the grace period cannot start another grace period.
	if g.now()-p.get("shift",-100.)>CHANGE_WINDOW:p.shift=g.now()
	p.role=role
	p.level=int(p.skills.get(role,1))
	stats()
	g.economy.recompute()
	g.note("%s   •   %s level %d"%[p.name,role.capitalize(),p.level])

func select(id):
	selected=id if selected!=id else -1

func toggle_shops():
	desk.shops=not desk.shops

func panel(ui,key):
	stats()
	if key=="Research":
		research_page(ui)
		return
	var s=g.s
	if s.get("passengers",[]):
		ui.action("Meet at the dock   •   %d waiting"%s.passengers.size(),g.landing.go_to_pier)
	ui.heading("Citizen requests   /   "+condition_line())
	var room=mini(s.beds,mini(s.food,s.water))-g.population()
	if room>=0:ui.row("Spare beds, food and water","Enough for %d more"%room)
	if shortages:
		var help=[]
		if s.beds<g.population():help.append(["Cottage",plan.bind("cottage")])
		if s.food<g.population():help.append(["Chicken coop",plan.bind("coop")])
		if s.water<g.population():help.append(["Well",plan.bind("well")])
		if s.happy<g.need():help.append(["Church",plan.bind("church")])
		if help:
			ui.text("Build or repair services before the newest active worker leaves.")
			help.append(["Repairs",g.show_page.bind("Works")])
			ui.buttons(help)
	if desk.petition:
		var kind=desk.petition.kind
		ui.text(REQUESTS[kind])
		ui.text(request_terms(kind))
		ui.action("Plan "+Catalog.ITEMS[kind].title,plan.bind(kind))
	if desk.missed>g.now():ui.row("Missed petition   •   −4 happiness","%d h left"%ceili(desk.missed-g.now()))
	if desk.festival_until>g.now():
		ui.row("Celebration   •   "+("+10% harvest" if desk.festival=="speech" else "+8 happiness"),"%d h left"%ceili(desk.festival_until-g.now()))
	if desk.arrears>0:ui.action("Settle overdue wages   $%d"%desk.arrears,pay_debt,s.cash<desk.arrears)
	ui.heading("Workforce   /   %d residents   •   $%d per day"%[g.population(),g.wages()])
	ui.text("Select a resident to assign a job. Crews choose sites automatically. Each shift lasts a day with 15 minutes to change your mind.")
	var roles=[]
	for role in g.ROLES:
		var n=g.workers(role).size()
		if n:roles.append("%s %d"%[role.capitalize(),n])
	ui.text("   •   ".join(roles))
	ui.row("Daily materials","%d wood   •   %d stone   •   %d metal"%[trade_totals.wood,trade_totals.stone,trade_totals.metal])
	if count("quarry") and count("mine"):ui.text("Miners split their time evenly between stone and metal.")
	if g.power("miner") and not count("mine") and not count("quarry"):ui.text("Miners can clear rock. Build a quarry or iron mine for steady output.")
	var shops=count("stand")+count("restaurant")+count("rum")
	var sales=shop_plan()
	ui.row("Local shops   •   %d staffed / %d"%[sales.size(),shops],"Last midnight   $%d"%desk.last_sales)
	if sales:
		var crates=0
		var cash=0
		for sale in sales:
			crates+=sale.crates
			cash+=sale.crates*sale.price
		ui.row("At current stock","%d crates for $%d"%[crates,cash])
		ui.text("At midnight the best clerks staff restaurants first ($8), then distilleries ($7) and stands ($5). Each sells level + 3 crates, or level + 2 at a stand. The home reserve is protected.")
	elif shops and desk.shops:ui.text("Assign a salesperson to sell crates at midnight.")
	ui.buttons([["Local shops   "+("On" if desk.shops else "Off"),toggle_shops,false,"Use a salesperson and stored crates per shop at midnight."],["Recruit",g.show_page.bind("Recruiting")],["Construction",g.show_page.bind("Build")]])
	for p in s.people:
		var wage=0 if p.status=="captured" else p.get("salary",2+int(p.level))
		var tag=p.status.capitalize() if p.status!="active" else p.role.capitalize()+"   L%d"%p.level
		ui.action("%s%s     •     %s     •     $%d / day"%["★ " if p.special else "",p.name,tag,wage],select.bind(p.id),p.status!="active")
		if p.id!=selected or p.status!="active":continue
		ui.text(JOBS[p.role])
		if p.role!="idle" and p.level<MAX_SKILL:
			var left=(120.*p.level-p.get("training",{}).get(p.role,0.))/(1.5 if count("school") else 1.)
			ui.row("Next level","%d h of work"%ceili(left))
		if locked(p):ui.row("Assigned","%d h remaining"%ceili(SHIFT-g.now()+p.shift))
		var opts=[]
		for role in g.ROLES:
			var lv=int(p.skills.get(role,1))
			opts.append(["%s  L%d  $%d"%[role.capitalize(),lv,p.get("salary",2+lv)],assign.bind(p,role),p.role==role or locked(p),JOBS[role]])
		ui.buttons(opts)

func research_page(ui):
	var rate=g.power("botanist") if count("lab") else 0
	if g.s.varieties.size()==Lab.VARIETIES.size():
		ui.heading("All varieties unlocked")
	else:
		ui.heading("Banana research   /   %d points daily"%rate)
		if not count("lab"):ui.action("Build a botany lab   •   Level 2",plan.bind("lab"))
		if not g.power("botanist"):ui.action("Assign a botanist",g.show_page.bind("Hiring"))
		if not desk.target:ui.text("Choose a project below to resume research.")
		ui.text("Each botanist earns one point per level daily. Switching projects preserves progress. Buyers may request new varieties.")
	for fruit in Lab.VARIETIES:
		var spec=Lab.VARIETIES[fruit]
		if fruit in g.s.varieties:
			ui.action("Plan a grove   •   "+fruit,plant.bind(fruit))
		elif eligible(fruit):
			var score=desk.points.get(fruit,0.)
			if desk.target==fruit:
				ui.heading("%s    %.1f / %d"%[fruit,score,spec.cost])
				ui.row("Time remaining","%.1f days"%((spec.cost-score)/rate) if rate else "Waiting for staff or lab")
			else:ui.action("Research %s   •   %.1f / %d"%[fruit,score,spec.cost],choose.bind(fruit))
		else:ui.row(fruit,"Requires "+", ".join(spec.needs))
