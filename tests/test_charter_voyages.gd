extends SceneTree
## Real Town and the physical inventory. No HQ simulator or second wallet.
const Town=preload("res://scripts/town/town.gd")
var failures:=0

func check(value:bool, label:String):
	print(("PASS " if value else "FAIL ")+label)
	if not value: failures+=1

func job(t, n:int, price_cents:=625, port:="havana") -> Dictionary:
	var tr=t.trade
	var o=tr._offer_from(tr.port(port),"Test buyer",n,6,4.)
	o.price_cents=price_cents
	o.price=price_cents*.01
	o.strain="Gros Michel"
	o.due=tr.now()+6000.
	tr.offers.append(o)
	return o

func _initialize():
	var t=Town.new()
	var tr=t.trade
	t.set_facilities({"warehouse":1})
	var opening=tr.offers[0]
	check(opening.crates==20 and tr.total(opening)==125 and tr.accept(opening.id),"Tutorial signs at $6.25")
	check(not tr.accept(opening.id) and t.civic.orders_booked.size()==1,"One demand booking")
	var initial=t.money
	for i in 20:
		var c=t._new_crate("rig",t.VL.DOCK,"rig1")
		check(tr.receive(c)=="pier","Vehicle delivery %d"%(i+1))
	check(t.money==initial and t.count("sea")==20 and tr.voyages.size()==1 and tr.planned().is_empty(),"Immediate departure releases slot but pays nothing")
	check(tr.voyages[0].arrive==1320. and tr.voyages[0].hull_id==1,"Full 16-hour return")
	t.minute=1320.
	tr.tick()
	check(t.money==initial and tr.receipts.size()==1,"Cargo returned before close")
	t.minute=1439.
	tr.tick()
	check(t.money==initial+125-tr.daily_cost(1439.) and tr.rep==1 and t.count("landed")==20,"First payment")
	tr.tick()
	check(t.money==initial+125-tr.daily_cost(1439.) and tr.rep==1,"Payment idempotent")
	t=Town.new()
	tr=t.trade
	t.civic.facilities={"warehouse":1,"rack":5}
	t.civic.shares=1
	t.civic.dividend_pct=3
	var large=job(t,320)
	check(not tr.accept(large.id),"One schooner cannot cover two trips")
	tr.buy_boat("schooner")
	check(tr.accept(large.id),"Two schooners form convoy")
	t.civic.dock_blocked=true
	var crates=[]
	for i in 280: crates.append(t._new_crate("rig",t.VL.STOREHOUSE))
	check(tr.loadable(crates).is_empty(),"Blocked dock")
	t.civic.dock_blocked=false
	for x in crates: tr.receive(x)
	check(t.storage_free()==0 and t.count("ship")==280 and tr.voyages.is_empty(),"Staged crates still occupy warehouse")
	check(tr.receive(t._new_crate("hands",Vector2.ZERO,"you"))=="blocked","Full warehouse blocks unreserved handoff")
	t.civic.facilities.extension=1
	for i in 39: tr.receive(t._new_crate("rig",t.VL.STOREHOUSE))
	large.due=1439.
	initial=t.money
	tr.receive(t._new_crate("rig",t.VL.STOREHOUSE))
	check(t.count("sea")==320 and tr.voyages.size()==2 and tr.planned().is_empty() and t.money==initial,"Both hulls leave together")
	check(large.hulls==[1,2] and large.shipped==320 and large.departure==360. and large.return_at==1439.,"Persistent hulls and return")
	var copy=Town.new()
	copy.load_state(t.save_state().duplicate(true))
	for sim in [t,copy]:
		sim.minute=1439.
		sim.trade.tick()
		var c=sim.trade.contract(large.id)
		check(c.state=="done" and c.landed==320 and c.paid==2000 and c.dividend==80 and sim.money==initial+1920-sim.trade.daily_cost(1439.) and sim.trade.rep==1,"Exact deadline and one payout with shares")
	t=Town.new()
	tr=t.trade
	var jobs:=[]
	for i in 4:
		var o=job(t,50,505)
		check(tr.award(o),"Award binding even when full")
		jobs.append(o)
	check(tr.planned().size()==2 and tr.waiting().size()==2,"Two plans and two waiting")
	tr.cancel(jobs[2].id)
	check(jobs[2].state=="open","Cannot discard a win")
	initial=t.money
	jobs[0].due=tr.now()
	tr.tick()
	check(jobs[0].penalty==26 and t.money==initial-26 and tr.waiting().size()==1,"10% shortfall rounds up and queue advances")
	t=Town.new()
	tr=t.trade
	t.civic.fleet=["coaster","schooner"]
	check(tr.convoy(job(t,320),320)==[[0,320]],"Fastest sufficient group")
	check(tr.convoy(job(t,330,500,"miami"),330).is_empty(),"Every ship meets port minimum")
	check(tr.voyage_minutes(tr.port("miami"),true,"coaster")==1065.,"Quarter-hour round up")
	print("CHARTER VOYAGES FAILURES ",failures)
	quit(failures)
