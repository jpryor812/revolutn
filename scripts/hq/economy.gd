extends Node
const Perks=preload("res://scripts/hq/specialist_perks.gd")
const Founder=preload("res://scripts/town/founder.gd")
## A paid shipment is a delivery, never the signature or the dispatch.
const Market=preload("res://scripts/hq/contract_market.gd")
const Office=preload("res://scripts/hq/office_eras.gd")
const Routes=preload("res://scripts/hq/econ_routes.gd")
const Paper=preload("res://scripts/hq/econ_panel.gd")
const Traffic=preload("res://scripts/hq/econ_traffic.gd")
# name, price, capacity, travel multiplier, upkeep, unlock level
const HULLS={
	"schooner":["Wooden schooner",1800,160,1.,12,1],
	"coaster":["Coastal steamer",6500,320,.8,40,2],
	"freighter":["Tramp freighter",25000,800,.65,140,5],
	"liner":["Great White liner",85000,1800,.4,280,8]}
const PORTS=[["Havana",16,0],["New Orleans",32,0],["Miami",22,1],["Houston",36,1],["New York",48,2],["Boston",54,2],["Liverpool",80,3]]
const SUPPLIES={"wood":30,"stone":60,"metal":90,"crates":80}
const BLOOM_HOURS=24.
const CONTRACT_RATE=1.25
const MAX_PLANNED=4
const STORE_CAPACITY={"small_warehouse":250,"warehouse":500,"cold":250,"depot":1000}
var g
var e:Dictionary
var road=Routes.new()
var visuals=Traffic.new()
var route_data=[]
var insights={}
var refresh_in=0.
var preview={}
var payment_stamp=null
var payment={}
var view=Paper.new()
var next_display=0.
const UPGRADES={
	"grading":["Grade dirt roads",220,0,0,0,16.,"Dirt roads at 120% speed"],
	"stone":["Lay stone paving",480,0,35,0,32.,"Dirt and gravel at 150% speed"],
	"axles":["Fit wheel bearings",300,6,0,3,12.,"Cart & wagon travel 20% faster"]}

func upgrade_cost(id):
	var spec=UPGRADES[id]
	return {"cash":spec[1],"wood":spec[2],"stone":spec[3],"metal":spec[4]}

func upgrade(id):
	if not UPGRADES.has(id) or e.get(id,false):return
	if id=="stone" and not e.get("grading",false):return
	var spec=UPGRADES[id]
	if g.build.queue_upgrade(id,spec[0],upgrade_cost(id),spec[5]):
		g.note(spec[0]+" added to the builders’ queue.")

func complete_upgrade(id):
	if not UPGRADES.has(id):return
	e[id]=true
	recompute()
	g.note(UPGRADES[id][0]+" complete • "+UPGRADES[id][6])


func setup(game):
	g=game
	restore()

func restore():
	preview={}
	payment_stamp=null
	visuals.reset()
	road.signature=-1
	if not g.s.has("econ"):
		g.s.econ={"lots":[],"signed":[],"offers":[],"fleet":[{"kind":"schooner","at":0.,"load":0}],"picked":0,"shipped":0,"id":0,"lost":0,"phase":{},"reserve":0,"day":floori(g.now()/24.),"today":opening(0)}
		g.s.vehicles=[]
	e=g.s.econ
	if not e.has("auctions"):e.auctions=[]
	# The retired market slider must not strand fruit in older saves.
	e.reserve=0
	# JSON saves duplicate objects shared between the lesson and the order book.
	var lesson=g.s.get("first_sale_orders",[])
	for i in lesson.size():
		for order in e.signed:
			if order.id==lesson[i].id:lesson[i]=order
	if e.id==0:offers()
	if not e.has("offers_day"):e.offers_day=e.day
	recompute()

func opening(n):
	return {"short":0,"blocked":0,"hauled":0,"opening":n,"picked":0,"received":0,"used":0,"added":0,"rotted":0,"sent":0,"paid":0,"close":n}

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

# stored() is loose stock available to workers, shops and the player.
# stock() includes loaded crates, which reserve storage until departure.
func stored(book,fruit=""):
	return stock(book,fruit)-staged(book,fruit)

func staged(book,fruit=""):
	var ready=0
	for batch in book.lots:
		if fruit=="" or batch.fruit==fruit:ready+=int(batch.get("ready",0))
	return ready

# Only ships physically in port can be loaded. No dockside stockpile.
func dock_capacity(book,now,order=null):
	if not road.docks:return 0
	var capacity=0
	for boat in book.fleet:
		if boat.load==0 and boat.at<=now and (order==null or suitable(boat,order)):capacity+=HULLS[boat.kind][2]
	return capacity

# Orders already at sea release their planning slot immediately. Winning
# bids beyond that limit remain binding, in order, with the original deadline.
func outstanding(book):
	return book.signed.filter(func(o):return o.sent<o.n)

func planned(book):
	return outstanding(book).slice(0,slots(book))

# Reserve the smallest eligible holds first. A steamer's spaces can serve
# several varieties, but the same spaces cannot be promised twice.
func claim_spaces(holds,tier,amount):
	var left=amount
	for i in range(int(tier),holds.size()):
		var used=mini(holds[i],left)
		holds[i]-=used
		left-=used
		if not left:break
	return amount-left

