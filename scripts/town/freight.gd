extends RefCounted
## Dispatch and preview share the same event queue. Cargo remains on a blocked rig.
const Industrial=preload("res://scripts/town/industrial.gd")
const Safety=preload("res://scripts/town/interception.gd")
const Track=preload("res://scripts/town/track.gd")
const Supply=preload("res://scripts/town/supply.gd")
const LEGACY={"pack":["Pack donkey",100,2,4,0.75],"small":["Small cart",300,2,12,1.],"large":["Large cart",1000,6,24,1.],"truck":["Motor truck",6000,16,60,2.5],"train":["Locomotive + car",30000,46,150,10.]}
const District=preload("res://scripts/town/freight_district.gd")
# Name, price, daily running cost, load, relative road speed. Keep a small
# pack animal for the original player-led village introduction.
const RIGS={
	"pack":["Pack donkey",100,2,4,.75],
	"small":["Donkey cart",300,2,16,1.],
	"large":["Team wagon",1000,6,36,1.375],
	"truck":["Motor truck",6000,16,100,350./120.],
	"train":["Freight train",30000,46,600,7.5]}
const ROADS=[1.,1.2,1.25,1.5]
const STOP_HOURS={"small":2.02,"large":1.86,"truck":1.70,"train":1.66}
const PROJECTS={
	"garage":["Motor garage",400,{"wood":10,"stone":10,"scrap_metal":12},"Required for trucks"],
	"station":["Harbor station",1100,{"wood":20,"stone":24,"scrap_metal":32},"Rail between home and the dock"],
	"grading":["Grade dirt roads",220,{},"Dirt roads at 120%"],
	"paving":["Lay stone paving",480,{"stone":35},"Dirt and gravel at 150%"],
	"axles":["Wheel bearings",300,{"wood":6,"scrap_metal":3},"20% faster carts and wagons"]}
const Map=preload("res://scripts/town/freight_map.gd")
const DOCK=Map.DOCK
static var _map

static func map():
	if not _map: _map=Map.new()
	return _map

static func has(t,id):
	return t.civic.get("freight_works",{}).get(id,false) or t.facility(id)

static func project_problem(t,id):
	if not PROJECTS.has(id) or has(t,id): return "Completed"
	if id=="paving" and not has(t,"grading"): return "Grade roads first"
	var spec=PROJECTS[id]
	if spec[1]>t.money: return "Needs $%d"%spec[1]
	if spec[2] and (not t.stock or not t.stock.can_afford(spec[2])): return "Missing materials"
	return ""

static func project(t,id):
	if project_problem(t,id)!="": return false
	var spec=PROJECTS[id]
	if spec[2] and not t.stock.spend(spec[2]): return false
	if not t.civic.has("freight_works"): t.civic.freight_works={}
	t.civic.freight_works[id]=true
	t.book(-spec[1],"civic",spec[0])
	return true

static func food_bonus(t):
	return 4*active(t).values().filter(func(v):return v.get("district","")=="fish").size()

static func warning_hours(t):
	return 4 if active(t).values().any(func(v):return v.get("district","")=="military") else 0

static func customers(t):
	var n=0
	for v in active(t).values():
		n+=v.get("population",0)*(2 if v.get("district","")=="commercial" else 1)
	return n

static func price(t,kind):
	if not t.civic.get("charter",false): return LEGACY[kind][1]
	var n=active(t).values().filter(func(v):return v.get("district","")=="industrial").size()
	return roundi(RIGS[kind][1]*maxf(0.,1.-.05*n))

static func domestic(r):
	return r.stops==[DOCK]

# A partnership gives access to an estate. A freight connection is a
# separate investment, shared by every vehicle serving this village.
static func road_open(t,key):
	if not t.civic.has("estate") or key in ["",DOCK]: return true
	# Keep paid improvements made before roads were required.
	return t.civic.get("estates",{}).get(key,{}).get("road_cost",0)>0

