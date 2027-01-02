extends RefCounted
## Crown & Cane finances a scout and two houses with larger early exports.
## Keep the generator and beacon ready for the next specialist report.

func _staff(g,f):
	var ace=f.workers.any(func(w):return w.job=="farmer" and w.get("specialist",false) and w.get("down",0.)<=g.now)
	if not ace:
		g.ai._crew(f)
		return
	# Clara handles the cart. The original farmer now searches for villages,
	# then returns to hauling once the second cart arrives.
	var watch=g.minute>=1300. or g.minute<360. or g.combat.waves.has(f.id)
	g.economy.assign(f,f.workers[0],"guard" if watch else "farmer")
	var mate=f.workers[1]
	g.economy.assign(f,mate,"farmer" if f.cart>1 else "scout")
	for w in f.workers:
		if w.job=="scout": w.focus="village" if w==mate else "specialist"

func before(g,f) -> bool:
	if f.points:
		for job in ["scout","sales","farmer"]:
			if g.level_up(f,job): break
	if f.ships.size()<2 or f.workers.size()<2 or g.economy.haul_problem(f): return false
	if f.buildings.any(func(b):return b.hp<b.max_hp): return false
	_staff(g,f)
	# Leave room for four payrolls and an overnight skill increase.
	var budget=f.cash-f.back_pay-maxi(110,4*g.economy.wages(f)+8)
	if g.count(f,"dirt")<25 and g.ai._grow(f,budget,true): return true
	for plan in [["hand_peel",7,1],g.ai.SECOND_STORE]+g.ai.UTILITIES:
		if g.ai._site(f,plan,budget): return true
	if not f.workers.any(func(w):return w.job=="scout"):
		if budget>=g.economy.hire_cost(f) and g.economy.hire(f,"scout"): return true
	if g.ai._site(f,["cottage",10,8],budget): return true
	for plan in [["well",15,10],["coop",13,9]]:
		if f.workers.size()>=5 and g.ai._site(f,plan,budget): return true
	for c in f.specialists+f.villages:
		if not c.signed and budget>=c.cost and g.outreach.sign(f,c): return true
	if g.ai._site(f,["research_bench",10,5],budget): return true
	if f.research<0:
		for index in [2,0]:
			if g.outreach.research(f,index): return true
	if f.plots.size()==16 and g.ai._expand(f,budget): return true
	if g.count(f,"dirt")<37 and g.ai._grow(f,budget): return true
	if f.ships.size()<3:
		g.ai._ship(f,"schooner",budget)
		return true
	for plan in [["tower",7,6],["road",8,12],g.ai.LARGE_STORE,["mortar",9,9]]:
		if g.ai._site(f,plan,budget): return true
	return false

func compete(g,f) -> bool:
	if g.day==1: return false
	# Wait until the last harvest before promising the next day's crops.
	if g.minute<1320.: return true
	var stock=f.dock_crates
	if not g.economy.haul_problem(f):
		var supply=0
		for c in f.villages:
			if c.signed: supply+=c.supply
		stock=mini(g.economy.capacity(f),stock+f.crates+supply)+floori(3.6*g.count(f,"dirt"))
	for o in f.orders:
		if o.state=="signed": stock-=o.crates
	var offers=f.offers.duplicate()
	offers.sort_custom(func(a,b):return a.high*a.crates>b.high*b.crates)
	for o in offers:
		# Keep the third hull available tomorrow instead of taking a half-load.
		if f.ships.size()>=3 and not o.emergency and o.crates<100: continue
		if o.crates<=stock and g.market.sign(f,o): stock-=o.crates
	return true

func observe(g,f):
	print("CROWN day=",g.day-1," scout=",g.skill(f,"scout")," villages=",
		f.villages.filter(func(c):return c.signed).size()," specialists=",
		f.specialists.filter(func(c):return c.signed).size()," wages=",g.economy.wages(f),
		" capacity=",g.economy.capacity(f))
