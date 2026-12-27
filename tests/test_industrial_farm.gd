extends SceneTree
const Town=preload("res://scripts/town/town.gd")
var failed:=0

func check(ok:bool,what:String):
	print("PASS " if ok else "FAIL ",what)
	if not ok: failed+=1

func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func _initialize():
	var t=Town.new()
	t.buy_plot()
	check(t.capacity()==4 and t.plants().size()==2 and t.plants().all(func(q): return q.stage==3),"Four plots, two ripe trees")
	for q in t.plants():
		var id=t.harvest(q.i)
		check(t.take_crate(id) and t.plant_carried(t.next_free_plot(),id),"Plant a whole harvested crate")
	check(t.plants().size()==4 and t.next_free_plot()==-1,"Only four plots before expansion")
	t.money=100000
	t.expand()
	t.expand()
	t.expand()
	check(t.capacity()==12 and t.money==99925,"General cap and $25/$50 costs")
	t.civic.varieties=["Gros Michel","Plantain","Plantain"]
	reload_town(t)
	check(t.capacity()==14,"Dedicated plots once per variety")
	for id in ["chencho","tomas"]:
		t.arrive_with(t.person(id),"farmer",5)
		t.hire(id,"farmer")
	t._grow(150.)
	check(t.grow_minutes()==300 and is_equal_approx(t.plots[39].growth,.5),"Two level 5 field farmers")
	t.civic.drivers.chencho="rig1"
	check(t.grow_minutes()==330 and t.minutes_left(t.plots[39])==165,"Driver loses field bonus, keeps progress")
	t=Town.new()
	t.buy_plot()
	t.money=50000
	for amount in [2,3,5,10]:
		check(t.upgrade_yield() and t.yield_size()==amount,"Yield ×%d"%amount)
	check(not t.upgrade_yield() and t.money==10750,"No charge at maximum")
	var q=t.plants()[0]
	var first=t.harvest(q.i)
	check(t.crates.size()==10 and t.crates.all(func(x):return x.batch==t.crate(first).batch),"Single split-ready commercial batch")
	check(t.take_crate(first) and t.storage_free()==6,"Carry reserves storage")
	q=t.plants()[1]
	t._grow(7200.)
	check(t.harvest(q.i)==0 and q.stage==3 and t.crates.size()==10,"Blocked tree retains one harvest")
	t=Town.new()
	var x=t._new_crate("store",Vector2.ZERO)
	t.day+=1
	t.set_facilities({"warehouse":true,"icehouse":true})
	t.day+=1
	reload_town(t)
	x=t.crate(1)
	check(t.trade.age(x)==2160 and t.trade.exportable(x,t.trade.now()),"24h dry + 24h refrigerated survives reload")
	t.set_facilities({"warehouse":true,"icehouse":true,"powered":false})
	t.minute+=720
	check(t.trade.age(x)==2880 and not t.trade.exportable(x,t.trade.now()) and not t.trade.rotten(x),"Power loss exhausts export life before compost")
	t=Town.new()
	t.civic.bay="choose"
	t.civic.crew=[0,1]
	check(t.Industrial.estates(t).is_empty(),"Choice preview does not grant a partner")
	t.civic.bay="home"
	t.hire("chencho","farmer")
	t.day+=1
	t.minute=600.
	var before=t.money
	var due=t.wages_due()
	var c={"id":77,"buyer":"Harbor","paid":0}
	t.trade._pay(c,100,"Receipt")
	t.payday()
	reload_town(t)
	t.payday()
	check(t.money==before+97-due and t.summary().dividends==3 and t.summary().wages==due,"Partner share and payroll exactly once after reload")
	quit(failed)
