extends RefCounted
## Dispatch and preview share the same event queue. Cargo remains on a blocked rig.
const Industrial=preload("res://scripts/town/industrial.gd")
const Safety=preload("res://scripts/town/interception.gd")
const Track=preload("res://scripts/town/track.gd")
const Supply=preload("res://scripts/town/supply.gd")
const RIGS={"pack":["Pack donkey",50,1,4,0.75],"small":["Small cart",150,1,12,1.],"large":["Large cart",500,3,24,1.],"truck":["Motor truck",3000,8,60,2.5],"train":["Locomotive + car",15000,23,150,10.]}
const ROADS=[1.,1.25,1.5,1.75]
static func capacity(r):
	return int(RIGS[r.kind][3])*int(r.get("cars",1))
static func upkeep(r):
	return int(RIGS[r.kind][2])+3*(int(r.get("cars",1))-1)
static func connect_site(t,key):
	return Track.build(t,key)
static func road(t,key):
	var e=active(t).get(key,{})
	if not e: return false
	var idx=ROADS.find(e.get("speed",1.))+1
	if idx>=ROADS.size() or t.money<(idx+1)*100: return false
	e.speed=ROADS[idx]
	e.road_cost=e.get("road_cost",0)+(idx+1)*100
	t.book(-(idx+1)*100,"civic","Road improvements • "+e.name)
	return true
static func add_car(t,id):
	var r=routes(t).get(id,{})
	if not r or r.kind!="train" or r.cars>=4 or r.step!=0 or t.money<2500: return false
	r.cars+=1
	r.paid+=2500
	t.book(-2500,"horse","Freight car")
	return true
static func set_stops(t,id,stops):
	var r=routes(t).get(id,{})
	if not r or r.step!=0 or r.cargo or not stops: return false
	var clean=[]
	for key in stops:
		if key in clean or not active(t).has(key) or (r.kind=="train" and not Track.path(t,key)): return false
		clean.append(key)
	r.stops=clean
	r.erase("duration")
	r.next=t.trade.now()+leg(t,r,0) if r.driver!="" else -1
	return true
static func toggle_stop(t,id,key):
	var stops=routes(t)[id].stops.filter(func(k):return active(t).has(k))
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
	return Track.length(t,a,b) if r.kind=="train" else Track.road(t,a,b)
static func leg(t,r,index):
	var p=t.person(r.driver)
	var a="" if index==0 else r.stops[int(index)-1]
	var b="" if index>=r.stops.size() else r.stops[int(index)]
	var d=distance(t,r,a,b)
	return maxf(.1,d/600.*maxf(120,360-15*(t.level(p,"farmer") if p else 0))/RIGS[r.kind][4])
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
static func buy(t,kind:String)->String:
	if not RIGS.has(kind) or not active(t): return ""
	var choices=active(t).keys()
	if kind=="train": choices=choices.filter(func(k):return not Track.path(t,k).is_empty())
	if not choices: return ""
	var spec=RIGS[kind]
	if not t.can_pay(spec[1]): return ""
	var fleet=routes(t)
	var id="rig%d"%(int(t.civic.get("rig_seq",0))+1)
	t.civic.rig_seq=int(t.civic.get("rig_seq",0))+1
	fleet[id]={"kind":kind,"driver":"","cars":1,"stops":[choices[0]],"cargo":[],"next":-1,"step":0,"paid":spec[1],"bought":t.day}
	t.book(-spec[1],"horse",spec[0])
	return id
static func cycle(t,r)->float:
	var duration=0.
	for j in r.stops.size()+1: duration+=leg(t,r,j)
	return duration
static func assign(t,id:String,worker:String)->bool:
	var r=routes(t).get(id)
	if not r or (r.driver!="" and (r.cargo or r.step!=0)): return false
	var p=t.person(worker)
	if worker!="" and (not p or p not in t.with_job("farmer") or assigned(t,p) or not p.carrying.is_empty() or p.state=="bonked"): return false
	if worker!="" and not is_finite(cycle(t,r)): return false
	t.civic.drivers.erase(r.driver)
	r.driver=worker
	r.erase("duration")
	r.erase("paused")
	t._assign_dirty=true
	if worker!="":
		t.civic.drivers[worker]=id
		p.task={}
		p.path=PackedVector2Array()
		p.state="idle"
		p.moving=false
	t._mind()
	r.next=t.trade.now()+leg(t,r,r.step) if worker!="" else -1
	return true