static func road_quote(t,key):
	var meters=ceili(map().meters(t,"",key))
	return {"meters":meters,"cost":50+25*ceili(meters/100.)}

static func build_road(t,key):
	if road_open(t,key): return false
	var v=active(t).get(key,{})
	if not v: return false
	var cost=road_quote(t,key).cost
	if not t.can_pay(cost): return false
	v.road_cost=cost
	t.book(-cost,"civic","Build road • "+v.name)
	return true

static func draw_road(t,key,host,terrain):
	if not key or not road_open(t,key) or t.civic.estates[key].get("owner",-1)!=0: return
	var line=map().line_for(t,key,"")
	preload("res://scripts/town/freight_road.gd").draw(host,terrain,line,road_quote(t,key).meters)

static func service(t,key):
	return t.civic.get("routes",{}).keys().filter(func(id):return key in t.civic.routes[id].stops)

static func needs_road(t):
	for key in t.civic.get("estates",{}):
		if t.civic.estates[key].get("inactive",false): continue
		if not road_open(t,key) or not service(t,key): return true
	return false

# Export receipts already debit a single rounded share, including any
# specialists. Split just the village portion without rounding it twice.
static func reserve_shares(t,gross,debited):
	var sites=active(t).values()
	var rate=0
	for v in sites: rate+=int(v.get("share_pct",0))
	if rate<=0: return
	var fund=mini(debited,roundi(gross*rate*.01))
	var cumulative=0
	var allocated=0
	for v in sites:
		if not v.get("share_pct",0): continue
		cumulative+=int(v.share_pct)
		var target=roundi(float(fund)*cumulative/rate)
		v.funded=int(v.get("funded",0))+target-allocated
		allocated=target

# A vehicle carries authorizations up to the balance funded when it
# left headquarters. Overlapping trips can never pay the same dollar
# twice. A redirected or intercepted trip cannot destroy unpaid money.
static func prepare_payments(t,r):
	if not t.civic.has("estate") or domestic(r): return
	r.authorized={}
	for key in r.stops:
		var site=t.civic.estates.get(key,{})
		if site.get("inactive",true) or not road_open(t,key): continue
		r.authorized[key]=int(site.get("funded",0))

static func deliver_payment(r,key,site,at):
	var target=int(r.get("authorized",{}).get(key,0))
	var paid=int(site.get("paid_out",0))
	if target<=paid: return
	site.paid_out=target
	site.payment_day=1+floori(at/1440.)
	r.payments=int(r.get("payments",0))+target-paid

static func operational(t,r):
	if domestic(r): return dock_open(t) and (r.kind!="train" or has(t,"station"))
	for k in r.stops:
		if road_open(t,k) and not t.civic.estates.get(k,{"inactive":true}).get("inactive",false): return true
	return false

static func home_cart(t):
	for r in routes(t).values():
		if r.kind=="small" and domestic(r): return r
	return {}

static func buy_cart(t):
	var id=buy(t,"small")
	if id!="": set_stops(t,id,[DOCK])
	return id

# Donkey carts use the village farm crew. No permanent post is required.
static func automatic(t,r):
	return t.civic.has("estate") and r.kind=="small"

static func available(t,ready=false):
	for p in t.field_farmers():
		if p.state=="driving" or t.traveling(p) or (ready and p.carrying): continue
		return p
	return {}

static func driver_for(t,r):
	if r.driver!="": return t.person(r.driver)
	return available(t) if automatic(t,r) else {}

# Quotations can cover several idle carts. Count each available farmer once
# without reserving them or changing any saved route.
static func staffed_routes(t):
	var forecast=[]
	var free=t.field_farmers().filter(func(p):return p.state!="driving" and not t.traveling(p))
	for route in t.civic.get("routes",{}).values():
		if route.has("paused") or route.has("threat") or not operational(t,route): continue
		if route.driver:
			var driver=t.person(route.driver)
			if driver and driver.hired and driver.job=="farmer" and driver.state!="bonked" and not driver.has("away"):
				forecast.append(route)
		elif automatic(t,route) and free:
			var trial=route.duplicate()
			trial.driver=free.pop_front().id
			forecast.append(trial)
	return forecast

