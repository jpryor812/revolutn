extends SceneTree
## Exercise the live charter market, register and hourly return handler
## without constructing a world or simulating political or combat outcomes.
const Town=preload("res://scripts/town/town.gd")
const Rivals=preload("res://scripts/town/rivals.gd")
const Ledger=preload("res://scripts/town/rival_ledger.gd")
const Auction=preload("res://scripts/town/auction_house.gd")
const US=preload("res://scripts/town/us_network.gd")
var t
var g=self
var s
var failures=0
func upkeep(_i): return 0
func rival_botany(_i): return 0
func benefits(_i): return []
func discovered(_fruit,_i,_d): pass
func check(ok,description):
	if not ok:
		print("FAIL ",description)
		failures+=1
	else: print("PASS ",description)

func fresh(seed_value):
	t=Town.new()
	t.civic.market_seed=seed_value
	t.civic.shipping=true
	s={"villages":[],"heroes":[],"firms":[{},{},{},{}]}
	t.firms=s.firms
	for i in range(1,4): Ledger.restore(s.firms[i],i)
	t.minute=0.

func restore():
	var town=JSON.parse_string(JSON.stringify(t.save_state()))
	s=JSON.parse_string(JSON.stringify(s))
	t=Town.new()
	t.load_state(town)
	t.firms=s.firms
	for i in range(1,4): Ledger.restore(s.firms[i],i)

func test_firm():
	fresh(1906)
	var f=s.firms[1]
	t.start_company()
	for i in range(1,4):
		var rival=s.firms[i]
		check(rival.cash==t.money and rival.grove==14 and rival.people==12 and rival.boats==1 and rival.room==0,"Same starting assets %d"%i)
		check(rival.roster.map(func(p):return p.job)==t.Economy.CREW and rival.payroll==t.daily_wages() and rival.payroll==96,"Same starting jobs and pay %d"%i)
		check(rival.wood==5 and rival.stone==5 and rival.metal==5 and rival.cloth==4,"Same supplies %d"%i)
	check(f.roster[0].name=="Alba Lara" and f.cycle==280 and f.defense==12,"Named workers and actual farmer/guard levels")
	Rivals.morning(self,1,1)
	check(f.cash==536 and f.assets==450 and f.room==80 and f.wood==0 and f.stone==1 and f.driver_level==2,"Plot and warehouse paid in cash and materials")
	check(f.grove==16 and f.grown==14 and f.storage==12 and f.wholesale==0,"Two starter crates planted, no free sales")
	check(f.cargo.size()==2 and f.cargo[0].left==20 and f.cargo[1].left==40 and f.cargo[1].price_cents==625,"Identical first buyers")
	var stamp=JSON.stringify(f)
	Rivals.morning(self,1,1)
	check(stamp==JSON.stringify(f),"Repeated day is inert")
	t.minute=299.
	Ledger.settle_all(t)
	check(f.grown==14,"Wait for farmer-adjusted crop")
	t.minute=300.
	Ledger.settle_all(t)
	check(f.grown==30 and f.storage==28 and f.voyages.is_empty(),"Second crop waits for dock transport")
	restore()
	f=s.firms[1]
	stamp=JSON.stringify(f)
	Rivals.morning(self,1,1)
	check(stamp==JSON.stringify(f),"Repeated day after reload is inert")
	t.minute=1438.
	Ledger.settle_all(t)
	check(not f.history and f.cash==536,"No premature receipts or pay")
	t.minute=1439.
	Ledger.settle_all(t)
	Ledger.settle_all(t)
	check(f.expenses==104 and f.orders==1 and f.wholesale==8 and f.cash==536+125+f.wholesale-104 and f.history["1"]==7+f.wholesale,"One real payroll, upkeep, galley and delivery at close")
	var hire=f.roster.pop_back()
	Ledger.sync(f)
	check(f.people==11 and f.payroll==96-t.Economy.wage(hire.level),"Transfer changes workforce and payroll")
	f.cash=12000
	check(Ledger.buy_ship(t,f,"schooner") and f.cash==11300 and f.boats==2,"Ship uses posted shipyard price")
	check(not Ledger.buy_ship(t,f,"coaster"),"Locked class cannot be obtained by waiting")
	f.office_era=1
	f.owner_level=2
	check(Ledger.buy_ship(t,f,"coaster") and f.cash==8300 and f.fleet==["schooner","schooner","coaster"],"New class requires full payment")
	fresh(1906)
	f=s.firms[1]
	f.business_day=1
	Ledger.Staff.work(t,f,2639.)
	check(f.wood==5 and f.metal==5,"No daily resource grant")
	Ledger.Staff.work(t,f,1.)
	check(f.wood==25 and f.stone==9 and f.metal==13,"Two lumberjacks and two miners deliver full loads")
	Ledger.Staff.work(t,f,14400.-2640.)
	check(f.roster[0].level==3 and f.payroll==120 and f.cycle==240,"Training changes wages and cycle together")
	Ledger.hire(f,1)
	Ledger.Staff.retention(f,1439.)
	check(f.people==13,"Unmet needs allow one full day")
	Ledger.Staff.retention(f,1.)
	check(f.people==12,"One departure per day")
	f.facilities.warehouse=1
	Ledger.sync(f)
	Ledger._add(f,"Gros Michel",90,1)
	Ledger._galley(t,f)
	check(f.storage==80 and f.cash==1000,"No vehicle means no galley revenue")
	f.stock[0].at="ship"
	Ledger._galley(t,f)
	check(f.storage==76 and f.cash==1008,"Staging and galley caps")

