extends SceneTree
## Independent review. Cross JSON boundaries, including halfway through a delivery.
const Town = preload("res://scripts/town/town.gd")
const Clock = preload("res://scripts/core/game_clock.gd")
const Stock = preload("res://scripts/core/inventory.gd")
var errors := 0
var stock := Stock.new()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: errors += 1

func fresh():
	stock.reset()
	var t = Town.new()
	t.stock = stock
	return t

func reload_town(t) -> void:
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func clock_skip() -> void:
	var clock = Clock.new()
	var settlement := []
	var midnight := []
	clock.hour_reached.connect(func(day, hour):
		if hour == 10: settlement.append([day, int(clock.minute)])
		if hour == 0: midnight.append(day))
	clock.minute = 599.75
	clock.advance(1440.5)
	check(settlement == [[1,600],[2,600]], "Skip crosses both settlements at 10 am %s" % [settlement])
	check(midnight.size() == 1 and clock.day == 2 and is_equal_approx(clock.minute,600.25), "One midnight, no time lost")
	clock.free()

func old_save() -> void:
	var t = fresh()
	var rows := []
	for i in range(30, 46):
		rows.append({"i":i, "old":true, "growth":0.6, "care":5, "bore":2, "strain":"Cavendish"})
	var legacy := {"version":3, "money":89, "day":2, "minute":420, "plot_owned":true,
		"civic":{"slots":16,"expanded":false,"fleet":["schooner"],"varieties":["Cavendish"]},
		"plots":rows, "ledger":[{"label":"Sale","amount":3,"day":1,"minute":545,"kind":"sales"}],
		"crates":[{"day":1,"id":1,"by":"chencho","pos":[0,0],"born":900.25,"at":"store","bought":true}]}
	t.load_state(JSON.parse_string(JSON.stringify(legacy)))
	var ledger_id: String = t.ledger[0].get("id","")
	reload_town(t)
	check(t.plants().size()==16 and t.plants().all(func(q):return q.strain=="Cavendish"), "Over-cap trees retained")
	check(t.money==89 and ledger_id!="" and t.ledger[0].get("id","")==ledger_id, "Old ledger has stable ID and unchanged cash")
	var c: Dictionary = t.crate(1)
	check(c.get("bought",false) and c.get("packed",0)==900.25 and is_equal_approx(t.trade.age(c),959.75), "Purchased crate and fractional age preserved")
	check(t._new_crate("store",Vector2.ZERO).id!=1,"Missing legacy counter cannot reuse crate ID")
	if Town.SAVE_VERSION >= 4:
		t.call("book",7,"sales","Order","test/replay")
		reload_town(t)
		t.call("book",7,"sales","Order","test/replay")
		check(t.money==96 and t.ledger.size()==2,"Explicit transaction cannot replay after restore")

func receipt() -> void:
	var t = fresh()
	t.buy_plot()
	t.civic.shipping = true
	var tr = t.trade
	var first = tr.starter(0,1)
	tr.offers=[first]
	for i in first.crates: t._new_crate("ship",Vector2.ZERO)
	check(tr.accept(first.id),"First order accepted")
	t.minute=600.
	tr.tick()
	check(tr.voyages.size()==1 and t.count("sea")==first.crates,"One outbound load")
	if tr.voyages.is_empty(): return
	reload_town(t)
	tr=t.trade
	var shipment = tr.voyages[0]
	var due = tr.total(tr.contract(first.id))
	t.day=1+floori(shipment.arrive/1440.)
	t.minute=fmod(shipment.arrive,1440.)
	tr.tick()
	check(t.summary().sales==due and t.count("sea")==0,"Customer pays invoice exactly at receipt")
	var cash=t.money
	var sold=t.sold_today
	reload_town(t)
	t.trade.tick()
	t.trade._land(shipment)
	check(t.money==cash and t.sold_today==sold and t.summary().sales==due,"Repeated receipt cannot pay salvage or count sales twice")

