extends Node
const Founder=preload("res://scripts/town/founder.gd")
## A paid shipment is a delivery, never the signature or the dispatch.
const Routes=preload("res://scripts/hq/econ_routes.gd")
const Paper=preload("res://scripts/hq/econ_panel.gd")
const Traffic=preload("res://scripts/hq/econ_traffic.gd")
# name, price, capacity, travel multiplier, upkeep, unlock level
const HULLS={
	"schooner":["Wooden schooner",1800,50,1.,12,1],
	"coaster":["Coastal steamer",6500,200,.8,40,2],
	"freighter":["Tramp freighter",25000,800,.65,140,5],
	"liner":["Great White liner",85000,1800,.4,280,8]}
const PORTS=[["Havana",16,0],["Miami",22,0],["New Orleans",32,1],["Houston",36,1],["New York",48,2],["Boston",54,2],["Liverpool",80,3]]
const SUPPLIES={"wood":3,"stone":6,"metal":9,"crates":8}
var g
var e:Dictionary
var road=Routes.new()
var visuals=Traffic.new()
var route_data=[]
var insights={}
var refresh_in=0.
var preview={}
var view=Paper.new()

func setup(game):
	g=game
	restore()

func restore():
	preview={}
	visuals.reset()
	road.signature=-1
	if not g.s.has("econ"):
		g.s.econ={"lots":[],"signed":[],"offers":[],"fleet":[{"kind":"schooner","at":0.,"load":0}],"picked":0,"shipped":0,"id":0,"lost":0,"phase":{},"reserve":0,"day":floori(g.now()/24.),"today":opening(0)}
		g.s.vehicles=[{"kind":"small","partner":-1,"travel":0.}]
	e=g.s.econ
	if e.id==0:offers()
	recompute()

func opening(n):
	return {"opening":n,"picked":0,"received":0,"used":0,"added":0,"rotted":0,"sent":0,"paid":0,"close":n}

func stock(book,kind=""):
	var total=0
	for lot in book.lots:
		if kind=="" or lot.fruit==kind:total+=int(lot.n)
	return total

func put(book,n,fruit,born,by):
	if n<=0:return
	if book.lots and book.lots.back().fruit==fruit and book.lots.back().born==born:
		book.lots.back().n+=n
	else:book.lots.append({"fruit":fruit,"born":born,"n":n})
	book.today[by]+=n
	book.today.close+=n

func remove(book,n,kind=""):
	var taken=0
	for batch in book.lots:
		if kind!="" and batch.fruit!=kind:continue
		var count=mini(n-taken,batch.n)
		batch.n-=count
		taken+=count
		if taken>=n:break
	book.lots=book.lots.filter(func(x):return x.n>0)
	book.today.close-=taken
	return taken

func consume_crates(n):
	var used=remove(e,maxi(0,n))
	e.today.used+=used
	return used

func add_crates(n,fruit="Gros Michel"):
	road.sync(g)
	var take=clampi(n,0,maxi(0,road.storage-stock(e)))
	put(e,take,fruit,g.now(),"added")
	return take

func offers():
	e.offers=[]
	var day=int(e.day)
	var volume=0
	for b in g.sites("farm"):volume+=40
	var next=mini(6,1+int(day/6.)+int(g.s.level/3.))
	var variants=g.s.varieties
	for i in (6 if Founder.owned(g.s,3) else 5):
		var port=PORTS[i] if i<=1 else PORTS[1+(day+i-1)%next]
		var fruit="Gros Michel"
		if i==3 and variants.size()>1:fruit=variants[1+day%(variants.size()-1)]
		var premium=maxi(0,variants.find(fruit))
		var n=[50,100,maxi(140,volume),maxi(40,volume/2),maxi(300,volume*3),maxi(50,volume/2)][i]
		if premium>0:n=mini(500,n)
		var base=5+(day+i)%3+int(port[2])*3+premium*3
		if i==1:base+=1
		if fruit=="Cavendish":base=mini(base,6)
		e.id+=1
		e.offers.append({"id":e.id,"city":port[0],"hours":port[1],"tier":port[2],"n":n,"fruit":fruit,"base":base,"sent":0,"delivered":0,"window":72+port[1]+i*12})

func price(o):
	var bonus=1.05 if Founder.owned(g.s,0) else 1.
	if Founder.owned(g.s,33) and o.fruit not in ["Gros Michel","Cavendish"]:bonus*=1.2
	var rate=roundi(o.base*bonus*(1.+minf(.5,.025*g.power("salesperson")))*100.)/100.
	return minf(rate,6.) if o.fruit=="Cavendish" else rate

func suitable(hull,o):
	return HULLS.keys().find(hull.kind)>=int(o.tier)

