extends SceneTree
## A single hull makes two sales through one American gateway.
const Town=preload("res://scripts/town/town.gd")
const US=preload("res://scripts/town/us_network.gd")
const Supply=preload("res://scripts/town/supply.gd")
var failed=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failed+=1

func _initialize(): run.call_deferred()
func run():
	var t=Town.new()
	var tr=t.trade
	t.money=300000
	t.civic.shipping=true
	t.civic.estates.port={"capacity":3,"stock":[]}
	check(Supply.queue(t,"port","fruit",2) and not Supply.queue(t,"port","wood",2),"Partner stock competes for finite space")
	check(Supply.queue(t,"port","watch",1) and t.civic.estates.port.stock.front().strain=="Gros Michel","One gift fills the last slot")
	var gift=t.civic.estates.port.stock.pop_back()
	check(Supply.unload(t,{"kind":"train"},gift) and not Supply.unload(t,{"kind":"train"},gift) and t.civic.watch==1,"One supply delivery")
	t.civic.estates.clear()
	var rows=[]
	US.rows(t,rows)
	var chart=rows[1].custom.call(Callable())
	chart.size=Vector2(660,208)
	root.add_child(chart)
	await process_frame
	await process_frame
	chart.queue_free()
	check(rows[2].buttons[0]["do"].call(),"Finance Memphis from the map")
	t.day=10
	t.arrive_with(t.person("chencho"),"shipper",5)
	t.hire("chencho","shipper")
	t.minute=480
	tr.buy_boat("liner")
	tr.sell_boat(0)
	tr._roll_offers(12)
	check(tr.offers.any(func(o):return o.get("inland","")=="memphis" and o.port=="new_orleans" and o.price>=16),"Unlocked customers quote inland prices")
	tr.offers=[]
	for destination in ["","memphis"]:
		var sale=tr._offer_from(tr.port("new_orleans"),"Bay",5,25,2.)
		sale.market=true
		if destination!="": sale.inland=destination
		tr.set_ship_by(sale,t.day)
		tr.offers.append(sale)
		check(tr.accept(sale.id),"Sign sale via New Orleans "+destination)
	for i in 10: t._new_crate("ship",Vector2.ZERO)
	t.minute=600
	tr.tick()
	check(tr.voyages.size()==2 and tr.voyages.all(func(v):return v.hull==0),"One hull carries coastal and rail orders")
	t.day+=1
	tr.tick()
	check(not tr.voyages and tr.receipts.size()==1 and tr.open_contracts().size()==1,"Coastal buyer paid and liner ready at gateway")
	t.day+=1
	tr.tick()
	check(not tr.open_contracts() and not tr.receipts and t.civic.us_links.memphis.earned==0,"Rail buyer paid with no self toll")
	quit(failed)
