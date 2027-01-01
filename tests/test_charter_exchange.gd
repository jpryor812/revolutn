extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const House=preload("res://scripts/town/auction_house.gd")
const X=preload("res://scripts/estate/exchange.gd")
const Ledger=preload("res://scripts/town/rival_ledger.gd")
const Markets=preload("res://scripts/town/markets.gd")
var failures=0

func check(ok,label):
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)

func town():
	var t=Town.new()
	t.civic.estate={}
	t.civic.shipping=true
	t.day=1
	t.minute=480.
	t.money=1000
	t.set_facilities({"warehouse":1})
	X.open_day(t,1)
	t.civic.market_wire.events=[]
	t.firms=[{},{},{},{}]
	for i in range(1,4): Ledger.restore(t.firms[i],i)
	return t

func offer(t,port=0):
	var o=House._offer(t,port,20,800,0,1)
	X.quote(t,o,1)
	return o

func sellers():
	var t=town()
	var o=offer(t)
	check(o.sail_day==2 and o.pay_day==4 and offer(t,6).pay_day==7,"Near and far ports pay two and five days after departure")
	for i in 4:
		var booking=offer(t)
		check(Markets.reserve(t,booking,i),"Reserve slot %d"%i)
	check(X.get_sales(t,"havana",4).is_empty(),"Orders without cargo do not count as sellers")
	X.register(t,o,0,8)
	X.register(t,o,0,12)
	var s=X.get_sales(t,"havana",4)
	check(s.size()==1 and s["0"].crates==20 and X.price_at(o,s.size())==1000,"Split hulls count once at the upper limit")
	var price=1000
	for i in range(1,4):
		X.register(t,o,i,20)
		check(X.price_at(o,s.size())<price,"Another seller lowers the price")
		price=X.price_at(o,s.size())
	var single=offer(t,2)
	single.low_cents=470
	single.high_cents=780
	for i in 3: X.register(t,single,i,20)
	var receipt=X.clear_order(t,single,0,20)
	var sale=X.get_sales(t,"miami",5)
	var avg=preload("res://scripts/estate/market_desk.gd")._totals(sale).price
	check(receipt==115 and is_equal_approx(avg,5.73),"City average preserves price in cents before whole-dollar payout rounding")
	var captured=JSON.stringify(t.civic.exchange)
	t.civic.exchange=JSON.parse_string(captured)
	for i in [3,1,0,2]:
		var c=o.duplicate(true)
		check(X.clear_order(t,c,i,20)==120 and c.settled_cents==600 and c.sellers==4,"Same floor after reload regardless of settlement order")
	var note=X.get_sales(t,"havana",4)
	check(note["1"].gross==120 and note["0"].sold==20,"Revenue and actual delivered volume recorded")
	var lot=House._pass(o,1,2,t)
	var win=House.contract(lot,lot.max_cents-50)
	check(win.low_cents==550 and win.high_cents==950 and win.sail_day==3 and win.pay_day==5,"Passed lot re-dated once, both endpoints discounted")
	check(X.get_sales(t,"havana",5).is_empty() and X.get_sales(t,"new_orleans",4).is_empty(),"Each city and payment day clears separately")
	t.firms[1].cargo=[win]
	var baseline=X.odds(t,"havana",5)
	check(X.purchase(t,"havana") and not X.purchase(t,"havana") and t.money==1000-X.REPORT_COST,"Report purchased exactly once")
	check(X.odds(t,"havana",5)!=baseline and X.report_until(t,"havana")==7,"Purchased city report uses booked cargo")
	t.day=8
	check(X.report_until(t,"havana")<t.day and X.purchase(t,"havana"),"Seven-day report expires")