func test_shared_bonuses():
	fresh(1910)
	t.start_company()
	var f=s.firms[1]
	var staff=Ledger.Staff
	for role in ["Architect","Engineer","Agronomist","Negotiator"]:
		staff.Rules.teach(f,role)
		staff.Rules.teach(t.civic,role)
	staff.sync(f)
	check(is_equal_approx(staff.factor(f),1.1) and f.profession_perks==t.civic.profession_perks,"Shared production and trade perks")
	f.business_day=1
	staff.work(t,f,2244.)
	check(f.wood==25 and f.metal==13,"Engineer and architect cut both level-two load times by 15 percent")
	staff.signing_bonus(f,{"bonus":"toolbox"})
	staff.signing_bonus(f,{"bonus":"savings"})
	check(f.wood==40 and f.metal==28 and f.cash==1040,"Signing bonuses go to the winning company")
	t.trade.contracts=[{"state":"done"}]
	f.orders=1
	f.sales_hours={"1":5760.}
	t.civic.sales_hours=f.sales_hours.duplicate()
	t.day=2
	var mine=Auction._player_offers(t,2)
	var theirs=Auction._rival_offers(t,1,2)
	check(mine.size()==theirs.size() and mine[0].price_cents==theirs[0].price_cents and mine[1].crates==theirs[1].crates,"Identical sales experience and perks yield the same quote")
	fresh(1906)
	Rivals.morning(self,1,1)
	var direct=s.firms[1].duplicate(true)
	for minute in range(1,1440): Ledger.advance(t,s.firms[1],minute)
	Ledger.advance(t,direct,1439.)
	f=s.firms[1]
	check(f.grown==direct.grown and f.storage==direct.storage and f.cash==direct.cash and f.history==direct.history and f.next_crop==direct.next_crop,"One-minute updates match a skipped day")

func test_convoy():
	fresh(1907)
	var f=s.firms[1]
	f.cash=13000
	Ledger.buy_ship(t,f,"schooner")
	f.facilities={"warehouse":1,"rack":5}
	Ledger.sync(f)
	var job=Auction._offer(t,0,240,2000,0,1)
	job.competitive=true
	check(Auction._accept_rival(t,1,job,1),"Reserve shared demand once")
	f.cargo[0].due_minutes=1439.
	Ledger._add(f,"Gros Michel",240,1)
	f.stock[0].at="ship"
	f.back[1]=1.
	Ledger.dispatch(t,f,0.)
	check(not f.voyages and f.storage==240 and f.cargo.size()==1,"Absent hull blocks entire convoy")
	f.back[1]=0.
	var before=f.cash
	Ledger.dispatch(t,f,0.)
	check(f.cash==before and f.storage==0 and not f.cargo and f.voyages.size()==1,"No premature payment")
	check(f.voyages.front().berths==[0,1] and f.voyages.front().hulls==f.hull_ids,"Real berths assigned")
	restore()
	f=s.firms[1]
	t.minute=1438.
	Ledger.settle_all(t)
	check(f.orders==0 and f.cash==before,"Returns do not pay one minute early")
	t.minute=1439.
	Ledger.settle_all(t)
	Ledger.settle_all(t)
	check(f.orders==1 and f.wins==1 and f.cash==before+4800 and f.sales==4800,"Exact deadline pays full signed terms once")
	check(t.civic.orders_booked[job.booking].landed==240,"One delivery consumes booked quota")
	var unfilled=Auction._offer(t,1,50,625,0,1)
	Auction._accept_rival(t,1,unfilled,1)
	f.cargo[0].due_minutes=1440.
	t.day=2
	t.minute=0.
	Rivals.morning(self,2,1)
	check(f.missed==1 and f.expenses==32 and f.wins==1,"Rounded failure fee without a phantom win")
	check(not t.civic.orders_booked[unfilled.booking].slots,"Expired quota released")