func port_loads(book,now):
	var holds=[0,0,0,0]
	if road.docks:
		for boat in book.fleet:
			if boat.load==0 and boat.at<=now:
				holds[HULLS.keys().find(boat.kind)]+=HULLS[boat.kind][2]
	var kept={}
	var open=[]
	for order in planned(book):
		var fruit=order.fruit
		var want=order.n-order.sent
		var assigned=kept.get(fruit,0)
		var ready=mini(want,staged(book,fruit)-assigned)
		var held=claim_spaces(holds,order.tier,ready) if ready else 0
		kept[fruit]=assigned+held
		if held<want:open.append([order,want-held])
	return {"holds":holds,"kept":kept,"open":open}

# A departing ship can take away the only eligible hold for another
# buyer. Return surplus to loose inventory, preserving the oldest loads.
func release_loads(book,now):
	var kept=port_loads(book,now).kept
	for lot in book.lots:
		if not lot.get("ready",0):continue
		var count=kept.get(lot.fruit,0)
		lot.ready=mini(lot.ready,count)
		kept[lot.fruit]=count-lot.ready

func needs_cart(book,now=-1.,fruit=""):
	if not book.signed:return false
	if now<0:now=g.now()
	if staged(book)>=dock_capacity(book,now):return false
	var port=port_loads(book,now)
	for load in port.open:
		var order=load[0]
		if fruit and order.fruit!=fruit:continue
		if claim_spaces(port.holds,order.tier,1):return true
	return false

func load_cart(book,capacity,now=-1.,fruit=""):
	if not book.signed:return 0
	if now<0:now=g.now()
	var left=mini(capacity,maxi(0,mini(book.today.close-book.reserve,dock_capacity(book,now))-staged(book)))
	var moved=0
	var port=port_loads(book,now)
	for load in port.open:
		if not left:break
		var order=load[0]
		if fruit and order.fruit!=fruit:continue
		var available=mini(left,stored(book,order.fruit))
		var need=claim_spaces(port.holds,order.tier,mini(available,load[1]))
		if need<=0:continue
		# FIFO within a variety, retaining the original packing date in port.
		for batch in book.lots:
			if batch.fruit!=order.fruit:continue
			var count=mini(need,batch.n-batch.get("ready",0))
			batch.ready=batch.get("ready",0)+count
			need-=count
			left-=count
			moved+=count
			if not need:break
	book.today.hauled=book.today.get("hauled",0)+moved
	book.today.docked=staged(book)
	return moved

func remove(book,n,kind="",at_pier=false,fresh_after=-INF):
	var taken=0
	for batch in book.lots:
		if batch.born<=fresh_after or (kind!="" and batch.fruit!=kind):continue
		var count=mini(n-taken,batch.get("ready",0) if at_pier else batch.n-batch.get("ready",0))
		batch.n-=count
		if batch.has("ready"):batch.ready=mini(batch.n,batch.ready-count) if at_pier else mini(batch.n,batch.ready)
		taken+=count
		if taken>=n:break
	book.lots=book.lots.filter(func(x):return x.n>0)
	book.today.close-=taken
	return taken

func consume_crates(n,fresh_after=-INF):
	var used=remove(e,maxi(0,n),"",false,fresh_after)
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
	e.offers_day=day
	var volume=0
	for b in g.sites("farm"):volume+=40
	var era=Office.level(g)
	var next=mini(6,1+2*era)
	var variants=g.s.varieties
	var sales=g.town.sales_bonus() if g.get("town") else 0.
	# Two local buyers at the start, then a flagship and a convoy buyer.
	var contacts=Founder.owned(g.s,3)
	var count=mini(4,Market.COUNTS[era]+int(contacts))
	for i in count:
		var port=PORTS[0 if i==0 else 1]
		var sizes=Market.SIZES[era]
		var n=50 if day==0 else 140
		if i==1:
			n=150 if volume>=200 else 100
			if day>0 and day%3!=0:
				n=[160,240,280,320][era]
				if era<2 and day%4==2:n=sizes[2+int(day%8==6)]
			if era and day%2:port=PORTS[2]
		elif i==2:
			port=PORTS[next]
			n=HULLS.values()[era][2] if era else sizes[2]
		elif i==3:
			port=PORTS[1+day%next]
			n=sizes[1+day%3]
		var fruit="Gros Michel"
		# This buyer rotates every other week. Advance once per offer so
		# an even number of researched varieties does not skip half of them.
		if i==3 and variants.size()>1 and day%2:fruit=variants[1+floori(day*.5)%(variants.size()-1)]
		var premium=maxi(0,variants.find(fruit))
		if i==0 or (i==2 and era) or (not era and i==1 and n==160):
			var hold=HULLS.values()[0 if i==0 else era][2]
			n=mini(n,maxi(1,floori(hold/(1.+sales*.01))))
		var listed=n
		n=roundi(n*(1.+sales*.01))
		if i==0:n=mini(n,HULLS.schooner[2])
		var base=5+(day+i)%3+int(port[2])*3+premium*3
		if i==1:base+=1
		if listed>=sizes[2]:base+=2
		if contacts and era>=2 and i==3:base+=1
		base+=Office.PREMIUM[era]
		e.id+=1
		e.offers.append({"id":e.id,"listed":listed,"sales_bonus":sales,"city":port[0],"hours":port[1],"tier":port[2],"n":n,"fruit":fruit,"base":base*CONTRACT_RATE,"sent":0,"delivered":0,"window":72+port[1]+i*12})

func price(o):
	if o.get("competitive",false):return o.price
	var bonus=1.05 if Founder.owned(g.s,0) else 1.
	if Founder.owned(g.s,33) and o.fruit not in ["Gros Michel","Cavendish"]:bonus*=1.2
	if Perks.has(g.s,"salesperson"):bonus*=1.05
	var rate=roundi(o.base*bonus*(1.+o.get("sales_bonus",0.)*.01)*100.)/100.
	return rate

