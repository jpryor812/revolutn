extends SceneTree
## Stress a full pier before and after a save. These are headless CPU samples, not rendered FPS.
const Town=preload("res://scripts/town/town.gd")
var errors=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func sample(n):
	var t=Town.new()
	t.minute=500.
	t.money=700000
	t.civic.shipping=true
	t.civic.sell_extra=false
	var tr=t.trade
	tr.buy_boat("liner")
	tr.sell_boat(0)
	for i in 5: tr.buy_boat("liner")
	var o=tr._offer_from(tr.port("havana"),"Pier stress fixture",n,15,2.)
	tr.set_ship_by(o,2)
	tr.offers.append(o)
	check(tr.accept(o.id),"Sign capacity fixture %d"%n)
	if not tr.open_contracts(): return
	for i in n: t._new_crate("ship",Vector2.ZERO)
	var start=Time.get_ticks_usec()
	var plan=tr.capacity_plan()
	var forecast=Time.get_ticks_usec()
	t.next_day()
	var sailed=Time.get_ticks_usec()
	check(plan[o.id].left==0 and tr.voyages.size()==ceili(n/3000.) and t.count("sea")==n,"All projected crates shipped %d"%n)
	var money=t.money
	var saved=JSON.stringify(t.save_state())
	t.load_state(JSON.parse_string(saved))
	tr=t.trade
	var reloaded=Time.get_ticks_usec()
	t.minute=1439.
	tr.tick()
	tr.tick()
	var landed=Time.get_ticks_usec()
	check(tr.contract(o.id).landed==n and tr.contract(o.id).paid==n*15 and not tr.voyages,"Reloaded cargo receives once %d"%n)
	check(t.money==money+n*15,"No repeated upkeep or invoice %d"%n)
	print("HEADLESS units ",n," plan_ms ",(forecast-start)/1000.," ship_ms ",(sailed-forecast)/1000.," JSON_roundtrip_ms ",(reloaded-sailed)/1000.," settle_ms ",(landed-reloaded)/1000.," save_bytes ",saved.length()," static_MiB ",Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.)

func remote(stored):
	var t=Town.new()
	t.minute=0.
	t.money=100000
	t.set_facilities({"warehouse":true,"rack":12,"icehouse":true,"powered":true})
	t.arrive_with(t.person("chencho"),"farmer",4)
	t.hire("chencho","farmer")
	t.civic.bay="home"
	var site=t.Freight.active(t).bay
	site.capacity=600
	site.stock=[]
	for lot in 4: site.stock.append({"n":150,"born":0.,"strain":"Gros Michel","origin":"bay","batch":"train"+str(lot)})
	t.Freight.connect_site(t,"bay")
	var id=t.Freight.buy(t,"train")
	for i in 3:t.Freight.add_car(t,id)
	t.Freight.assign(t,id,"chencho")
	for i in stored:t._new_crate("store",Vector2.ZERO)
	t.minute=5.
	t.Freight.tick(t)
	check(t.Freight.count(t.Freight.routes(t)[id].cargo)==600,"Full train collected")
	if stored==1:
		t.set_facilities({"warehouse":true,"rack":2})
		var held=t._new_crate("hands",Vector2.ZERO,"you")
		held.reserved="store"
		check(t.storage_free()==538 and t.Freight.count(t.Freight.forecast(t,9.))==538,"Forecast leaves room for protected hand delivery")
		t.minute=9.
		t.Freight.tick(t)
		check(t.count("store")==539 and not t.count("loose") and t.Freight.count(t.Freight.routes(t)[id].cargo)==62,"Four lots obey one shared capacity budget")
		t._move(held,"store")
		t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
		t.Freight.tick(t)
		check(t.count("store")==540 and t.Freight.count(t.Freight.routes(t)[id].cargo)==62,"Blocked train survives reload with no overflow")
		t.set_facilities({"warehouse":true,"rack":3})
		t.Freight.tick(t)
		t.Freight.tick(t)
		check(t.count("store")==602 and not t.Freight.routes(t)[id].cargo and t.civic.estates.bay.received==600,"Added rack unblocks exactly the remaining 62")
		return
	t.minute=9.
	var start=Time.get_ticks_usec()
	t.Freight.tick(t)
	var end=Time.get_ticks_usec()
	check(t.count("store")==stored+600 and not t.Freight.routes(t)[id].cargo,"Safe 600-unit unload with %d stored"%stored)
	print("HEADLESS train stored ",stored," unload_ms ",(end-start)/1000.)

func freshness():
	var t=Town.new()
	t.minute=500.
	t.set_facilities({"warehouse":true,"icehouse":true,"powered":true})
	var tr=t.trade
	for kind in tr.CLASSES:
		var port=tr.port("havana")
		var order=tr._offer_from(port,"Mixed harvest",400,20,2.)
		var items=[]
		var expected=[]
		for fruit in ["Gros Michel","Lady Finger","Cavendish","Blue Java"]:
			for loc in ["ship","store"]:
				var window=tr.export_age({"strain":fruit})
				for delta in [-1.,-.01,0.,.01,1.]:
					var item={"strain":fruit,"born":600.-window+delta,"cooled_at":400.,"at":loc,"id":items.size()}
					if tr.would_land(item,port,600.,kind):expected.append(item.id)
					items.append(item)
		var before=items.duplicate()
		var batches=tr.manifests([order],items,600.,{order.id:{"left":400}},[kind])
		var shipped=[]
		for lot in batches:
			for x in lot.take: shipped.append(x.id)
		shipped.sort()
		check(shipped==expected and items.size()+shipped.size()==before.size(),"Mixed ages, strains and cold stock match per-crate checks for "+kind)
		check(before.all(func(x):return not x.has("_loaded") and not x.has("_expiry")),"No scratch state left on "+kind+" fruit")

func _initialize():
	freshness()
	for stored in [0,1,2000]:remote(stored)
	for n in [900,3000,6000]: sample(n)
	print("SUMMARY ",errors," errors")
	quit(errors)
