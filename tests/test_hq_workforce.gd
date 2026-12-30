extends SceneTree
const Game=preload("res://scripts/hq/game.gd")
var fails=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:fails+=1

func _initialize():run.call_deferred()

func run():
	var g=Game.new()
	g.intro=false
	root.add_child(g)
	var s=g.s
	var jobs=preload("res://scripts/hq/job_plan.gd").new()
	check(g.wages()==192 and jobs.wages(s.people)==192,"Starting payroll and hiring preview match")
	var roster=[{"level":1,"role":"idle"},{"level":2},{"level":10},{"level":10,"status":"captured"},{"salary":35,"level":3}]
	check(jobs.wages(roster)==12+16+48+35,"Idle pay, level scaling, captivity and negotiated pay")
	var t=g.town
	var sim=g.economy
	var agent=g.workers("salesperson")[0]
	agent.level=7
	t.record_sales_staff(24.)
	check(t.sales_bonus()==1.,"One staffed day counts one seventh")
	t.record_sales_staff(144.)
	sim.offers()
	var offer=sim.e.offers[1]
	var quote=sim.price(offer)
	check(offer.n==107 and quote==roundi(offer.base*107.)/100.,"Both price and quantity grow")
	agent.focus="stand"
	t.record_sales_staff(72.)
	check(t.sales_bonus()==4. and sim.price(offer)==quote,"Three days expire exactly and live offers keep terms")
	t.record_sales_staff(96.)
	check(t.sales_bonus()==0.,"Store clerks do not negotiate exports")
	for i in 6:g.add_worker("Sales","salesperson",10)
	t.record_sales_staff(168.)
	check(t.sales_bonus()==60.,"Sales levels keep counting after 50")
	var customers=g.population()
	var v=s.villages[0]
	v.kind="farm"
	v.population=30
	v.seen=true
	check(g.council.market_demand()==customers+15,"Discovered village")
	v.partner=true
	check(g.council.market_demand()==customers+30,"Partner customers")
	g.place("stand",Vector2(-45,-46))
	g.place("stand",Vector2(45,-46))
	g.workers("salesperson")[1].focus="stand"
	t.stats()
	sim.add_crates(4,"Cavendish")
	s.econ.reserve=2
	var plan=t.market_plan()
	check(plan.rows.size()==1 and plan.rows[0].staff==2 and plan.rows[0].sold==48 and plan.cents==2880,"Two stands share demand at tier price")
	check(plan.crates==2 and plan.remaining[0].n==12 and sim.stock(s.econ)==4,"Preview preserves crates")
	t.daily()
	check(sim.stock(s.econ)==2 and t.desk.till==80,"Reserved stock and fractional proceeds")
	check(t.market_plan().rows[0].sold==12 and t.market_plan().crates==0,"Only opened fruit available")
	var path=OS.get_temp_dir()+"/estate-workforce-%d.save"%OS.get_process_id()
	check(g.write_save(path) and g.load_game(path) and t.sales_bonus()==60. and g.s.econ.reserve==0 and sim.stock(g.s.econ)==2 and t.market_plan().rows[0].sold==48 and t.market_plan().crates==2,"Reload releases legacy reserves and preserves sales history and loose fruit")
	g.s.hour+=71.75
	check(t.market_plan().rows[0].sold==48,"Opened and sealed fruit keep for three weeks")
	g.s.hour+=.25
	check(t.market_plan().rows[0].sold==0,"Loose bananas expire three weeks after packing")
	DirAccess.remove_absolute(path)
	print("SUMMARY ",fails," errors")
	quit(fails)