func suitable(hull,o):
	return HULLS.keys().find(hull.kind)>=int(o.tier)

# Pick the quickest eligible convoy that can take the whole balance.
# All hulls in a convoy depart and return together at the slowest ship's pace.
func convoy(fleet,o,now=INF):
	var candidates=[]
	for i in fleet.size():
		var boat=fleet[i]
		if is_finite(now) and (boat.load>0 or boat.at>now):continue
		if suitable(boat,o):candidates.append(i)
	candidates.sort_custom(func(a,b):return HULLS[fleet[a].kind][3]<HULLS[fleet[b].kind][3])
	var group=[]
	var left=int(o.n-o.sent)
	for i in candidates:
		var held=mini(left,HULLS[fleet[i].kind][2])
		group.append([i,held])
		left-=held
		if left<=0:return group
	return []

func duration(fleet,group,o):
	if not group:return INF
	return ceilf(4.*o.hours*HULLS[fleet[group.back()[0]].kind][3])*.25

# If there is no suitable convoy yet, mark the week by which the
# minimum ship class for this buyer would have to leave.
func last_sailing(o,due,travel):
	if not is_finite(travel):
		travel=ceilf(4.*o.hours*HULLS.values()[int(o.tier)][3])*.25
	return due-travel

func stockroom():
	return maxi(0,road.storage-stock(e))

func bill():
	var amount=0
	for boat in e.fleet:amount+=HULLS[boat.kind][4]
	for rig in g.s.vehicles:amount+=Routes.RIGS[rig.kind][4]
	return amount

func share_rate():return 2 if Founder.owned(g.s,32) else 3

func shares():
	var specialists=roundi(100.*g.race.share_rate()) if g.get("race") and g.race.get("g") else 0
	return mini(100,specialists+g.s.villages.filter(func(v):return v.partner).size()*share_rate())

func equipment_cost(amount):
	return g.council.equipment_cost(amount) if g.get("council") else amount

func slots(book=null,extra_ships=0):
	return mini(MAX_PLANNED,((book if book!=null else e).fleet.size()+extra_ships)*2)

# Rebuild before the signing callback returns, including confirmation
# dialogs, tutorial and Operations signatures. Never depend on a clock tick.
func refresh_orders():
	payment_stamp=null
	view.signature=null
	recompute()
	if g.get("ui") and g.page in g.ui.FORECAST_PAGES:
		g.ui.refresh()
		g.ui.payment_button.text=g.ui.payment_text()


func propose(o):
	inspect(o)
	if not convoy(e.fleet,o):
		g.note("Increase eligible fleet capacity before signing this order.")
		return
	if preview.landed==o.n and not preview.other_short and not preview.delay:
		self.sign(o.id)
		return
	var missing=o.n-preview.landed
	var fee=ceili(missing*price(o)*.1)
	var assumption="Assuming you buy a $%d donkey cart immediately, "%equipment_cost(Routes.RIGS.small[1]) if preview.cart else "With your current routes, "
	var risk=assumption+"%d of %d crates arrive on time."%[preview.landed,o.n]
	if missing:risk+=" A shortfall of %d costs $%d."%[missing,fee]
	if preview.delay:risk+=" "+preview.delay
	if preview.other_short:risk+=" With this order, signed contracts also fall short by %d crates."%preview.other_short
	g.pause_event("Delivery at risk • "+o.city,risk+" You can still sign and improve supply or fleet capacity.",
		[["Review schedule",Callable()],["Sign anyway",self.sign.bind(o.id)]])

func sign(id):
	for o in e.offers:
		if o.id==id and outstanding(e).size()<slots() and not convoy(e.fleet,o).is_empty():
			preview={}
			e.offers.erase(o)
			o.specialist_price=Perks.has(g.s,"salesperson")
			o.price=price(o)
			o.due=g.now()+o.window
			e.signed.append(o)
			e.erase("missed_order")
			g.s.reviewed_orders=g.s.get("orders",0)
			if g.s.get("trade_intro","") in ["shipping","contracts","cart","cart_bought"]:
				if not g.s.has("first_sale_orders") or g.s.get("retry_sale",false):g.s.first_sale_orders=[]
				g.s.first_sale_orders.append(o)
			if g.s.get("trade_intro","") in ["shipping","contracts"]:
				if g.s.vehicles.is_empty():g.s.trade_intro="cart"
				else:g.s.trade_intro="cart_bought"
				g.s.erase("retry_sale")
				if g.get("ui"):g.ui.scroll.scroll_vertical=0
			g.note("%s signed • %d crates due in %.2f wk"%[o.city,o.n,o.window/24.])
			refresh_orders()
			return

func second_ship_tip():
	if e.fleet.size()!=1 or insights.rate<=HULLS.schooner[2]:return ""
	var spec=HULLS.schooner
	var tip="You can pack %d crates a week. A second schooner adds %d spaces per sailing and two planning slots ($%d, then $%d/week)." % [floori(insights.rate),spec[2],equipment_cost(spec[1]),spec[4]]
	if insights.haul<insights.rate:tip+=" Check cart capacity too."
	return tip

func buy_ship(kind):
	if HULLS.keys().find(kind)>Office.level(g):return
	var spec=HULLS[kind]
	if g.s.level<spec[5] or e.fleet.size()>=6 or (spec[5]>=5 and not road.fleet_access):return
	if g.pay(equipment_cost(spec[1])):
		e.fleet.append({"kind":kind,"at":0.,"load":0})
		g.note(spec[0]+" joined your fleet.")
		recompute()