func closure():
	var t=town()
	var o=offer(t,1)
	t.trade.offers=[o]
	t.civic.market_wire.events=[{"kind":"strike","ports":["new_orleans"],"printed":1,"start":4,"end":4,"chance":100,"passes":{"1":2}}]
	X.quote(t,o,1)
	check(o.premium_pct>0,"Risk premium quoted before decision")
	check(t.trade._bind_order(o,"port"),"Sign city contract")
	o.departure=1440.
	o.shipped=20
	t.trade.receipts=[{"contract":o.id,"arrive":o.due,"receipt":o.due,"good":20,"ids":[],"hull":-1,"city":o.city}]
	X.register(t,o,0,20)
	for i in [1,2]:
		var trip={"arrive":o.due,"port":o.port,"sail_day":2,"pay_day":4}
		t.firms[i].voyages.append(trip)
		X.register(t,trip,i,20)
	t.day=4
	X.open_day(t,4)
	X.open_day(t,4)
	check(o.pay_day==5 and o.due==7199 and t.trade.receipts[0].arrive==7199,"Strike postpones payment only once")
	check(X.get_sales(t,o.port,4).keys()==["1"] and X.get_sales(t,o.port,5).size()==2,"Protected crew unloads, held shipments join next-day supply")
	check(t.firms[1].voyages[0].arrive==5759 and t.firms[2].voyages[0].arrive==7199,"Rivals respect the same strike")
	t.day=5
	X.open_day(t,5)
	t.minute=1439.
	t.trade.tick()
	check(o.state=="done" and o.sellers==2 and o.paid==roundi(20*X.price_at(o,2)*.01),"Delayed shipment pays on the new seller count")

func emergency():
	var t=town()
	var count=0
	for d in range(1,15):
		t.day=d
		t.civic.market_wire.events=[]
		var board=House._player_offers(t,d)
		for o in board:
			if o.get("emergency",false):
				count+=1
				check(not X.ranged(o) and o.pay_day==d+1 and o.sail_day==d+1,"Emergency order fixed and next-day")
				t.trade.offers=[o]
				check(t.trade.sign_problem(o.id)!="","No rescue shipments against future fruit")
				check(House.pass_offer(t,o.id) and not t.civic.auctions,"Passed emergencies expire")
			elif d==1: check(o.sail_day==1 and o.pay_day==3,"Opening order sails today and pays Day 3")
			else: check(X.ranged(o) and o.sail_day==d+1,"Ordinary private order sails tomorrow")
	check(count==4,"Two emergency offers per week")

func reload_town(t):
	var loaded=Town.new()
	loaded.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	loaded.firms=JSON.parse_string(JSON.stringify(t.firms))
	return loaded

func rush_closure():
	var t=town()
	var rush=House._offer(t,0,10,1250,0,1)
	rush.emergency=true
	X.quote(t,rush,1)
	t.trade.offers=[rush]
	for i in 10: t._new_crate("ship",t.VL.STOREHOUSE)
	check(t.trade.accept(rush.id),"A spare shipment qualifies for the rush order")
	t.civic.market_wire.events=[{"kind":"strike","ports":["havana"],"printed":1,"start":2,"end":3,"chance":100,"passes":{}}]
	t.trade.Charter.dispatch(t.trade)
	check(t.trade.voyages.is_empty() and t.crates_at("ship").size()==10,"Today's stock stays at the pier until tomorrow")
	t.day=2
	t.minute=0.
	X.open_day(t,2)
	check(rush.sail_day==2 and rush.pay_day==4 and rush.original_day==2,"Announced closure keeps sailing date and moves cash to first open day")
	t.trade.Charter.dispatch(t.trade)
	check(t.trade.voyages.size()==1 and t.trade.voyages[0].receipt==5759.,"Rush cargo sailing during a closure waits for payment")
	check(X.get_sales(t,"havana",2).is_empty() and X.get_sales(t,"havana",4).get("0",{}).get("crates",0)==10,"Rush cargo affects supply only on its revised date")
	t=reload_town(t)
	rush=t.trade.contracts[0]
	var forecast=t.trade.project(3).daily
	check(forecast[0].paid==0 and forecast[1].paid==0 and forecast[2].paid==125,"Reloaded forecast preserves fixed cash on reopening day")
	for d in [2,3,4]:
		t.day=d
		t.minute=1439.
		X.open_day(t,d)
		t.trade.tick()
		t.trade.tick()
		check(rush.paid==(125 if d==4 else 0),"Fixed cash paid once on reopening • Day %d"%d)
	check(X.get_sales(t,"havana",4)["0"].sold==10,"Repeated ticks do not double-count delivered cargo")