static func instruction(t):
	if not t.storage_limit():
		if t.civic.has("estate"): return "B → Shipping → Storage   •   Place a warehouse"
		return "Build a small warehouse • B → Utilities or L → Operations → Production"
	if not has_home_driver(t):
		if not home_cart(t): return "B → Shipping → Vehicles   •   Buy a donkey cart" if t.civic.has("estate") else "Buy a donkey cart • L → Operations → Logistics • Warehouse → Dock"
		if t.civic.has("estate"): return "Hire a farmer for the cart • Settlement → Hiring"
		return "Assign a farmer to the dock cart • L → Operations → Logistics"
	if not t.field_farmers() and not t.civic.has("estate"): return "Keep at least one farmer in the field • L → Settlement → Hiring"
	return ""

static func has_home_driver(t):
	for r in t.civic.get("routes",{}).values():
		if not domestic(r): continue
		var driver=driver_for(t,r)
		if driver and driver.hired and driver.job=="farmer" and driver.state!="bonked" and not driver.has("away"): return true
	return false

static func dock_open(t):
	return t.civic.get("shipping",true) and not t.civic.get("dock_blocked",false)

static func road_speed(t,k):
	var speed=t.civic.estates.get(k,{}).get("speed",1.)
	if has(t,"paving"): return 1.5
	return maxf(speed,1.2 if has(t,"grading") else 1.)

static func capacity(r):
	if r.get("charter",false): return RIGS[r.kind][3]
	return int(LEGACY[r.kind][3])*int(r.get("cars",1))
static func upkeep(r):
	if r.get("charter",false): return RIGS[r.kind][2]
	return int(LEGACY[r.kind][2])+6*(int(r.get("cars",1))-1)
static func connect_site(t,key):
	return road_open(t,key) and Track.build(t,key)
static func repair_crossing(t):
	# Opening a shorter wagon route does not relocate existing steel.
	if not t.civic.get("north_bridge",false):
		for link in t.civic.get("track",{}).values(): link.north_bridge=false
	t.civic.north_bridge=true
static func road(t,key):
	var e=active(t).get(key,{})
	if not e or not road_open(t,key): return false
	var idx=ROADS.find(road_speed(t,key))+1
	if idx==0:return false
	if idx>=ROADS.size() or t.money<(idx+1)*200: return false
	e.speed=ROADS[idx]
	e.road_cost=e.get("road_cost",0)+(idx+1)*200
	t.book(-(idx+1)*200,"civic","Road improvements • "+e.name)
	return true
static func add_car(t,id):
	var r=routes(t).get(id,{})
	if not r or r.get("charter",false) or r.kind!="train" or r.cars>=4 or r.step!=0 or t.money<5000: return false
	r.cars+=1
	r.paid+=5000
	t.book(-5000,"horse","Freight car")
	return true
static func set_stops(t,id,stops):
	var r=routes(t).get(id,{})
	if not r or r.step!=0 or r.cargo or not stops: return false
	var clean=[]
	for key in stops:
		if key==DOCK:
			if stops.size()!=1 or not r.get("charter",false) or (r.kind=="train" and not has(t,"station")): return false
		elif key in clean or not road_open(t,key) or not active(t).has(key) or (r.kind=="train" and not Track.path(t,key)): return false
		clean.append(key)
	r.stops=clean
	r.erase("duration")
	schedule(t,r)
	return true
static func toggle_stop(t,id,key):
	var stops=routes(t)[id].stops.filter(func(k):return active(t).has(k))
	if key==DOCK: return set_stops(t,id,[DOCK])
	if not active(t).has(key): return set_stops(t,id,stops)
	if key in stops: stops.erase(key)
	else: stops.append(key)
	return set_stops(t,id,stops)
