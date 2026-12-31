extends SceneTree
const Town=preload("res://scripts/town/town.gd")
var failures:=0

func check(value:bool, label:String):
	print(("PASS " if value else "FAIL ")+label)
	if not value: failures+=1

func _initialize():
	var t=Town.new()
	t.civic.facilities={"warehouse":1,"rack":4}
	t.civic.shipping=true
	t.civic.sell_extra=false
	t.reserve=0
	var tr=t.trade
	var o=tr._offer_from(tr.port("havana"),"Existing",160,5,2.)
	var candidate=tr._offer_from(tr.port("havana"),"Second",100,5,2.)
	tr.offers=[o,candidate]
	for i in 240: t._new_crate("store",t.VL.STOREHOUSE)
	check(tr.accept(o.id),"Signing first 160")
	var original=hash(t.save_state())
	var before=Time.get_ticks_msec()
	var out=tr.project(6,[candidate])
	print("Unstaffed 240 stock six-day forecast ms ",Time.get_ticks_msec()-before)
	var line=out.plan[candidate.id]
	check(line.covered==80 and line.short==20,"240 cannot cover 160 + 100")
	check(out.daily.size()==6 and out.daily[0].opening==240 and out.daily[3].spoiled==240 and out.daily[3].closing==0,"Full aged balance expires on day four")
	check(hash(t.save_state())==original,"Preview state untouched")
	tr.cancel(o.id)
	out=tr.project(6,[candidate])
	check(out.plan[candidate.id].short==0 and out.plan[candidate.id].left==100 and "driver" in out.plan[candidate.id].reason,"Paused update sees restored supply but missing labor")
	t.hire("chencho","farmer")
	var key=t.Freight.buy(t,"small")
	check(t.Freight.assign(t,key,"chencho"),"Freight assignment")
	original=hash(t.save_state())
	before=Time.get_ticks_msec()
	out=tr.project(6,[candidate])
	print("Driven cart six-day forecast ms ",Time.get_ticks_msec()-before)
	line=out.plan[candidate.id]
	check(not line.left and line.eta==tr.Charter.close_at(line.first+960.),"Driven rig covers 100 and pays at close")
	check(hash(t.save_state())==original,"Preview leaves real rig and budget alone")
	check(out.daily.reduce(func(n,d):return n+d.paid,0)==500,"Correct return value")
	out.daily[0].paid=50000
	before=Time.get_ticks_msec()
	out=tr.project(6,[candidate])
	print("Cache hit ms ",Time.get_ticks_msec()-before)
	check(out.daily[0].paid!=50000,"Projection cache protected")
	t.civic.dock_blocked=true
	out=tr.project(6,[candidate])
	check(out.plan[candidate.id].left==100 and not out.daily[0].shipped,"Pier access rechecked synchronously")
	t=Town.new()
	tr=t.trade
	var first=tr.offers[0].duplicate(true)
	first.award_time=1440.
	first.competitive=true
	t.set_facilities({"warehouse":1})
	for i in 20: t._new_crate("store",t.VL.STOREHOUSE)
	t.civic.shipping=true
	t.reserve=0
	t.set_facilities({"warehouse":1})
	t.hire("chencho","farmer")
	t.Freight.assign(t,t.Freight.buy_cart(t),"chencho")
	out=tr.project(6,[first])
	check(out.daily[0].bids==0 and out.daily[1].bids==20 and out.daily[1].shipped==0,"Bid loads only after award and once")
	test_convoy()
	test_net_payment()
	test_ages()
	print("CHARTER FORECAST FAILURES ",failures)
	quit(failures)

func test_convoy():
	var t=Town.new()
	var tr=t.trade
	t.civic.facilities={"warehouse":1,"rack":4}
	t.civic.fleet=["schooner","schooner"]
	t.reserve=0
	t.civic.sell_extra=false
	var order=tr._offer_from(tr.port("havana"),"Convoy",320,5,5.)
	var out=tr.project(6,[order])
	check("80 short" in out.plan[order.id].reason,"240 warehouse spaces cannot stage 320")
	t.money=10000
	t.civic.facilities.rack=9
	t.civic.facilities.garage=1
	t.hire("chencho","farmer")
	var key=t.Freight.buy(t,"truck")
	check(t.Freight.assign(t,key,"chencho"),"Truck staffed for the convoy")
	for i in range(2):
		var job=tr._offer_from(tr.port("havana"),"Prior",1,5,1.)
		tr.offers.append(job)
		tr.accept(job.id)
		tr.receive(t._new_crate("rig",t.VL.STOREHOUSE))
		check(tr.voyages.size()==i+1 and not tr.convoy(order,320,tr.now()),"No 320-crate convoy with %d away"%(i+1))
	for i in 320: t._new_crate("store",t.VL.STOREHOUSE)
	check(tr.loadable(t.crates_at("store")).is_empty(),"No staging on absent hulls")
	out=tr.project(6,[order])
	var line=out.plan[order.id]
	check(not line.reason and line.first>=1320. and line.ships.size()==1 and line.ships.get(line.first)==320,"Returning pair covers one 320-crate sailing from 400 spaces")
	order.due=1320.+960.-1.
	out=tr.project(6,[order])
	check("returns" in out.plan[order.id].reason,"Late ships explain the missed sailing")

func test_net_payment():
	var t=Town.new()
	t.set_facilities({"warehouse":1})
	var tr=t.trade
	t.civic.decree={"port":"","day":1}
	t.civic.union="dividends"
	t.civic.shares=1
	var order=tr._offer_from(tr.port("havana"),"Deductions",4,25,0.)
	tr.offers.append(order)
	tr.accept(order.id)
	for i in 4: tr.receive(t._new_crate("rig",t.VL.STOREHOUSE))
	var out=tr.project(6)
	var before=t.money
	t.minute=order.due
	tr.tick()
	check(out.daily[0].paid==86 and out.daily[0].paid==t.money-before+tr.daily_cost(t.minute),"Deadline payout matches ledger after tax, worker dividend and specialist share")

func test_ages():
	var t=Town.new()
	t.civic.facilities={"warehouse":1,"icehouse":1}
	for i in 5: t._new_crate("store",t.VL.STOREHOUSE)
	t.crates[0].born-=2160.
	var out=t.trade.project(6)
	check(out.daily[2].spoiled==1 and out.daily[4].spoiled==4,"Cold storage expires each age separately")
	t.fire_crate()
	out=t.trade.project(6,[],t.trade.fleet(),[{"at":1800.,"born":1800.,"strain":"Gros Michel","n":2}])
	check(out.daily[0].opening==4 and out.daily[1].partners==2 and out.daily[4].spoiled==3 and out.daily[5].spoiled==2 and out.daily[5].closing==0,"Ammunition and timed purchase reconcile through day six")
