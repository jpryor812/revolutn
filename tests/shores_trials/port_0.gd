extends RefCounted
## Balanced home. First get a viable route, then a second hull and some
## crossfire. Reserve several payrolls. All purchases use the ordinary APIs.

func _build(g,f,key,x,y,budget):
	var tile=Vector2i(x,y)
	var b=g.land.get_at(f,tile)
	if b:
		if b.key=="cottage" and key=="cottage":
			var bit=g.land.next_piece(b)
			if bit and budget>=g.land.piece_cost(bit): return g.land.add_piece(f,b,bit)
		return false
	var def=g.land.specs[key]
	if def.level>f.level or def.price>budget: return false
	return not g.land.build(f,key,tile).is_empty()

func before(g,f):
	var ai=g.ai
	var economy=g.economy
	var budget=f.cash-maxi(150,3*economy.wages(f))-f.back_pay
	if f.points:
		for job in ["sales","farmer","guard","scout","botanist"]:
			if g.level_up(f,job): break
	ai._crew(f)
	for b in f.buildings:
		if b.hp<b.max_hp and (b.hp<=0. or budget>g.land.repair_cost(f,b)):
			if g.land.repair(f,b): return true
	for plan in [["cottage",11,1],["well",10,2],["coop",13,1],["warehouse",5,9],
			["road",7,12],["road",7,13],["road",7,14],["road",7,15]]:
		if _build(g,f,plan[0],plan[1],plan[2],budget): return true
	if not f.cart and budget>=economy.CART_PRICE: return economy.buy_cart(f)
	var trees=g.count(f,"dirt")
	if trees<20 and budget>=17:
		for j in 20:
			var pos=Vector2i(1+j%5,1+j/5)
			if g.land.get_at(f,pos): continue
			var plot=g.land.build(f,"dirt",pos)
			if plot: return g.land.plant(f,plot)
	if f.ships.size()<2 and budget>=700: return g.market.buy_ship(f,"schooner")
	if _build(g,f,"hand_peel",7,4,budget): return true
	if _build(g,f,"tower",9,10,budget): return true
	if _build(g,f,"stand",12,6,budget): return true
	if _build(g,f,"generator",13,7,budget): return true
	if _build(g,f,"radio_post",13,6,budget): return true
	if f.workers.size()<3 and budget>economy.hire_cost(f) and economy.hire(f,"guard"): return true
	if _build(g,f,"extension",3,12,budget): return true
	if _build(g,f,"cottage",10,8,budget): return true
	if _build(g,f,"research_bench",10,5,budget): return true
	if f.workers.size()<4 and budget>economy.hire_cost(f) and economy.hire(f,"scout"): return true
	if f.research<0:
		for index in [0,3,1,2,4]:
			if g.outreach.research(f,index): return true
	for c in f.villages+f.specialists:
		if not c.signed and budget>=c.cost and g.outreach.sign(f,c): return true
	if f.ships.size()<3 and budget>=700: return g.market.buy_ship(f,"schooner")
	if _build(g,f,"auto_peel",0,13,budget): return true
	if _build(g,f,"mortar",5,6,budget): return true
	if f.plots.size()<18 and budget>=g.land.parcel_price(f,Vector2i(-4,4)): return ai._expand(f,budget)
	if trees<44 and budget>=17 and ai._grow(f,budget): return true
	if _build(g,f,"road",8,12,budget): return true
	if _build(g,f,"depot",9,11,budget): return true
	var fleet=["schooner","schooner","schooner","coaster","coaster","freighter","freighter","liner","liner"]
	if f.ships.size()<fleet.size():
		var kind=fleet[f.ships.size()]
		if budget>=g.market.ships[kind].price: return g.market.buy_ship(f,kind)
	return true