func rig_lesson_requirement(kind):
	match g.s.get("trade_intro",""):
		"shipping","contracts":return "Sign the first contract in Shipping"
		"cart":
			if kind!="small":return "Buy your first donkey cart"
			if not g.power("farmer"):return "Assign a farmer in Hiring"
	return ""

func buy_rig(kind):
	if rig_lesson_requirement(kind):return
	var spec=Routes.RIGS[kind]
	if not g.sites(spec[5]).is_empty() and g.pay(equipment_cost(spec[1])):
		var before=insights.haul
		g.s.vehicles.append({"kind":kind,"partner":-1,"travel":.5})
		recompute()
		if kind=="small" and g.s.get("trade_intro","")=="cart":
			g.s.first_sale_cart=equipment_cost(spec[1])
			g.s.trade_intro="cart_bought"
			if g.get("ui"):g.ui.scroll.scroll_vertical=0
		g.note("%s • home route %d → %d crates/week"%[spec[0],floori(before),floori(insights.haul)])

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
	rig.erase("last_load")
	rig.travel=.5 if dest<0 else 0.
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
	if g.get("ui") and g.s.get("trade_intro","")=="services":g.ui.coach.supplied(g,key)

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

func drive_hours(rig,worker):
	var h=road.hours(rig,int(worker.skills.get("farmer",worker.level)))
	if Founder.owned(g.s,17) and rig.kind in ["small","large"]:h*=.8
	return h

func new_route(kind,benchmark=false):
	var workers=g.workers("farmer")
	var used=driver_ids().size()
	if used>=workers.size() and not benchmark:return {"hours":INF,"capacity":0.,"driver":-1}
	var w=workers[used] if used<workers.size() else {"level":2,"skills":{}}
	var h=drive_hours({"kind":kind,"partner":-1},w)
	return {"hours":h,"capacity":24.*Routes.RIGS[kind][2]/h,"driver":used}

func grove_output():
	return 44 if Perks.has(g.s,"farmer") else 40

func recompute():
	road.sync(g)
	# Established management estates start with mature groves. A newly
	# planted block gets the town's full 1,440-minute growing cycle.
	if not e.has("blooms"):e.blooms={}
	for id in e.blooms.keys():
		if not road.groves.has(id):e.blooms.erase(id)
	for id in road.groves:
		if e.blooms.has(id):continue
		var first=road.groves[id].first
		e.blooms[id]=first if first!=null and first>g.now() else g.now()+BLOOM_HOURS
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
			hours=drive_hours(rig,w)
			if not is_inf(hours):drivers+=1
		var throughput=24.*Routes.RIGS[rig.kind][2]/hours
		if rig.partner<0:capacity+=throughput
		route_data.append({"hours":hours,"capacity":throughput,"driver":drivers-1 if not is_inf(hours) else -1})
	var trees=0
	for n in road.crop.values():trees+=n
	var factor=g.s.bonus*(1.+.1*g.sites("irrigation").size()+.05*g.sites("fertilizer").size())
	if Founder.owned(g.s,13):factor*=1.+minf(.2,.002*trees)
	if Founder.owned(g.s,27):factor*=1.15
	factor*=grove_output()/40.
	var possible=(trees+road.disconnected)*4.*factor
	var base=workers.size()*65+farmers*15
	var pick_factor=factor/(1.+road.farm_distance/250.)
	var farm=base*pick_factor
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
		# Shipping frees space for the next batch. Voyage durations
		# use the same quarter-hour ticks as the dispatch loop.
		if not is_inf(duration):
			var hold=spec[2]
			vessels+=hold*24./(ceilf(duration*4.)*.25)
	if not road.docks:vessels=0.
	var limit=minf(minf(trees*4.*factor,farm),packing)

	var throughput=minf(minf(limit,capacity),minf(matched,vessels))
	var blocked=e.reserve>=road.storage or (stock(e)>=road.storage and not unmet.keys().any(func(f):return unmet[f]>0 and stock(e,f)>0))
	if blocked or e.get("arrears",0)>0:throughput=0.
	var hint="All stages cover the weekly crop."
	if e.get("arrears",0)>0:hint="Dispatch suspended. Settle fleet costs to resume deliveries."
	elif possible<=0:hint="Plant a ten-tree block in Build."
	elif not road.docks:hint="Build or repair a dock to dispatch ships."
	elif road.pack==0:hint="Build or repair a packing house."
	elif road.disconnected:hint="%d trees cannot reach packing. Connect a bridge or add packing on their bank."%road.disconnected
	elif road.storage==0:hint="Build or repair a warehouse."
	elif e.reserve>=road.storage:hint="The reserve fills storage. Expand warehouse capacity."
	elif blocked:hint="Storage full. Sell to Hale in Materials or sign a buyer for stored fruit."
	elif farm<=throughput and farm<possible:hint="More farmers or shorter walks to packing would lift output."
	elif packing<=throughput and packing<possible:hint="Add packing capacity near the grove."
	elif capacity<=0.:hint="Buy a cart in Operations → Vehicles and assign a farmer to drive it. Picking continues until storage fills."
	elif capacity<=throughput and capacity<possible:hint="Check cart drivers, road quality and distance to the dock."
	elif stock(e)>=road.storage:hint="No free storage. Dispatch fruit or expand the warehouse."
	elif demand<possible and demand<=vessels:hint="Open orders cover only %d crates. Review contracts or sell to Hale."%demand
	elif matched<possible and matched<=vessels:hint="Some varieties lack buyers. Match the crop mix to signed orders."
	elif vessels<possible:hint="Fleet capacity is below harvest. Check routes and available ships."
	insights={"trees":trees+road.disconnected,"reachable":trees,"possible":possible,"farm":farm,"pack":packing,"haul":capacity,
		"base":base,"pick_factor":pick_factor,"crop":trees*4.*factor,
		"rate":limit,"demand":demand,"vessels":vessels,"efficiency":floori(100.*throughput/maxf(1.,possible)+.000001),"hint":hint}
	# A petition can be met in planning, exactly one week before a harvest.
	# Include that boundary even when stats have already rolled forward.
	var expires=g.town.desk.get("petition_boost",-1.) if g.get("town") else -1.
	if expires>=g.now():
		var normal=g.s.bonus-(.1 if expires>g.now() else 0.)
		var raw=minf(trees*4.*factor,farm)/g.s.bonus
		insights.petition_until=expires
		insights.normal_rate=minf(packing,raw*normal)
		insights.petition_rate=minf(packing,raw*(normal+.1))
	refresh_in=1.