func _initialize() -> void:
	clock_skip()
	old_save()
	receipt()
	grove()
	ageing()
	planting()
	yield_progression()
	fishing()
	full_shed()
	reservations()
	expiry()
	research()
	stock.free()
	print("INDUSTRIAL REVIEW failures ", errors)
	quit(errors)

func grove() -> void:
	var t = fresh()
	t.buy_plot()
	check(t.capacity()==4 and t.plants().size()==2 and t.storage_limit()==16,"Two mature trees, four plots and a shed")
	var started=t.money
	t.expand()
	check(t.capacity()==8 and started-t.money==25,"First expansion costs $25")
	t.money=100
	t.expand()
	t.expand()
	check(t.capacity()==12 and t.money==50,"Second expansion costs $50 and stops at twelve")
	t.civic.varieties=["Cavendish","Plantain"]
	reload_town(t)
	reload_town(t)
	check(t.capacity()==16,"Two varieties add exactly four dedicated plots across two loads")
	t.civic.shipping=true
	var tree=t.plants()[0]
	tree.growth=0.5
	tree.care=500
	t._restage(tree)
	check(is_equal_approx(t.grow_minutes(),360.),"Six-hour base cycle")
	for id in ["chencho","tomas"]:
		t.arrive_with(t.person(id),"farmer",5)
		t.hire(id,"farmer")
	check(is_equal_approx(t.grow_minutes(),300.) and is_equal_approx(t.minutes_left(tree),150.),"Two level-five farmers retain half-cycle progress")
	t.civic.drivers["chencho"]="pack"
	check(is_equal_approx(t.grow_minutes(),330.) and is_equal_approx(t.minutes_left(tree),165.),"Driver loses field bonus without resetting progress")
	for i in t.storage_limit(): t._new_crate("store",Vector2.ZERO)
	t._grow(165.)
	check(tree.stage==3 and t.harvest(tree.i)==0 and tree.stage==3,"Full shed leaves fruit on tree")
	t._grow(5000.)
	check(tree.stage==3 and t.count("loose")==0 and t.count("spoiled")==0,"One ripe harvest held without overflow")
	t._move(t.crates_at("store")[0],"fired")
	check(t.harvest(tree.i)>0 and t.harvest(tree.i)==0 and t.crates.size()==17,"Only one harvest after blockage")

func ageing() -> void:
	var t=fresh()
	t.minute=360.25
	var x=t._new_crate("store",Vector2.ZERO)
	t.day+=1
	t.set_facilities({"warehouse":true,"icehouse":true})
	check(is_equal_approx(t.trade.export_age(x),2880.) and is_equal_approx(t.trade.age(x),1440.),"24 hours dry consumes half the export window")
	t.day+=1
	reload_town(t)
	x=t.crate(1)
	check(is_equal_approx(t.trade.age(x),2160.) and x.packed==360.25,"24 hours refrigerated consumes another quarter")
	check(t.trade.exportable(x,t.trade.now()),"Cooled fruit remains exportable at 48 hours")
	t.set_facilities({"warehouse":true,"icehouse":true,"powered":false})
	t.minute+=120.
	check(is_equal_approx(t.trade.age(x),2280.), "Power interruption restores dry aging")
	t.set_facilities({"warehouse":true,"icehouse":true,"industrial":true})
	t.minute+=300.
	t._move(x,"hands",Vector2.ZERO,"you")
	t._move(x,"store")
	check(is_equal_approx(t.trade.age(x),2380.) and x.packed==360.25, "Industrial cooling and transfers conserve age")

func planting() -> void:
	var t=fresh()
	t.buy_plot()
	for i in 2:
		var fruit=t._new_crate("hands",Vector2.ZERO,"you")
		var plot=t.next_free_plot()
		check(t.plant_carried(plot,fruit.id) and is_equal_approx(t.minutes_left(t.plots[plot]),1440.),"Tutorial planting %d needs a full day"%(i+1))
	check(t.plants().size()==4,"Four planted before expansion")
	t.civic.varieties=["Gros Michel","Cavendish","Cavendish"]
	reload_town(t)
	var fruit=t._new_crate("hands",Vector2.ZERO,"you")
	var destination=t.next_free_plot()
	check(t.capacity()==6 and not t.plant_carried(destination,fruit.id) and fruit.at=="hands","Dedicated plot rejects staple and keeps seed")
	fruit.strain="Cavendish"
	check(t.plant_carried(destination,fruit.id),"Dedicated plot accepts researched strain")
	reload_town(t)
	check(t.capacity()==6 and t.plants().size()==5,"Dedicated tree survives restore")

