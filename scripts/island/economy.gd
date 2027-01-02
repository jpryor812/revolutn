extends RefCounted
## One clock and one inventory for every company. Freight is reserved in the
## warehouse until the cart reaches the pier. Laying a road never moves stock.
const CAPACITY={"warehouse":80,"extension":160,"depot":320}
const PERIOD=360.
const CART_PRICE=100
const CART_SIZE=16
const TRIP_EPSILON=1e-9
const Shops=preload("res://scripts/town/shops.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
var g
var roads={}

func setup(game):
	g=game

func prepare(f):
	f.merge({"cart_progress":0.,"cart_load":0,"yield_carry":0.,"work_time":0.,
		"back_pay":0,"unmet":0,"yield_bonus":0,"shortage":"","today_grown":0,"today_haul":0,
		"yesterday_grown":0,"yesterday_haul":0,"last_harvest":-1.})

func _spaces(b):
	return floori(CAPACITY[b.key]*clampf(float(b.hp)/b.max_hp,0.,1.))

func capacity(f):
	var total=0
	for b in f.buildings:
		if b.key in CAPACITY: total+=_spaces(b)
	if total: total+=40*(g.count(f,"rack")+g.count(f,"icehouse"))
	return total

func beds(f):
	var total=0
	for b in f.buildings:
		if b.key=="cottage" and b.hp>0: total+=g.land.beds(b)
	return total

func food(f):
	return 6*g.count(f,"coop")+6*g.count(f,"dairy")+8*g.count(f,"butcher")+f.get("extra_food",0)

func water(f):
	return 6*g.count(f,"well")+8*g.count(f,"water_pump")+(12*g.count(f,"purifier") if g.count(f,"generator") else 0)

func happiness(f):
	var n=1+f.workers.size()
	var missing=maxi(n-beds(f),0)+maxi(n-water(f),0)+maxi(n-food(f),0)
	return clampi(60+4*g.count(f,"park")+6*g.count(f,"pitch")+8*g.count(f,"church")+5*g.count(f,"fountain")-10*missing-20*int(f.back_pay>0),0,100)

func warning(f):
	var lack=needs(f)
	if f.back_pay or f.cash<wages(f)+f.back_pay: lack+=(", wages" if lack else "wages")
	if not lack or not f.workers: return ""
	return "%s • fix by end of Day %d"%[lack.capitalize(),g.day+int(f.unmet==0)]

func transfer(f,to,w):
	if not f.workers.any(func(person):return is_same(w,person)): return false
	f.workers.erase(w)
	if not g.worker(f,"farmer"): _cancel_trip(f)
	var id=1
	for p in to.workers: id=maxi(id,p.id+1)
	w.id=id
	for key in ["world_pose","down","ready_at","aim_at","relief_job"]: w.erase(key)
	w.joined=g.day
	to.workers.append(w)
	if w.get("specialist",false) and g.outreach:
		g.outreach.data.owners[w.name]=to.id
		for contact in f.specialists.duplicate():
			if contact.name==w.name and contact.signed:
				f.specialists.erase(contact)
				to.specialists=to.specialists.filter(func(c):return c.name!=w.name)
				to.specialists.append(contact)
	g.notify("%s left %s for %s"%[w.name,f.name,to.name])
	g.changed()
	return true

# Everyone closes the same night with the crew who actually worked it.
# Rank neighbors before any departures, to avoid cascades around the island.
var closing=false
var leaving=[]
func move_departures():
	closing=false
	var moves=[]
	for firm in leaving:
		moves.append([firm,destination(firm)])
	leaving.clear()
	for pair in moves: depart(pair[0],pair[1])

func destination(f):
	var a=g.firms[posmod(f.id-1,g.firms.size())]
	var b=g.firms[(f.id+1)%g.firms.size()]
	return a if happiness(a)>happiness(b) or (happiness(a)==happiness(b) and a.workers.size()<=b.workers.size()) else b

func depart(f,target=null):
	if closing:
		leaving.append(f)
		return
	for i in range(f.workers.size()-1,-1,-1):
		var w=f.workers[i]
		if w.get("joined",-1)==g.day: continue
		if g.firms.size()==1:
			f.workers.erase(w)
			if not g.worker(f,"farmer"): _cancel_trip(f)
			return
		if not target: target=destination(f)
		transfer(f,target,w)
		return

func needs(f,extra=0):
	var people=1+f.workers.size()+extra
	var missing=[]
	if beds(f)<people: missing.append("housing")
	if food(f)<people: missing.append("food")
	if water(f)<people: missing.append("water")
	return ", ".join(missing)

func wage(w):
	return 4+2*w.levels.get(w.job,1)

func wages(f):
	var bill=0
	for w in f.workers: bill+=wage(w)
	return bill

func hire_cost(f):
	return maxi(20,60-2*g.skill(f,"recruiter"))

func hire_problem(f):
	if not g.count(f,"generator"): return "Build a generator"
	if not g.count(f,"radio_post"): return "Build a recruiting beacon"
	var missing=needs(f,1)
	if missing!="": return "Provide "+missing+" first"
	if f.back_pay: return "Settle outstanding wages first"
	if f.cash<hire_cost(f): return "Need $%d to recruit"%hire_cost(f)
	return ""

func hire(f,job):
	if job not in g.jobs or hire_problem(f)!="": return false
	if not g.pay(f,hire_cost(f),"Recruit "+job): return false
	var w=g.add_worker(f,job)
	g.award(f,1)
	g.notify(w.name+" joined as "+job,f.id)
	return true

func assign(f,w,job):
	if job not in g.jobs or not f.workers.any(func(p):return is_same(w,p)): return false
	if job==w.job: return true
	if not w.has("job_xp"): w.job_xp={}
	w.job_xp[w.job]=w.xp
	w.xp=w.job_xp.get(job,0.)
	w.job=job
	if not g.worker(f,"farmer"): _cancel_trip(f)
	g.changed()
	return true

func buy_cart(f):
	if not g.pay(f,CART_PRICE,"Donkey cart"): return false
	f.cart+=1
	g.award(f,1)
	g.notify("Cart purchased   •   "+("Ready to haul" if not haul_problem(f) else haul_problem(f)),f.id)
	return true

func route(f):
	# Combat damage can close a route even without a new placement.
	var signature=0
	for b in f.buildings:
		if (b.key=="road" and b.hp>0) or (b.key in CAPACITY and _spaces(b)>0): signature=signature*31+b.id
	var cache=roads.get(f.id,{})
	if cache.get("revision",-1)==g.land.revision and cache.signature==signature: return cache.cells
	var cells=[]
	for b in f.buildings:
		if b.key not in CAPACITY or not _spaces(b): continue
		var path=g.land.path(f,b)
		if path and (not cells or path.size()<cells.size()): cells=path
	roads[f.id]={"revision":g.land.revision,"signature":signature,"cells":cells}
	return cells

func haul_problem(f):
	if not capacity(f): return "Build or repair a warehouse"
	if not route(f): return "Connect a road to the dock"
	if not f.cart: return "Buy a donkey cart"
	if not g.worker(f,"farmer"): return "Assign a farmer in Staff"
	return ""

func yield_percent(f):
	return g.skill(f,"farmer")+f.yield_bonus

func tick(dt):
	for f in g.firms:
		f.work_time+=dt
		# Resolve once per game minute, independently of display frame rate.
		var elapsed=floori(f.work_time+0.000001)
		if elapsed<=0: continue
		f.work_time-=elapsed
		for _minute in elapsed:
			harvest(f,1.)
			haul(f,1.)

func lots(f):
	if not f.has("fruit"): f.fruit=[]
	var difference=f.crates+f.dock_crates
	for lot in f.fruit: difference-=lot.n
	if difference>0:
		f.fruit.append({"n":difference,"strain":"Gros Michel","age":0.})
	elif difference<0:
		take(f,-difference)
	return f.fruit

func take(f,n,receiver=null):
	var premium=0
	if receiver!=null: lots(receiver)
	while n and f.fruit:
		var lot=f.fruit.front()
		var used=mini(lot.n,n)
		premium+=Lab.price(lot.strain)*used
		if receiver!=null:
			receiver.fruit.append({"n":used,"strain":lot.strain,"age":lot.age})
			receiver.crates+=used
		lot.n-=used
		n-=used
		if not lot.n: f.fruit.pop_front()
	if receiver!=null: receiver.fruit.sort_custom(func(a,b):return a.age>b.age)
	return premium

func shelf(f,strain):
	var life=72.
	if g.count(f,"generator") and g.count(f,"icehouse"):
		life=144. if g.count(f,"industrial") else 96.
	return (life+Lab.shelf_hours(strain))/(.9 if g.count(f,"vents") else 1.)

func age(f):
	lots(f)
	f.spoiled=0
	for lot in f.fruit.duplicate():
		lot.age+=24.
		if lot.age<shelf(f,lot.strain): continue
		f.spoiled+=lot.n
		var at_dock=mini(f.dock_crates,lot.n)
		f.dock_crates-=at_dock
		f.crates-=lot.n-at_dock
		f.fruit.erase(lot)
	if f.cart_load>f.crates: _cancel_trip(f)
	if f.spoiled:
		g.notify("%d crates spoiled"%f.spoiled,f.id)
		var trees=8*mini(f.spoiled/4,g.count(f,"compost"))
		for b in f.buildings:
			if not trees: break
			if b.key=="dirt" and b.planted and not b.ripe:
				b.grow+=54.
				trees-=1

func harvest(f,dt):
	var free=maxi(0,capacity(f)-f.crates-f.dock_crates)
	var n=0
	var stage_changed=false
	for b in f.buildings:
		if b.key!="dirt" or not b.planted or b.hp<=0: continue
		if not b.ripe:
			var was_young=b.grow<=180.
			b.grow+=dt*b.hp/b.max_hp
			if was_young and b.grow>180.: stage_changed=true
			if b.grow>=PERIOD:
				b.grow-=PERIOD
				f.yield_carry+=yield_percent(f)
				var bonus=floori(f.yield_carry/100.)
				f.yield_carry-=bonus*100
				b.ripe=1+bonus
				stage_changed=true
		if b.ripe and free>0:
			var amount=mini(free,b.ripe)
			b.ripe-=amount
			free-=amount
			n+=amount
			stage_changed=true
	if stage_changed: g.land.revision+=1
	if n:
		# The founder contributes baseline field labor even without hired farmers.
		lots(f)
		var fruit=f.get("strain","Gros Michel")
		if f.fruit and f.fruit.back().age==0. and f.fruit.back().strain==fruit: f.fruit.back().n+=n
		else: f.fruit.append({"n":n,"strain":fruit,"age":0.})
		f.crates+=n
		f.stats.grown+=n
		f.today_grown+=n
		f.last_harvest=g.now
		g.award(f,n*.08)
		if f.stats.grown==n: g.notify("First harvest in storage",f.id)
		g.changed()

func _cancel_trip(f):
	f.cart_progress=0.
	f.cart_load=0
	f.erase("cart_route")

func haul(f,dt):
	if (not f.cart or not f.crates) and f.cart_progress==0.: return
	var farmers=0
	for w in f.workers:
		if w.job=="farmer" and w.get("down",0.)<=g.now: farmers+=1
	var cells=route(f)
	if not f.cart or not cells or not farmers:
		_cancel_trip(f)
		return
	var size=CART_SIZE*mini(farmers,f.cart)
	# A new route starts at its own warehouse, even if a previous road was cut mid-trip.
	if f.cart_progress>0. and f.get("cart_route",cells)!=cells: _cancel_trip(f)
	if f.cart_progress==0.:
		if not f.crates: return
		f.cart_route=cells
		f.cart_load=mini(f.crates,size)
	# Additional farmers can staff additional carts. One farmer cannot operate two.
	f.cart_load=mini(f.cart_load,mini(f.crates,size))
	var minutes=(24.+cells.size()*3.)/minf(2.,1.+.05*g.skill(f,"farmer"))
	var last=f.cart_progress
	f.cart_progress+=dt/minutes
	# Fifteen steps of 1/30 can fall just short of the pier at midnight.
	if last<.5 and f.cart_progress>=.5-TRIP_EPSILON:
		f.cart_progress=maxf(.5,f.cart_progress)
		f.crates-=f.cart_load
		f.dock_crates+=f.cart_load
		f.today_haul+=f.cart_load
		f.cart_load=0
		g.changed()
	if f.cart_progress>=1.-TRIP_EPSILON: _cancel_trip(f)

func surplus(f):
	var free=f.crates+f.dock_crates-f.cart_load
	for order in f.get("orders",[]):
		if order.state=="signed": free-=order.crates
	return maxi(0,free)

func consume(f,n,receiver=null):
	lots(f)
	var inside=mini(n,f.crates-f.cart_load)
	f.crates-=inside
	f.dock_crates-=n-inside
	return take(f,n,receiver)

func _stand_sales(f):
	f.extra_food=0
	f.shop_income={}
	f.arms_sold=false
	if g.count(f,"generator"):
		var peeled=mini(surplus(f),g.count(f,"peeler"))
		if peeled:
			consume(f,peeled)
			f.extra_food+=2*peeled
	var customers=6+2*g.skill(f,"sales")+f.workers.size()+2*f.get("villages",[]).filter(func(c):return c.signed).size()
	for id in Shops.LIST:
		var stores=g.count(f,id)
		if not stores: continue
		var units=mini(customers*stores,surplus(f)*Shops.UNITS+f.get("loose",0))
		if units<=0: continue
		var amount=0
		var remaining=units
		while remaining>0:
			if not f.get("loose",0):
				lots(f)
				f.retail_strain=f.fruit.front().strain
				consume(f,1)
				f.loose=Shops.UNITS
			var served=mini(remaining,f.loose)
			amount+=served*Shops.unit_cents(null,id,f.retail_strain)
			f.loose-=served
			remaining-=served
		amount+=f.get("cents",0)
		f.cents=amount%100
		var earned=amount/100
		f.shop_income[id]=earned
		g.credit(f,earned,g.land.specs[id].title)
		f.stats.sales+=earned
		if id=="bakery": f.extra_food+=3*stores
		if id=="arms": f.arms_sold=true
		if id=="rum" and absi(hash([f.id,g.day,"rum"]))%4==0: g.pay(f,mini(f.cash,10),"Rum fine")

func midnight(f):
	_stand_sales(f)
	age(f)
	var due=wages(f)+f.back_pay
	var paid=mini(due,f.cash)
	if paid>0: g.pay(f,paid,"Payroll")
	f.back_pay=due-paid
	f.shortage=needs(f)
	if f.back_pay: f.shortage="unpaid wages"
	if f.shortage:
		f.unmet+=1
		if f.unmet>=2 and f.workers:
			depart(f)
		else: g.notify("Resolve by end of tomorrow   •   "+f.shortage,f.id)
	else: f.unmet=0
	for w in f.workers:
		if w.get("down",0.)>g.now or w.levels[w.job]>=10: continue
		w.xp+=1
		if w.xp>=w.levels[w.job]+1:
			w.xp=0
			w.levels[w.job]+=1
			g.notify("%s   •   %s level %d"%[w.name,w.job,w.levels[w.job]],f.id)
	# The owner's baseline applies without an assigned gatherer. A farmer
	# is still required to carry exports to the dock.
	f.wood+=g.skill(f,"logger")
	var mined=g.skill(f,"miner")
	f.stone+=mined
	f.metal+=mined+3*g.count(f,"workbench")
	f.yesterday_grown=f.today_grown
	f.yesterday_haul=f.today_haul
	f.today_grown=0
	f.today_haul=0
	g.changed()
