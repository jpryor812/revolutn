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
	o.merge({"id":id,"crates":crates,"price":5,"landed":0,"late":0,"paid":0,"state":"open","starter":false},true)
	o.erase("ship_by")
	o.due=t.trade.now()+t.trade.voyage_minutes(t.trade.port(o.port),false)+600.+1440.*days
	return o

## Four boats: rising prices, two slots each, and spare boats helping with a big order.
func bigger_fleet() -> void:
	var tr=t.trade
	t.civic.partners=0
	t.money=200
	check(tr.boat_price()==300,"The third boat costs $300")
	tr.buy_boat()
	check(tr.boats()==2 and t.money==200,"Too dear: nothing bought")
	t.money=2000
	tr.buy_boat()
	if tr.boats()==2: tr.buy_boat()   # the wage warning takes a second click
	check(tr.boats()==3 and t.money==1700 and tr.boat_price()==500,"Third boat, the next is $500")
	tr.buy_boat()
	check(tr.boats()==4 and t.money==1200 and tr.slots()==8 and tr.boat_price()==0,"Fourth boat, eight slots")
	tr.buy_boat()
	check(tr.boats()==4 and t.money==1200,"There is no fifth")
	var kept=JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(kept)
	check(tr.boats()==4,"Boats are saved")
	t.civic.erase("boats")
	t.civic.second_boat=true
	check(tr.boats()==2,"Older saves keep their second boat")
	# One order for 70 crates and one for 5, four boats holding 20 each.
	for n in [[1,[5,15]],[2,[5,20]],[4,[5,20,20,20]]]:
		t.civic.erase("second_boat")
		t.civic.boats=n[0]
		t.minute=1000.
		tr._sailed_day=0
		tr.voyages=[]
		t.crates=[]
		tr.contracts=[_order(90,70),_order(91,5)]
		tr.loading=90
		for i in 90: t._new_crate("ship",Vector2.ZERO)
		var plan=tr.capacity_plan()
		t.minute=1080.
		tr._sail()
		var loads=tr.voyages.map(func(v):return v.good)
		var big=0
		for v in tr.voyages:
			if v.contract==90: big+=v.good
		var ids={}
		for v in tr.voyages:
			for x in v.ids: ids[x]=true
		check(tr.voyages.size()==n[0] and big==[0,20,20,0,60][n[0]] and ids.size()==loads.reduce(func(a,b):return a+b,0),"%d boat(s): loads %s"%[n[0],loads])
		check(70-int(plan[90].left)==big,"and the Shipping page promised the same")
	check(tr.still_needed(tr.contract(90))==10,"What's left is still owed")

func _initialize():
	t.stock=Stock.new()
	t.stock.reset()
	t.buy_plot()
	t.money=300
	var tr=t.trade
	var first=tr.offers[0]
	tr.offers.clear()
	for i in 6:
		var offer=first.duplicate()
		offer.id=i+10
		offer.crates=2
		offer.price=10
		if i in [3,4]: offer.due+=1440
		tr.offers.append(offer)
	check(tr.accept(10) and not tr.accept(11),"One boat, duplicate deadline blocked")
	tr.owned.wire=true
	check(tr.slots()==2,"Telegraph only adds offers")
	tr.buy_boat()
	check(t.money==150 and tr.slots()==4 and tr.accept(11) and not tr.accept(12),"Second boat")
	t.civic.partners=1
	check(tr.accept(12) and tr.accept(13) and tr.accept(14) and not tr.accept(15),"Flexible partner slot")
	t.minute=1080
	for i in 8: t._new_crate("ship",Vector2.ZERO)
	tr._sail()
	check(tr.voyages.size()==2 and tr.voyages[0].contract!=tr.voyages[1].contract,"Two voyages")
	for voyage in tr.voyages.duplicate(): tr._land(voyage)
	check(t.money==188 and t.summary().dividends==2,"5% share on each completed contract")
	bigger_fleet()
	t.stock.free()
	quit(failures)
