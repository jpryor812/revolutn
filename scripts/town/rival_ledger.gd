extends RefCounted
const Exchange=preload("res://scripts/estate/exchange.gd")
## Daily charter accounts. The competition save owns one register per firm.
## Fleet indices are physical berths. Only append hulls, never renumber a voyage.
const Markets=preload("res://scripts/town/markets.gd")
const US=preload("res://scripts/town/us_network.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
const Freight=preload("res://scripts/town/freight.gd")
const NAMES=["Alba","Julián","Clara","Esteban","Belén","Rosa","Daniel","José","Teresa","Irene","Alejo","Vicente","Carmen","Sergio","Inés","Simón"]
const LAST=["Lara","Cruz","Luna","Mora","Vega","Cano","Ríos","Paz","Prado","Vidal","Gil","Flores","Peña","Ruiz","Soto","Rey"]
const Economy=preload("res://scripts/town/company_rules.gd")
const Staff=preload("res://scripts/town/rival_workforce.gd")
const House=preload("res://scripts/town/auction_house.gd")
const Farm=Economy.Farm
const JOBS=Staff.Rules.JOBS
const LEADERS=["Catalina Reyes","Rafael Solís","Marisol Vega"]
const CITIES=["Puerto Coral","San Aurelio","Bahía Palma"]
const FLAGS=["bd543e","e4a438","268d89"]
const DAY=1440.

static func payroll(f) -> int:
	return Staff.payroll(f)

static func sync(f):
	Staff.sync(f)

static func hire(f,n):
	var index=int(f.company_id)-1
	for j in n:
		var k=int(f.serial)
		f.serial+=1
		var job=Economy.CREW[k] if k<Economy.CREW.size() else JOBS[(k+2*index)%JOBS.size()]
		var skill=2
		var abilities={}
		for role in JOBS: abilities[role]=1
		abilities[job]=skill
		f.roster.append({"id":"firm%d:%d"%[f.company_id,k],"name":NAMES[(k+index*5)%16]+" "+LAST[(k/16+5*index)%16],
			"job":job,"talent":job,"status":"active","skills":abilities,"level":skill,"special":false,
			"art":"villager_"+["a","b","c","d"][(k+index)%4],"tint":FLAGS[index]})
	sync(f)

static func restore(f,i):
	if not f.has("company_id"):
		f.company_id=i
		f.cash=int(Economy.data().money.start)
		f.grove=Economy.data().field.old_plants.size()
		f.leader=LEADERS[i-1]
		f.city=CITIES[i-1]
		f.roster=[]
		f.serial=0
		f.fleet=["schooner"]
		f.back=[0.]
		f.hull_ids=["r%d/1"%i]
		f.wood=Economy.START.wood
		f.stone=Economy.START.stone
		f.metal=Economy.START.scrap_metal
		f.cloth=Economy.START.cloth
		f.happy=24
		f.facilities={}
	elif not f.has("facilities"):
		# Old accounts counted groups of trees and had no storage ceiling.
		f.grove=clampi(f.grove*4,16,Farm.GENERAL_LIMIT)
		f.facilities={"warehouse":1,"rack":maxi(0,ceili((f.get("storage",0)-Farm.WAREHOUSE)/float(Farm.RACK)))}
		f.plot_owned=true
		f.closed_day=f.get("business_day",-1)
		f.erase("passed")
	f.merge({"home_route":{},"office_era":0,"plot_owned":false,"yield_level":0,"sales_hours":{},"profession_perks":{},
		"short_minutes":0.,"experts":[],"expert_progress":{},"accountants":0,"benefits":[],"sold":0,
		"closed_day":-1,"materials":0,"harvested":0,"fraction":0.,"cloth":0,"owner_level":1})
	f.merge({"voyages":[],"cargo":[],"paid":[0],"history":{},"intel":[],"assets":0,"trucks":0,"cold":0,
		"links":0,"stations":0,"track":{},"storage":0,"stock":[],"waste":0,"missed":0,"score":0,
		"income":0,"expenses":0,"sales":0,"wholesale":0,"earnings":0,"share":0,"partners":0,
		"specials":0,"shares":0,"orders":0,"wins":0,"grown":0,"best":0,"profit":0,"record":0,
		"happy":60,"kos":0,"nights":0,"guard_kos":0,"jobs":0,"rigs":[],"dividends":0,"receipts":0,
		"revenue":0,"tolls":0,"daily_supply":0,"special_pay":0,"remote_trees":0,"business_day":-1})
	Lab.state(f)
	if not f.serial: hire(f,Economy.CREW.size())
	# JSON restores the two references to a specialist as separate objects.
	for p in f.experts:
		if p.has("name"): f.expert_progress[p.name]=p
	sync(f)

static func score(f,day):
	return mini(4,f.partners)+int(f.specials>0)+mini(5,f.boats)+mini(5,int(f.orders/25.))+mini(5,int(f.grove/8.)+int(f.yield_level))+mini(5,int(day/24.))

static func settle_all(t):
	for i in range(1,t.firms.size()):
		var f=t.firms[i]
		if not f.has("company_id"): continue
		advance(t,f,t.trade.now())
		if f.voyages: settle(t,f,t.trade.now())

static func settle(t,f,at):
	for trip in f.voyages.duplicate():
		if trip.arrive>at: continue
		f.voyages.erase(trip)
		if trip.has("sail_day"):
			trip.payment=Exchange.clear_order(t,trip,f.company_id,trip.cargo)
			trip.gross=trip.payment
		Markets.deliver(t,trip,trip.cargo)
		var toll=US.toll(t,trip.inland,f.company_id,trip.cargo,true) if trip.inland!="" else 0
		var share=roundi(trip.payment*.01*mini(100,f.share+f.shares))
		var tax=roundi(trip.payment*.01*t.trade.tax(1+floori(trip.arrive/DAY)))
		var net=int(trip.payment)-share-toll-tax
		f.cash+=net
		f.earnings+=net
		f.tolls+=toll
		f.dividends+=share
		f.receipts+=trip.payment
		f.sales+=trip.gross
		f.sold+=trip.cargo
		f.revenue+=net
		f.orders+=1
		f.record=maxi(f.record,trip.gross)
		if trip.competitive: f.wins+=1

static func _expire(t,f,at):
	for o in f.cargo.duplicate():
		if at<float(o.due_minutes): continue
		var fee=ceili(o.left*o.price_cents/1000.)
		f.expenses+=fee
		f.missed+=1
		Markets.release(t,o)
		f.cargo.erase(o)

static func _available(f,fruit,location:=""):
	var n=0
	for x in f.stock:
		if x.strain==fruit and (location=="" or x.get("at","store")==location): n+=x.n
	return n

static func _add(f,fruit,n,d,born:float=-1.):
	n=mini(n,maxi(0,f.room-f.storage))
	if n<=0: return
	f.stock.append({"strain":fruit,"n":n,"day":d,"born":born if born>=0 else (d-1)*DAY})
	f.storage+=n

static func _remove(f,fruit,n,location:=""):
	for x in f.stock:
		if x.strain!=fruit or (location!="" and x.get("at","store")!=location): continue
		var take=mini(x.n,n)
		x.n-=take
		f.storage-=take
		n-=take
		if n==0: break
	f.stock=f.stock.filter(func(x):return x.n>0)

static func _produce(f,at):
	if not f.plot_owned or (not f.farmers and not f.get("driver_grows",false)): return
	var raw=(f.get("mature_grove",f.grove) if f.get("driver_grows",false) else f.grove)*Farm.YIELDS[f.yield_level]*Staff.factor(f)+f.fraction
	f.fraction=raw-floorf(raw)
	var picked=mini(f.limit-f.harvested,mini(floori(raw),f.room-f.storage))
	if picked<=0: return
	f.harvested+=picked
	f.grown+=picked
	var remaining=picked
	var target={}
	for o in f.cargo:
		if not Lab.known(f,o.strain): continue
		target[o.strain]=int(target.get(o.strain,0))+int(o.left)
		var n=mini(remaining,maxi(0,target[o.strain]-_available(f,o.strain)))
		_add(f,o.strain,n,f.business_day,at)
		remaining-=n
		if not remaining: break
	_add(f,"Gros Michel",remaining,f.business_day,at)
	if f.grove<16 and _available(f,"Gros Michel")>=16-f.grove:
		_remove(f,"Gros Michel",16-f.grove)
		f.grove=16
		sync(f)

# The same lots remain in the storage account while travelling and at the pier.
static func haul(t,f,at):
	var r=f.home_route
	if not r or f.driver_level==0 or at<r.next: return
	if r.step==1:
		for lot in f.stock:
			if lot.get("at","store")=="rig": lot.at="ship"
		r.step=2
		r.next=at+r.leg
		return
	r.step=0
	r.next=-1.
	var remaining=int(Freight.RIGS[r.kind][3])
	var demand={}
	for o in f.cargo: demand[o.strain]=int(demand.get(o.strain,0))+o.left
	if not demand: demand["Gros Michel"]=int(t.trade.data().spot.per_day)
	for fruit in demand:
		var need=mini(remaining,demand[fruit]-_available(f,fruit,"ship"))
		for lot in f.stock.duplicate():
			if need<=0: break
			if lot.strain!=fruit or lot.get("at","store")!="store": continue
			var n=mini(need,lot.n)
			if n<lot.n:
				var rest=lot.duplicate()
				rest.n-=n
				lot.n=n
				f.stock.insert(f.stock.find(lot)+1,rest)
			lot.at="rig"
			remaining-=n
			need-=n
	if remaining==Freight.RIGS[r.kind][3]: return
	r.leg=Freight.leg_minutes(r.kind,r.distance,f.driver_level)
	r.step=1
	r.next=at+r.leg

static func _galley(t,f):
	var keep={}
	for o in f.cargo: keep[o.strain]=int(keep.get(o.strain,0))+int(o.left)
	var spot=t.trade.data().spot
	var remaining=int(spot.per_day)
	for x in f.stock.duplicate():
		var n=mini(remaining,maxi(0,_available(f,x.strain,"ship")-int(keep.get(x.strain,0))))
		if n: _remove(f,x.strain,n,"ship")
		remaining-=n
		if remaining<=0: break
	var sold=int(spot.per_day)-remaining
	var gross=sold*(int(spot.price)+2*f.accountants)
	f.sold+=sold
	f.cash+=gross
	f.earnings+=gross
	f.wholesale+=gross
	f.revenue+=gross

static func dispatch(t,f,at):
	var tr=t.trade
	var specs=tr.data().fleet
	for o in f.cargo.duplicate():
		if o.has("sail_day") and (at<(o.sail_day-1)*DAY or at>=o.sail_day*DAY-1.): continue
		if o.left>f.storage or o.left>_available(f,o.strain,"ship") or tr.embargo(o,at): continue
		var remaining=int(o.left)
		var berths=[]
		var hulls=[]
		var slowest=0.
		for j in f.fleet.size():
			var kind=f.fleet[j]
			if f.back[j]>at or not tr.can_serve(kind,o): continue
			remaining-=int(specs[kind].hold)
			slowest=maxf(slowest,specs[kind].time)
			berths.append(j)
			hulls.append(f.hull_ids[j])
			if remaining<=0: break
		if remaining>0: continue
		var port=tr.port(o.port)
		var back=at+15.*ceilf(4.*port.hours*slowest)
		var receipt=tr.Charter.close_at(back+(DAY if o.inland!="" else 0.))
		if o.has("sail_day"):
			receipt=o.pay_day*DAY-1.
			back=Exchange.return_time(o,back)
		elif receipt>float(o.due_minutes): continue
		for j in berths: f.back[j]=back
		_remove(f,o.strain,o.left,"ship")
		for j in berths:
			if f.fleet[j]=="coaster": f.expenses+=5
		f.voyages.append({"id":o.id,"booking":o.booking,"inland":o.inland,"city":port.city,"port":o.port,
			"berths":berths,"hulls":hulls,"departure":at,"back":back,"arrive":receipt,
			"competitive":o.competitive,"cargo":o.left,"gross":o.total,"payment":o.total})
		Exchange.copy_terms(o,f.voyages.back())
		Exchange.register(t,o,f.company_id,o.left)
		f.cargo.erase(o)

static func _invest(f,amount):
	if f.cash<amount+2*(f.payroll+f.special_pay+f.expenses): return false
	f.cash-=amount
	f.assets+=amount
	return true

static func buy_ship(t,f,kind):
	var spec=t.trade.data().fleet[kind]
	if f.boats>=t.trade.MAX_BOATS or f.office_era<t.trade.CLASSES.find(kind) or f.owner_level<spec.level: return false
	var price=ceili(spec.price*(.85 if "shipyard" in f.benefits else 1.))
	if not _invest(f,price): return false
	f.fleet.append(kind)
	f.paid.append(price)
	f.back.append(0.)
	f.boats=f.fleet.size()
	f.hull_ids.append("r%d/%d"%[f.company_id,f.boats])
	return true

static func _build(t,f,i,d):
	Staff.support(t,f)
	if not f.facilities.has("warehouse"): Staff.build(t,f,"warehouse")
	if not f.home_route and f.farmers>1 and f.room and _invest(f,Freight.RIGS.small[1]):
		f.home_route={"kind":"small","step":0,"next":-1.,"distance":Freight.map().meters(t,"",Freight.DOCK)}
		sync(f)
	if f.home_route and f.home_route.kind=="small" and f.cash>2500 and _invest(f,Freight.RIGS.large[1]):
		f.home_route.kind="large"
	if f.home_route and f.home_route.kind=="large" and f.cash>9500:
		var cost=Freight.PROJECTS.garage[1]
		var materials=Freight.PROJECTS.garage[2]
		if f.metal>=materials.scrap_metal and f.wood>=materials.wood and f.stone>=materials.stone and _invest(f,cost+Freight.RIGS.truck[1]):
			f.wood-=materials.wood
			f.stone-=materials.stone
			f.metal-=materials.scrap_metal
			f.home_route.kind="truck"
			f.trucks=1
	if f.orders<1: return
	if f.boats<2: buy_ship(t,f,"schooner")
	if f.boats<2: return
	if f.room<160: Staff.build(t,f,"extension")
	if f.grove>=16 and Farm.EXPANSIONS.has(int(f.grove)) and _available(f,"Gros Michel","store")>=4:
		if _invest(f,Farm.EXPANSIONS[int(f.grove)]):
			_remove(f,"Gros Michel",4,"store")
			f.grove+=4
			sync(f)
	if f.yield_level<1 and _invest(f,Farm.YIELD_COSTS[1]):
		f.yield_level=1
		sync(f)
	if not f.facilities.has("research_bench") and Staff.build(t,f,"research_bench"):
		for p in f.roster:
			if p.job=="logger":
				p.job="botanist"
				p.level=p.skills.botanist
				sync(f)
				break
	if (f.room<[160,320,560,800][f.office_era] or f.jobs<4) and f.cash>1200: Staff.build(t,f,"rack")
	if f.office_era<3:
		var terms=Economy.OFFICE[f.office_era+1]
		if f.jobs>=terms[1] and f.orders>=terms[2] and f.tree.known.size()>terms[3] and f.cash>=terms[0]+3000:
			f.cash-=terms[0]
			f.office_era+=1
	if f.office_era and f.boats<2+f.office_era:
		var tier=mini(f.office_era,2)
		if f.cash>t.trade.data().fleet[t.trade.CLASSES[tier]].price+2000: buy_ship(t,f,t.trade.CLASSES[tier])
	# Maintain the old US investment option once a rival can serve the
	# gateway. Ownership and lease proceeds remain in the shared network.
	if f.boats>=6 and d%7==i:
		for city in US.PARENT:
			var gateway=US.gateway(city)
			if not f.fleet.any(func(k):return t.trade.can_serve(k,{"port":gateway})): continue
			if f.cash>=2*US.cost(city)+2*f.expenses and US.buy(t,city,i,f): break

static func _station(t,f,site,key):
	if f.track.has(key) or (f.boats<4 and "train" not in f.rigs): return
	var rail=t.civic.get("track",{}).get(key,{})
	if rail.get("broken",false): return
	var owner=int(rail.get("owner",site.get("rail_owner",-1)))
	var price=int(rail.get("cost",Freight.Track.quote(t,key).cost))
	if owner<0:
		if not _invest(f,price): return
		site.rail_owner=f.company_id
	elif owner!=f.company_id:
		var fee=ceili(price*.25)
		if f.cash<fee+f.expenses*2: return
		f.expenses+=fee
		site.rail_owner=owner # Taking a lease never transfers the original title.
		if owner==0:
			t.book(fee,"sales","Rail access • "+site.name)
		else:
			if not t.civic.has("toll_credits"): t.civic.toll_credits={}
			var credits=t.civic.toll_credits
			credits[str(owner)]=int(credits.get(str(owner),0))+fee
	f.track[key]=true

static func _villages(race,f,i,d,at):
	var t=race.t
	f.partners=0
	f.remote_trees=0
	f.stations=0
	f.share=0
	# A single daily train serves successive connected stops. Older saves
	# may own several trains, each with its own capacity and running cost.
	var rail_room=0
	var rail_paid=false
	f.drivers=0
	sync(f)
	var available_drivers=maxi(0,f.farmers-1)
	var carts=f.rigs.filter(func(k):return k!="train")
	for v in race.s.villages:
		if v.owner!=i or v.get("trouble","")!="": continue
		f.partners+=1
		f.share+=int(v.get("rate",0)) if v.get("rate",0)>0 else 3
		var key=v.get("site","")
		var site=t.civic.get("estates",{}).get(key,{})
		if not site: continue
		f.remote_trees+=site.trees
		if not site.defense and _invest(f,150): site.defense=1
		_station(t,f,site,key)
		var connected=f.track.has(key) and not t.civic.get("track",{}).get(key,{}).get("broken",false)
		if connected: f.stations+=1
		# The site is inactive for the player. Run its production clock once
		# here, using its actual storage, before the rival's collection.
		while site.next<=at:
			Freight.harvest(t,site,key,site.next,true,true)
			site.next+=Freight.Industrial.interval(t)
		if f.drivers>=available_drivers and not (connected and rail_paid): continue
		if connected and "train" not in f.rigs and f.cash>60000 and f.rigs.size()+4<f.people and _invest(f,Freight.RIGS.train[1]):
			f.rigs.append("train")
		var rig=""
		if connected and "train" in f.rigs:
			rig="train"
			if not rail_paid:
				var trains=mini(f.rigs.count("train"),available_drivers-f.drivers)
				f.drivers+=trains
				rail_room=trains*Freight.RIGS.train[3]
				f.expenses+=trains*Freight.RIGS.train[2]
				rail_paid=true
		else:
			if not carts and f.rigs.size()+4<f.people:
				# A district produces 28–96 crates per day. A team wagon
				# clears most sites in one trip, with a cheaper cart fallback.
				for kind in ["large","small"]:
					if _invest(f,Freight.RIGS[kind][1]):
						f.rigs.append(kind)
						carts.append(kind)
						break
			if not carts: continue
			rig=carts.pop_front()
			f.drivers+=1
			f.expenses+=int(Freight.RIGS[rig][2])
		var capacity=rail_room if rig=="train" else int(Freight.RIGS[rig][3])
		var room=mini(capacity,maxi(0,f.room-f.storage))
		var available=room
		for lot in site.stock:
			if lot.has("goods") or lot.n<=0: continue
			var take=mini(room,lot.n)
			_add(f,lot.strain,take,1+floori(lot.born/DAY),lot.born)
			lot.n-=take
			room-=take
			if rig=="train" and take>0: f.rail_moved=true
			if room<=0: break
		site.stock=site.stock.filter(func(x):return x.n>0)
		if rig=="train": rail_room=room
		var taken=available-room
		if taken>0: site.rival_load={"firm":i,"rig":rig,"start":d*DAY,"n":taken}

	sync(f)

static func _close(t,f):
	var d=int(f.business_day)
	if f.closed_day>=d: return
	f.closed_day=d
	_galley(t,f)
	var credits=t.civic.get("toll_credits",{})
	var key=str(int(f.company_id))
	var royalties=int(credits.get(key,0))
	credits.erase(key)
	f.expenses+=f.payroll+f.special_pay
	if f.home_route: f.expenses+=int(Freight.RIGS[f.home_route.kind][2])
	for kind in f.fleet: f.expenses+=int(t.trade.data().fleet[kind].upkeep)
	f.income=f.earnings
	f.transit_income=royalties
	var net=f.income+royalties-f.expenses-f.materials
	f.history[str(d)]=net
	f.profit+=net
	f.best=maxi(f.best,net)
	f.cash+=royalties-f.expenses
	f.earnings=0
	f.materials=0
	if not t.civic.has("estate"): f.score=score(f,d)

# Sample only events between frames, so a skip and a played day use
# the same harvest, sailing and closing times.
static func advance(t,f,stamp):
	var d=int(f.business_day)
	if d<1 or f.closed_day>=d or not f.has("clock"): return
	var close=d*DAY-1.
	var until=mini(floori(stamp),int(close))
	if until<=f.clock: return
	while f.clock<until:
		var at=minf(until,f.next_crop)
		if f.home_route and f.home_route.next>f.clock: at=minf(at,f.home_route.next)
		for back in f.back:
			if back>f.clock: at=minf(at,back)
		Staff.work(t,f,at-f.clock)
		Staff.retention(f,at-f.clock)
		f.clock=at
		settle(t,f,at)
		_expire(t,f,at)
		for x in f.stock.duplicate():
			if at-x.get("born",(x.day-1)*DAY)>=60.*(t.trade.data().shelf_hours+Lab.shelf_hours(x.strain)):
				f.stock.erase(x)
				f.storage-=x.n
				f.waste+=x.n
		if at>=f.next_crop:
			_produce(f,at)
			f.next_crop=at+f.cycle
		# Release staged freight before deciding what an idle driver should pick up.
		var unloading=f.home_route and f.home_route.step==1 and at>=f.home_route.next
		if unloading: haul(t,f,at)
		dispatch(t,f,at)
		if not unloading: haul(t,f,at)
	if until>=close: _close(t,f)

static func operate(race,d,i):
	var t=race.t
	var f=race.s.firms[i]
	if f.get("business_day",-1)>=d: return
	restore(f,i)
	var at=(d-1)*DAY
	advance(t,f,at)
	if f.has("clock"):
		Staff.work(t,f,1.)
		Staff.retention(f,1.)
	f.business_day=d
	f.clock=at
	f.harvested=0
	f.expenses=0
	f.sales_hours.erase(str(int(d)-8))
	US.refresh(t)
	for p in f.roster:
		if p.job=="idle" and p.get("moved",0)<d:
			p.job=p.talent if p.talent in ["logger","miner","farmer","shipper","guard"] else "farmer"
			p.level=p.skills.get(p.job,1)
	Staff.specialists(race,f,i)
	settle(t,f,at)
	_expire(t,f,at)
	if not f.plot_owned:
		var price=t.price("plot")
		if f.cash<price:
			f.next_crop=at+DAY
			return
		f.cash-=price
		f.assets+=price
		f.plot_owned=true
	f.owner_level=mini(10,1+int(f.orders/6.))
	if f.get("driver_grows",false): f.mature_grove=f.grove
	_build(t,f,i,d)
	_villages(race,f,i,d,at)
	House.open_firm(t,i,d)
	f.cargo.sort_custom(func(a,b):
		if a.due_minutes!=b.due_minutes: return a.due_minutes<b.due_minutes
		if a.price_cents!=b.price_cents: return a.price_cents>b.price_cents
		return a.id<b.id)
	if not f.has("next_crop") or f.next_crop<=at:
		_produce(f,at)
		f.next_crop=at+f.cycle
	haul(t,f,at)
	dispatch(t,f,at)
	if f.cash>0:
		if f.botanists: race.discovered(Staff.research(f),i,d)
		if t.civic.has("estate"):
			# Resolve the previous night once, after paying the guards.
			if d>1 and f.guards:
				var pressure=4+int((d-2)/5)+f.partners+3*int((d-1)%5==0)
				var total=10+2*int((d-1)/2)
				var held=f.defense+f.guards>=pressure
				f.nights+=int(held)
				f.kos+=mini(total,f.defense+f.guards*2)
				f.guard_kos+=mini(total,2*f.guards)
		elif d%3==0 and f.defense>=8+3*f.partners:
			f.nights+=1
			f.guard_kos+=8+3*f.partners
			f.kos+=8+3*f.partners
	if not t.civic.has("estate"): f.score=score(f,d)
