extends RefCounted
## Imperial Fruit front-loads storage and waits for the evening auction wire.
## Use only public price bands and sailing dates, never the hidden delay roll.

var posted=-1
var passed=-1
var bids=0

func before(g,f) -> bool:
	# The starter warehouse limits both the harvest and tomorrow's listings.
	# Keep three payrolls, then reserve a larger store before expanding inland.
	if f.ships.size()<2 or f.workers.size()<2 or g.economy.haul_problem(f): return false
	var budget=f.cash-f.back_pay-maxi(120,3*g.economy.wages(f))
	var store=g.land.specs.extension
	if f.level>=store.level and budget>=store.price and not g.count(f,"extension"):
		return not g.land.build(f,"extension",Vector2i(3,12)).is_empty()
	if g.count(f,"extension") and f.ships.size()<3 and budget>=g.market.ships.schooner.price:
		return g.market.buy_ship(f,"schooner")
	return false

func _value(o):
	var discount=.85 if o.state=="bid" else 1.
	return (o.low+o.high)*.5*o.crates*discount/maxi(1,o.due-o.sail)

func compete(g,f) -> bool:
	if g.day==1: return false
	# Let rivals release their surplus before filling the last berth.
	if g.minute<1100. or (posted==g.day and g.minute<=g.market.CLOSE): return true
	var stock=f.dock_crates
	if not g.economy.haul_problem(f):
		stock=mini(g.economy.capacity(f),stock+f.crates+3*g.count(f,"dirt"))
	for o in f.orders:
		if o.state=="signed": stock-=o.crates
	var choices=f.offers.duplicate()
	if g.minute<g.market.CLOSE and posted!=g.day:
		choices.append_array(f.bids)
	choices.sort_custom(func(a,b):return _value(a)>_value(b))
	for o in choices:
		if o.crates>stock or g.market.problem(f,o): continue
		if o.state=="bid":
			if g.market.bid(f,o,15):
				bids+=1
				posted=g.day
				break
		elif g.market.sign(f,o): stock-=o.crates
	if passed!=g.day and g.minute<g.market.CLOSE:
		for o in f.offers:
			if not o.emergency and g.market.pass_offer(f,o):
				passed=g.day
				break
	return true

func observe(g,f):
	print("IMPERIAL day=",g.day-1," bids=",bids," won=",f.stats.auctions," capacity=",g.economy.capacity(f))
