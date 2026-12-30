extends SceneTree
## Management start. Use live placement, construction, paid purchases and forecasts.
## Model field outcomes separately. No skill spending, shop income or cart loot.
var g
var plots=[]
var plan=[]
var ambitious=false
var match_wages=false
var sales_only=false
var promises=["boat","house","statue","band"]
var delay
var delegate=false
var village_fights=0
var balanced=true
var first={}
var raids=0
var carts=0
var minor=0
var idle=0
var events=0
var signed=0
func _initialize():run.call_deferred()

func construct(kind):
	var b=g.build
	var d=b.C.ITEMS[kind]
	if g.s.level<d.level:return false
	var price=b.cash_cost(d)
	for k in ["wood","metal","stone"]:price+=g.economy.lot_price(k,maxi(0,d[k]-g.s[k]))
	if g.s.cash<price+400:return false
	for k in ["wood","metal","stone"]:g.economy.supply(k,d[k]-g.s[k])
	b.selected=kind
	var candidates=plots
	if kind=="shipyard":
		candidates=[]
		for x in range(-70,80,4):
			for y in range(60,84,2):candidates.append(Vector2(x,y))
	var done=false
	if b.expansion_lot(kind):candidates=plots.filter(func(p):return g.s.cleared.has(g.land._tile(p)))
	for p in candidates:
		if b.problem([p])=="":
			done=b.commit([p])
			break
	b.selected=""
	return done

func politics():
	var s=g.s
	var council=g.council
	for i in s.villages.size():
		var v=s.villages[i]
		if v.partner:
			if v.threat>v.security+int(v.loyalty/20.) and s.cash>1200:
				g.economy.supply("metal",5-s.metal)
				council.aid(i,"security")
			if v.migrants and g.population()<32 and mini(s.food,mini(s.water,s.beds))>g.population():
				council.choose_residents(i)
				for p in v.picks:
					if v.picks.filter(func(w):return w.on).size()>=s.beds-g.population():break
					council.toggle_pick(i,p)
				council.welcome(i)
				g.close_page()
		elif v.seen and v.owner<0 and s.cash>3000 and g.now()>=v.retry:
			var d=council.SITES[i]
			if d[5] in ["metal","wood","stone"]:g.economy.supply(d[5],d[6]-s[d[5]])
			if not council.can_pay(i):continue
			if not v.pledged:
				g.pay(d[7])
				s[d[5]]-=d[6]
				v.pledged=true
			council.c.selected=i
			g.mission="village"
			village_fights+=1
			council.result(true)
			council.sign_pact(i)
			g.mission=""
	for p in g.workers("idle"):
		for role in ["scout","botanist","farmer","guard","salesperson"]:
			if g.workers(role).size()<{"scout":2,"botanist":3,"farmer":8,"guard":7,"salesperson":10}[role]:
				g.town.assign(p,role)
				break
	for c in s.race.cards:
		if c.winner or c.close<=g.now():continue
		if ambitious:
			if sales_only and (c.role!="salesperson" or s.race.perks.has(c.role)):continue
			if g.population()>=35 or s.cash<9000:continue
			var offer=g.Payroll.regular(c.level) if match_wages else 40
			g.race.adjust(c,offer-c.daily)
			for id in promises:g.race.promise(c,id)
		else:g.race.adjust(c,30-c.daily)
		for k in 12:g.race.pitch(c,k)

func manage():
	var s=g.s
	var sim=g.economy
	var e=s.econ
	if not s.vehicles:sim.buy_rig("small")
	for j in 2:
		var done=false
		for kind in plan.slice(0,8):
			if construct(kind):
				plan.erase(kind)
				done=true
				break
		if not done:break
	if not g.town.desk.target and g.sites("lab"):
		for f in g.town.Lab.VARIETIES:
			if g.town.eligible(f):
				g.town.choose(f)
				break
	politics()
	if g.office.ready(g) and s.cash>g.office.TERMS[s.era+1][0]+1500:
		g.office.improve(g)
		first[str(s.era)]=s.week
	if e.fleet.size()<2 and s.cash>3200:sim.buy_ship("schooner")
	if s.era and s.cash>9500 and e.fleet.size()<3:sim.buy_ship("coaster")
	if s.era>=2 and s.cash>32000 and e.fleet.size()<5:sim.buy_ship("freighter")
	if s.era==3 and s.cash>100000 and e.fleet.size()<6:sim.buy_ship("liner")
	if s.vehicles.size()<2 and s.week>20 and s.cash>2000:sim.buy_rig("small")
	if s.week<=delay:return
	sim.recompute()
	var offers=e.offers.duplicate()
	offers.sort_custom(func(a,b):return sim.price(a)>sim.price(b))
	var accepted=0
	for o in offers:
		if sim.outstanding(e).size()>=sim.slots():break
		if o.fruit!="Gros Michel" or not sim.convoy(e.fleet,o):continue
		var q=sim.quote(o)
		if q.landed==o.n and q.other_short==0 and not q.delay:
			sim.sign(o.id)
			accepted+=1
	signed+=accepted
	if not accepted and not g.turns.tasks(g):idle+=1