func stockroom():
	return maxi(0,road.storage-stock(e))

func bill():
	var amount=0
	for boat in e.fleet:amount+=HULLS[boat.kind][4]
	for rig in g.s.vehicles:amount+=Routes.RIGS[rig.kind][4]
	return amount

func share_rate():return 2 if Founder.owned(g.s,32) else 3

func shares():
	return mini(100,g.s.villages.filter(func(v):return v.partner).size()*share_rate())

func slots():
	return e.fleet.size()*2+g.s.villages.filter(func(v):return v.partner).size()

func propose(o):
	inspect(o)
	if preview.landed==o.n:
		self.sign(o.id)
		return
	var missing=o.n-preview.landed
	var fee=ceili(missing*price(o)*.1)
	g.pause_event("Delivery at risk • "+o.city,
		"Current routes deliver %d of %d crates on time. A shortfall of %d costs $%d. You can still sign and improve supply or fleet capacity."%[preview.landed,o.n,missing,fee],
		[["Review schedule",Callable()],["Sign anyway",self.sign.bind(o.id)]])

func sign(id):
	for o in e.offers:
		if o.id==id and e.signed.size()<slots() and e.fleet.any(func(b):return suitable(b,o)):
			preview={}
			e.offers.erase(o)
			o.price=price(o)
			o.due=g.now()+o.window
			e.signed.append(o)
			g.note("%s signed • %d crates due in %dh"%[o.city,o.n,o.window])
			recompute()
			return

func buy_ship(kind):
	var spec=HULLS[kind]
	if g.s.level<spec[5] or e.fleet.size()>=6 or (spec[5]>=5 and not road.fleet_access):return
	if g.pay(spec[1]):
		e.fleet.append({"kind":kind,"at":0.,"load":0})
		g.note(spec[0]+" joined your fleet.")
		recompute()

func buy_rig(kind):
	var spec=Routes.RIGS[kind]
	if not g.sites(spec[5]).is_empty() and g.pay(spec[1]):
		g.s.vehicles.append({"kind":kind,"partner":-1,"travel":0.})
		recompute()

func route(i,dest):
	var rig=g.s.vehicles[i]
	if rig.partner==dest:return
	if dest>=0 and not g.s.villages[dest].partner:return
	if rig.kind=="train" and dest>=0:
		var v=g.s.villages[dest]
		if not v.get("spur",false):
			if not g.pay(1200):return
			v.spur=true
		rig.spur=true
	rig.partner=dest
	rig.travel=0.
	recompute()

func lot_price(key,n):
	return roundi(SUPPLIES[key]*n*(.85 if Founder.owned(g.s,1) else 1.))

func supply(key,n):
	if n<=0:return
	road.sync(g)
	if key=="crates" and stockroom()<n:return
	if not g.pay(lot_price(key,n)):return
	if key=="crates":add_crates(n)
	else:g.reward(key,n)
	g.note("Hale delivered %d %s"%[n,key])

func sell():
	var sold=consume_crates(mini(10,maxi(0,stock(e)-int(e.reserve))))
	if sold:
		g.reward("cash",2*sold)
		g.note("Hale’s galley bought %d crates • +$%d"%[sold,2*sold])

func driver_ids():
	var out=[]
	var workers=g.workers("farmer")
	for info in route_data:
		if info.driver>=0 and info.driver<workers.size():out.append(workers[info.driver].id)
	return out