func test_rail():
	fresh(1910)
	var f=s.firms[2]
	f.cash=30000
	check(US.buy(t,"memphis",2,f) and not t.civic.access.has("memphis"),"Fund rail with delayed access")
	t.day=2
	check(US.refresh(t).has("memphis"),"Open shared link on schedule")
	var job=Auction._offer(t,1,80,1200,0,2)
	job.inland="memphis"
	Auction._accept_rival(t,1,job,2)
	var other=s.firms[1]
	other.facilities={"warehouse":1,"rack":1}
	Ledger.sync(other)
	Ledger._add(other,"Gros Michel",80,2)
	other.stock[0].at="ship"
	Ledger.dispatch(t,other,1440.)
	check(other.voyages.size()==1 and other.voyages.front().back==3360. and other.voyages.front().arrive==5759.,"Release berth before rail receipt")
	Ledger.settle(t,other,3360.)
	check(other.orders==0,"No payment at gateway")
	Ledger.settle(t,other,5759.)
	check(other.orders==1 and other.wins==0 and other.tolls==1280 and t.civic.toll_credits["2"]==1280,"Private order pays tolls, no auction win")
	s.villages=[{"site":"v0","owner":1,"rate":5}]
	t.civic.distress=3
	t.owed=100
	t.civic.estates.v0={"name":"Playa","capacity":120,"stock":[],"trees":4,"next":1440.,"defense":1,"distance":600,"district":"farm","population":20,"founding_population":20,"growth_at":5760.}
	Ledger._villages(self,other,1,2,1440.)
	check(other.partners==1 and other.share==5 and other.storage==16 and t.civic.estates.v0.stock[0].n==8 and other.rigs.has("small"),"Player insolvency does not halt rival partner collections")
	s.villages[0].owner=0
	Ledger._villages(self,other,1,3,2880.)
	check(other.partners==0 and other.storage==16 and not other.share,"Loss of access stops collection")
	s.villages=[{"site":"v0","owner":1},{"site":"v1","owner":1}]
	other.facilities.rack=15
	Ledger.sync(other)
	other.cash=100000
	other.track={"v0":true,"v1":true}
	other.expenses=0
	for key in ["v0","v1"]:
		var site=t.civic.estates.v0.duplicate(true)
		site.stock=[{"strain":"Gros Michel","born":2880.,"n":400}]
		site.next=4320.
		t.civic.estates[key]=site
	Ledger._villages(self,other,1,3,2880.)
	check(other.cash==70000 and other.expenses==46 and other.rigs.count("train")==1,"One train purchase and upkeep for two connected stops")
	check(other.storage==616 and not t.civic.estates.v0.stock and t.civic.estates.v1.stock[0].n==200,"The second station uses only the remaining 200 train spaces")

func simulate(seed_value):
	fresh(seed_value)
	var violations=0
	for d in range(1,151):
		t.day=d
		t.minute=0.
		t.trade.morning()
		for i in range(1,4):
			Rivals.morning(self,d,i)
			var f=s.firms[i]
			if f.history.size()!=d-1 or f.storage>f.room or f.storage!=t.Freight.count(f.stock) or f.boats!=f.hull_ids.size() or f.boats>6 or f.grove>24: violations+=1
			var away=[]
			for v in f.voyages:
				if v.back<=t.trade.now(): continue
				for j in v.berths:
					if j in away: violations+=1
					away.append(j)
		if d in [27,73,122]: restore()
		t.minute=1439.
		Ledger.settle_all(t)
	check(violations==0,"No duplicate berth or missing date over 150 days")
	for i in range(1,4):
		var f=s.firms[i]
		print("Seed %d, company %d: cash $%d, %d ships, %d groves, %d exports, %d competitive, %d missed, %d links, %d score before politics"%[seed_value,i,f.cash,f.boats,f.grove,f.orders,f.wins,f.missed,f.links,f.score])
		check(f.orders>0 and f.profit>0 and f.history.has("150") and f.wins<=f.orders,"Company %d maintains real export activity"%i)

func _initialize():
	test_firm()
	test_shared_bonuses()
	test_convoy()
	test_rail()
	for n in [1906,236690,24680]: simulate(n)
	print("CHARTER RIVALS FAILURES ",failures)
	quit(failures)
