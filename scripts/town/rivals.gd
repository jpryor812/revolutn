extends RefCounted
## One deterministic midnight company turn. All costs and deliveries are saved on the firm.
const Markets=preload("res://scripts/town/markets.gd")
const US=preload("res://scripts/town/us_network.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
const Farm=preload("res://scripts/town/industrial.gd")
const Freight=preload("res://scripts/town/freight.gd")

static func initialize(f):
	f.merge({"fleet":[],"back":[],"paid":[],"history":{},"assets":0,"trucks":0,"cold":0,"links":0,"stations":0,"rail_moved":false,"track":{},"yield_level":0,"storage":0,"room":16,"stock":[],"deliveries":[],"rigs":[],"lab":false,"serial":0,"waste":0,"missed":0,"saturated":0})
	if not f.fleet:
		for k in clampi(f.boats,1,6): f.fleet.append("schooner" if k==0 else "coaster")
	while f.back.size()<f.fleet.size(): f.back.append(0)
	while f.paid.size()<f.fleet.size(): f.paid.append(0)
	Lab.state(f)

static func invest(f,amount):
	if f.cash<amount+maxi(45,f.get("expenses",0)): return false
	f.cash-=amount
	f.assets+=amount
	return true

static func ship(f,tr,kind,d):
	var cost=tr.data().fleet[kind].price
	var replace=-1
	if f.fleet.size()>=6:
		for k in f.fleet.size():
			if f.back[k]<=d and tr.CLASSES.find(f.fleet[k])<tr.CLASSES.find(kind):
				replace=k
				break
		if replace==-1: return false
	if not invest(f,cost): return false
	if replace>=0:
		f.assets-=f.paid[replace]
		f.paid.remove_at(replace)
		f.fleet.remove_at(replace)
		f.back.remove_at(replace)
	f.fleet.append(kind)
	f.paid.append(cost)
	f.back.append(d+1)
	f.boats=f.fleet.size()
	return true

static func plant(f,fruit,n,d):
	n=mini(n,f.room-f.storage)
	if n<=0: return
	f.stock.append({"strain":fruit,"n":n,"day":d})
	f.storage+=n
	f.grown+=n

static func produce(race,f,i,d):
	var t=race.t
	var target="Gros Michel"
	for fruit in f.tree.known:
		if Markets.LEVEL.get(fruit,0)>Markets.LEVEL[target]: target=fruit
	var aim=target
	if f.cargo and f.cargo.front().left>0:
		var order=f.cargo.front()
		if order.get("bulk",false): aim="Cavendish" if Lab.known(f,"Cavendish") else "Gros Michel"
		elif order.strain!="": aim=order.strain
	var sites=[]
	f.share=0
	if t.civic.get("bay","") in ["home","race"]:
		f.share=3
		if not f.has("bay"): f.bay={"trees":4,"capacity":16,"distance":160,"defense":0}
		sites.append(["bay",f.bay])
	for v in race.s.villages:
		if v.owner!=i or not v.seen[i] or v.get("trouble","")!="" or not v.has("site"): continue
		sites.append([v.site,t.civic.estates[v.site]])
		f.share+=v.get("rate",0) if v.get("rate",0)>0 else 3
	if f.rigs.size()<sites.size() and f.rigs.size()+4<f.people:
		var kind="truck" if f.cash>5000 else ("large" if f.cash>1000 else "pack")
		if invest(f,Freight.RIGS[kind][1]): f.rigs.append(kind)
	if f.rigs.has("pack") and f.cash>8000 and invest(f,3000):
		f.rigs[f.rigs.find("pack")]="truck"
		f.assets-=50
	if sites and f.rigs and f.cash>45000 and not f.rigs.has("train") and invest(f,15000):
		f.assets-=Freight.RIGS[f.rigs[0]][1]
		f.rigs[0]="train"
	f.trucks=f.rigs.count("truck")
	f.remote_trees=0
	f.stations=0
	var growth=Farm.YIELDS[int(f.yield_level)]
	# One salesperson, one paid driver per rig, then guards, lab and fields.
	# Higher research priority trades field capacity for earlier varieties.
	var available=maxi(0,int(f.people)-1-f.rigs.size())
	f.guards=mini(available,int(f.people/4)+int(i==1))
	available-=f.guards
	f.botanists=mini(maxi(0,available-1),mini(int(f.people/3),6 if i==2 else 4)) if f.lab and f.tree.target!="" else 0
	var farmers=clampi(available-f.botanists,0,12)
	var period=maxf(120.,360.-5.*farmers*(f.skill+1))/(1.+t.productivity_for(f.happy-f.people)/100.)
	var cycles=floori(1440./period) if farmers else 0
	var before=f.storage
	# Twelve general plots can follow a contract. Every additional pair is
	# dedicated to its own variety, even when another crop pays more.
	var general=mini(f.grove,12)
	if f.cargo and f.cargo.front().left>0:
		plant(f,aim,general*cycles*growth,d)
		general=0
	var extra=maxi(0,f.grove-12)
	var varieties=f.tree.known.duplicate()
	varieties.reverse()
	for fruit in varieties:
		if fruit=="Gros Michel" or extra==0: continue
		plant(f,fruit,mini(extra,2)*cycles*growth,d)
		extra-=mini(2,extra)
	# In ordinary trading diversify the general grove when one buyer
	# cannot absorb it. Prefer scarce varieties only while there is room.
	varieties.sort_custom(func(a,b):return Markets.LEVEL[a]>Markets.LEVEL[b])
	for fruit in varieties:
		if general<=0 or not cycles: break
		var market=0
		for p in t.trade.ports():
			if p.level>f.skill or not f.fleet.any(func(k):return t.trade.can_serve(k,{"port":p.id})): continue
			market+=Markets.left(t,p.id,fruit,d+1)
		var plots=mini(general,ceili(market/(3.*growth*cycles)))
		plant(f,fruit,plots*cycles*growth,d)
		general-=plots
	if general: plant(f,"Gros Michel",general*cycles*growth,d)
	f.staples=mini(f.room,cycles*growth*mini(f.grove,12+2*int(Lab.known(f,"Cavendish"))))
	for k in sites.size():
		var key=sites[k][0]
		var e=sites[k][1]
		f.remote_trees+=e.trees
		if not e.defense and invest(f,150): e.defense=1
		if f.rigs.has("train") and not f.track.has(key):
			var existing=t.civic.get("track",{}).get(key,{})
			var cost=ceili(e.distance*6)
			if existing and existing.owner==0 and not existing.get("broken",false):
				var fee=ceili(existing.cost*.25)
				if f.cash>=fee+f.expenses:
					f.expenses+=fee
					t.book(fee,"sales","Line access • "+e.name)
					f.track[key]=true
					e.rail_owner=0
			elif invest(f,cost):
				f.track[key]=true
				if key!="bay": e.rail_owner=i
		if f.track.has(key): f.stations+=1
		var rig="train" if f.track.has(key) else (f.rigs[k] if k<f.rigs.size() else "")
		if not rig or (rig=="train" and not f.track.has(key)): continue
		var spec=Freight.RIGS[rig]
		var cycle=(360.-15.*f.skill)*maxf(1.,e.distance)/600./spec[4]
		if rig=="train": cycle*=maxi(1,f.track.size())
		var n=mini(floori(1440./cycle)*spec[3],4*mini(e.trees*growth,e.capacity))
		if rig=="train" and n and f.storage<f.room: f.rail_moved=true
		plant(f,e.get("strain","Gros Michel"),n,d)
		if e.trees<32 and f.storage<f.room and f.cash>2000 and invest(f,125):
			e.trees+=4
			e.plots=e.trees
		if e.capacity<e.trees*growth and invest(f,80): e.capacity+=80
	f.daily_supply=f.storage-before
	f.favorite=target

static func check_receipts(t,f,i,d):
	f.income=0
	f.tolls=0
	for lot in f.deliveries.duplicate():
		if lot.day>d: continue
		f.deliveries.erase(lot)
		var load=lot.order
		Markets.deliver(t,load,lot.n)
		if load.get("inland","")!="": f.tolls+=US.toll(t,load.inland,i,lot.n,true)
		if lot.get("spot",false):
			f.income+=lot.n*load.price
			f.orders+=1
		else:
			for claim in f.cargo:
				if claim.get("booking","")==load.booking: claim.owed-=lot.n
	for claim in f.cargo.duplicate():
		if claim.get("owed",1)==0:
			f.income+=claim.total
			f.orders+=1
			f.wins+=1
			f.cargo.erase(claim)

static func routes(t,f,kind,d,fruit,i):
	var out=[]
	for p in t.trade.ports():
		if p.level>f.skill or not t.trade.can_serve(kind,{"port":p.id}): continue
		if t.trade.embargo({"port":p.id},(d-1)*1440): continue
		var days=maxi(1,roundi(p.hours*t.trade.data().fleet[kind].time/24.))
		var cities=[p.id]
		for key in t.civic.access:
			if US.gateway(key)==p.id: cities.append(key)
		for city in cities:
			var inland=city!=p.id
			var arrival=d+days+int(inland)
			var room=Markets.left(t,city,fruit,arrival)
			if not room:
				f.saturated+=1
				continue
			var band=Markets.band(fruit)
			var value=band[0]+absi(hash("%s/%d/%s"%[city,d,fruit]))%(band[1]-band[0]+1)
			if inland: value=roundi(value*US.BONUS)
			var toll=US.toll(t,city,i)
			var age=days*(12 if kind=="liner" else 24)+24*int(inland)
			out.append({"port":p.id,"city":city,"age":age,"day":arrival,"back":d+days,"room":room,"price":value,"score":float(value-toll)/days})
	out.sort_custom(func(a,b):return a.score>b.score)
	return out

static func dispatch(t,f,i,d):
	var tr=t.trade
	f.capacity=0
	for j in f.fleet.size():
		var kind=f.fleet[j]
		var cap=int(tr.data().fleet[kind].hold)
		f.capacity+=cap
		if f.back[j]>d: continue
		var gateway=""
		for claim in f.cargo:
			if not claim.has("owed"): claim.owed=claim.left
			if tr.port(claim.port).level>f.skill or claim.left<=0 or claim.due<d or tr.embargo(claim,(d-1)*1440) or not tr.can_serve(kind,claim): continue
			var due=claim.get("daily",0)
			var quota=mini(cap,claim.left)
			if due>0: quota=mini(quota,maxi(0,due-claim.get("sent_today",0)))
			for x in f.stock:
				if claim.get("bulk",false) and x.strain not in ["Gros Michel","Cavendish"]: continue
				if claim.strain!="" and x.strain!=claim.strain: continue
				var n=mini(x.n,quota)
				if n<=0: continue
				var duration=maxi(1,roundi(tr.port(claim.port).hours*tr.data().fleet[kind].time/24.))
				var delivery=Markets.receipt(t,claim,claim.owed-claim.left+n-1,d+duration+int(claim.get("inland","")!=""))
				var age=(d-x.day)*(12 if f.cold else 24)+duration*(12 if kind=="liner" else 24)+(delivery-d-duration)*24
				if age>=72+Lab.shelf_hours(x.strain): continue
				x.n-=n
				f.storage-=n
				claim.left-=n
				claim.sent_today=claim.get("sent_today",0)+n
				quota-=n
				cap-=n
				gateway=claim.port
				f.back[j]=d+duration
				f.deliveries.append({"day":delivery,"order":{"booking":claim.booking,"inland":claim.get("inland","")},"n":n})
		for x in f.stock:
			if x.n<=0 or cap<=0: continue
			for route in routes(t,f,kind,d,x.strain,i):
				if gateway!="" and gateway!=route.port: continue
				if route.age+(d-x.day)*(12 if f.cold else 24)>=72+Lab.shelf_hours(x.strain): continue
				var n=mini(mini(x.n,cap),route.room)
				if Markets.LEVEL[x.strain]>=4: n=mini(n,500)
				f.serial+=1
				var order={"id":"spot%d"%f.serial,"market":true,"strain":x.strain,"crates":n,"delivery_day":route.day,"port":route.port,"price":route.price}
				if route.city!=route.port: order.inland=route.city
				if not Markets.reserve(t,order,i): continue
				f.deliveries.append({"day":route.day,"order":order,"n":n,"spot":true})
				f.back[j]=route.back
				gateway=route.port
				x.n-=n
				f.storage-=n
				cap-=n
				break
		if gateway and kind=="coaster": f.expenses+=5
	for claim in f.cargo.duplicate():
		if claim.left and (claim.due<=d or claim.get("sent_today",0)<claim.get("daily",0)):
			f.expenses+=roundi(claim.total*.1)
			f.missed+=1
			Markets.release(t,claim)
			f.cargo.erase(claim)
		claim.sent_today=0
	f.stock=f.stock.filter(func(x):return x.n>0)

static func morning(race,d,i):
	if race.t.civic.get("charter",false):
		preload("res://scripts/town/rival_ledger.gd").operate(race,d,i)
		return
	var f=race.s.firms[i]
	if f.get("business_day",-1)>=d: return
	f.business_day=d
	initialize(f)
	var t=race.t
	US.refresh(t)
	check_receipts(t,f,i,d)
	f.skill=clampi(1+int(f.orders/3),1,8)
	f.expenses=race.g.upkeep(i)+ceili(t.wage_at(f.skill)*f.people)
	for kind in f.fleet: f.expenses+=t.trade.data().fleet[kind].upkeep
	for rig in f.rigs: f.expenses+=Freight.RIGS[rig][2]
	for x in f.stock.duplicate():
		if (d-x.day)*(12 if f.cold else 24)>=48+Lab.shelf_hours(x.strain):
			f.stock.erase(x)
			f.storage-=x.n
			f.waste+=x.n
	produce(race,f,i,d)
	# Decide before an idle hull leaves, so a fully utilized fleet may still
	# replace its smallest hull without selling any cargo in transit.
	var premium=Markets.LEVEL[f.favorite]>=4
	var need=f.daily_supply>f.get("capacity",50)*.78
	if f.skill>=5 and "liner" not in f.fleet and (need or (premium and f.daily_supply>=40)) and f.cash>100000:
		ship(f,t.trade,"liner",d)
	elif need:
		var kind="freighter" if f.skill>=3 and f.cash>30000 else ("coaster" if f.cash>1900 else "schooner")
		if kind!="schooner" or f.fleet.size()<3: ship(f,t.trade,kind,d)
	dispatch(t,f,i,d)
	var credits=t.civic.get("toll_credits",{})
	var royalties=credits.get(str(i),0)
	credits.erase(str(i))
	f.dividends=ceili(f.income*f.share*.01)
	f.expenses+=f.dividends+roundi(f.income*t.trade.tax(d)*.01)+f.tolls
	var net=f.income+royalties-f.expenses
	f.history[str(d)]=net
	f.sales+=f.income
	f.profit+=net
	f.best=maxi(f.best,net)
	f.cash+=net
	f.happy=clampi(f.happy+(2 if f.cash>0 else -8),15,95)
	if f.cash<=0: return
	if not f.lab and invest(f,15): f.lab=true
	if f.lab:
		var points=f.botanists*f.skill+race.g.rival_botany(i)+3*race.g.benefits(i).count("lab")
		race.discovered(Lab.advance(f,points),i,d)
	# Additional workers require housing regardless of recruitment policy.
	var hires=mini(55-f.people,2 if i==3 or (f.people<20 and net>500) else 1)
	if hires>0 and invest(f,35*hires):
		f.people+=hires
		f.defense+=1+int(i==1)
		f.jobs+=1
	if f.people>=10:
		var guards=f.guards
		var raid=8+3*int(f.share/3)
		if d%3==0 and f.defense+guards>=raid:
			f.nights+=1
			f.guard_kos+=raid
			f.kos+=raid
		# A sortie needs two days to regroup. A crew that is ready today
		# need not wait for a particular day parity to start its first one.
		if d>=f.get("regroup",0) and guards>=4 and f.defense>12:
			f.regroup=d+2
			f.kos+=guards
			if guards>=7 and d%3==0: f.army+=1
			else: f.bandits+=1
	if f.grove<12+2*(f.tree.known.size()-1) and invest(f,50): f.grove+=2
	if f.room<maxi(500,f.capacity*2) and f.daily_supply+f.storage>=f.room*.65 and invest(f,25 if f.room==16 else 250):
		f.room=40 if f.room==16 else f.room+250
	if f.cold or (f.cash>2000 and invest(f,1200)): f.cold=f.room
	if f.yield_level<Farm.YIELDS.size()-1 and invest(f,Farm.YIELD_COSTS[int(f.yield_level)+1]): f.yield_level+=1
	if premium and f.cash>50000 and "liner" in f.fleet and f.saturated>0 and (not f.links or f.income>75000):
		for city in US.PARENT:
			if f.cash<US.cost(city)+f.expenses*2: continue
			var daily=mini(Markets.left(t,city,f.favorite,d+3),f.daily_supply)
			var spread=Markets.band(f.favorite)[0]*(US.BONUS-1.)-US.toll(t,US.PARENT[city],i)
			# Finance only if fresh surplus can repay the segment during a
			# planning horizon, allowing for other firms using the same demand.
			if daily*spread*(14 if i==2 else 10)<US.cost(city): continue
			if US.buy(t,city,i,f): break
