extends "res://tests/test_hq_controls.gd"
## Deliberately stress cash and housing independently of paid campaigns.
func run():
	seed(4827)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	var s=g.s
	var sim=g.economy
	sim.buy_rig("small")
	g.pay(s.cash)
	g.turns.resolving=true
	g.turns.Review.close(g,g.turns.Review.resolve(g,96))
	verify(s.cash==0 and s.econ.arrears>0 and g.town.desk.arrears>0,"No free credit when payroll and fleet both come due")
	var bills=s.econ.arrears+g.town.desk.arrears
	# The next cash receipt must actually retire the arrears.
	g.reward("cash",bills+1000)
	g.town.pay_debt()
	sim.sign(s.econ.offers.front().id)
	for i in 3:g.turns.Review.close(g,g.turns.Review.resolve(g,96))
	verify(s.econ.arrears==0 and g.town.desk.arrears==0 and s.orders>0 and s.cash>=0,"Solvent again, the held fleet delivers")
	g.pending.clear()
	g.ui.pop.hide()
	for i in 500-g.population():g.add_worker("Worker %d"%i,"farmer",2)
	g.town.stats()
	verify(g.population()==500 and g.town.shortages,"Five hundred people immediately strain services")
	var wage=g.wages()
	g.reward("cash",wage*10)
	var stamp=Time.get_ticks_msec()
	var r=g.turns.Review.resolve(g,96)
	print("500-person simulation, one week (headless, ms) ",Time.get_ticks_msec()-stamp)
	verify(r.spent>=wage and r.net==r.earned-r.spent and r.packed<=250,"Payroll scales with workers, packing stays capacity limited")
	g.turns.Review.close(g,r)
	for i in 3:g.turns.Review.close(g,g.turns.Review.resolve(g,96))
	verify(g.population()==500,"No one leaves before the fifth week of shortages")
	g.turns.Review.close(g,g.turns.Review.resolve(g,96))
	verify(g.population()==499,"First departure after five weeks of shortages")
	for i in 2:g.turns.Review.close(g,g.turns.Review.resolve(g,96))
	verify(g.population()==499,"Two weeks between departures remain safe")
	g.turns.Review.close(g,g.turns.Review.resolve(g,96))
	verify(g.population()==498,"Later departures are three weeks apart")
	quit(int(failures>0))