static func optimize(t,id):
	var r=routes(t)[id]
	var todo=r.stops.duplicate()
	var result=[]
	var from=""
	while todo:
		var best=todo[0]
		for k in todo:
			if distance(t,r,from,k)<distance(t,r,from,best): best=k
		todo.erase(best)
		result.append(best)
		from=best
	var trial=r.duplicate()
	trial.stops=result
	return cycle(t,trial)<=cycle(t,r) and set_stops(t,id,result)
static func distance(t,r,a,b):
	if a==DOCK or b==DOCK:
		if not dock_open(t): return INF
		if r.kind=="train": return map().meters(t,a,b)*.2 if has(t,"station") else INF
		return map().meters(t,a,b)/road_speed(t,DOCK)
	if not r.get("charter",false): return Track.length(t,a,b) if r.kind=="train" else Track.road(t,a,b)
	if r.kind=="train":
		var legs=map().itinerary(t,a,b,true)
		if not legs: return INF
		var length=0.
		for i in range(1,legs.size()):
			var a_stop=legs[i-1]
			var b_stop=legs[i]
			length+=map().meters(t,a_stop,b_stop,map().rail_bridge(t,a_stop,b_stop))
		return length*.2
	var speed=1.5
	for key in [a,b]:
		if key!="": speed=minf(speed,road_speed(t,key))
	return map().meters(t,a,b)/speed
static func leg(t,r,index):
	var p=driver_for(t,r)
	var a="" if index==0 else r.stops[int(index)-1]
	var b="" if index>=r.stops.size() else r.stops[int(index)]
	var d=distance(t,r,a,b)
	var level=t.level(p,"farmer") if p else 0
	if not r.get("charter",false):
		return maxf(.1,d/600.*maxf(120,360-15*level)/LEGACY[r.kind][4])
	var travel=leg_minutes(r.kind,d,level,has(t,"axles"),t.learned(17))
	return travel*.8 if t.civic.has("estate") and t.learned(14) else travel

static func leg_minutes(kind,d,level,axles=false,trained=false):
	var pace=120.*RIGS[kind][4]
	if kind in ["small","large"] and axles: pace*=1.2
	if kind in ["small","large"] and trained: pace*=1.25
	# A standard round trip splits one handling charge between both ends.
	var handling=maxf(.25,(STOP_HOURS[kind]-.25*level)*.5)
	return 60.*(d/pace+handling)

static func schedule(t,r):
	r.next=-1.
	if r.driver=="": return
	if not operational(t,r) and r.step==0 and not r.cargo: return
	if domestic(r) and not r.cargo and r.step==0: return
	if r.step==0: prepare_payments(t,r)
	var delay=leg(t,r,r.step)
	r.north_bridge=t.civic.get("north_bridge",true)
	r.duration=delay if is_finite(delay) else 1.
	r.next=t.trade.now()+r.duration
static func retire(t,id):
	var r=routes(t).get(id,{})
	if not r or r.step or r.cargo: return false
	if r.driver!="": assign(t,id,"")
	routes(t).erase(id)
	return true
static func assigned(t,p)->bool:
	return t.civic.get("drivers",{}).has(p.id)
static func routes(t)->Dictionary:
	if not t.civic.has("routes"): t.civic.routes={}
	return t.civic.routes
static func active(t):
	var out={}
	var all=Industrial.estates(t)
	for key in all:
		if not all[key].get("inactive",false): out[key]=all[key]
	return out
