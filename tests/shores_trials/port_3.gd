extends RefCounted
## Verde Estates grows the first orchard early, then secures room for its
## harvest before investing in higher yields. Use the ordinary crew and
## construction plan for housing, repairs and expansion.
var passed=-1
var bid_day=-1

func before(g,f) -> bool:
	if f.points:
		for job in ["farmer","sales","botanist"]:
			if g.level_up(f,job): break
	if g.day==1 and g.count(f,"dirt")<25:
		return g.ai._grow(f,f.cash,true)
	if f.ships.size()<2 or f.workers.size()<2 or g.economy.haul_problem(f): return false
	if f.buildings.any(func(b):return b.hp<b.max_hp): return false
	g.ai._crew(f)
	var budget=f.cash-f.back_pay-maxi(90,4*g.economy.wages(f))
	for plan in [g.ai.SECOND_STORE,["hand_peel",7,1],["research_bench",10,5]]:
		if g.ai._site(f,plan,budget): return true
	for index in [1,0,3,4,6,5,2,7]:
		if index in f.completed: continue
		if f.research>=0: break
		if g.outreach.research(f,index): return true
		return true
	# Keep a berth available for the hybrid crop even if a returning boat
	# loses a day to bad weather.
	if f.ships.size()<3:
		if budget>=g.market.ships.schooner.price: return g.market.buy_ship(f,"schooner")
		return true
	return false

func compete(g,f) -> bool:
	if g.day==1: return false
	# Sign late, once we can count today's dock stock and estimate how
	# much tomorrow's harvest will add before the sailing deadline.
	if g.minute<1140. or bid_day==g.day: return true
	var stock=f.dock_crates
	if not g.economy.haul_problem(f):
		stock+=f.crates+4*g.count(f,"dirt")
	for o in f.orders:
		if o.state=="signed": stock-=o.crates
	var offers=f.offers.duplicate()
	offers.sort_custom(func(a,b):return a.high*a.crates>b.high*b.crates)
	for o in offers:
		if stock>=o.crates and g.market.sign(f,o): stock-=o.crates
	if g.minute<g.market.CLOSE and passed!=g.day:
		for o in f.offers:
			if not o.emergency and g.market.pass_offer(f,o):
				passed=g.day
				break
	if f.ships.size()>=3 and g.minute>=1180. and g.minute<g.market.CLOSE:
		var lots=f.bids.duplicate()
		lots.sort_custom(func(a,b):return a.high*a.crates>b.high*b.crates)
		for lot in lots:
			if lot.sail==g.day+1 and lot.crates>=80 and lot.crates<=stock and g.market.bid(f,lot,10):
				bid_day=g.day
				break
	return true

func observe(g,f):
	print("VERDE day=",g.day-1," projects=",f.completed," active=",f.research,
		" yield=",g.economy.yield_percent(f)," capacity=",g.economy.capacity(f),
		" stock=",f.crates+f.dock_crates," waiting=",f.buildings.filter(func(b):return b.get("ripe",0)>0).size())
