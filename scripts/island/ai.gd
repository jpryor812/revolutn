extends RefCounted
## The four estates use the same construction, training, hiring and fleet
## transactions as the player. The market handles contracts and auctions.
var g
var data={"next":[0.,362.,364.,366.,368.]}

# Imperial Fruit invests in sales, Bluewater in defense, Verde in yield,
# Crown & Cane in scouting. Alternate coasts mirror the whole street plan.
const ROLES=["","sales","guard","botanist","scout"]
const ORCHARDS=[0,18,18,25,22]
const FRONTIER=[
	Vector2i(-4,4),Vector2i(16,4),Vector2i(-4,8),Vector2i(16,8),
	Vector2i(-4,0),Vector2i(16,0),Vector2i(-4,12),Vector2i(16,12),
	Vector2i(0,-4),Vector2i(12,-4),Vector2i(4,-4),Vector2i(8,-4)]
const PORT=[
	["cottage",11,1],["well",10,2],["coop",13,1],["warehouse",5,9],
	["road",7,12],["road",7,13],["road",7,14],["road",7,15]]
const UTILITIES=[["generator",13,7],["radio_post",13,6]]
const SECOND_STORE=["extension",3,12]
const LARGE_STORE=["depot",9,11]
const BACK_ROAD=[
	["road",8,11],["road",8,10],["road",8,9],["road",8,8],
	["road",7,8],["road",6,8],["road",5,8]]
const FLEET=["schooner","schooner","schooner","coaster","coaster","freighter","freighter","liner","liner"]

func setup(game):
	g=game

func tick(_dt):
	for i in range(1,g.firms.size()):
		if g.now<data.next[i]: continue
		var f=g.firms[i]
		data.next[i]=g.now+(8. if g.day==1 else 45.)
		_manage(f)

func _cell(f,x,z,width=1):
	return Vector2i(x if f.id%2 else 16-width-x,z)

# Return true when a site still needs funding or was built this turn.
func _site(f,plan,budget):
	var key=plan[0]
	var spec=g.land.specs[key]
	var cell=_cell(f,plan[1],plan[2],spec.w)
	if f.level<spec.level: return false
	var existing=g.land.get_at(f,cell)
	if existing:
		if key=="cottage" and existing.key==key:
			var bit=g.land.next_piece(existing)
			if bit:
				if budget>=g.land.piece_cost(bit): g.land.add_piece(f,existing,bit)
				return true
		return false
	if budget<spec.price: return true
	return not g.land.build(f,key,cell).is_empty()

func _grow(f,budget,home=false):
	if budget<g.land.specs.dirt.price+5: return true
	# Fill holes after a loss. A tree count alone cannot identify the next
	# free cell when a competing claim changed which parcel was bought.
	var origins=[Vector2i(1,1)] if home else FRONTIER
	var width=5 if home else 4
	for origin in origins:
		if not g.land.owned(f,_cell(f,origin.x,origin.y)): continue
		for i in (25 if home else 12):
			var cell=_cell(f,origin.x+i%width,origin.y+i/width)
			if g.land.get_at(f,cell): continue
			var plot=g.land.build(f,"dirt",cell)
			if plot: return g.land.plant(f,plot)
	return false

func _crew(f):
	var attacked=f.get("hostile_until",0.)>g.now or (g.combat and g.combat.waves.has(f.id))
	var watch=g.minute>=1300. or g.minute<360. or attacked
	if f.id==2 and g.count(f,"tower"):
		# Staff Bluewater's dock tower during the day until a guard is hired.
		if not f.workers.slice(2).any(func(w):return w.job=="guard" and w.get("down",0.)<=g.now): watch=true
	# A farmer covers the road and the grove. Keep one on duty during raids.
	var farmer={}
	var reserve={}
	for w in f.workers:
		if w.get("down",0.)>g.now: continue
		if not reserve: reserve=w
		if w.job=="farmer" and not w.has("relief_job"):
			farmer=w
			break
	if not farmer and reserve:
		farmer=reserve
		if farmer.job!="farmer":
			farmer.relief_job=farmer.job
			g.economy.assign(f,farmer,"farmer")
	for w in f.workers:
		if w.has("relief_job") and not is_same(w,farmer):
			g.economy.assign(f,w,w.relief_job)
			w.erase("relief_job")
		if w.job=="scout": w.focus="specialist"
	for w in f.workers.slice(0,2):
		if w.get("down",0.)>g.now or is_same(w,farmer): continue
		var job="guard" if watch else "farmer"
		if w.job!=job: g.economy.assign(f,w,job)

