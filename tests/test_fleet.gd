extends SceneTree
const Town = preload("res://scripts/town/town.gd")
const Stock = preload("res://scripts/core/inventory.gd")
var t := Town.new()
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1
func _order(id: int, crates: int, days := 0) -> Dictionary:
	var o: Dictionary = t.trade.contracts[0].duplicate()
	o.merge({"port":"havana","city":"Havana","id":id,"crates":crates,"price":5,"landed":0,"late":0,"paid":0,"state":"open","starter":false},true)
	o.erase("ship_by")
	o.due=t.trade.now()+t.trade.voyage_minutes(t.trade.port(o.port),false)+600.+1440.*days
	return o

func bigger_fleet() -> void:
	var tr=t.trade
	t.civic.partners=0
	t.money=349
	tr.buy_boat("schooner")
	check(tr.boats()==2 and t.money==349,"Too dear: nothing bought")
	t.money=6000
	for kind in ["schooner","coaster","schooner","coaster"]: tr.buy_boat(kind)
	check(tr.boats()==6 and t.money==2300 and tr.slots()==12 and tr.prestige()==9,"Six hulls at class prices, 12 slots")
	var kept=JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(kept)
	check(tr.boats()==6 and tr.fleet().count("coaster")==3,"Mixed fleet saved")
	kept.civic.erase("fleet")
	kept.civic.erase("hull_receipts")
	kept.civic.free_starter=false
	kept.civic.second_boat=true
	t.load_state(kept)
	check(tr.fleet()==["coaster","coaster"],"Older saves keep their second boat")
	kept.civic.boats=4
	t.load_state(kept)
	check(tr.fleet().count("coaster")==4,"Old count becomes coasters")
	var legacy=_order(89,2,4)
	legacy.port="new_york"
	legacy.city="New York"
	tr.contracts=[legacy]
	tr.loading=89
	var saved=tr.save_state()
	saved.erase("fleet_version")
	saved.sailed_day=0
	tr.load_state(JSON.parse_string(JSON.stringify(saved)))
	check(tr.contract(89).get("legacy_route",false) and not tr.supports("new_york"),"Only signed legacy orders keep New York access")
	t.minute=600.
	t.crates=[]
	tr.voyages=[]
	for i in 2: t._new_crate("ship",Vector2.ZERO)
	# Regular three-day crossing exceeds the shelf life of unchilled fruit.
	tr.assign_load(0,89,2,true)
	tr._sail()
	check(tr.voyages.size()==1 and tr.voyages[0].boat=="coaster" and tr.voyages[0].fast,"Legacy New York order can still sail express")
	# More demand than four 250-crate coasters. The second hull fills the small order and shares its hold.
	for n in [1,2,4]:
		t.civic.erase("second_boat")
		t.civic.fleet=[]
		for i in n: t.civic.fleet.append("coaster")
		t.minute=1320.
		tr._sailed_day=0
		tr.voyages=[]
		t.crates=[]
		tr.contracts=[_order(90,1010),_order(91,5)]
		tr.loading=90
		for i in 1015: t._new_crate("ship",Vector2.ZERO)
		var plan=tr.capacity_plan()
		t.day+=1
		t.minute=0.
		tr._sail()
		var loads=tr.voyages.map(func(v):return v.good)
		var big=0
		for v in tr.voyages:
			if v.contract==90: big+=v.good
		var ids={}
		for v in tr.voyages:
			for x in v.ids: ids[x]=true
		check(loads==({1:[250],2:[250,5,245],4:[250,5,245,250,250]})[n] and ids.size()==n*250,"%d boat(s): loads %s"%[n,loads])
		check(1010-int(plan[90].left)==big,"and the Shipping page promised the same")
	check(tr.still_needed(tr.contract(90))==15,"What's left is still owed")

func mixed():
	var tr=t.trade
	t.civic.fleet=["coaster","schooner"]
	t.civic.hull_receipts=[1500,350]
	t.civic.free_starter=false
	t.minute=1320.
	tr._sailed_day=0
	tr.voyages=[]
	t.crates=[]
	tr.contracts=[_order(100,15),_order(101,20)]
	var gulf=tr.contracts[1]
	gulf.port="new_orleans"
	gulf.city="New Orleans"
	tr.set_ship_by(gulf,t.day+1)
	tr.loading=100
	for i in 35: t._new_crate("ship",Vector2.ZERO)
	var plan=tr.capacity_plan()
	check(tr.sale_problem(0)!="" and tr.sale_problem(1)!="","Protect signed routes and capacity")
	t.day+=1
	t.minute=0.
	tr._sail()
	check(tr.voyages.size()==2 and tr.voyages[0].boat=="schooner" and tr.voyages[1].boat=="coaster","Use coaster on Gulf run")
	for v in tr.voyages: check(plan[v.contract].eta==v.arrive and plan[v.contract].left==0,"ETA and hold agree")
	tr.contracts=[]
	tr.voyages=[]
	var cash=t.money
	tr.sell_boat(0)
	check(t.money==cash+750 and tr.fleet()==["schooner"],"Half-price resale")
	tr.offers=[gulf]
	check(not tr.accept(gulf.id),"Schooner cannot sign Gulf run")
	for day in range(2,7):
		t.day=day
		tr.offers=[]
		tr.morning()
		tr.morning()
		check(tr.offers.size()==day+1 and tr.offers.all(func(o):return tr.tier(o.port)==0),"Day %d + Telegraph"%day)

func _initialize():
	t.stock=Stock.new()
	t.stock.reset()
	t.buy_plot()
	t.money=2000
	var tr=t.trade
	var first=tr.offers[0]
	tr.offers.clear()
	for i in 6:
		var offer=first.duplicate()
		offer.id=i+10
		offer.crates=2
		offer.price=10
		if i in [3,4]:
			offer.due+=1440
			offer.ship_by+=1
		tr.offers.append(offer)
	check(tr.accept(10) and tr.accept(11) and not tr.accept(12),"Same-day Havana orders share one boat, two slots maximum")
	tr.owned.wire=true
	check(tr.slots()==2,"Telegraph only adds offers")
	tr.buy_boat()
	check(t.money==500 and tr.slots()==4 and tr.accept(12) and tr.accept(13) and not tr.accept(14),"Second boat")
	t.civic.partners=1
	check(tr.accept(14) and not tr.accept(15),"Flexible partner slot")
	t.minute=600
	for i in 10: t._new_crate("ship",Vector2.ZERO)
	tr._sail()
	check(tr.voyages.size()==5 and tr.voyages.all(func(v):return v.hull==0 and v.good==2),"Five agreements pooled on the schooner")
	for voyage in tr.voyages.duplicate(): tr._land(voyage)
	check(t.money==572 and t.summary().dividends==5 and t.summary().fleet_cost==23,"Rounded 3%% shares and upkeep for both hulls ($%d left)"%t.money)
	bigger_fleet()
	mixed()
	t.stock.free()
	quit(failures)
