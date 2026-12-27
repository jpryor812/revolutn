extends SceneTree
## B4–6 model regressions. Full scene interactions use test_industrial_build.gd.
const Town=preload("res://scripts/town/town.gd")
const Payroll=preload("res://scripts/town/payroll.gd")
const Freight=preload("res://scripts/town/freight.gd")
const Shops=preload("res://scripts/town/shops.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
var errors:=0
var passed:=0

func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1
	else: passed+=1

func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func debt():
	var t=Town.new()
	t.loses_workers=true
	t.civic.shipping=true
	t.civic.briefed=true
	t.civic.bay="home"
	t.hire("chencho","farmer")
	t.hire("beto","guard")
	var due=t.daily_wages()
	t.money=-8
	for day in 3:
		t.next_day()
		t.minute=600.
		t.payday()
		reload_town(t)
		t.payday()
		check(t.civic.distress==day+1 and t.owed==due*(day+1) and t.money==-8,"One unpaid settlement, exact debt on day %d"%(day+1))
		check(Payroll.insolvent(t)==(day==2),"Only three consecutive misses trigger insolvency")
	check(t.hired().size()==1 and t.owed==3*due,"A departure preserves both outstanding debt and a worker")
	check(not Payroll.repay(t),"No borrowing to settle wages")
	t.book(9,"sales","Material sale")
	check(Payroll.repay(t) and t.owed==3*due-1 and Payroll.insolvent(t),"Partial payment leaves distress active")
	reload_town(t)
	t.book(t.owed,"sales","Fruit sale")
	check(Payroll.repay(t) and not Payroll.insolvent(t) and t.owed==0 and t.money==0,"Clear debt with actual funds")
	check(not Payroll.repay(t) and t.civic.distress==0,"Cannot pay same arrears twice")
	check(t.summary().wages==3*due,"Ledger contains exact wage payments")
	t.civic.loan_due=650
	t.next_day()
	t.money=-2
	t.payday()
	check(t.civic.loan_due==650 and t.owed==t.daily_wages(),"Overdraft does not compound principal or payroll")

func shop():
	var t=Town.new()
	t.civic.shops={"stand":[0,0]}
	t.hire("chencho","stand")
	t.set_reserve(1)
	t.minute=480.
	for i in 2: t._new_crate("store",Vector2.ZERO)
	var before=t.money
	Shops.run(t)
	check(t.count("store")==1 and t.count("retail")==1 and t.money==before+1,"Opening customer consumes one crate into shop stock")
	reload_town(t)
	Shops.run(t)
	check(t.money==before+1 and t.civic.shop_sales.stand.left==8,"Opening sale not replayed on load")
	for step in 720:
		t.minute=480.+step
		Shops.run(t)
	check(t.money==before+5 and t.count("store")==1,"Five customers per crate and seed reserve protected")
	t.next_day()
	t.minute=480
	t.set_reserve(0)
	t.bonk("chencho",10)
	Shops.run(t)
	check(t.count("store")==1 and t.money==before+5,"Incapacitated seller cannot work")

func union_recovery():
	var t=Town.new()
	t.hire("chencho","farmer")
	t.civic.union="training"
	t.civic.recovery={"chencho":10}
	t.next_day()
	t.money=0
	t.payday()
	check(t.civic.recovery.chencho==10,"Unpaid day does not grant union training")
	t.book(50,"sales","Recovery sale")
	Payroll.repay(t)
	for i in 5:
		t.next_day()
		t.payday()
		reload_town(t)
		t.payday()
	check(t.civic.recovery.chencho==5,"Exactly one training level after five paid working days")

func _initialize():
	debt()
	shop()
	union_recovery()
	resident_requests()
	remote_distress()
	protection()
	print("SUMMARY ",passed," passed, ",errors," failed")
	quit(errors)

func resident_requests():
	var t=Town.new()
	var cm=load("res://scripts/town/community.gd").new()
	cm.t=t
	t.stock=load("res://scripts/core/inventory.gd").new()
	t.stock.reset()
	t.civic.briefed=true
	t.day=3
	cm.request_tick()
	var school=t.civic.resident_request
	cm.request_tick()
	check(school.id==t.civic.resident_request.id and t.civic.requests_issued==1,"Only one pending resident request")
	reload_town(t)
	var before=t.stock.count("wood")
	var baseline=cm.happy()
	check(cm.help_resident(school.id) and not cm.help_resident(school.id) and t.stock.count("wood")==before-4,"Resident request charges once after restore")
	check(cm.happy()==baseline+4,"Resident reward adds happiness")
	t.day+=2
	check(cm.happy()==baseline,"Reward expires after two days")
	t.day+=1
	cm.request_tick()
	var lunch=t.civic.resident_request
	t.set_reserve(1)
	for i in 2:t._new_crate("store",Vector2.ZERO)
	check(not cm.help_resident(lunch.id) and t.count("store")==2,"Donation respects the planting reserve")
	t._new_crate("store",Vector2.ZERO)
	check(cm.help_resident(lunch.id) and t.count("store")==1 and t.count("donated")==2,"Lunch consumes two unreserved crates")
	t.day+=3
	cm.request_tick()
	t.day+=2
	cm.request_tick()
	reload_town(t)
	cm.request_tick()
	check(cm.happy()==baseline-2 and not t.civic.has("resident_request"),"Expired request applies only one penalty")
	check(cm.amenity_points("park",1)==3 and cm.amenity_points("park",2)==5 and cm.amenity_points("park",3)==6,"Duplicate parks contribute less happiness")
	cm.badge.free()
	cm.clocks.sim.free()
	cm.clocks.free()
	cm.free()
	t.stock.free()

func remote_distress():
	var t=Town.new()
	t.civic.bay="home"
	t.civic.distress=3
	t.owed=3
	Freight.tick(t)
	t.minute+=720.
	Freight.tick(t)
	check(t.civic.estates.bay.stock.is_empty(),"Two partner crops paused while insolvent")
	Payroll.repay(t)
	Freight.tick(t)
	check(t.civic.estates.bay.stock.is_empty(),"Repayment cannot create missed harvests")
	t.next_day()
	Freight.tick(t)
	check(Freight.count(t.civic.estates.bay.stock)==4,"One normal harvest on next cycle")

func protection():
	var t=Town.new()
	t.civic.bay="home"
	var key=Freight.buy(t,"pack")
	var rig=Freight.routes(t)[key]
	t.day=3
	t.minute=600.
	while (t.day+int(hash("bay")%4))%5!=0: t.day+=1
	var estate=t.civic.estates.bay
	estate.loyalty=75
	estate.stock=[{"n":8,"born":t.trade.now(),"origin":"bay","batch":"local","strain":"Gros Michel"}]
	var before=JSON.parse_string(JSON.stringify(t.save_state()))
	var strength=2+int(t.day/4)
	Freight.Safety.watch(t)
	reload_town(t)
	Freight.Safety.watch(t)
	estate=t.civic.estates.bay
	check(estate.loyalty==58 and Freight.count(estate.stock)==8-strength,"Unprotected raid takes only its deficit and applies one penalty")
	t.load_state(before)
	estate=t.civic.estates.bay
	var cost=t.money
	Freight.Safety.reinforce(t,estate)
	check(t.money==cost-50 and estate.defense==3,"Reinforcement debits $50 once")
	Freight.Safety.watch(t)
	check(estate.loyalty==84 and Freight.count(estate.stock)==8,"Protected site repels attack and retains crop")
	rig=Freight.routes(t)[key]
	t.book(20,"sales","Protection sale")
	Freight.Safety.provision(t,rig)
	rig.cargo=[{"n":4,"born":t.trade.now(),"origin":"bay","batch":"1","strain":"Gros Michel"}]
	Freight.Safety.attack(t,rig,"bay",t.trade.now(),0.)
	reload_town(t)
	rig=Freight.routes(t)[key]
	t.minute+=90.
	Freight.tick(t)
	check(not rig.has("threat") and Freight.count(rig.cargo)==4 and not rig.has("lost"),"Escort preserves load at deadline through reload")
	check(t.money==16,"One escort fee and one rig fee on the same day, balance $%d"%t.money)