func projected_prices():
	var t=town()
	var o=offer(t)
	for i in 20: t._new_crate("ship",t.VL.STOREHOUSE)
	t.trade._bind_order(o,"port")
	X.purchase(t,"havana")
	var price=t.trade.project(4).daily[3].paid
	t.firms[1].cargo=[offer(t)]
	var changed=t.trade.project(4).daily[3].paid
	check(changed<price and changed==roundi(20*X.expected(t,o)*.01),"Paid forecast updates after a rival accepts cargo during planning")
	check(t.trade.total(o)==changed and X.caption(o) in t.trade.sum_text(o) and t.trade.pay_day(o)==4,"Shared receipt helpers show the same estimate and payday as the contract")
	check(not X.get_sales(t,o.port,4) and not t.trade.voyages and not o.has("settled_cents"),"Projections do not manifest shipments or settle live rates")

func shared_manifest():
	var t=town()
	var f=t.firms[1]
	var o=offer(t)
	t.trade._bind_order(o,"port")
	check(House._accept_rival(t,1,offer(t),1),"Rival signs the same destination and date")
	for i in 20: t._new_crate("ship",t.VL.STOREHOUSE)
	f.stock=[{"strain":"Gros Michel","n":20,"at":"ship","day":1}]
	f.storage=20
	Ledger.dispatch(t,f,480.)
	check(f.voyages.is_empty() and f.storage==20,"Rival cannot depart a day early")
	t.day=2
	t.minute=0.
	X.open_day(t,2)
	Ledger.dispatch(t,f,1440.)
	t.trade.Charter.dispatch(t.trade)
	check(f.voyages.size()==1 and t.trade.voyages.size()==1 and not f.receipts and not o.paid,"Both companies manifest once without advance cash")
	t=reload_town(t)
	t.day=3
	var next=offer(t,1)
	next.sail_day=3
	next.pay_day=5
	next.due=7199.
	next.crates=80
	next.expires=4320.
	t.trade.offers=[next]
	var trial=t.trade.project(7,[next]).plan[next.id]
	check(trial.left==80 and trial.ships.is_empty() and "Day 4" in trial.reason,"No projected shipment while the schooner is away")
	check(t.trade.afloat(0,t.trade.now()) and t.firms[1].back[0]==4320.,"Both hulls stay away through Day 3")
	check("Day 4" in t.trade.sign_problem(next.id) and not t.trade.accept(next.id),"Lone schooner returning Day 4 cannot accept 80 crates for Day 3")
	t.civic.fleet.append("schooner")
	check(t.trade.sign_problem(next.id)=="","Another eligible ship frees the sailing")
	f=t.firms[1]
	o=t.trade.contracts[0]
	t.day=4
	t.minute=1439.
	X.open_day(t,4)
	Ledger.settle(t,f,t.trade.now())
	t.trade.tick()
	var gross=roundi(20*X.price_at(o,2)*.01)
	check(f.receipts==gross and o.paid==gross and o.sellers==2,"Real rival and player receive the same two-seller quote after reloading")
	check(X.get_sales(t,"havana",4)["1"].sold==20 and X.get_sales(t,"havana",4)["0"].sold==20,"Both companies reached the physical delivery log")

func _initialize():
	shared_manifest()
	rush_closure()
	projected_prices()
	sellers()
	closure()
	emergency()
	quit(failures)