func summary():
	return {"stock":stock(e),"capacity":road.storage,"picked":e.today.picked,"shipped":e.today.sent,"efficiency":insights.efficiency,"hint":insights.hint,"revenue":g.s.revenue,"expenses":g.s.expenses}

func tick(hours):
	refresh_in-=hours
	if refresh_in<=0:recompute()
	step(e,g.s.vehicles,g.s.villages,g.now(),hours,true)

func frame(dt):
	visuals.animate(self,dt)
	# Only simulation work changes stock. Travel animations have a separate clock.
	var minute=floori((g.now()+g.carry)*60.)
	if next_display!=minute+1:
		next_display=minute+1
		update_stores()

# Fixed in-game harvest dates survive changes to staffing, time scale and view.
func update_stores():
	if not g.land.get("structures"):return
	var left=stored(e)
	var full=stock(e)>=road.storage
	for b in g.s.buildings:
		if b.hp<=0 or b.progress<1 or b.kind not in ["farm","warehouse","small_warehouse","cold","depot"]:continue
		if not g.land.structures.has(b.id):continue
		var model=g.land.structures[b.id].node
		if b.kind!="farm":
			var cargo=model.get_node_or_null("Inventory")
			if not cargo:continue
			var capacity=STORE_CAPACITY[b.kind]
			var stored=mini(left,capacity)
			left-=stored
			var visible_cases=ceili(float(stored)*cargo.get_child_count()/capacity)
			if cargo.get_meta("cases",-1)!=visible_cases:
				cargo.set_meta("cases",visible_cases)
				for i in cargo.get_child_count():cargo.get_child(i).visible=i<visible_cases
			continue
		var timer=model.get_node_or_null("Bloom")
		if not timer:continue
		var id=road.grove_key(b)
		if not e.blooms.has(id) or not road.groves.has(id):
			timer.text="No packing route"
			continue
		var label="Harvest   •   Week %d"%(1+floori(e.blooms[id]/24.))
		if not road.groves[id].connected:label+="   •   No packing route"
		elif road.storage==0:label+="   •   Needs warehouse"
		elif full:label+="   •   Storage full"
		elif e.get("arrears",0)>0:label+="   •   Upkeep overdue"
		elif insights.rate<=0.:label+="   •   Harvest paused"
		if timer.text!=label:timer.text=label

func harvest(book,now):
	var rate=insights.rate
	if insights.has("petition_until"):
		var expires=insights.petition_until
		rate=insights.petition_rate if now>expires-24. and now<=expires else insights.normal_rate
	for id in book.blooms:
		if book.blooms[id]>now:continue
		book.blooms[id]+=BLOOM_HOURS*(1+floori((now-book.blooms[id])/BLOOM_HOURS))
		if book.get("arrears",0)>0 or not road.groves.has(id) or not road.groves[id].connected:continue
		var kind=road.groves[id].fruit
		var expected=float(book.phase.get(kind,0.))+rate*10./insights.reachable
		var n=mini(maxi(0,road.storage-stock(book)),floori(expected))
		book.phase[kind]=expected-floorf(expected)
		book.today.blocked=book.today.get("blocked",0)+floori(expected)-n
		book.picked+=n
		put(book,n,kind,now,"picked")

func panel(ui,key):
	recompute()
	view.draw(self,ui,key)

func charge(n):
	if n<=0:return
	if g.pay(n):return
	e.arrears=int(e.get("arrears",0))+n

func shelf_life(add_cold=false):
	var hours=72 if road.chill==0 and not add_cold else (144 if Founder.owned(g.s,11) else 96)
	return hours+(24 if Founder.owned(g.s,29) else 0)

# Midnight local sales and partner deliveries precede dispatch. The new
# journal must open before either so yesterday's close stays unchanged.
func open_day(book,day,live):
	if day<=book.day or book.get("opened",-1)==day:return
	if live:
		if not book.has("daily_flow"):book.daily_flow=[]
		book.daily_flow.append({"day":book.day+1,"packed":book.today.picked,"sent":book.today.sent})
		if book.daily_flow.size()>7:book.daily_flow.pop_front()
	book.opened=day
	book.today=opening(stock(book))
	book.today.docked=staged(book)

func combine_receipt(total,r):
	if total.order!=r.order or total.at!=r.at:return
	for key in ["crates","gross","shares","net"]:total[key]+=r[key]
	total.remaining=r.remaining