func _manage(f):
	var role=ROLES[f.id]
	if f.points:
		for job in [role,"farmer","sales","guard","scout"]+g.jobs:
			if g.level_up(f,job): break
	_crew(f)
	# Restore the supply line first. All repairs, even a destroyed road,
	# come out of this estate's cash balance.
	var wages=g.economy.wages(f)
	var budget=f.cash-f.back_pay-maxi(160,wages*3)
	var urgent=f.cash-f.back_pay-wages
	var fighting=g.combat and g.combat.waves.has(f.id)
	var damage={}
	var priority=0
	var trees=0
	for b in f.buildings:
		if b.key=="dirt": trees+=1
		if b.hp>=b.max_hp: continue
		# Don't repeatedly spend payroll rebuilding the same house under fire.
		if fighting and b.key not in g.land.DEFENSE_RANGE: continue
		var rank=1
		if b.hp<=0:
			rank=2
			if b.key in ["cottage","well","coop"] and not g.count(f,b.key): rank=6 if f.unmet>0 else 3
			if b.key in g.land.STORE_TYPES: rank=4 if not g.economy.route(f) else 2
			if b.key=="road": rank=5
		if rank>priority and g.land.repair_cost(f,b)<=(urgent if rank>=3 else budget):
			damage=b
			priority=rank
	if damage and g.land.repair(f,damage): return
	for site in PORT:
		if _site(f,site,budget): return
	if f.workers.size()<2 and not f.back_pay:
		for site in UTILITIES:
			if _site(f,site,budget): return
		if f.cash>=g.economy.hire_cost(f)+g.economy.wages(f)+8:
			g.economy.hire(f,"farmer")
		return
	if budget<=0: return
	if not f.cart:
		if budget>=g.economy.CART_PRICE: g.economy.buy_cart(f)
		return
	var initial=ORCHARDS[f.id]
	if trees<initial and _grow(f,budget,true): return
	# Both opening contracts can sail before dusk, but require distinct hulls.
	if f.ships.size()<2:
		_ship(f,"schooner",budget)
		return
	# The exporter prioritizes storage. Keep enough for a first turret and
	# wages if the store ends up taking the rest of the surplus.
	if f.id==1:
		if f.plots.size()==16 and _expand(f,budget): return
		if _site(f,SECOND_STORE,budget): return
		if _site(f,["hand_peel",7,1],urgent-wages): return
	if _site(f,["hand_peel",7,1],budget): return
	if f.plots.size()==16 and _expand(f,budget): return
	if f.id==2 and _site(f,["tower",1,12],budget): return
	# A full warehouse halts tree production. Make room for the crop
	# before sinking the entire reserve into research.
	if f.id in [2,3] and _site(f,SECOND_STORE,budget): return
	for site in UTILITIES:
		if _site(f,site,budget): return
	if f.workers.size()<3:
		if budget>=g.economy.hire_cost(f): g.economy.hire(f,role)
		return
	if f.id==3 and _site(f,["research_bench",10,5],budget): return
	if _site(f,SECOND_STORE,budget): return
	if trees<initial+12 and _grow(f,budget): return
	if _site(f,["cottage",10,8],budget): return
	if _site(f,["tower",7,6],budget): return
	if _site(f,["research_bench",10,5],budget): return
	if f.workers.size()<4:
		if budget>=g.economy.hire_cost(f): g.economy.hire(f,"sales" if role=="guard" else "guard")
		return
	if f.ships.size()<3:
		_ship(f,"schooner",budget)
		return
	if _site(f,["road",8,12],budget): return
	if _site(f,LARGE_STORE,budget): return
	if _site(f,["mortar",9,9],budget): return
	var blocks=mini(8,f.ships.size()-1)
	if f.plots.size()<16+blocks and _expand(f,budget): return
	if trees<initial+blocks*12 and _grow(f,budget): return
	if f.ships.size()>=4:
		for site in [["auto_peel",0,11],["auto_peel",15,8],["auto_peel",14,14],["well",15,10],["coop",13,9]]:
			if _site(f,site,budget): return
		if f.cart<2:
			if budget>=g.economy.CART_PRICE: g.economy.buy_cart(f)
			return
		if f.workers.filter(func(w):return w.job=="farmer").size()<2 and f.workers.size()<7:
			if budget>=g.economy.hire_cost(f): g.economy.hire(f,"farmer")
			return
		for site in BACK_ROAD:
			if _site(f,site,budget): return
		if _site(f,["depot",0,6],budget): return
	if f.ships.size()<FLEET.size(): _ship(f,FLEET[f.ships.size()],budget)

func _ship(f,kind,budget):
	if budget>=g.market.ships[kind].price: g.market.buy_ship(f,kind)

func _expand(f,budget):
	for origin in FRONTIER:
		var cell=_cell(f,origin.x,origin.y)
		if g.land.owned(f,cell): continue
		if budget<g.land.parcel_price(f,cell): return true
		if g.land.buy_land(f,cell): return true
	return false