static func buy(t,kind:String,partner:="")->String:
	if not RIGS.has(kind): return ""
	var modern=t.civic.get("charter",false) and kind!="pack"
	if modern and kind=="truck" and not has(t,"garage"): return ""
	var choices=active(t).keys().filter(func(k):return road_open(t,k))
	if kind=="train": choices=choices.filter(func(k):return not Track.path(t,k).is_empty())
	if partner!="":
		if partner not in choices: return ""
		choices=[partner]
	elif not choices and modern and (kind!="train" or has(t,"station")): choices=[DOCK]
	if partner=="" and t.civic.has("estate") and kind=="small": choices=[DOCK]
	if not choices: return ""
	var spec=RIGS[kind] if modern else LEGACY[kind]
	var cost=price(t,kind)
	if not t.can_pay(cost): return ""
	var fleet=routes(t)
	var id="rig%d"%(int(t.civic.get("rig_seq",0))+1)
	t.civic.rig_seq=int(t.civic.get("rig_seq",0))+1
	fleet[id]={"kind":kind,"driver":"","charter":modern,"cars":4 if modern and kind=="train" else 1,"stops":[choices[0]],"cargo":[],"next":-1,"step":0,"paid":cost,"bought":t.day}
	t.book(-cost,"horse",spec[0])
	return id
static func cycle(t,r)->float:
	var duration=0.
	for j in r.stops.size()+1: duration+=leg(t,r,j)
	return duration
static func assign(t,id:String,worker:String)->bool:
	var r=routes(t).get(id)
	if not r or (r.driver!="" and (r.cargo or r.step!=0)): return false
	var p=t.person(worker)
	if worker!="" and (not p or p not in t.with_job("farmer") or assigned(t,p) or not p.carrying.is_empty() or p.state in ["bonked","driving"] or p.has("away")): return false
	if worker!="" and not is_finite(cycle(t,r)): return false
	t.civic.drivers.erase(r.driver)
	r.driver=worker
	r.erase("duration")
	r.erase("paused")
	t._assign_dirty=true
	if worker!="": take_wheel(t,id,p)
	t._mind()
	schedule(t,r)
	return true

static func take_wheel(t,id,p):
	t.civic.drivers[p.id]=id
	p.task={}
	p.path=PackedVector2Array()
	p.state="idle"
	p.moving=false
	t._assign_dirty=true

# A suspended partnership stops new departures. If a farmer is injured
# on the return leg, a replacement must still be able to bring the load home.
static func can_staff(t,r):
	return operational(t,r) or (not domestic(r) and (r.step>0 or not r.cargo.is_empty()))

static func crew_cart(t,key,r):
	if r.driver!="" or t.money<0 or not can_staff(t,r) or r.has("threat"): return
	var now=t.trade.now()
	if r.step==0 and not r.cargo:
		if now<r.get("retry",0.): return
		r.retry=now+1.
		if domestic(r) and not t.count("store"): return
	var worker=available(t,true)
	if not worker: return
	# Reserve cargo before taking a worker off a task. No load, no driver.
	if domestic(r) and r.step==0 and not r.cargo:
		r.driver=worker.id
		_dock_trip(t,key,r,now)
		if not r.cargo:
			r.driver=""
			return
		take_wheel(t,key,worker)
	else:
		# Resume interrupted trips without resetting cargo or their ETA.
		r.driver=worker.id
		take_wheel(t,key,worker)
		if r.next<0: schedule(t,r)
	t._mind()

static func count(stock)->int:
	var n=0
	for x in stock: n+=int(x.n)
	return n