func step(book,vehicles,villages,now,dt,live,planned_cart=null,receipts=null):
	# In a forecast an auction win cannot use cargo before next week's opening.
	if book.has("awards_at") and now>=book.awards_at:
		book.signed.append_array(book.awards)
		book.erase("awards_at")
		book.erase("awards")
	var day=floori(now/24.)
	if day>book.day:
		open_day(book,day,live)
		if not live and g.get("town") and g.town.desk.get("shops",false):
			var plan=g.town.market_plan(book,now,book.get("loose"))
			if plan.crates:book.today.used+=remove(book,plan.crates,"",false,now-shelf_life())
			book.loose=plan.remaining
			var cents=book.get("till",g.town.desk.get("till",0))+plan.cents
			if cents>=100:book.today.shops=floori(cents/100.)
			book.till=int(cents)%100
	# Council ticks before the economy in the campaign. Forecast only into
	# the cloned villages and lots, never the live council's stock.
	if not live and g.get("council")!=null and g.council.has_method("forecast_step"):
		var available=maxi(0,road.storage-book.today.close)
		var bonus=g.council.forecast_step(villages,dt,now,available)
		put(book,bonus,"Gros Michel",now,"added")
	if day>book.day:
		book.day=day
		for rig in vehicles:
			rig.moved_today=0
			rig.spaces_today=0
		if live:
			charge(bill())
			if e.get("arrears",0)>0:g.note("Fleet suspended • see unpaid upkeep in Shipping.")
	if live and e.get("offers_day",-1)<day:offers()
	if live and e.get("arrears",0)>0 and g.pay(e.arrears):e.arrears=0
	var today=book.today
	var spoil=shelf_life()
	while book.lots and book.lots[0].born+spoil<=now:
		var bad=book.lots.pop_front().n
		today.rotted+=bad
		today.close-=bad
		book.lost+=bad
	for index in book.fleet.size():
		var boat=book.fleet[index]
		if boat.load<=0 or boat.at>now:continue
		for o in book.signed:
			if o.id!=boat.order:continue
			o.delivered+=boat.load
			var gross=roundi(o.price*o.delivered)-roundi(o.price*(o.delivered-boat.load))
			var cut=roundi(roundi(o.price*o.delivered)*shares()*.01)-roundi(roundi(o.price*(o.delivered-boat.load))*shares()*.01)
			o.paid_net=o.get("paid_net",0)+gross-cut
			today.paid+=gross-cut
			today.partner=today.get("partner",0)+cut
			if receipts!=null or (live and (not g.s.sales or book.get("first_receipt",{}).get("at",-1)==now)):
				var receipt={"boat":index,"departure":boat.start,"kind":boat.kind,"port":o.city,"crates":boat.load,"gross":gross,"shares":cut,"net":gross-cut,
					"remaining":o.n-o.delivered,"order":o.id,"at":now,"hours":now-g.now()}
				if not live:receipts.append(receipt)
				elif not book.has("first_receipt"):book.first_receipt=receipt
				else:combine_receipt(book.first_receipt,receipt)
			if live:
				g.reward("cash",gross)
				g.s.sales+=gross
				charge(cut)
				g.note("%s return • %d crates • +$%d net"%[o.city,boat.load,gross-cut])
				if o.delivered==o.n:
					g.s.orders+=1
					g.earn(5)
			break
		boat.load=0
	for o in book.signed.duplicate():
		if o.delivered==o.n:book.signed.erase(o)
		elif o.due<=now:
			today.short=today.get("short",0)+o.n-o.delivered
			var fee=ceili((o.n-o.delivered)*o.price*.1)
			today.fees=today.get("fees",0)+fee
			book.signed.erase(o)
			if staged(book):release_loads(book,now)
			if live:
				book.missed_order=true
				charge(fee)
				g.note("%s • %d short at deadline, $%d penalty"%[o.city,o.n-o.delivered,fee])
	if live and not book.signed and not g.s.sales and g.s.get("trade_intro","") in ["cart","cart_bought"]:
		g.s.trade_intro="contracts"
		g.s.retry_sale=true
		g.note("Order expired   •   Choose a new buyer in Shipping.")
	book.today.docked=staged(book)
	if book.get("arrears",0)>0:
		harvest(book,now)
		return
	for i in vehicles.size():
		var v=vehicles[i]
		if v.partner>=0 and not villages[int(v.partner)].partner:
			v.travel=0.
			continue
		var cycle=route_data[i].hours if i<route_data.size() else planned_cart.hours
		if is_inf(cycle):continue
		if v.partner<0 and not needs_cart(book,now):
			# Finish the return leg, then wait at the warehouse for a buyer.
			v.travel=minf(.5,v.travel+dt/cycle)
			continue
		v.travel+=dt/cycle
		if v.travel>=1:
			v.travel-=1.
			if v.partner>=0:
				var farm=villages[int(v.partner)]
				var n=mini(maxi(0,road.storage-today.close),mini(Routes.RIGS[v.kind][2],farm.stock))
				farm.stock-=n
				put(book,n,"Gros Michel",now,"received")
				v.last_load=n
			else:
				v.last_load=load_cart(book,Routes.RIGS[v.kind][2],now)
			v.moved_today=v.get("moved_today",0)+v.last_load
			v.spaces_today=v.get("spaces_today",0)+Routes.RIGS[v.kind][2]
	harvest(book,now)
	if not road.docks:return
	if book.has("loading_history"):track_loads(book,now)
	if book.has("probe") and now<=book.cutoff:
		for order in planned(book):
			if order.id!=book.target:continue
			var room=dock_capacity(book,now,order)
			if room:
				var probe=book.probe
				probe.space=maxi(probe.get("space",0),room)
				probe.loaded=maxi(probe.get("loaded",0),staged(book,order.fruit))
				probe.supply=maxi(probe.get("supply",0),stock(book,order.fruit))
			break
	for o in planned(book):
		var left=int(o.n-o.sent)
		if left<=0 or staged(book,o.fruit)<left:continue
		var group=convoy(book.fleet,o,now)
		var time=duration(book.fleet,group,o)
		if now+time>o.due:continue
		remove(book,left,o.fruit,true)
		for cargo in group:
			var boat=book.fleet[cargo[0]]
			boat.order=o.id
			boat.city=o.city
			boat.start=now
			boat.at=now+time
			boat.load=cargo[1]
		o.sent+=left
		if staged(book):release_loads(book,now)
		book.shipped+=left
		today.sent+=left
		if o.get("hypothetical",false):today.bid_sent=today.get("bid_sent",0)+left
		today.docked=staged(book)

