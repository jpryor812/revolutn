extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Book=preload("res://scripts/overhead/crate_book.gd")
var failures=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func forecast(t):
	var report=[]
	var tr=t.trade
	var plan=tr.capacity_plan({},tr.fleet(),report,6)
	var days=Book.forecast(t,report,plan,tr.daily_yield(6))
	for d in days:
		var total=d.opening+d.transit+d.adjust+d.picked+d.partners-d.used-d.galley-d.waste
		if total!=d.available or total!=d.closing+d.shipped+d.outside or d.closing>d.cap or d.closing<0 or d.shipped>d.dock or d.used<0:
			check(false,"Unbalanced "+str(d))
	check(days[0].closing==days[1].opening,"Warehouse rolls forward")
	return days

func _initialize():
	var t=Town.new()
	t.money=5000
	t.buy_plot()
	t.hire("chencho","farmer")
	for i in t.storage_limit():t._new_crate("store",Vector2.ZERO)
	var d=forecast(t)
	check(d[0].blocked>0 and d[0].picked==0 and d[0].closing==16,"Full warehouse stops collection")
	t.set_facilities({"warehouse":true})
	d=forecast(t)
	check(d[0].picked>0 and d[0].closing>16 and d[0].blocked==0,"More storage restores the harvest")
	t.fire_crate()
	d=forecast(t)
	check(d[0].used==1 and d[0].adjust==16,"Local use excluded from tomorrow's opening balance")
	t=Town.new()
	t.minute=1380
	var tr=t.trade
	var crate=t._new_crate("store",Vector2.ZERO)
	crate.born=tr.now()-47*60.
	d=forecast(t)
	check(d[0].aged==1 and d[0].closing==1 and d[1].waste==1 and d[1].closing==0,"Overripe still occupies space until spoiled")
	t._move(crate,"hands",Vector2.ZERO,"you")
	check(forecast(t)[0].outside==1,"Personal cargo stays outside storage")
	t=Town.new()
	t.minute=1380
	tr=t.trade
	var order=tr._offer_from(tr.port("miami"),"Hotel",6,8,0.)
	tr.set_ship_by(order,2)
	order.merge({"state":"open","landed":0,"late":0,"paid":0,"source":"port","bonus":0},true)
	tr.contracts=[order]
	tr.loading=order.id
	for i in 5:t._new_crate("ship",Vector2.ZERO)
	for i in 3:t._new_crate("store",Vector2.ZERO)
	d=forecast(t)
	check(d[0].shipped==5 and d[0].loads[0].gap==1 and d[0].closing==3,"Manifest and contract shortage use the same cargo")
	t.next_day()
	check(t.civic.dispatch.out==d[0].shipped and t.civic.crate_opening==d[0].closing,"Midnight dispatch matches the forecast")
	t._new_crate("store",Vector2.ZERO)
	t.fire_crate()
	var saved=JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(saved)
	d=forecast(t)
	check(d[0].opening==3 and d[0].adjust==1 and d[0].used==1,"Save preserves the opening balance and activity")
	saved.civic.erase("crate_opening")
	t.load_state(saved)
	check(not t.civic.has("crate_opening") and forecast(t)[0].closing==3,"Older save keeps stock without inventing a starting count")
	t=Town.new()
	t.money=10000
	t.minute=0
	t.arrive_with(t.person("chencho"),"farmer",4)
	t.hire("chencho","farmer")
	t.civic.estates["a"]={"distance":150,"name":"A","trees":0,"next":360.,"capacity":40,"defense":12,
		"stock":[{"born":0.,"n":4,"origin":"a","strain":"Gros Michel","batch":"first"}]}
	var truck=t.Freight.buy(t,"pack")
	t.Freight.set_stops(t,truck,["a"])
	t.Freight.assign(t,truck,"chencho")
	d=forecast(t)
	check(d[0].partners==4 and d[0].closing==4 and t.crates.is_empty(),"Partner delivery counts without moving real inventory")
	t.minute=500
	t.Freight.tick(t)
	d=forecast(t)
	check(d[0].partners==4 and d[0].closing==4 and d[0].adjust==0 and t.count("store")==4,"Unloading counts a delivery once")
	t=Town.new()
	t.trade.receive(t._new_crate("hands",Vector2.ZERO))
	d=forecast(t)
	check(d[0].galley==1 and d[0].used==0 and d[0].shipped==0,"Galley purchases are neither local consumption nor exports")
	print("SUMMARY ",failures," errors")
	quit(failures)