# Home rigs carry references to real, reserved crates. Their return trip
# is empty. A second rig, worker or shop cannot take the same unit.
static func _dock_trip(t,id,r,at):
	if r.step==0 and r.cargo:
		var batch=[]
		for item in r.cargo:
			var c=t.crate(int(item.id))
			if c and c.at=="rig" and c.by==id: batch.append(c)
		if r.get("galley",false):
			for c in batch:
				if t.trade.galley_open():
					t.trade.receive(c)
					r.delivered=int(r.get("delivered",0))+1
				else: t._move(c,"store",t.VL.STOREHOUSE)
			r.erase("galley")
		elif t.trade.has_method("receive_load"):
			r.delivered=int(r.get("delivered",0))+t.trade.receive_load(batch)
		else:
			for c in batch:
				c.pos=t.VL.DOCK
				var result=t.trade.receive(c)
				if result=="blocked": t._move(c,"store",t.VL.STOREHOUSE)
				if result in ["pier","sold"]: r.delivered=int(r.get("delivered",0))+1
		r.cargo.clear()
		r.step=1
	else:
		# The empty return already includes handling time. Reload at this
		# event, independent of frame rate or forecast step length.
		r.step=0
		r.next=-1.
		if not t.auto_cart or t.civic.get("routing","")=="store" or t.replanting(): return
		var left=capacity(r)
		var pending=t.crates_at("rig")
		var load=[]
		if t.trade.open_contracts().is_empty():
			if not t.trade.contracts or not t.trade.galley_open(): return
			left=mini(left,int(t.trade.data().spot.per_day)-t.trade.spot_today-pending.size())
			if left<=0: return
			load=t.export_stock()
			r.galley=true
		elif t.trade.loading_window():
			r.erase("galley")
			load=t.trade.loadable(pending+t.export_stock())
		for c in load:
			if c.at!="store": continue
			t._move(c,"rig",t.VL.STOREHOUSE,id)
			r.cargo.append({"id":c.id,"strain":c.get("strain","Gros Michel"),"n":1})
			left-=1
			if not left: break
		if not r.cargo: return
	r.duration=leg(t,r,r.step)
	r.next=at+r.duration
	r.depart=at

static func _bonus(t,site,free,at,preview,loads):
	if not site.get("bonus_stock",[]): return free
	for lot in site.bonus_stock:
		if at-lot.born>=4320.: lot.n=0
		var n=mini(free,lot.n)
		if n<=0: continue
		if preview:
			var copy=lot.duplicate()
			copy.n=n
			copy.at=at
			loads.append(copy)
		else:
			for i in n:
				var c=t._append_crate("store",t.VL.STOREHOUSE)
				for field in ["strain","origin","batch","born"]: c[field]=lot[field]
				c.packed=lot.born
				c.cooled_at=at
			t.civic.crate_received=int(t.civic.get("crate_received",0))+n
			site.received=int(site.get("received",0))+n
		free-=n
		lot.n-=n
	site.bonus_stock=site.bonus_stock.filter(func(x):return x.n>0)
	return free