func recompute():
	road.sync(g)
	var workers=g.workers("farmer")
	var farmers=g.power("farmer")
	var capacity=0.
	var drivers=0
	route_data=[]
	for i in g.s.vehicles.size():
		var rig=g.s.vehicles[i]
		var hours=INF
		if drivers<workers.size():
			var w=workers[drivers]
			hours=road.hours(rig,int(w.skills.get("farmer",w.level)))
			if Founder.owned(g.s,17) and rig.kind in ["small","large"]:hours*=.8
			if not is_inf(hours):drivers+=1
		var throughput=24.*Routes.RIGS[rig.kind][2]/hours
		if rig.partner<0:capacity+=throughput
		route_data.append({"hours":hours,"capacity":throughput,"driver":drivers-1 if not is_inf(hours) else -1})
	var trees=0
	for n in road.crop.values():trees+=n
	var factor=g.s.bonus*(1.+.1*g.sites("irrigation").size()+.05*g.sites("fertilizer").size())
	if Founder.owned(g.s,13):factor*=1.+minf(.2,.002*trees)
	if Founder.owned(g.s,27):factor*=1.15
	var possible=(trees+road.disconnected)*4.*factor
	var farm=(workers.size()*65.+farmers*15.)*factor/(1.+road.farm_distance/250.)
	var packing=float(road.pack)*(1.5 if Founder.owned(g.s,14) else 1.)
	var vessels=0.
	var demand=0
	var unmet={}
	for o in e.signed:
		demand+=o.n-o.sent
		unmet[o.fruit]=int(unmet.get(o.fruit,0))+o.n-o.sent
	var matched=0.
	for fruit in road.crop:
		matched+=minf(unmet.get(fruit,0),road.crop[fruit]*4.*factor)
	for boat in e.fleet:
		var spec=HULLS[boat.kind]
		var duration=INF
		for o in e.signed:
			if suitable(boat,o) and o.sent<o.n:duration=minf(duration,o.hours*spec[3])
		# A boat cannot load more than fits in accessible storage. Durations
		# use the same quarter-hour ticks as the dispatch loop.
		if not is_inf(duration):
			var hold=mini(spec[2],maxi(0,road.storage-e.reserve))
			vessels+=hold*24./(ceilf(duration*4.)*.25)
	if not road.docks:vessels=0.
	var limit=minf(minf(trees*4.*factor,farm),minf(packing,capacity))

	var throughput=minf(limit,minf(matched,vessels))
	var blocked=e.reserve>=road.storage or (stock(e)>=road.storage and not unmet.keys().any(func(f):return unmet[f]>0 and stock(e,f)>0))
	if blocked or e.get("arrears",0)>0:throughput=0.
	var hint="All stages cover the daily crop."
	if e.get("arrears",0)>0:hint="Dispatch suspended. Settle fleet costs to resume deliveries."
	elif possible<=0:hint="Plant a ten-tree block in Build."
	elif not road.docks:hint="Build or repair a dock to dispatch ships."
	elif road.pack==0:hint="Build or repair a packing house."
	elif road.disconnected:hint="%d trees cannot reach packing. Connect a bridge or add packing on their bank."%road.disconnected
	elif road.storage==0:hint="Build or repair a warehouse."
	elif e.reserve>=road.storage:hint="The reserve fills storage. Reduce the reserve in Market or add storage."
	elif blocked:hint="Storage full. Sell to Hale in Market or sign a buyer for stored fruit."
	elif farm<=throughput and farm<possible:hint="More farmers or shorter walks to packing would lift output."
	elif packing<=throughput and packing<possible:hint="Add packing capacity near the grove."
	elif capacity<=throughput and capacity<possible:hint="Check cart drivers, road quality and distance to the dock."
	elif stock(e)>=road.storage:hint="No free storage. Dispatch fruit or expand the warehouse."
	elif demand<possible and demand<=vessels:hint="Open orders cover only %d crates. Review contracts or sell to Hale."%demand
	elif matched<possible and matched<=vessels:hint="Some varieties lack buyers. Match the crop mix to signed orders."
	elif vessels<possible:hint="Fleet capacity is below harvest. Check routes and available ships."
	insights={"trees":trees+road.disconnected,"reachable":trees,"possible":possible,"farm":farm,"pack":packing,"haul":capacity,
		"rate":limit,"demand":demand,"vessels":vessels,"efficiency":floori(100.*throughput/maxf(1.,possible)+.000001),"hint":hint}
	refresh_in=1.

func summary():
	return {"stock":stock(e),"capacity":road.storage,"picked":e.today.picked,"shipped":e.today.sent,"efficiency":insights.efficiency,"hint":insights.hint,"revenue":g.s.revenue,"expenses":g.s.expenses}

func tick(hours):
	refresh_in-=hours
	if refresh_in<=0:recompute()
	step(e,g.s.vehicles,g.s.villages,g.now(),hours,true)

func frame(dt):
	visuals.animate(self,dt)

func panel(ui,key):
	recompute()
	view.draw(self,ui,key)

func charge(n):
	if n<=0:return
	if g.pay(n):return
	e.arrears=int(e.get("arrears",0))+n

func shelf_life():
	var hours=48 if road.chill==0 else (144 if Founder.owned(g.s,11) else 96)
	return hours+(12 if Founder.owned(g.s,29) else 0)