func yield_progression() -> void:
	var t=fresh()
	t.buy_plot()
	check(t.yield_size()==1 and not t.upgrade_yield(),"No unaffordable harvest upgrade")
	t.money=50000
	for n in [2,3,5,10]:
		var price=t.yield_price()
		var before=t.money
		check(price>0 and t.upgrade_yield() and t.money==before-price and t.yield_size()==n,"Yield ×%d costs $%d"%[n,price])
	reload_town(t)
	check(t.yield_size()==10 and not t.upgrade_yield(),"Final upgrade persists and cannot repeat")
	var q=t.plants()[0]
	q.growth=1.
	t._restage(q)
	t.harvest(q.i)
	check(t.crates.size()==10 and t.crates.all(func(x):return x.batch==t.crates[0].batch),"One harvest produces ten units under one batch ID")
	if t.crates.size()!=10:return
	for i in 10: t._move(t.crates[i],"ship" if i<4 else "store")
	reload_town(t)
	var ids:={}
	for x in t.crates: ids[x.id]=true
	check(t.count("store")==6 and t.count("ship")==4 and ids.size()==10 and t.crates.all(func(x):return x.batch==t.crates[0].batch),"Splitting and reloading preserves identities and quantities")

const Freight=preload("res://scripts/town/freight.gd")
const Industrial=preload("res://scripts/town/industrial.gd")
func fishing_town():
	var t=fresh()
	t.minute=0.
	# Isolate partner cargo by clearing the two mature home trees.
	for q in t.plants(): t.chop(q.i)
	t.civic.bay="choose"
	t.civic.crew=[0,1]
	check(not Industrial.estates(t).has("bay"),"Provisional choices do not transfer ownership")
	t.civic.bay="home"
	t.civic.partners=1
	t.civic.sharing=1
	t.civic.shipping=true
	t.civic.sell_extra=false
	t.set_reserve(0)
	t.hire("chencho","farmer")
	t.hire("tomas","farmer")
	var id=Freight.buy(t,"pack")
	check(id!="" and Freight.assign(t,id,"chencho"),"Earned fishing partnership enables a staffed route")
	return t

func fishing() -> void:
	var t=fishing_town()
	var first=t.trade.starter(0,1)
	t.trade.offers=[first]
	var before=JSON.stringify(t.save_state())
	var forecast=Freight.forecast(t,600.)
	check(Freight.count(forecast)==4 and before==JSON.stringify(t.save_state()),"Forecast predicts four and spends nothing")
	check(t.trade.accept(first.id),"Havana order signed for incoming catch")
	var plan=t.trade.capacity_plan()[first.id]
	check(plan.left==0,"All four promised by the forecast")
	var resumed:=false
	for i in 1200:
		t.tick(0.5,0.5)
		if not resumed and Freight.count(Freight.routes(t).values()[0].cargo)==4:
			reload_town(t)
			resumed=true
	check(resumed and t.count("sea")==4,"Departure matches forecast after save mid-trip (store %d, ship %d, sea %d)"%[t.count("store"),t.count("ship"),t.count("sea")])
	check(t.crates.size()==4 and t.crates.all(func(x):return x.origin=="bay" and x.packed==360. and is_equal_approx(t.trade.age(x),240.)),"A single six-hour harvest retains origin and age")
	if t.trade.voyages.is_empty(): return
	var price=t.trade.total(t.trade.contract(first.id))
	check(plan.eta==t.trade.voyages[0].arrive,"Forecast receipt timestamp matches the sailing")
	reload_town(t)
	t.next_day()
	var start=t.money
	var wages=t.daily_wages()
	t.tick(.5,600.)
	t.payday()
	var expected=start+price-roundi(price*.03)-wages-3-1
	check(t.money==expected and t.summary().dividends==roundi(price*.03) and t.summary().wages==wages,"Invoice, partner gross share, wages and upkeep reconcile ($%d vs $%d)"%[t.money,expected])
	reload_town(t)
	Freight.tick(t)
	t.trade.tick()
	t.payday()
	check(t.money==expected,"Reload at 10 am cannot repeat settlement")