static func _advance(t,farms,fleet,limit,preview,pipeline=false)->Array:
	var free=t.storage_free() if preview and not pipeline else 2147483647
	var loads=[]
	var blocked={}
	for v in farms.values():
		if v.get("bonus_stock",[]):
			free=_bonus(t,v,free if preview else t.storage_free(),t.trade.now(),preview,loads)
	for key in fleet:
		var r=fleet[key]
		if r.has("threat"):
			if not preview and limit>=r.threat.until: Safety.resolve(t,r,"escort")
			else: blocked[key]=true
		if r.driver=="": continue
		# A full warehouse may have held the load for hours. Retry at the
		# current clock, so it can spoil and cannot start a trip in the past.
		if r.get("waiting_storage",false):
			r.next=t.trade.now()
			r.erase("waiting_storage")
		var p=t.person(r.driver)
		if (preview and domestic(r)) or not p or p.state=="bonked" or not p.hired or p.job!="farmer" or p.has("away") or (domestic(r) and not dock_open(t)) or (r.get("charter",false) and t.money<0):
			blocked[key]=true
			if not r.has("paused"): r.paused=t.trade.now()
		elif r.has("paused"):
			if r.next>=0: r.next+=maxf(0,t.trade.now()-r.paused)
			r.erase("paused")
		if not blocked.has(key) and not domestic(r) and not r.cargo and r.step==0:
			if not operational(t,r): r.next=-1.
			elif r.next<0: schedule(t,r)
		if not blocked.has(key) and domestic(r) and r.next<0 and limit>=r.get("retry",0.):
			r.retry=limit+1.
			_dock_trip(t,key,r,limit)
	while true:
		var at=limit+1
		var farm=""
		var truck=""
		for key in farms:
			if farms[key].get("inactive",false): continue
			if farms[key].next<at:
				at=farms[key].next
				farm=key
		for key in fleet:
			var r=fleet[key]
			if not blocked.has(key) and r.next>=0 and r.next<at and r.driver!="":
				at=r.next
				truck=key
		if at>limit: break
		if truck=="":
			var v=farms[farm]
			harvest(t,v,farm,at,preview)
			v.next+=Industrial.interval(t)
			continue
		var r=fleet[truck]
		if r.kind=="train" and not is_finite(leg(t,r,r.step)):
			r.next=limit+1
			blocked[truck]=true
			continue
		if domestic(r):
			_dock_trip(t,truck,r,at)
			continue
		if r.step<r.stops.size():
			var stop=r.stops[int(r.step)]
			var v=farms.get(stop,{}) if road_open(t,stop) else {}
			if v and not v.get("inactive",false):
				if not preview: deliver_payment(r,stop,v,at)
				var space=capacity(r)-count(r.cargo)
				for b in v.stock:
					if space<=0: break
					if not b.has("goods") and at-b.born>=(4320. if t.civic.get("charter",false) else 2880.): continue
					var part=b.duplicate()
					part.n=mini(space,b.n)
					b.n-=part.n
					space-=part.n
					r.cargo.append(part)
				v.stock=v.stock.filter(func(b):return b.n>0)
			if not preview and v and not v.get("inactive",false) and r.cargo and not r.get("checked",false):
				r.checked=true
				Safety.attack(t,r,r.stops[int(r.step)],at)
				if r.has("threat"): blocked[truck]=true
			r.step+=1
		else:
			# One synchronous unload shares a single budget across all lots.
			# storage_free accounts for both stored and hand-carried reservations.
			if not preview and r.cargo: free=t.storage_free()
			for b in r.cargo:
				if b.has("goods"):
					if preview: b.n=0
					else: Supply.unload(t,r,b)
					continue
				if at-b.born>=(4320. if t.civic.get("charter",false) else 2880.):
					b.n=0
					continue
				var aboard=int(b.n)
				var site=farms.get(b.origin,{})
				if preview:
					var x=b.duplicate()
					x.at=at
					x.n=mini(b.n,free)
					if x.n>0: loads.append(x)
					b.n-=x.n
					free-=x.n
				else:
					while b.n>0 and free>0:
						free-=1
						var c=t._append_crate("store",t.VL.STOREHOUSE)
						for field in ["strain","origin","batch","born"]: c[field]=b[field]
						c.packed=b.born
						c.cooled_at=at
						c.route=truck
						if r.kind=="train": t.civic.rail_moved=true
						b.n-=1
					t.civic.crate_received=int(t.civic.get("crate_received",0))+aboard-int(b.n)
					if site and b.n<aboard:
						site.received=int(site.get("received",0))+aboard-int(b.n)
						r.delivered=int(r.get("delivered",0))+aboard-int(b.n)
				if site and b.n<aboard:
					District.collect(t,site,b,aboard-int(b.n),at,preview)
					free=_bonus(t,site,free,at,preview,loads)
			r.cargo=r.cargo.filter(func(b):return b.n>0)
			if r.cargo:
				r.next=limit
				r.waiting_storage=true
				blocked[truck]=true
				continue
			r.step=0
			r.checked=false
			if not operational(t,r):
				r.next=-1.
				continue
			if not preview: prepare_payments(t,r)
		var delay=leg(t,r,r.step)
		r.north_bridge=t.civic.get("north_bridge",true)
		r.next=at+(delay if is_finite(delay) else 1.)
		r.depart=at
		r.duration=delay if is_finite(delay) else 1.
	return loads