# Include a first cart only in an explicitly marked pre-purchase quote.
func inspect(offer):
	recompute()
	preview=quote(offer,tutorial_cart())

func tutorial_cart():
	return g.s.vehicles.is_empty() and g.s.get("trade_intro","") in ["contracts","shipping"]

func award_time():
	return (floori(g.now()/24.)+1)*24.

func forecast_awards(book,orders):
	book.awards_at=award_time()
	book.awards=[]
	for o in orders:
		book.awards.append(Market.contract(o,o.bid_cents if o.bid_cents else Market.ceiling(o),book.awards_at))
		book.awards.back().hypothetical=true

func forecast_copy(extra_ship):
	var book=e.duplicate(true)
	if extra_ship:book.fleet.append({"kind":extra_ship,"at":0.,"load":0})
	return book

func quote(offer,with_cart=false,extra_ship="",purchase=0):
	var book=forecast_copy(extra_ship)
	if purchase:put(book,purchase,"Gros Michel",g.now(),"added")
	var vehicles=g.s.vehicles.duplicate(true)
	var villages=g.s.villages.duplicate(true)
	var proposed=null
	if with_cart and vehicles.is_empty() and g.sites("stable") and g.s.cash>=equipment_cost(Routes.RIGS.small[1]):
		var route_info=new_route("small")
		if is_finite(route_info.hours):
			proposed=route_info
			vehicles.append({"kind":"small","partner":-1,"travel":.5})
	var existing=book.signed.filter(func(o):return o.id==offer.id)
	var reserved={}
	if not existing and book.signed:
		# Compare to exactly the same fleet and cart plan without this buyer.
		var trips=[]
		if proposed==null and not purchase and not extra_ship:
			next_payment()
			trips=cached_trips
		else:
			var base=book.duplicate(true)
			var base_routes=vehicles.duplicate(true)
			var towns=villages.duplicate(true)
			var at=g.now()
			while base.signed:
				at+=.25
				step(base,base_routes,towns,at,.25,false,proposed,trips)
		for trip in trips:reserved[trip.order]=floori(trip.departure/24.)+1
	var auction=offer.has("bid_cents")
	var job=existing.front() if existing else offer.duplicate()
	# Retain all other commitments, even after dispatch retires them.
	var commitments=book.signed.filter(func(o):return o.id!=offer.id)
	if auction:
		forecast_awards(book,[offer])
		job=book.awards.front()
	elif not existing:
		job.price=price(job)
		job.due=g.now()+job.window
		book.signed.append(job)
	var clock=g.now()
	var receipts=[]
	# Only a failed sailing needs the loading trace. Keep it on this copy.
	var measure={}
	book.probe=measure
	book.target=job.id
	book.cutoff=job.due-duration(book.fleet,convoy(book.fleet,job),job)
	var finished=job.due
	while book.signed or book.has("awards"):
		clock+=.25
		step(book,vehicles,villages,clock,.25,false,proposed,receipts)
		if job.delivered==job.n:finished=minf(finished,clock)
	var other_short=0
	# Only charge the candidate for missed voyages it actually displaced.
	# A shortage for another variety may already have no route to payment.
	for order in commitments:
		if existing or reserved.has(order.id):other_short+=order.n-order.delivered
	var delay=""
	var first={}
	var net=0
	for receipt in receipts:
		if reserved.has(receipt.order):
			var week=floori(receipt.departure/24.)+1
			var planned=reserved[receipt.order]
			if week>planned:
				delay="Would delay signed order #%d from Week %d to Week %d."%[receipt.order,planned,week]
		if receipt.order!=job.id:continue
		if not first:first=receipt
		net+=receipt.net
	return {"probe":measure,"cart":proposed!=null,"id":job.id,"tested":g.now(),"sent":job.sent,"landed":job.delivered,
		"voyages":receipts.filter(func(r):return r.order==job.id),"first":first,"net":net,"hours":finished-g.now(),"other_short":other_short,"delay":delay}

# Staff and shop toggles can divert fruit from a signed buyer while paused.
func local_market_stamp():
	if not g.get("town") or not g.town.desk.get("shops",false):return 0
	return hash([g.town.desk.get("open_fruit",[]),g.town.desk.get("till",0),g.population(),
		g.workers("salesperson").map(func(w):return [w.level,w.get("focus","shipping")])])

# The HUD can ask every frame. Re-run dispatch only when the forecast inputs
# change, including a signature, driver change or a purchase while paused.
var cached_trips=[]
var loading=[]

