extends SceneTree
## Tuning run, not a playthrough. Extra infrastructure & staff supplied at
## intervals without construction costs. No combat, trade from partners or skill purchases.
func _initialize():run.call_deferred()
func run():
	seed(24680)
	var g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	g.s.defense.due=100000.
	var sim=g.economy
	sim.buy_rig("small")
	var first=-1
	var challenge=-1
	for day in 150:
		if day>=10 and g.office.ready(g):g.office.improve(g)
		if day==10 or day==25 or (day>25 and sim.e.fleet.size()<3):
			sim.buy_ship("coaster")
			if day==10:sim.buy_rig("large")
		if day==20:
			for j in 5:g.place("farm",Vector2(-83+j*18,-47))
			g.place("packing",Vector2(-47,-25))
			g.place("apartment",Vector2(46,5))
			g.place("ranch",Vector2(48,24))
			g.place("pump",Vector2(29,-19))
			g.place("church",Vector2(48,-16))
			for i in 5:g.add_worker("Sim %d"%i,"farmer" if i<3 else "salesperson",4)
			g.town.stats()
			sim.recompute()
		if day==50:
			g.s.projects=12
			g.s.varieties.append("Cavendish")
			g.place("shipyard",Vector2(40,70))
			sim.recompute()
			if g.office.ready(g):g.office.improve(g)
			sim.buy_ship("freighter")
		for offer in sim.e.offers.duplicate():
			if offer.n<=360 and offer.fruit=="Gros Michel":sim.sign(offer.id)
		for quarter in 96:
			g.step(.25)
			if g.ui.pop.visible:
				g.ui.pop.hide()
				g.pending.clear()
		if first<0 and g.s.cash>=500000:first=day+1
		if challenge<0 and g.s.race.threat>=0:challenge=day+1
		if day in [6,27,90,120,149]:
			print("SIM turn ",day+1," cash ",g.s.cash," ships ",g.s.econ.fleet.size()," sales ",g.s.sales," orders ",g.s.orders," population ",g.population()," rivals ",g.s.rivals.map(func(f):return [f.score,f.cash,f.partners]))
	print("SIM stake turn ",first," rival challenge ",challenge," winner ",g.s.race.win)
	var failed=first<100 or first>150 or challenge<100 or challenge>150 or g.s.week!=151 or g.s.orders<150 or g.s.cash<200000 or g.s.rivals.any(func(f):return f.orders<100)
	print("SUMMARY ",int(failed)," errors")
	quit(int(failed))