static func tick(t):
	var farms=Industrial.estates(t)
	if not farms and not t.civic.get("routes",{}): return
	var fleet=routes(t)
	for key in fleet:
		var r=fleet[key]
		var p=t.person(r.driver)
		if r.driver!="" and (not p or p not in t.with_job("farmer") or (automatic(t,r) and p.state=="bonked")):
			t.civic.drivers.erase(r.driver)
			r.driver=""
			t._assign_dirty=true
		if automatic(t,r):
			if domestic(r) and r.driver!="" and not r.cargo and r.step==0:
				assign(t,key,"")
			crew_cart(t,key,r)
		if t.minute>=1439. and t.day>r.bought:
			if r.get("escort",false) and not t.civic.transactions.has("escort:%s:%d"%[key,t.day]):
				if t.money>=6: t.book(-6,"fleet_cost","Convoy escort","escort:%s:%d"%[key,t.day])
				else: r.escort=false
			t.book(-upkeep(r),"fleet_cost","%s upkeep"%RIGS[r.kind][0],"rig:%s:%d"%[key,t.day])
	Safety.watch(t)
	_advance(t,farms,fleet,t.trade.now(),false)
	for key in fleet:
		var r=fleet[key]
		if automatic(t,r) and r.driver!="" and r.next<0 and not r.step and not r.cargo:
			assign(t,key,"")
static func forecast(t,until_absolute,pipeline=false)->Array:
	var fleet=t.civic.get("routes",{}).duplicate(true)
	if t.civic.has("estate"):
		# Include unstarted automatic routes in the yard's first forecast.
		# Scheduling the copied rigs must never reserve an actual farmer.
		var free=t.field_farmers().filter(func(p):return p.state!="driving" and not t.traveling(p))
		for r in fleet.values():
			if not free: break
			if r.driver or domestic(r) or not automatic(t,r) or not can_staff(t,r) or r.has("threat"): continue
			r.driver=free.pop_front().id
	return _advance(t,t.civic.get("estates",{}).duplicate(true),fleet,until_absolute,true,pipeline)

static func improve(t,key,choice):
	var v=active(t).get(key,{})
	if not v: return false
	var cost={"plots":200,"storage":160,"plant":50,"replace":50}.get(choice,0)
	if not cost or t.money<cost: return false
	var kind=v.get("select","Gros Michel")
	if choice in ["plant","replace"] and kind!="Gros Michel" and kind not in t.civic.get("varieties",[]): return false
	match choice:
		"plots":
			if v.get("plots",4)>=32: return false
			v.plots=v.get("plots",4)+4
		"storage": v.capacity+=80
		"plant","replace":
			if choice=="plant" and v.trees>=v.get("plots",4): return false
			if not v.has("rows"): v.rows=[{"n":v.trees,"strain":v.get("strain","Gros Michel"),"ready":0}]
			var n=mini(4,v.get("plots",4)-v.trees)
			if choice=="replace":
				var old=v.rows.pop_front()
				n=old.n
				v.trees-=n
			v.rows.append({"n":n,"strain":kind,"ready":t.trade.now()+Industrial.interval(t)})
			v.trees+=n
	v.capital=v.get("capital",0)+cost
	t.book(-cost,"civic",v.name+" • "+choice)
	return true

static func select_fruit(t,key):
	var v=active(t).get(key,{})
	if not v: return
	var options=t.civic.get("varieties",["Gros Michel"])
	if options: v.select=options[(options.find(v.get("select","Gros Michel"))+1)%options.size()]

static func harvest(t,v,farm,at,preview,rival:=false):
	v.stock=v.stock.filter(func(x):return x.has("goods") or at-x.born<(4320. if t.civic.get("charter",false) else 2880.))
	if not rival and preload("res://scripts/town/payroll.gd").insolvent(t): return
	var room=v.capacity-count(v.stock)
	for row in v.get("rows",[{"n":v.trees,"strain":v.get("strain","Gros Michel"),"ready":0}]):
		if row.ready>at: continue
		var n=mini(District.production(t,v,row,at),room)
		if n<=0: continue
		v.stock.append({"n":n,"born":at,"origin":farm,"strain":row.strain,"batch":"%s:%s:%d"%[farm,at,v.stock.size()]})
		room-=n
		if not preview:
			v.grown=int(v.get("grown",0))+n
			t.civic.partner_grown=int(t.civic.get("partner_grown",0))+n
