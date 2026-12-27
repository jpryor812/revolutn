extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Markets=preload("res://scripts/town/markets.gd")
var failed:=0

func check(ok:bool,what:String):
	print("PASS " if ok else "FAIL ",what)
	if not ok: failed+=1

func _initialize():
	var t=Town.new()
	var tr=t.trade
	t.civic.shipping=true
	t.money=300000
	tr.buy_boat("liner")
	tr.sell_boat(0)
	t.arrive_with(t.person("chencho"),"shipper",5)
	t.hire("chencho","shipper")
	t.minute+=20
	var o=tr._offer_from(tr.port("new_york"),"Staple exchange",2000,15,3.)
	o.market=true
	o.strain="Gros Michel"
	tr.set_ship_by(o,3)
	tr.offers=[o]
	check(tr.accept(o.id),"2,000 staple sale signed")
	if not o.has("booking"):
		quit(1)
		return
	check(t.civic.orders_booked[o.booking].slots.size()==2,"Booking spans two dates")
	for i in 2000: t._new_crate("ship",Vector2.ZERO)
	var plan=tr.capacity_plan()[o.id]
	t.next_day()
	check(plan.left==0 and plan.eta==5759. and t.count("sea")==2000,"Industrial manifest matches dispatch")
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	t.day=3
	t.minute=1439
	tr.tick()
	check(tr.voyages.is_empty() and tr.receipts.size()==1 and tr.contract(o.id).landed==Markets.limit("new_york","Gros Michel"),"Ship released and only first date delivered")
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	t.day=4
	t.minute=1439
	tr.tick()
	check(t.civic.orders_booked[o.booking].landed==2000 and tr.contract(o.id).landed==2000,"Ledger delivered exactly once across save")
	o=tr._offer_from(tr.port("havana"),"Tender",20,15,4.)
	o.competitive=true
	tr.set_ship_by(o,5)
	tr.offers=[o]
	check(tr.accept(o.id),"Tender reserved")
	var before=t.money
	tr.cancel(o.id)
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	tr.cancel(o.id)
	check(t.money==before-30 and t.civic.orders_booked[o.booking].slots.is_empty(),"One 10% cancellation charge and quota released")
	check(tr.matches({"strain":"Cavendish"},{"bulk":true}) and not tr.matches({"strain":"Plantain"},{"bulk":true}),"Distributor accepts only staple varieties")
	t=Town.new()
	tr=t.trade
	for i in 10:
		t.next_day()
		for spot in tr.offers:
			if not spot.get("market",false): continue
			var band=Markets.band(spot.strain)
			if spot.price<band[0] or spot.price>band[1]:
				check(false,"Spot price outside the tuned band")
				quit(failed)
				return
	check(true,"Ten days within premium-adjusted spot bands")
	quit(failed)
