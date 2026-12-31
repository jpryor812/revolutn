extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Ledger=preload("res://scripts/town/rival_ledger.gd")
const House=preload("res://scripts/town/auction_house.gd")
const Exchange=preload("res://scripts/estate/exchange.gd")
var t
var s
var g=self
var failures=0
func upkeep(_i): return 0
func rival_botany(_i): return 0
func benefits(_i): return []
func discovered(_fruit,_i,_d): pass
func check(ok,label):
	if not ok: failures+=1
	print(("PASS " if ok else "FAIL ")+label)

func check_strategy():
	var o=House._offer(t,1,40,625,1,1)
	Exchange.quote(t,o,1)
	var margin=House.Strategy.score(t,o,2)
	var volume=House.Strategy.score(t,o,1)
	t.civic.market_wire.events=[{"kind":"weather","ports":["new_orleans"],"start":4,"end":4,"chance":75,"passes":{}}]
	var cautious=House.Strategy.score(t,o,2)/margin
	var bold=House.Strategy.score(t,o,1)/volume
	check(cautious<bold and bold<1.,"Public storm warnings deter the margin trader more than the volume trader")
	t.civic.market_wire.events=[]
	Exchange.register(t,o,3,40)
	check(House.Strategy.score(t,o,2)<margin,"Confirmed competing shipments reduce expected earnings")
	t.civic.exchange.days={}
	var firm=t.firms[1].duplicate(true)
	firm.daily_supply=100
	firm.room=100
	var second=o.duplicate()
	second.id+=1
	o.passed_by=0
	second.passed_by=2
	t.civic.auctions=[o,second]
	check(House.Strategy.bid_fits(t,firm,o) and not House.Strategy.bid_fits(t,firm,second),"Sealed bids respect the single available ship")
	var own=o.duplicate()
	own.passed_by=1
	own.id+=2
	t.civic.auctions.append(own)
	check(not House.Strategy.bid_fits(t,firm,own),"A company cannot reserve its own pass")
	o.bid_cents=Exchange.minimum_bid(o)
	check(House.Strategy.bid_fits(t,firm,o),"Player’s sealed amount does not influence rival capacity planning")
	firm.back[0]=2880.
	check(not House.Strategy.room(t,firm,o),"A hull returning the next day cannot sail today")
	t.civic.auctions=[]

func check_legacy_migration():
	var saved=Town.new()
	saved.civic.estate={}
	saved.civic.shipping=true
	saved.civic.market_day=1
	var submitted=House._pass(House._offer(saved,0,20,700,0,1),1,1)
	submitted.bid_cents=650
	var pending=House._pass(House._offer(saved,0,20,700,0,1),2,1)
	saved.civic.auctions=[submitted,pending]
	var untouched=submitted.duplicate(true)
	House.refresh(saved)
	check(submitted==untouched and House.pending(saved)[0].price_cents==650,"Preserve a sealed bid placed under legacy pricing")
	check(Exchange.ranged(pending) and pending.sail_day==2,"Refresh unbid lots into dated ranges")
	var quoted=pending.duplicate(true)
	House.refresh(saved)
	check(pending==quoted,"Repeated refresh never compounds an offer premium")

func _initialize():
	check_legacy_migration()
	t=Town.new()
	t.civic.market_seed=1910
	t.civic.shipping=true
	t.civic.estate={}
	t.minute=0.
	s={"villages":[],"heroes":[],"firms":[{},{},{},{}]}
	t.firms=s.firms
	for i in range(1,4): Ledger.restore(t.firms[i],i)
	# Avoid a particular natural draw being required for a repeatable test.
	Exchange.open_day(t,1)
	t.civic.market_wire.events=[]
	t.civic.market_wire.rng="1906"
	t.start_company()
	check_strategy()
	var early_awards=0
	for d in range(1,17):
		t.day=d
		t.minute=0.
		House.refresh(t)
		for i in range(1,4): Ledger.operate(self,d,i)
		if d==1:
			for f in t.firms.slice(1):
				check(f.cargo.size()==1 and f.passed.size()==1 and f.cargo[0].sail_day==2,"One ship, one exclusive sailing for firm %d"%f.company_id)
				check(not f.voyages,"No early deliveries")
			check(t.firms[1].cargo[0].port!=t.firms[2].cargo[0].port,"Volume and margin lead to different destinations")
		t.minute=1439.
		Ledger.settle_all(t)
		House.close_day(t)
		if d>=2 and d<=10:
			var results=t.civic.bid_history[0].results
			for lot in results:
				if lot.winner<=0: continue
				early_awards+=1
				check(lot.winner!=lot.passed_by and lot.sail_day==d+1,"Rival accepts only another company's pass for tomorrow")
				var signed=t.firms[lot.winner].cargo.filter(func(o):return o.id==lot.id)
				check(signed.size()==1 and signed[0].low_cents==lot.low_cents-(lot.max_cents-lot.winning),"Winning bid binds exactly one discounted cargo lot")
		if d==10: check(early_awards>0,"Rivals keep room to compete for attractive public lots in the first ten days")
		if d==2:
			check(Exchange.get_sales(t,"havana",4).size()+Exchange.get_sales(t,"new_orleans",4).size()==3,"All three rivals dispatched orders on Day 2")
		for f in t.firms.slice(1):
			if d<4 and f.receipts: check(false,"No early payments")
	for i in range(1,4):
		var f=t.firms[i]
		check(f.receipts>0 and f.orders>=6 and f.cash>0,"Firm %d receives delayed payments and keeps trading"%i)
		check(f.missed<f.orders,"Most orders fulfilled for firm %d"%i)
	quit(1 if failures else 0)
