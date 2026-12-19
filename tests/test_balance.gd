extends SceneTree
## Ten days of contracts on the real town and shipping rules, with no looting, no raids and nothing
## built: what does the fruit business bring in on its own? A sensible but not perfect player: hires
## as in the tutorial, fills the field, signs what the board shows in green twice a day, and buys a boat
## once the last one is full. Prints a table; the checks are what Justin asked for on December 19.
## Run: Godot --headless --path . -s res://tests/test_balance.gd      (SEEDS=8 by default)
const Town=preload("res://scripts/town/town.gd")
const Stock=preload("res://scripts/core/inventory.gd")
const DAYS:=10
const UPKEEP:=8        # what a player spends a day on wood, metal and promises from Day 2
var fails:=0

func check(ok:bool,what:String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok: fails+=1

func _initialize() -> void: run.call_deferred()

func sign_up(t) -> int:
	var tr=t.trade
	var n:=0
	var board:Array=tr.offers.duplicate()
	# Best pay for each boat it ties up; the quicker one when that's level.
	var worth:=func(o): return tr.total(o)/ceilf(float(o.crates)/tr.hold_size())-.5*(tr.pay_day(o)-t.day)
	board.sort_custom(func(a,b): return worth.call(a)>worth.call(b))
	for o in board:
		if tr.sign_problem(int(o.id))!="": continue
		if tr.capacity_plan(o)[o.id].reason!="": continue
		if tr.accept(int(o.id)): n+=1
	return n

## Offers the fleet could carry, whatever the trees are doing.
func carryable(t) -> int:
	return t.trade.offers.filter(func(o): return t.trade.sign_problem(int(o.id))=="").size()

func play(seed_value:int) -> Array:
	var t=Town.new()
	var stock=Stock.new()
	stock.reset()
	t.stock=stock
	t.civic.accepted=true
	t.warn_low_cash=false
	t.trade._rng.seed=seed_value
	t.trade.offers=[]
	t.trade._offered_day=0
	t.civic.shipping=true
	t.minute=420.
	t.buy_plot()
	for id in ["chencho","tomas"]: t.hire(id,"farmer")
	for id in ["lupe","beto"]: t.hire(id,"guard")
	t.civic.replant=true
	t.auto_cart=true
	t.trade.first_offers()
	var out:=[]
	for d in DAYS:
		var row:={"offers":t.trade.offers.size(),"can":0,"signed":0,"pier":0,"boats":0,"sales":0,"wages":0,"cash":0,"failed":0}
		if t.day==2:
			for id in ["nico","nena"]: t.person(id).arrives=1
			t.hire("nico","farmer")
			t.hire("nena","shipper")
		if t.day==4: t.person("ines").arrives=1; t.hire("ines","farmer")
		if t.day>=2: t.book(-mini(UPKEEP,t.money),"materials","Odds and ends")
		row.can=carryable(t)
		if t.day==1:   # Remedios's first lesson (campaign.gd sign_lesson)
			var tr=t.trade
			var lesson:Dictionary=tr._offer_from(tr.port("havana"),"Gulf & Caribbean Fruit Co.",6,6,3.)
			tr.set_ship_by(lesson,3)
			tr.offers=tr.offers.filter(func(o): return not o.get("starter",false))
			tr.offers.push_front(lesson)
			tr.accept(lesson.id)
		for look in [480.,780.,1440.]:
			# Six trees, then choose Dock and buy the last two planting crates.
			if t.plants().size()+t.suckers>=6: t.civic.replant=false
			if t.day>=3 and t.money>=8+t.daily_wages(): t.buy_seed()
			if t.day>=2 or look>480.: row.signed+=sign_up(t)
			if t.day>=3 and t.trade.boats()<6 and t.count("ship")>=10:
				var price:int=t.trade.boat_price("schooner")
				if t.money>=price+2*t.daily_wages(): t.trade.buy_boat("schooner")
			while t.minute<look: t.tick(1.,1.)
		row.pier=t.count("ship")
		row.boats=t.trade.boats()
		var pay=t.payday()
		for l in t.ledger:
			if int(l.day)!=t.day: continue
			if l.kind=="sales": row.sales+=int(l.amount)
			if l.kind=="wages": row.wages-=int(l.amount)
		row.owed=pay.owed if pay is Dictionary and pay.has("owed") else t.owed
		row.cash=t.money
		row.failed=t.trade.contracts.filter(func(c): return c.state=="failed").size()
		out.append(row)
		if OS.get_environment("SHOW")!="": print("ROW %d %d %d ms %s"%[seed_value,t.day,Time.get_ticks_msec(),JSON.stringify(row)])
		t.next_day()
	stock.free()
	return out

func run() -> void:
	var seeds:=int(OS.get_environment("SEEDS")) if OS.get_environment("SEEDS")!="" else 8
	var all:=[]
	var first:=int(OS.get_environment("FIRST")) if OS.get_environment("FIRST")!="" else 400
	for s in seeds: all.append(play(first+s))
	var keys:=["offers","can","signed","pier","boats","sales","wages","owed","cash","failed"]
	print("\nday   "+"  ".join(keys.map(func(k): return "%7s"%k)))
	var mean:=[]
	for d in DAYS:
		var m:={}
		for k in keys:
			m[k]=0.
			for r in all: m[k]+=float(r[d][k])/seeds
		mean.append(m)
		print("%3d   "%(d+1)+"  ".join(keys.map(func(k): return "%7.1f"%m[k])))
	var early:=0.
	var pay:=0.
	for d in 5: early+=mean[d].sales
	for d in 5: pay+=mean[d].wages
	var sales:Array=all.map(func(r): return r.reduce(func(a,b): return a+b.sales,0))
	sales.sort()
	print("\ncontract income, days 1-5: $%.0f against $%.0f wages.   Ten days, worst to best: %s"%[early,pay,sales])
	check(early>pay*1.3,"Contracts alone beat wages in the first five days")
	check(early<pay*4.,"but not by so much that looting stops mattering")
	print("BALANCE FAILURES ",fails)
	quit(fails)