# Select the next forecast departure per idle hull. If the order cannot
# depart, keep a red warning on an eligible ship until the problem clears.
func loading_plan():
	if not e.signed:return []
	next_payment()
	return loading

# The dispatch forecast records changes at the pier before removing cargo.
# This lets each ship report its own fill time even in a shared sailing.
func track_loads(book,now):
	var allocated={}
	for o in book.signed:
		if o.sent>=o.n:continue
		var ready=clampi(staged(book,o.fruit)-allocated.get(o.fruit,0),0,o.n-o.sent)
		allocated[o.fruit]=allocated.get(o.fruit,0)+ready
		if not book.loading_history.has(o.id):book.loading_history[o.id]=[]
		var history=book.loading_history[o.id]
		if not history or history.back()[1]!=ready:history.append([now,ready])

func forecast_loading(history):
	var allocated={}
	var booked={}
	var plans=[]
	for o in e.signed:
		if o.sent>=o.n:continue
		var group=[]
		var depart=INF
		for trip in cached_trips:
			if trip.order==o.id and trip.departure>g.now():
				group.append([trip.boat,trip.crates])
				depart=trip.departure-g.now()
		if not group:group=convoy(e.fleet,o)
		var cutoff=o.due-duration(e.fleet,group,o)-g.now()
		var ready=maxi(0,staged(e,o.fruit)-allocated.get(o.fruit,0))
		allocated[o.fruit]=allocated.get(o.fruit,0)+o.n-o.sent
		var target=0
		for cargo in group:
			target+=cargo[1]
			var load=mini(ready,cargo[1])
			ready-=load
			var index=cargo[0]
			if e.fleet[index].load or (booked.has(index) and booked[index].leaves<=depart):continue
			var full=0. if load==cargo[1] else INF
			for event in history.get(o.id,[]):
				if event[1]<target:full=INF
				elif is_inf(full):full=event[0]-g.now()
			if is_inf(full) and is_finite(depart):full=depart
			booked[index]={"boat":index,"order":o.id,"city":o.city,"loaded":load,"need":cargo[1],
				"full":full,"leaves":depart,"cutoff":cutoff,"good":is_finite(depart) and depart<=cutoff}
	for item in booked.values():plans.append(item)
	return plans

func next_payment():
	if not e.signed:return {}
	var stamp=hash([g.now(),e,g.s.vehicles,g.s.villages,route_data,insights,road.signature,shares(),shelf_life(),local_market_stamp()])
	if stamp==payment_stamp:return payment
	payment_stamp=stamp
	payment={}
	var history={}
	cached_trips=itinerary(false,"",history) if insights.haul or staged(e) or e.fleet.any(func(b):return b.load>0) else []
	loading=forecast_loading(history)
	if cached_trips:
		payment=cached_trips.front().duplicate()
		for i in range(1,cached_trips.size()):combine_receipt(payment,cached_trips[i])
	return payment

# A single dispatch run across all signed buyers prevents two contracts
# being forecast on the same ship at the same time.
func itinerary(first_only=false,extra_ship="",history=null):
	if not e.signed:return []
	var book=forecast_copy(extra_ship)
	if history!=null:book.loading_history=history
	var vehicles=g.s.vehicles.duplicate(true)
	var villages=g.s.villages.duplicate(true)
	var clock=g.now()
	var receipts=[]
	while book.signed and (not first_only or not receipts):
		clock+=.25
		step(book,vehicles,villages,clock,.25,false,null,receipts)
	return receipts

func project(days=2,extra_ship="",include_bids=false,calendar=false):
	var copy=forecast_copy(extra_ship)
	if include_bids:forecast_awards(copy,Market.entries(e))
	var orders=copy.signed+copy.get("awards",[]) if calendar else []
	var vehicles=g.s.vehicles.duplicate(true)
	var villages=g.s.villages.duplicate(true)
	var clock=g.now()
	var day=floori(clock/24.)
	copy.today.docked=staged(copy)
	var totals=[copy.today]
	var end=(day+days)*24.
	while clock<end-.0001:
		var dt=minf(.25,end-clock)
		clock+=dt
		if clock>=end:break
		step(copy,vehicles,villages,clock,dt,false)
		if copy.day==day+totals.size():totals.append(copy.today)
	# The accounts charge a fee at the payment deadline. The shipment
	# calendar needs to show the missing load on the last safe sailing.
	for o in orders:
		if o.sent>=o.n:continue
		var travel=duration(copy.fleet,convoy(copy.fleet,o),o)
		var week=maxi(0,floori(last_sailing(o,o.due,travel)/24.)-day)
		if week<totals.size():
			var key="bid_short" if o.get("hypothetical",false) else "sailing_short"
			totals[week][key]=totals[week].get(key,0)+o.n-o.sent
	return totals

# Simulate every awarded order together through the final payment deadline.
# Include harm to signed orders. Orders finishing this week free slots first.
func bid_outlook(orders):
	var book=forecast_copy("")
	forecast_awards(book,orders)
	var vehicles=g.s.vehicles.duplicate(true)
	var villages=g.s.villages.duplicate(true)
	var clock=g.now()
	var all=book.signed+book.awards
	var over=0
	while book.signed or book.has("awards"):
		clock+=.25
		step(book,vehicles,villages,clock,.25,false)
		if clock==award_time():over=maxi(0,outstanding(book).size()-slots(book))
	var short=0
	var late=[]
	for order in all:
		if order.n>order.delivered:
			short+=order.n-order.delivered
			late.append("#%d"%order.id)
	return {"short":short,"late":", ".join(late),"over":over}