func step(book,vehicles,villages,now,dt,live):
	# Council ticks before the economy in the campaign. Forecast only into
	# the cloned villages and lots, never the live council's stock.
	if not live and g.get("council")!=null and g.council.has_method("forecast_step"):
		var available=maxi(0,road.storage-book.today.close)
		var bonus=g.council.forecast_step(villages,dt,now,available)
		put(book,bonus,"Gros Michel",now,"added")
	var day=floori(now/24.)
	if day>book.day:
		book.day=day
		book.today=opening(stock(book))
		if live:
			offers()
			charge(bill())
			if e.get("arrears",0)>0:g.note("Fleet suspended • settle upkeep in Fleet.")
	if live and e.get("arrears",0)>0 and g.pay(e.arrears):e.arrears=0
	var today=book.today
	var spoil=shelf_life()
	while book.lots and book.lots[0].born+spoil<=now:
		var bad=book.lots.pop_front().n
		today.rotted+=bad
		today.close-=bad
		book.lost+=bad
	for boat in book.fleet:
		if boat.load<=0 or boat.at>now:continue
		for o in book.signed:
			if o.id!=boat.order:continue
			o.delivered+=boat.load
			var gross=roundi(o.price*o.delivered)-roundi(o.price*(o.delivered-boat.load))
			var cut=roundi(float(gross)*shares()*.01)
			today.paid+=gross-cut
			today.partner=today.get("partner",0)+cut
			if live:
				g.reward("cash",gross)
				g.s.sales+=gross
				charge(cut)
				g.note("%s received %d • +$%d, partners $%d"%[o.city,boat.load,gross,cut])
				if o.delivered==o.n:
					g.s.orders+=1
					g.earn(5)
			break
		boat.load=0
	for o in book.signed.duplicate():
		if o.delivered==o.n:book.signed.erase(o)
		elif o.due<=now:
			var fee=ceili((o.n-o.delivered)*o.price*.1)
			today.fees=today.get("fees",0)+fee
			book.signed.erase(o)
			if live:
				charge(fee)
				g.note("%s • %d short at deadline, $%d penalty"%[o.city,o.n-o.delivered,fee])
	if book.get("arrears",0)>0:return
	for i in vehicles.size():
		var v=vehicles[i]
		if v.partner>=0 and not villages[int(v.partner)].partner:
			v.travel=0.
			continue
		var cycle=route_data[i].hours
		if is_inf(cycle):continue
		v.travel+=dt/cycle
		if v.travel>=1:
			v.travel-=1.
			if v.partner>=0:
				var farm=villages[int(v.partner)]
				var n=mini(maxi(0,road.storage-today.close),mini(Routes.RIGS[v.kind][2],farm.stock))
				farm.stock-=n
				put(book,n,"Gros Michel",now,"received")
	# The harvest rate is constrained by both packing and field transport.
	# No queue of phantom fruit accumulates when every storage slot is full.
	for kind in road.crop:
		var expected=float(book.phase.get(kind,0.))+dt/24.*insights.rate*road.crop[kind]/insights.reachable
		var n=mini(maxi(0,road.storage-today.close),floori(expected))
		book.phase[kind]=expected-floorf(expected)
		book.picked+=n
		put(book,n,kind,now,"picked")
	if not road.docks:return
	for boat in book.fleet:
		if boat.load>0 or boat.at>now:continue
		var spec=HULLS[boat.kind]
		for o in book.signed:
			var left=o.n-o.sent
			var time=o.hours*spec[3]
			if left<=0 or now+time>o.due or not suitable(boat,o):continue
			var need=mini(left,spec[2])
			var have=mini(stock(book,o.fruit),maxi(0,today.close-book.reserve))
			var last_chance=now+time+.25>o.due
			if not have or (have<need and not last_chance and today.close<road.storage):continue
			var n=remove(book,mini(have,need),o.fruit)
			boat.order=o.id
			boat.city=o.city
			boat.start=now
			boat.at=now+time
			boat.load=n
			o.sent+=n
			book.shipped+=n
			today.sent+=n
			break

# Simulate the actual queue, warehouse and vessel timetable with the prospective
# order last. Keep it opt-in, so hovering over the board never runs five trials.
func inspect(offer):
	recompute()
	var book=e.duplicate(true)
	var vehicles=g.s.vehicles.duplicate(true)
	var villages=g.s.villages.duplicate(true)
	var job=offer.duplicate()
	job.price=price(job)
	job.due=g.now()+job.window
	book.signed.append(job)
	var clock=g.now()
	while clock<job.due and job.delivered<job.n:
		clock+=.25
		step(book,vehicles,villages,clock,.25,false)
	preview={"id":job.id,"tested":g.now(),"sent":job.sent,"landed":job.delivered,"hours":clock-g.now()}

func project(days=2):
	var copy=e.duplicate(true)
	var vehicles=g.s.vehicles.duplicate(true)
	var villages=g.s.villages.duplicate(true)
	var clock=g.now()
	var day=floori(clock/24.)
	var totals=[copy.today]
	var end=(day+days)*24.
	while clock<end-.0001:
		var dt=minf(.25,end-clock)
		clock+=dt
		if clock>=end:break
		step(copy,vehicles,villages,clock,dt,false)
		if copy.day==day+totals.size():totals.append(copy.today)
	return totals