static func count(stock)->int:
	var n=0
	for x in stock: n+=int(x.n)
	return n
static func _advance(t,farms,fleet,limit,preview,pipeline=false)->Array:
	var free=t.storage_free() if preview and not pipeline else 2147483647
	var loads=[]
	var blocked={}
	for key in fleet:
		var r=fleet[key]
		if r.has("threat"):
			if not preview and limit>=r.threat.until: Safety.resolve(t,r,"escort")
			else: blocked[key]=true
		if r.driver=="": continue
		var p=t.person(r.driver)
		if not p or p.state=="bonked" or not p.hired or p.job!="farmer" or p.has("away"):
			blocked[key]=true
			if not r.has("paused"): r.paused=t.trade.now()
		elif r.has("paused"):
			r.next+=maxf(0,t.trade.now()-r.paused)
			r.erase("paused")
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
			v.next+=Industrial.CYCLE
			continue
		var r=fleet[truck]
		if r.kind=="train" and not is_finite(leg(t,r,r.step)):
			r.next=limit+1
			blocked[truck]=true
			continue
		if r.step<r.stops.size():
			var v=farms.get(r.stops[int(r.step)],{})
			if v and not v.get("inactive",false):
				var space=capacity(r)-count(r.cargo)
				for b in v.stock:
					if space<=0: break
					if not b.has("goods") and at-b.born>=2880.: continue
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
				if at-b.born>=2880.:
					b.n=0
					continue
				if preview:
					var x=b.duplicate()
					x.at=at
					x.n=mini(b.n,free)
					if x.n>0: loads.append(x)
					b.n-=x.n
					free-=x.n
				else:
					var aboard=int(b.n)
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
					var site=farms.get(b.origin,{})
					if site and b.n<aboard:
						site.received=int(site.get("received",0))+aboard-int(b.n)
						r.delivered=int(r.get("delivered",0))+aboard-int(b.n)
			r.cargo=r.cargo.filter(func(b):return b.n>0)
			if r.cargo:
				r.next=limit
				blocked[truck]=true
				continue
			r.step=0
			r.checked=false
		var delay=leg(t,r,r.step)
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
		if r.driver!="" and (not p or p not in t.with_job("farmer")):
			t.civic.drivers.erase(r.driver)
			r.driver=""
		if t.day>r.bought:
			if r.get("escort",false) and not t.civic.transactions.has("escort:%s:%d"%[key,t.day]):
				if t.money>=3: t.book(-3,"fleet_cost","Convoy escort","escort:%s:%d"%[key,t.day])
				else: r.escort=false
			t.book(-upkeep(r),"fleet_cost","%s upkeep"%RIGS[r.kind][0],"rig:%s:%d"%[key,t.day])
	Safety.watch(t)
	_advance(t,farms,fleet,t.trade.now(),false)
static func forecast(t,until_absolute,pipeline=false)->Array:
	return _advance(t,t.civic.get("estates",{}).duplicate(true),t.civic.get("routes",{}).duplicate(true),until_absolute,true,pipeline)

static func improve(t,key,choice):
	var v=active(t).get(key,{})
	if not v: return false
	var cost={"plots":100,"storage":80,"plant":25,"replace":25}.get(choice,0)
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
			v.rows.append({"n":n,"strain":kind,"ready":t.trade.now()+1440})
			v.trees+=n
	v.capital=v.get("capital",0)+cost
	t.book(-cost,"civic",v.name+" • "+choice)
	return true

static func select_fruit(t,key):
	var v=active(t).get(key,{})
	if not v: return
	var options=t.civic.get("varieties",["Gros Michel"])
	if options: v.select=options[(options.find(v.get("select","Gros Michel"))+1)%options.size()]

static func harvest(t,v,farm,at,preview):
	v.stock=v.stock.filter(func(x):return x.has("goods") or at-x.born<2880.)
	if preload("res://scripts/town/payroll.gd").insolvent(t): return
	var room=v.capacity-count(v.stock)
	for row in v.get("rows",[{"n":v.trees,"strain":v.get("strain","Gros Michel"),"ready":0}]):
		if row.ready>at: continue
		var n=mini(row.n*t.yield_size(),room)
		if n<=0: break
		v.stock.append({"n":n,"born":at,"origin":farm,"strain":row.strain,"batch":"%s:%s:%d"%[farm,at,v.stock.size()]})
		room-=n
		if not preview:
			v.grown=int(v.get("grown",0))+n
			t.civic.partner_grown=int(t.civic.get("partner_grown",0))+n
