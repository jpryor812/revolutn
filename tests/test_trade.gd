extends SceneTree
const Town = preload("res://scripts/town/town.gd")
const Stock = preload("res://scripts/core/inventory.gd")
var t := Town.new()
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1

func run_for(minutes: int) -> void:
	for i in minutes*2: t.tick(1,.5)

func _initialize() -> void:
	t.stock = Stock.new()
	t.stock.reset()
	t.buy_plot()
	t.person("nico").arrives=1      # Paloma no longer lives here; Nico ships
	t.hire("nico","shipper")
	t.hire("chencho","farmer")
	t.hire("beto","logger")
	var total=t.trade.daily_yield(1)[0]
	check(total>0,"Opening grove can produce fruit before midnight")
	var picked=7
	t.civic.harvest_today=picked
	var by_close=picked
	for q in t.minded_plants():
		by_close+=t.yield_next_day(q,1440.-t.minute)
	check(t.trade.daily_yield(1)[0]==by_close and by_close==total+picked,"Ledger and production agree on the whole day including picked fruit")
	t.civic.harvest_today=0
	var before: int = t.stock.count("wood")
	run_for(170)
	check(t.count("store")==2 and t.sold_today==0 and t.auto_cart,"Protect two harvested crates")
	check(t.earmark() and t.earmark(),"Reserve earned crates")
	run_for(69)
	check(t.civic.projects.has("grove") and t.reserve==0,"Farmer restores grove")
	var cycle=t.load_minutes(t.person("beto"))
	check(t.stock.count("wood")==before and t.lumber_left(t.person("beto"))==cycle-239,"Wood countdown")
	t.civic.timber.beto=cycle-1
	run_for(1)
	check(t.stock.count("wood")==before+10,"10 wood per cycle")
	# The galley only buys loose stock once a first order has been signed.
	var past=t.trade.starter(0,1)
	past.state="done"
	past.landed=4
	t.trade.contracts.append(past)
	run_for(310)
	check(t.sold_today==2 and not t.cart.built,"Automatic on-foot shipping")
	t.auto_cart=false
	run_for(330)
	check(t.sold_today==2 and t.count("store")==2,"Turning delivery off holds sales")
	t.stock.add("wood",30)
	t.stock.add("scrap_metal",10)
	check(t.build_cart(),"Build cart")
	t.set_reserve(1)
	t.auto_cart=true
	run_for(125)
	check(t.sold_today==3 and t.count("store")==1,"Automatic cart trip respects reserve")
	t.auto_cart=false
	var saved := t.save_state()
	t.load_state(saved)
	check(not t.auto_cart and t.reserve==1 and t.lumber_left(t.person("beto"))==cycle-765,"Saved work progress and delivery preference")
	t.trade.reset()
	t.crates.clear()
	t.minute=1320
	var tr=t.trade
	var port=tr.port("havana")
	var first=tr._offer_from(port,"Buyer A",4,5,1.)
	var second=tr._offer_from(port,"Buyer B",4,6,1.)
	first.due=tr.next_sailing()+tr.voyage_minutes(port)+1
	second.due=first.due
	tr.offers=[first,second]
	for i in 4: t._new_crate("ship",Vector2.ZERO)
	check(tr.capacity_plan(second)[second.id].reason=="","Candidate fits alone")
	tr.accept(first.id)
	second.due+=1440
	check(tr.capacity_plan(second)[second.id].left==4,"No double counting signed inventory")
	for i in 4: t._new_crate("ship",Vector2.ZERO)
	second.due=first.due
	check(tr.capacity_plan(second)[second.id].left==0,"Two buyers share a ship to Havana")
	second.due+=1440
	check(tr.capacity_plan(second)[second.id].reason=="" and t.count("ship")==8,"Second sailing fits with more fruit")
	check(tr.accept(second.id),"Second buyer signed")
	for i in 4: t._new_crate("ship",Vector2.ZERO)
	t.next_day()
	check(t.count("store")==4 and t.count("ship")==0 and tr.still_needed(second)==0 and tr.still_needed(first)==0 and tr.voyages.size()==2,"After departure unused stock returns to storage")
	check(not tr.loading_window() and tr.loadable(t.crates_at("store")).is_empty(),"No pier storage after departure")
	t.minute=60
	for fruit in t.crates_at("store"): tr.receive(fruit)
	check(t.count("ship")==0 and t.count("store")==4,"Already loaded second buyer does not claim more fruit")
	t.minute=1439
	tr.tick()
	check(t.count("ship")==0 and first.paid==tr.total(first),"First buyer pays")
	t.day+=1
	tr.tick()
	check(second.paid==tr.total(second),"Second buyer pays")
	t.stock.free()
	print("TRADE FAILURES ",failures)
	quit(failures)
