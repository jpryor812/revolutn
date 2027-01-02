extends RefCounted
## Bluewater keeps one farmer on the route while fruit is moving. A spare
## farmer takes a watch only during a raid with no load or trip to interrupt.
var watchman={}

func _staff(g,f):
	# A daytime patrol can reach the warehouse before the next 45-minute
	# decision. Keep the first tower staffed until a dedicated guard arrives.
	if f.workers.size()==2 and g.count(f,"tower") and g.worker(f,"farmer"):
		var farmer=g.worker(f,"farmer")
		if farmer: g.economy.assign(f,farmer,"guard")
		if g.worker(f,"guard"): return
	g.ai._crew(f)

func before(g,f) -> bool:
	var ai=g.ai
	if watchman:
		g.economy.assign(f,watchman,"farmer")
		watchman={}
	if f.points: g.level_up(f,"guard")
	var budget=f.cash-f.back_pay-maxi(110,4*g.economy.wages(f))
	var battle=g.combat.waves.has(f.id)
	var urgent={}
	var best=0
	for b in f.buildings:
		if b.hp>=b.max_hp: continue
		var rank=0
		if b.key in ["tower","hand_peel","auto_peel","mortar","wall"]: rank=3 if battle else 1
		if b.key in g.land.STORE_TYPES: rank=2
		if b.hp<=0. and b.key in ["road","warehouse","well","coop","cottage"]: rank=4
		if rank>best and g.land.repair_cost(f,b)<=(f.cash if rank==4 else budget):
			urgent=b
			best=rank
	if urgent:
		_staff(g,f)
		return g.land.repair(f,urgent)
	if not f.cart: return false
	if g.count(f,"dirt")<22: return ai._grow(f,budget,true)
	if f.ships.size()<2: return false
	_staff(g,f)
	if battle and not f.crates and not f.cart_progress and g.worker(f,"guard"):
		watchman=g.worker(f,"farmer")
		if watchman: return g.economy.assign(f,watchman,"guard")
	# Cover the dock-side flank and give fruit room to grow between voyages.
	if ai._site(f,["tower",1,12],budget): return true
	if ai._site(f,ai.SECOND_STORE,budget): return true
	# Break up a rush straight from the landing, beside the cart lane.
	if ai._site(f,["wall",8,14],budget): return true
	if ai._site(f,["wall",9,10],budget): return true
	if ai._site(f,["tower",7,6],budget): return true
	if ai._site(f,["mortar",9,9],budget): return true
	if f.workers.size()==2:
		for plan in ai.UTILITIES:
			if ai._site(f,plan,budget): return true
		if budget>=g.economy.hire_cost(f) and g.economy.hire(f,"guard"): return true
	return false

func compete(g,f) -> bool:
	if g.day==1: return false
	if g.minute<1150.: return true
	# Budget for two three-crate thefts overnight. Tomorrow has up to four
	# harvests, but a broken route leaves just the fruit already on the dock.
	var stock=f.dock_crates-6
	if not g.economy.haul_problem(f): stock+=f.crates+4*g.count(f,"dirt")
	for o in f.orders:
		if o.state=="signed": stock-=o.crates
	var offers=f.offers.duplicate()
	offers.sort_custom(func(a,b):
		if a.emergency!=b.emergency: return a.emergency
		return a.high*a.crates>b.high*b.crates)
	for o in offers:
		if stock>=o.crates and g.market.sign(f,o): stock-=o.crates
	return true

func observe(g,f):
	print("BLUEWATER day=",g.day-1," towers=",g.count(f,"tower")," mortars=",g.count(f,"mortar"),
		" guards=",f.workers.filter(func(w):return w.job=="guard").size(),
		" kills=",f.stats.kills," raidedFromOthers=",f.stats.stolen," capacity=",g.economy.capacity(f))