func full_shed() -> void:
	var t=fishing_town()
	for i in 16: t._new_crate("store",Vector2.ZERO)
	t.minute=360.
	Freight.tick(t)
	check(Freight.count(t.civic.estates.bay.stock)==4,"Partner holds first crop until pickup")
	check(Freight.count(Freight.forecast(t,600.))==0,"Full shed prevents forecast unload")
	t.minute=600.
	Freight.tick(t)
	reload_town(t)
	check(t.count("store")==16 and Freight.count(Freight.routes(t).values()[0].cargo)==4,"Full rig holds blocked load across reload")
	t._move(t.crates_at("store")[0],"fired")
	Freight.tick(t)
	check(t.count("store")==16 and Freight.count(Freight.routes(t).values()[0].cargo)==3,"Exactly one available slot receives fruit")

func reservations() -> void:
	var t=fresh()
	t.buy_plot()
	for q in t.plants():
		q.growth=1.
		t._restage(q)
	for i in 15: t._new_crate("store",Vector2.ZERO)
	var cut=t.harvest(t.plants()[0].i)
	t.take_crate(cut)
	var next=t.plants()[1]
	check(t.storage_free()==0 and t.harvest(next.i)==0,"Player and farmer cannot reserve the same final slot")
	check(t.put_crate(cut,t.VL.STOREHOUSE)=="store","Player can deposit into the last reserved slot")
	t.take_crate(cut)
	t._move(t.crate(cut),"fired")
	check(t.storage_free()==1,"Opening a fruit releases its storage reservation")
	var worker=t.person("chencho")
	t.hire(worker.id,"farmer")
	var cargo=t.harvest(next.i,worker.pos,worker)
	check(cargo!=0 and t.storage_free()==0,"Worker reserves last available slot")
	t.civic.bay="home"
	t.money=100
	var route=Freight.buy(t,"pack")
	check(not Freight.assign(t,route,worker.id),"Cannot leave for a route carrying reserved goods")
	reload_town(t)
	check(t.storage_free()==0 and cargo in t.person(worker.id).carrying,"Worker and reservation survive reload")

func expiry() -> void:
	var t=fresh()
	t.civic.shipping=true
	t.civic.sell_extra=false
	var tr=t.trade
	var o=tr._offer_from(tr.port("havana"),"Priority",1,7,1.)
	tr.set_ship_by(o,1)
	tr.offers=[o]
	var long_lived=t._new_crate("ship",Vector2.ZERO)
	long_lived.strain="Cavendish"
	t.minute+=30.
	var short_lived=t._new_crate("ship",Vector2.ZERO)
	short_lived.strain="Lady Finger"
	check(tr.accept(o.id),"Priority order accepted")
	t.minute=600.
	tr.tick()
	check(short_lived.at=="sea" and long_lived.at=="store","Earlier expiry wins over earlier packing time")

const Lab=preload("res://scripts/town/lab_tree.gd")
func research() -> void:
	var t=fresh()
	t.civic.benefits=["lab"]
	t.set_facilities({"research_bench":true})
	check(Lab.per_day(t)==0,"Greenhouse perk needs a staffed bench")
	t.arrive_with(t.person("chencho"),"botanist",5)
	t.hire("chencho","botanist")
	check(Lab.per_day(t)==8,"Staffed bench earns research with partner bonus")
	t.person("chencho").state="bonked"
	check(Lab.per_day(t)==0,"An incapacitated botanist cannot provide research")
	t.person("chencho").state="idle"
	t.set_facilities({})
	check(Lab.per_day(t)==0,"No research after bench removal")