func run():
	var args=OS.get_cmdline_user_args()
	ambitious="bid" in args
	# Hold salary, eligibility and pitch policy constant when comparing deposits.
	if "pair" in args:promises=["boat","house"]
	elif "modest" in args:promises=["band","statue"]
	elif "three" in args:promises=["band","statue","house"]
	elif "salary" in args:promises=[]
	if "share" in args:promises.push_front("share")
	match_wages="match" in args
	sales_only="sales_only" in args
	delegate="guards" in args
	delay=int(args[1]) if args.size()>1 else 0
	seed(int(args[0]) if args else 24680)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	g.town.founding_village()
	for x in range(-92,97,4):
		for y in range(-72,61,4):plots.append(Vector2(x,y))
	plots.sort_custom(func(a,b):return a.length_squared()<b.length_squared())
	plan=Array("tower tower well coop church mine quarry farm farm lab duplex pump ranch church tower tower duplex church tower packing farm farm duplex church tower farm farm shipyard farm farm farm farm farm farm warehouse garage".split(" "))
	plan.insert(20,"church")
	plan.insert(21,"church")
	plan.insert(22,"church")
	if ambitious and not sales_only:plan.append_array(["duplex","church","tower"])
	g.build.selected="clear"
	var tiles=[]
	for x in [50,60,70,-80,-90,-70,-60,-50,-40,40,30,20,-30,-20]:
		for z in range(40,-61,-10):
			var p=Vector2(x,z)
			if not g.build.problem([p]):tiles.append(p)
	g.build.commit(tiles.slice(0,65))
	g.build.selected=""
	var s=g.s
	g.turns.resolving=true
	for turn in range(1,151):
		manage()
		var before=s.econ.signed.duplicate()
		var r=g.turns.Review.resolve(g,g.turns.TICKS)
		for order in before:
			if order.delivered<order.n and not s.econ.signed.has(order):print("MISSED Week ",turn," ",order)
		g.turns.Letters.weekly(g)
		g.turns.Review.close(g,r)
		if r.net!=r.earned-r.spent:
			push_error("Unbalanced weekly report on turn %d"%turn)
			balanced=false
		if g.now()>=s.defense.due:
			raids+=1
			if not s.defense.get("major",false):minor+=1
			if delegate and g.turns.Guards.home_odds(g):
				s.prep=g.combat.warning_hours()
				g.turns.Guards.hold(g,s.defense.raids)
			else:
				# Personal combat modeled as 80% successful with partial knockout credit.
				var won=raids%5!=0
				s.kills+=int(s.defense["size"]*(.7 if won else .25))
				if won:
					s.wins+=1
					s.clean_defenses=s.get("clean_defenses",0)+1
					g.earn(20)
				g.combat.schedule()
		for ev in g.pending:
			if ev[0]=="Government freight":carts+=1
		events+=g.pending.size()
		g.pending.clear()
		g.ui.pop.hide()
		if s.cash>=500000 and not first.has("cash"):first.cash=turn
		if g.race.eligible() and not first.has("palace"):first.palace=turn
		if s.race.threat>=0 and not first.has("threat"):first.threat=turn
		if s.race.win and not first.has("loss"):first.loss=turn
		if turn==125:print("PRESSURE raids, minor, won, cart offers, liberation fights ",[raids,minor,s.wins,carts,village_fights])
		if turn in [10,30,60,90,120,150]:
			print("TURN ",turn," cash ",s.cash," people ",g.population()," projects ",s.projects," next ",plan.slice(0,1)," varieties ",s.varieties.size()," orders ",s.orders," ships ",s.econ.fleet.size()," milestones ",[0,1,2,3,4].map(g.race.ready_count)," picked/sent/spoiled ",[s.econ.picked,s.econ.shipped,s.econ.lost])
	print("PERKS ",s.race.perks.keys())
	var letters=s.rivals.map(func(f):return f.get("letters",0))
	print("TRADE INVITATIONS ",letters)
	print("CONTESTS ",s.race.cards.size()," hired ",s.race.cards.filter(func(c):return c.winner=="Your company").size()," service gaps ",g.town.shortages)
	print("BALANCE ",s.seed," delay ",delay," milestones ",first," raids/minor/carts ",[raids,minor,carts]," idle ",idle," events ",events," signed ",signed," pending ",s.econ.signed.size()," paid ",s.orders)
	var failed=not balanced or s.week!=151 or s.orders<100 or raids<15 or raids>26 or first.get("threat",0)<100
	if not args:
		failed=failed or letters.min()<1
		failed=failed or s.era!=3 or not first.has("palace") or first.palace<100 or first.palace>150 or first.get("loss",151)>150 or first.palace>=first.loss
		failed=failed or s.econ.lost>s.econ.picked*.15 or s.orders+s.econ.signed.size()!=signed
	print("SUMMARY ",int(failed)," errors")
	quit(int(failed))
