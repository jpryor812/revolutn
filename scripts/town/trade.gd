extends RefCounted
## Contracts, sailings and rot. A crate starts ageing the minute it's cut. Crates taken to the
## dock wait on the pier until the fleet sails at 10 am, starting with the priority contract. Trips
## take whole days, so boats leave at 10 am and land (and pay) at 10 am.
## They count towards it only if they land in that city before they turn and before the
## deadline. A contract met in full pays its price for every crate landed; a missed one pays a
## quarter. With nothing loading, the captain buys a few crates for his galley at $2.
## Numbers live in data/trade.json.

const DATA_PATH := "res://data/trade.json"
static var _data := {}

signal changed
signal news(kind: String, info: Dictionary)   ## offer, accepted, sailed, landed, paid, failed, rotted, upgrade

var _town: WeakRef               ## the Town owns this; a weak link back so neither keeps the other alive
var town: RefCounted:
	get: return _town.get_ref() if _town else null
var rep := 0
var offers: Array = []        ## {id, port, city, buyer, crates, price, hours, due, note, expires}
var contracts: Array = []     ## the same plus {landed, late, state: open|done|failed, paid}
var voyages: Array = []       ## {contract, city, sail, arrive, good, bad}
var loading := 0              ## contract id the pier is loading for; 0 = none
var owned := {}
var spot_today := 0
var history: Array = []       ## closed contracts, newest last
var _next_id := 1
var _sailed_day := 0
var _offered_day := 0
var _rng := RandomNumberGenerator.new()

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data

func _init(owner_town: RefCounted = null) -> void:
	_town = weakref(owner_town) if owner_town else null

func reset(seed_value := 1910) -> void:
	rep = 0
	offers = []
	contracts = []
	voyages = []
	loading = 0
	owned = {}
	spot_today = 0
	history = []
	_next_id = 1
	_sailed_day = 0
	_offered_day = 0
	_rng.seed = seed_value

# ---------------------------------------------------------------- time and freshness

## Game minutes since the start of Day 1.
func now() -> float:
	return float(town.day - 1) * 1440.0 + float(town.minute)

func shelf_minutes() -> float:
	var h := float(data().shelf_hours)
	for u in upgrades():
		if owned.has(u.id):
			h += float(u.get("shelf", 0))
	return h * 60.0

## Whole days, at least one: out at 10 am, in at 10 am. `crewed` is left from when shippers sped ships up.
func voyage_minutes(port: Dictionary, _crewed := true, kind := "") -> float:
	var m := float(port.hours) * 60.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage"):
			m *= float(u.voyage)
	if kind=="": kind=default_boat(port)
	m*=float(data().fleet[kind].time)
	return maxf(1.0, roundf(m / 1440.0)) * 1440.0

## How much faster than on land a crate ages in the hold (1 = the same).
func sea_ageing() -> float:
	var f := .5 if town and town.facility("ice_hold") and not owned.has("ice") else 1.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage_age"):
			f *= float(u.voyage_age)
	return f

func hold_size(kind:="") -> int:
	if kind=="": kind="coaster" if town and "coaster" in fleet() else "schooner"
	var n:int = (3*town.perk("port") if town else 0)+int(data().fleet[kind].hold)+(4*town.specialist("Engineer") if town else 0)
	for u in upgrades():
		if owned.has(u.id):
			n += int(u.get("hold", 0))
	return n

const MAX_BOATS := 6
const CLASSES := ["schooner","coaster","freighter","liner"]

func fleet() -> Array:
	return town.civic.get("fleet",["schooner"]) if town else ["schooner"]

# Per-hull overrides apply only to the next sailing. String keys survive JSON saves.
func orders_for(i:int) -> Dictionary:
	return town.civic.get("manifest",{}).get(str(i),{})

func assign_load(i:int,id:int,amount:int=0,express:=false) -> void:
	if i<0 or i>=boats(): return
	if not town.civic.has("manifest"): town.civic.manifest={}
	if id==0: town.civic.manifest.erase(str(i))
	else:
		var kind:String=fleet()[i]
		var o:=contract(id)
		if id>0 and (o.get("state","")!="open" or (kind=="schooner" and tier(o.port)>0)): return
		var fast:=express and id>0 and kind=="coaster" and voyage_minutes(port(o.port),true,kind)>1440.
		town.civic.manifest[str(i)]={"id":id,"amount":clampi(amount,0,hold_size(kind)),"fast":fast}
		if id>0 and loading==0: loading=id
	changed.emit()

func docked_until(i:int) -> float:
	return float(town.civic.get("layup",{}).get(str(i),0))

func in_service(i:int,at:float) -> bool:
	return docked_until(i)<=at

func afloat(i:int,at:float) -> bool:
	return voyages.any(func(v):return int(v.get("hull",-1))==i and float(v.arrive)>at)

func toggle_layup(i:int) -> void:
	if i<0 or i>=boats() or afloat(i,now()): return
	if not town.civic.has("layup"): town.civic.layup={}
	var wake:=docked_until(i)
	if wake<1e9 and wake>now(): return
	town.civic.layup[str(i)]=1e10 if wake<=now() else now()+1440.
	assign_load(i,0)

func hull_cost(i:int,at:float) -> int:
	if i==0 and town.civic.get("free_starter",false) and contracts.is_empty(): return 0
	var steam:bool=fleet()[i]=="coaster"
	if not in_service(i,at): return 2 if steam else 1
	return 6 if steam else 4

func daily_cost(at:float) -> int:
	var cost:=0
	for i in boats(): cost+=hull_cost(i,at)
	return cost

func fleet_bill(amount:int,label:String) -> void:
	var due:=amount+int(town.civic.get("fleet_due",0))
	var paid:=clampi(town.money,0,due)
	town.civic.fleet_due=due-paid
	if paid: town.book(-paid,"fleet_cost",label)

func charge_fleet() -> void:
	if town.civic.get("fleet_paid",0)==town.day: return
	town.civic.fleet_paid=town.day
	var cost:=daily_cost(now())
	fleet_bill(cost,"Fleet • maintenance and crew")

func boats() -> int:
	return fleet().size()

func prestige() -> int:
	var points=0
	for kind in fleet(): points+=int(data().fleet[kind].prestige)
	return points

func tier(id:String) -> int:
	match id:
		"new_orleans","houston": return 1
		"new_york","boston": return 2
		"liverpool": return 3
	return 0

func default_boat(p:Dictionary) -> String:
	return "schooner" if tier(p.id)==0 and "schooner" in fleet() else "coaster"

func requirement(o:Dictionary) -> String:
	var k=tier(o.port)
	if k>1 and o in contracts: return "Coaster • legacy route"
	var need:=int(port(o.port).get("level",1))
	return CLASSES[k].capitalize()+(" or better" if k<3 else "")+("" if need<=sales_level() else " • Salesperson level %d"%need)

func boat_price(kind:="coaster") -> int:
	return ceili(data().fleet[kind].price*(.85 if town and town.perk("shipyard") else 1.)) if boats()<MAX_BOATS and data().fleet.has(kind) else 0

func buy_boat(kind:="coaster") -> void:
	var cost:=boat_price(kind)
	if cost==0 or town.money<cost or not town.wage_ok(cost,"boat"): return
	fleet().append(kind)
	town.book(-cost,"civic",kind.capitalize())
	changed.emit()

func resale(i:int) -> int:
	if i==0 and town.civic.get("free_starter",false): return 0
	return int(data().fleet[fleet()[i]].price)/2

func potential_load(o:Dictionary,hulls:Array) -> int:
	var total=0
	for kind in hulls:
		if kind=="schooner" and tier(o.port)>0: continue
		var last=minf(last_sailing(o),float(o.due)-voyage_minutes(port(o.port),true,kind))
		var nights=maxi(0,1+floori((last-next_sailing())/1440.))
		total+=hold_size(kind)*nights
	return mini(total,still_needed(o))

func sale_problem(i:int) -> String:
	if i<0 or i>=boats() or boats()==1: return "Keep one boat."
	if afloat(i,now()): return "At sea."
	var remaining=fleet().duplicate()
	remaining.remove_at(i)
	var active=open_contracts()
	if active.size()>remaining.size()*2+int(town.civic.get("partners",0)): return "Signed orders need these slots."
	if deadline_overflow(active,remaining)>int(town.civic.get("partners",0)): return "Signed deadlines need this boat."
	for o in active:
		if tier(o.port)>0 and "coaster" not in remaining: return "Keep a coaster for "+o.city
		if potential_load(o,remaining)<potential_load(o,fleet()): return "Keep enough hold space for "+o.city
	var before=capacity_plan()
	var after=capacity_plan({},remaining)
	for o in active:
		if after[o.id].left>before[o.id].left: return "Needed to deliver to "+o.city
	return ""

func sell_boat(i:int) -> void:
	if sale_problem(i)!="": return
	var price=resale(i)
	for field in ["layup","manifest"]:
		var shifted:={}
		for key in town.civic.get(field,{}):
			if int(key)!=i: shifted[str(int(key)-int(int(key)>i))]=town.civic[field][key]
		town.civic[field]=shifted
	for v in voyages:
		if v.get("hull",-1)>i: v.hull-=1
	var kind=fleet().pop_at(i)
	if i==0: town.civic.free_starter=false
	if price: town.book(price,"civic","Sold "+kind)
	changed.emit()

func deadline_overflow(orders:Array,hulls:Array) -> int:
	var days={}
	for o in orders:
		var day=floori(o.due/1440.)
		if not days.has(day): days[day]=[0,0]
		days[day][0]+=1
		if tier(o.port)>0: days[day][1]+=1
	var extra=0
	for counts in days.values():
		extra+=maxi(0,maxi(counts[0]-hulls.size(),counts[1]-hulls.count("coaster")))
	return extra

## Partner villages taking 3%: the ones that have sent you people (competition.gd `welcome`).
func sharing() -> int:
	var partners:=int(town.civic.get("partners",0))
	return mini(partners,int(town.civic.get("sharing",partners)))

func slots() -> int:
	return boats()*2+int(town.civic.get("partners",0))

func berth_problem(o:Dictionary) -> String:
	var orders=open_contracts()
	if orders.size()>=slots(): return "All %d slots full. "%slots()+("Buy another boat or earn a partner." if boats()<MAX_BOATS else "Finish an order or earn a partner.")
	if tier(o.port)>1 or (tier(o.port)==1 and "coaster" not in fleet()) or sales_level()<int(port(o.port).get("level",1)):
		return "Requires "+requirement(o)
	var excess=deadline_overflow(orders+[o],fleet())
	if excess>int(town.civic.get("partners",0)):
		return "Eligible boats booked for Day %d. No flexible slot free."%(floori(o.due/1440.)+1)
	var room:=hold_room(o)
	if room<int(o.crates):
		return "Your boats can carry only %d of these %d crates in time%s. %s"%[room,o.crates," after your signed orders" if not orders.is_empty() else "","Buy another boat or pick a smaller order." if boats()<MAX_BOATS else "Pick a smaller order."]
	return ""

## Crates of a new order the boats could carry by its last sailing, after the orders already
## signed, supposing there were bananas for all of them. Same turns as `manifests`.
func embargo(o:Dictionary,leave:float) -> bool:
	var p:Dictionary=town.civic.get("decree",{})
	return p.get("port","")!="" and p.port==o.get("port","") and int(p.day)==floori(leave/1440.)+1

func tax(day:int)->int:
	var p:Dictionary=town.civic.get("decree",{})
	return 10 if p.get("day",-1)==day and p.port=="" else 0

func hold_room(o:Dictionary) -> int:
	var queue:=open_contracts()
	queue.sort_custom(func(a,b): return last_sailing(a)<last_sailing(b))
	queue.append(o)
	var left:={}
	for c in queue: left[c.id]=int(c.crates) if is_same(c,o) else still_needed(c)
	var sail:=next_sailing()
	while sail<=last_sailing(o)+1.:
		var free:Array=[]
		for i in boats():
			if in_service(i,sail) and not afloat(i,sail): free.append(fleet()[i])
		while not free.is_empty():
			var before:=free.size()
			for c in queue:
				if sail<float(c.get("award_time",0)) or embargo(c,sail) or left[c.id]<=0 or sail>last_sailing(c)+1.: continue
				var kind:="coaster" if tier(c.port)>0 else ("schooner" if "schooner" in free else "coaster")
				if kind not in free: continue
				free.erase(kind)
				left[c.id]=maxi(0,left[c.id]-hold_size(kind))
			if free.size()==before: break
		sail+=1440.
	return int(o.crates)-int(left[o.id])

## Shelf life for one crate: the base, the upgrades, and its variety (scripts/town/lab_tree.gd).
func shelf_for(c: Dictionary) -> float:
	return shelf_minutes() + preload("res://scripts/town/lab_tree.gd").shelf_hours(String(c.get("strain", ""))) * 60.0

func age(c: Dictionary) -> float:
	var elapsed:=now()-float(c.get("born",now()))
	if c.get("at","")=="store":
		elapsed-=maxf(0.,now()-float(c.get("cooled_at",now())))*(1.-town.storage_rate())
	return maxf(0.,elapsed)

# Export eligibility ends before fruit becomes unusable locally. Cooling only
# slows time spent inside storage. At sea each route has a separate arrival test.
func export_age(c:Dictionary) -> float:
	return shelf_for(c)*2./3.

func exportable(c:Dictionary,at:float) -> bool:
	return not c.get("rot",false) and at-float(c.born)<export_age(c)

func stage(c:Dictionary) -> int:
	if rotten(c): return 3
	return clampi(floori(age(c)*3./shelf_for(c)),0,2)

func route_surplus() -> void:
	var policy=town.civic
	if policy.get("process_old",true) and not policy.get("shops",{}).is_empty() and town.count("store")<town.storage_limit() and town.Shops.processing_demand(town)>0:
		for x in town.crates_at("ship"):
			if stage(x)==2 and origin(x)=="port":
				town._move(x,"store",town.VL.STOREHOUSE)
				break
	if not policy.get("sell_extra",true) or spot_today>=int(data().spot.per_day): return
	var stock=town.crates_at("ship").filter(func(x):return not rotten(x) and origin(x)=="port")
	if stock.is_empty(): return
	# Only sell uncommitted fruit. Keep every named variety and protect fresh exports.
	var needed=0
	var protected=[]
	for o in open_contracts():
		if o.get("source","port")!="port": continue
		needed+=still_needed(o)
		if o.get("strain","")!="": protected.append(o.strain)
	if stock.size()<=needed: return
	stock.sort_custom(func(a,b):return a.born<b.born)
	var fruit:Dictionary={}
	for x in stock:
		if x.get("strain","") not in protected:
			fruit=x
			break
	if fruit.is_empty(): return
	town._move(fruit,"sold")
	spot_today+=1
	_sold(1)
	town.book(spot_price(),"sales","Surplus • galley")

func waste(c:Dictionary) -> void:
	var place=c.at
	c.rot=true
	town._move(c,"spoiled")
	news.emit("rotted",{"where":place})


## 1 fresh off the plant, 0 the moment it turns.
func freshness(c: Dictionary) -> float:
	return clampf(1.0 - age(c) / shelf_for(c), 0.0, 1.0)

func rotten(c: Dictionary) -> bool:
	return c.get("rot", false) or age(c) >= shelf_for(c)

## Hours a crate has left, rounded down. Negative once it has turned.
func hours_left(c: Dictionary) -> int:
	return floori((shelf_for(c) - age(c)) / 60.0)

## Would this crate, sailing tonight to `port`, land sound?
func would_land(c: Dictionary, port: Dictionary, sail := -1.0, kind := "", fast:=false) -> bool:
	if c.get("rot",false): return false
	var leave := next_sailing() if sail < 0.0 else sail
	var at_sea := (1440. if fast else voyage_minutes(port,true,kind)) * sea_ageing()
	var elapsed:=age(c)+leave-now() if c.has("at") else leave-float(c.get("born",now()))
	return elapsed<export_age(c) and elapsed+at_sea<maxf(shelf_for(c),5760. if tier(port.id)>1 else 0.)

func next_sailing() -> float:
	var today := float(town.day - 1) * 1440.0 + float(data().sail_hour) * 60.0
	return today if now() < today and _sailed_day != town.day else today + 1440.0

# ---------------------------------------------------------------- ports and offers

func ports() -> Array:
	return data().ports

func port(id: String) -> Dictionary:
	for p in ports():
		if String(p.id) == id:
			return p
	return {}

func upgrades() -> Array:
	return data().upgrades

func upgrade(id: String) -> Dictionary:
	for u in upgrades():
		if String(u.id) == id:
			return u
	return {}

func _offer_from(p: Dictionary, buyer: String, crates: int, price: int, slack_days: float, note := "") -> Dictionary:
	price+=int(town.civic.get("skills",{}).get("Negotiation",0)) if town else 0
	if town and town.specialist("Accountant") > 0: price = ceili(float(price) * (1.0 + 0.1 * town.specialist("Accountant")))
	var c := {"id": _next_id, "port": String(p.id), "city": String(p.city), "buyer": buyer, "crates": crates, "price": price,
		"hours": int(p.hours), "note": note, "expires": now() + float(data().offer_days) * 1440.0}
	# Room for the voyage, plus a day or more to grow and pick.
	c.due = ceilf((now() + voyage_minutes(p, false) + slack_days * 1440.0) / 60.0) * 60.0
	_next_id += 1
	return c

## Your best salesperson's level decides which ports send telegrams (each port has a `level`).
func sales_level() -> int:
	var best := 1
	if town:
		for p in town.with_job("shipper"):
			if not town.sales_active(p): continue
			best = maxi(best, int(town.level(p, "shipper")))
	return best

func open_ports() -> Array:
	var lv := sales_level()
	return ports().filter(func(p): return tier(p.id)<=1 and int(p.get("level", 1)) <= lv)

# ---------------------------------------------------------------- salespeople

## A seller at level 3, and each Negotiator specialist, gets new orders an extra day.
func extra_days() -> int:
	if town == null: return 0
	return (1 if sales_level() >= 3 else 0) + town.specialist("Negotiator")

## What an order pays in full. `bonus` is the percentage your salespeople added, fixed when you sign.
func total(c: Dictionary) -> int:
	return with_bonus(c, int(c.crates))

func with_bonus(c: Dictionary, crates: int) -> int:
	var base := crates * int(c.price)
	var pay=base+roundi(base*bonus(c)/100.)
	if c.get("capped",false):
		pay=mini(pay,crates*fruit_limit(c.strain))
		if fruit_limit(c.strain)<=6: pay=mini(400,pay)
	return pay

func bonus(c: Dictionary) -> int:
	return int(c.get("bonus", 0 if c.has("signed") else (town.sales_bonus() if town else 0)))

## "35 crates × $4 + 8% = $151"
func sum_text(c: Dictionary) -> String:
	var more := bonus(c)
	if c.get("capped",false): return "%d crates • up to $%d each • $%d total"%[c.crates,fruit_limit(c.strain),total(c)]
	return "%d crates × $%d%s = $%d" % [int(c.crates), int(c.price), " + %d%%" % more if more > 0 else "", total(c)]

# ---------------------------------------------------------------- the morning's offers

## The first five days only Havana and Miami write, with orders one schooner can carry.
const EASY_DAYS := 5

func _roll_offers(fresh := -1) -> void:
	offers = offers.filter(func(o): return float(o.expires) > now())
	var new_ones:int = town.day if fresh < 0 else fresh
	for u in upgrades():
		if owned.has(u.id):
			new_ones += int(u.get("offers", 0))
	var open: Array = open_ports()
	if open.is_empty(): return
	var easy: Array = open.filter(func(p): return tier(p.id) == 0)
	var start: bool = town.day <= EASY_DAYS
	for index in new_ones:
		# Every morning at least two (a third of a long list) are level 1 orders your boats have room for.
		var simple: bool = start or index < maxi(2, ceili(new_ones / 3.0))
		var from: Array = easy if simple else open
		var p: Dictionary = from[_rng.randi() % from.size()]
		var buyers: Array = p.buyers
		# 20–100 crates to start; every completed order lifts the floor by 5 and the ceiling by 15.
		var span := size_range()
		var size := _rng.randi_range(span.x, span.y)
		var price := _rng.randi_range(int(p.price[0]), int(p.price[1]))
		# Ship within 1–2 days (one more for a big order); paid when the fruit lands.
		var ship_by: int = (town.day if town else 1) + _rng.randi_range(1, 2) + (1 if size > (span.x + span.y) / 2 else 0)
		var fresh_offer := _offer_from(p, String(buyers[_rng.randi() % buyers.size()]), size, price, 0.0)
		set_ship_by(fresh_offer, ship_by + extra_days())
		if index>=2 and index%3==2:
			var fruit=town.civic.get("varieties",[]).filter(func(v):return v!="Gros Michel")
			if not fruit.is_empty():
				var kind=fruit[_rng.randi()%fruit.size()]
				var limit=fruit_limit(kind)
				fresh_offer.strain=kind
				fresh_offer.capped=true
				fresh_offer.price=mini(limit,fresh_offer.price+preload("res://scripts/town/lab_tree.gd").price(kind)+town.specialist("Chef")*int(limit>=16)*3)
				fresh_offer.crates=mini(size,90)
		if simple: _fit(fresh_offer, 1 if index == 0 else (2 if start else 4))
		if fresh_offer.get("capped",false):
			fresh_offer.crates=mini(fresh_offer.crates,400/int(fresh_offer.price) if fruit_limit(fresh_offer.strain)<=6 else 90)
		offers.append(fresh_offer)
		news.emit("offer", fresh_offer)
	news.emit("board",{"count":new_ones})
	changed.emit()

## Cuts an order to what your boats have left after everything you've signed: half of that room or
## more, with a deadline within `days`. The first order of the morning is always a quick one, for the
## next sailing with a boat free, so there's money coming in while the big orders fill up.
const FIT_DAYS := 4
func _fit(o: Dictionary, days: int) -> void:
	var first := floori(next_sailing() / 1440.0) + 1
	var turn := _rng.randi() % days
	for k in FIT_DAYS:
		set_ship_by(o, first + (k if k >= days else (turn + k) % days))
		if deadline_overflow(open_contracts() + [o], fleet()) > int(town.civic.get("partners", 0)): continue
		o.crates = size_range().y
		var room := hold_room(o)
		if room < 6: continue
		o.crates = _rng.randi_range(maxi(6, room / 2), room)
		return
	# Every boat is spoken for: something for when one comes free.
	set_ship_by(o, first + FIT_DAYS - 1)
	o.crates = _rng.randi_range(8, hold_size("schooner") * 2)

## Crates a new order can ask for: 20–100, +5 / +15 for each regular order completed.
func size_range() -> Vector2i:
	var n := contracts.filter(func(c): return c.get("state", "") == "done" and not c.get("starter", false)).size()
	return Vector2i(20 + 5 * n, 100 + 15 * n)

## "Ship by day N": the crates must leave on that day's sailing. The buyer pays when they land,
## so the pay day follows from the port's distance.
func set_ship_by(c: Dictionary, day: int) -> void:
	var sail := float(day - 1) * 1440.0 + float(data().sail_hour) * 60.0
	c.ship_by = day
	c.due = sail + voyage_minutes(port(String(c.port)), false) + 360.0   # six hours' grace at the far end
	c.expires = minf(float(c.expires), sail)

## The day the money arrives if the last crate goes on the ship-by sailing.
func pay_day(c: Dictionary) -> int:
	var sail := float(int(c.get("ship_by", 1)) - 1) * 1440.0 + float(data().sail_hour) * 60.0
	return int((sail + voyage_minutes(port(String(c.port)))) / 1440.0) + 1

## "Ships Day 2 (10 am)   •   Paid Day 3". With a plan (capacity_plan) that works out, these are the days
## the crates will really go and the money really comes, as in the table under it and in the Ledger. The
## buyer's deadline is added only when it's later. Without one: "Ship by Day 3 (10 am)   •   Paid Day 4".
func terms(c: Dictionary, plan := {}) -> String:
	if plan.get("reason", "-") == "" and float(plan.get("eta", 0)) > 0.0:
		var days: Array = plan.ships.keys().map(func(sail): return floori(float(sail) / 1440.0) + 1)
		days.sort()
		var paid := floori(float(plan.eta) / 1440.0) + 1
		var out := "At sea" if days.is_empty() else "Ships Day %d%s (10 am)" % [days[0], "–%d" % days[-1] if days[-1] > days[0] else ""]
		out += "   •   Paid Day %d" % paid
		if not days.is_empty() and c.has("ship_by") and int(c.ship_by) > int(days[-1]): out += "   •   Deadline: 10 am ship on Day %d" % int(c.ship_by)
		return out
	if not c.has("ship_by"): return "Due " + preload("res://scripts/ui/paper.gd").when(float(c.due))
	return "Ship by Day %d (10 am)   •   Paid Day %d" % [int(c.ship_by), pay_day(c)]

## A standing order waits on the board: its days only start counting when you sign.
const STANDING_DAYS := 6
func standing_dates(c: Dictionary) -> void:
	set_ship_by(c, floori(next_sailing() / 1440.0) + STANDING_DAYS)
	c.expires = now() + 60.0 * 1440.0

## An order for one variety only, at a better price. `standing`: for one you haven't bred yet.
static func fruit_limit(fruit:String) -> int:
	var row=preload("res://scripts/town/lab_tree.gd").VARIETIES.get(fruit,{}).get("row",0)
	return [5,6,11,16,24][row]

func variety_offer(strain: String, crates: int, price: int, standing: bool) -> Dictionary:
	var p: Dictionary = port("miami" if strain == "Cavendish" else "havana")
	var c := _offer_from(p, String(p.buyers[0]), crates, price, 0.0, "%s only" % strain)
	c.strain = strain
	c.price=mini(c.price,fruit_limit(strain))
	c.capped=true
	if fruit_limit(strain)<=6: c.crates=mini(c.crates,400/int(c.price))
	c.source = "port"
	if standing:
		c.standing = true
		standing_dates(c)
	else: set_ship_by(c, floori(next_sailing() / 1440.0) + _rng.randi_range(3, 5))
	offers.push_front(c)
	news.emit("offer", c)
	changed.emit()
	return c

## The size of the contract you signed most recently (the starter order before any).
func last_signed_crates() -> int:
	var last: Dictionary = {}
	for c in contracts:
		if last.is_empty() or float(c.get("signed", 0)) >= float(last.get("signed", 0)): last = c
	return int(last.crates) if not last.is_empty() else int(data().starter.crates)

## The first two orders, both from Havana. [crates, price, sailing (1 = the first one), buyer, note]
## Four crates on tomorrow's 10 am ship, then six on the one after.
const STARTERS := [[4, 6, 1, "Gulf & Caribbean Fruit Co.", "A trial order. Get it on the next 10 am ship."],
	[6, 6, 2, "Havana Grocers' Guild", "Six more on the following ship and we'll talk about bigger orders."]]

## Starter order `i`, for the 10 am ship of `day`. It counts as a lesson: later orders don't grow from it.
func starter(i: int, day: int) -> Dictionary:
	var s: Array = STARTERS[i]
	var c := _offer_from(port("havana"), String(s[3]), int(s[0]), int(s[1]), 0.0, String(s[4]))
	set_ship_by(c, day)
	c.starter = true
	return c

## The 10 am ship that can surely carry `n` crates: the next one, unless the trees can't fill it in time.
func sure_day(n: int) -> int:
	var first := floori(next_sailing() / 1440.0) + 1
	var have: int = town.count("loose") + town.count("store") + town.count("cart") + town.count("ship")
	for q in town.plants():
		var ripe: float = town.minutes_left(q)
		while now() + ripe + TO_PIER <= next_sailing():
			have += 1
			ripe += town.grow_minutes()
	return first if have >= n else first + 1

func first_offers() -> void:
	for i in STARTERS.size(): offers.append(starter(i, 1 + int(STARTERS[i][2])))
	_offered_day = town.day
	_roll_offers()


func morning() -> void:
	spot_today = 0
	if _offered_day != town.day:
		_offered_day = town.day
		_roll_offers()

# ---------------------------------------------------------------- contracts

func open_contracts() -> Array:
	return contracts.filter(func(c): return c.state == "open")

func contract(id: int) -> Dictionary:
	for c in contracts:
		if int(c.id) == id:
			return c
	for c in offers:
		if int(c.id) == id:
			return c
	return {}

## Why you can't sign this one, or "".
func sign_problem(id: int) -> String:
	var o := contract(id)
	if o.is_empty() or contracts.has(o):
		return "That telegram has gone."
	if o.get("urgent",false) and now()>=o.expires: return "Signing window closed."
	if o.get("standing",false) and not String(o.strain) in town.civic.get("varieties",[]): return "Research %s first, in L → Lab"%o.strain
	return berth_problem(o)

static func origin(crate: Dictionary) -> String:
	return String(crate.get("source","ridge" if crate.get("red",false) else "port"))

func accept(id: int, source:="port") -> bool:
	if sign_problem(id) != "":
		return false
	var o := contract(id)
	if o.get("standing",false): standing_dates(o)
	o.erase("standing")
	offers.erase(o)
	o["source"]="port" if o.get("exclusive",false) else source
	o.landed = 0
	o.late = 0
	o.state = "open"
	o.paid = 0
	o.bonus = bonus(o)   # what your salespeople talked them up to
	o.signed = now()
	contracts.append(o)
	if loading == 0 or contract(loading).get("state", "") != "open" or still_needed(contract(loading))==0:
		loading = int(o.id)
	news.emit("accepted", o)
	changed.emit()
	return true

## Tearing up a contract: the buyer pays the quarter for what already landed, and talks.
func cancel(id: int) -> void:
	var c := contract(id)
	if c.get("state", "") == "open":
		_fail(c, "cancelled")

func set_loading(id: int) -> void:
	loading = id if contract(id).get("state", "") == "open" else 0
	changed.emit()

## Crates still needed, counting those already at sea that will land sound in time.
func still_needed(c: Dictionary) -> int:
	var coming := 0
	for v in voyages:
		if int(v.contract) == int(c.id) and float(v.arrive) <= float(c.due):
			coming += int(v.good)
	return maxi(0, int(c.crates) - int(c.landed) - coming)

## The last moment a crate can sail and still land before the deadline.
func last_sailing(c: Dictionary) -> float:
	if c.has("ship_by"): return (int(c.ship_by)-1)*1440.+float(data().sail_hour)*60.
	var p := port(String(c.port))
	var latest := float(c.due) - voyage_minutes(p, false)
	var day_start := floorf(latest / 1440.0) * 1440.0
	var sail := day_start + float(data().sail_hour) * 60.0
	return sail if sail <= latest else sail - 1440.0

func _pay(c: Dictionary, amount: int, label: String) -> void:
	if amount > 0:
		c.paid = int(c.paid) + amount
		town.book(amount, "sales", label)
		var red:=int(c.get("red_unpaid",0))
		if red>0:
			var rate:=1. if c.state=="done" else float(data().salvage)
			var red_sales:=mini(amount,floori(red*int(c.price)*rate))
			town.happened.emit("red_contract",{"red":true,"price":red_sales})
			c.red_unpaid=0

func _complete(c: Dictionary) -> void:
	c.state = "done"
	_pay(c, with_bonus(c, int(c.landed)), "%s, %s" % [c.buyer, c.city])
	var share=roundi(int(c.paid)*.03*sharing())
	c.dividend=share
	if tax(town.day)>0: town.book(-roundi(c.paid*.1),"dividends","Export tax • "+c.buyer)
	if town.civic.get("union","")=="dividends":
		town.book(-roundi(int(c.paid)*.03),"dividends","Worker dividend • "+c.buyer)
	if share>0: town.book(-share,"dividends","Partner shares • "+c.buyer)
	var promised=ceili(int(c.paid)*.02*int(town.civic.get("shares",0)))   # 2% for each specialist you promised it
	if promised>0: town.book(-promised,"dividends","Specialist shares • "+c.buyer)
	rep += 1
	_close(c)
	news.emit("paid", c)

func _fail(c: Dictionary, why := "late") -> void:
	c.state = "failed"
	c.why = why
	_pay(c, floori(float(int(c.landed) + int(c.late)) * float(c.price) * float(data().salvage)), "Salvage, %s" % c.city)
	rep = maxi(0, rep - 2)
	_close(c)
	news.emit("failed", c)

func _close(c: Dictionary) -> void:
	if loading == int(c.id):
		var open := open_contracts()
		loading = int(open[0].id) if not open.is_empty() else 0
	history.append(c)
	changed.emit()

# ---------------------------------------------------------------- the pier

# Test actual fruit against the same hull, route, freshness and quota rules as departure.
func loading_window() -> bool:
	return _sailed_day!=town.day and town.minute<float(data().sail_hour)*60.

func galley_open() -> bool:
	return loading==0 and not open_contracts().any(func(o):return o.has("daily")) and town.civic.get("sell_extra",true) and spot_today<int(data().spot.per_day)

func loadable(extra:Array) -> Array:
	if not loading_window() or extra.is_empty(): return []
	var queue=open_contracts()
	if loading==0 and not queue.any(func(o):return o.has("daily")): return []
	var first=contract(loading)
	if first in queue:
		queue.erase(first)
		queue.push_front(first)
	var rows={}
	for o in queue: rows[o.id]={"left":still_needed(o)}
	var staged=town.crates_at("ship")
	var cargo=staged+extra
	var selected=[]
	for batch in manifests(queue,cargo,next_sailing(),rows,fleet()):
		for x in batch.take:
			if x in extra: selected.append(x)
	if cargo.any(func(x):return x in staged):
		# A changed manifest or spoilage can leave unmatched crates on the pier.
		# Accept a new crate only if it increases the planned cargo.
		var previous=staged.duplicate()
		for o in queue: rows[o.id].left=still_needed(o)
		manifests(queue,previous,next_sailing(),rows,fleet())
		if cargo.size()>=extra.size()+previous.size(): return []
	return selected

func clear_pier():
	for x in town.crates_at("ship"):
		if rotten(x): waste(x)
		else: town._move(x,"store",town.VL.STOREHOUSE)

## A crate has reached the dock. Returns what happened: "pier", "sold", "spoiled".
func receive(c: Dictionary) -> String:
	if rotten(c):
		town._move(c, "spoiled")
		news.emit("rotted", {"where": "dock"})
		return "spoiled"
	if galley_open():
		spot_today += 1
		town._move(c, "sold")
		_sold(1)
		town.book(spot_price(), "sales", "Galley crate")
		return "sold"
	if loadable([c]).is_empty():
		town._move(c,"store",town.VL.STOREHOUSE)
		return "stored"
	town._move(c, "ship")
	changed.emit()
	return "pier"

## Every crate somebody has bought. Saves from before this was counted add up their contracts.
func crates_sold() -> int:
	if town.civic.has("crates_sold"): return int(town.civic.crates_sold)
	var n := 0
	for c in contracts: n += int(c.landed) + int(c.get("late", 0))
	return n

func _sold(n: int) -> void:
	town.civic.crates_sold = crates_sold() + n

func spot_price() -> int:
	return int(data().spot.price)+(2*town.specialist("Accountant") if town else 0)

## What the dock gives for the next crate right now, for labels: the contract price or $2.
func next_offer() -> int:
	var c := contract(loading)
	if c.get("state", "") == "open":
		return int(c.price)
	return spot_price() if spot_today < int(data().spot.per_day) else 0

func matches(c:Dictionary,o:Dictionary) -> bool:
	return o.get("strain","")=="" or c.get("strain","")==o.strain

## Simulate each candidate separately behind the signed queue. A crate and a
## sailing can each be used once. No changes to the real ledger or loading order.
## Crates the farmers' plants should ripen on each of the next `n` days (index 0 = the rest of today).
## Days are counted 10 am to 10 am, as the boats see them: index 0 is what can still make today's
## sailing (nothing once it has gone), index 1 everything after that up to tomorrow's, and so on.
const TO_PIER := 60.0   # minutes from the tree to the pier, as in capacity_plan
func daily_yield(n: int) -> Array:
	var out := []
	for k in n: out.append(0)
	var plots: Array = town.minded_plants()
	plots.sort_custom(func(a, b): return town.minutes_left(a) < town.minutes_left(b))
	var departure := float(town.day - 1) * 1440.0 + float(data().sail_hour) * 60.0
	for q in plots:
		var born: float = now() + town.minutes_left(q)
		while true:
			var k: int = maxi(0 if next_sailing() <= departure else 1, ceili((born + TO_PIER - departure) / 1440.0))
			if k >= n: break
			out[k] += 1
			born += town.growth_period(q) if born<q.get("fed_until",0) else town.grow_minutes()
	return out

func capacity_plan(candidate:Dictionary={}, hulls:Array=fleet(), report:Array=[], days:=0, manifest:Array=[]) -> Dictionary:
	var orders=open_contracts()
	var priority=contract(loading)
	if priority in orders:
		orders.erase(priority)
		orders.push_front(priority)
	if not candidate.is_empty(): orders.append(candidate)
	var result={}
	var limit=maxf(now(),next_sailing()+1440.*(days-1)) if days else now()
	for o in orders:
		var need=int(o.crates) if o==candidate else still_needed(o)
		result[o.id]={"left":need,"eta":0.,"first":0.,"reason":"","ships":{}}
		limit=maxf(limit,last_sailing(o))
		for v in voyages:
			if v.contract==o.id and v.arrive<=o.due:
				result[o.id].eta=maxf(result[o.id].eta,v.arrive)
	var stock=[]
	var held=[]
	for x in town.crates_at("ship"): stock.append(x.duplicate())
	var hourly=0
	for worker in town.with_job("farmer"):
		if worker.state!="bonked": hourly+=town.haul_capacity(worker)
	var released=town.export_stock()
	var room=maxi(0,town.storage_limit()-town.count("store")+released.size())
	var ready=town.auto_cart and town.civic.get("routing","shops")!="store" and hourly>0 and not town.replanting() and (not candidate.is_empty() or town.civic.get("shipping",true))
	if ready:
		var reserve=town.store_target()+maxi(0,int(town.civic.get("ration",0))-int(town.civic.get("meals",0)))
		var pipeline=[]
		reserve=maxi(0,reserve-town.count("store"))
		for at in ["cart","hands","store","loose"]:
			for x in town.crates_at(at):
				if at=="hands" and x.by=="you": continue
				if at=="store" and not x in released: continue
				if not rotten(x):
					var item=x.duplicate()
					item.born=now()-age(x)
					item.erase("at")
					pipeline.append(item)
		var plots=town.minded_plants().filter(func(q):return town.person(q.minder).get("state","")!="bonked")
		plots.sort_custom(func(a,b):return town.minutes_left(a)<town.minutes_left(b))
		for q in plots:
			var born=now()+town.minutes_left(q)
			while born<=limit:
				pipeline.append({"born":born,"strain":q.get("strain","")})
				born+=town.growth_period(q) if born<q.get("fed_until",0) else town.grow_minutes()
		pipeline.sort_custom(func(a,b):return a.born<b.born)
		var day=town.day
		for x in pipeline:
			if floori(x.born/1440.)+1>day:
				day=floori(x.born/1440.)+1
				reserve+=int(town.civic.get("ration",0))+(town.Shops.wanted(town,false) if town.civic.get("routing","shops")!="export" else 0)
			if reserve>0:
				reserve-=1
				continue
			x.pick=maxf(now(),x.born)
			x.ready=INF
			stock.append(x)
	if days>0:
		# Kept-back stock can age out too, but never enters the pier balance.
		var moving={}
		for fruit in stock:
			if fruit.has("id"): moving[fruit.id]=true
		for fruit in town.crates:
			if fruit.at in ["store","cart","hands","loose"] and not moving.has(fruit.id) and not rotten(fruit):
				var rate=town.storage_rate() if fruit.at=="store" else 1.
				held.append([now()+(export_age(fruit)-age(fruit))/rate,now()+(shelf_for(fruit)-age(fruit))/rate])
	stock.sort_custom(func(a,b):return a.born<b.born)
	var sail=next_sailing()
	var occupied={}
	var busy={}
	while sail<=limit and (days>0 or loading!=0 or not candidate.is_empty() or orders.any(func(o):return o.has("daily"))):
		# Only the warehouse can carry a harvest through the night. One trip
		# takes an hour and the first pickup cannot start before midnight.
		var midnight=sail-float(data().sail_hour)*60.
		var available=maxf(midnight,now())
		var slots=0
		var stored=0
		var rate=town.storage_rate()
		var keep=[]
		for x in stock:
			if not x.has("pick") or x.pick>sail:
				keep.append(x)
				continue
			if x.pick<midnight and stored>=room and not x.has("id"): continue
			stored+=1
			var pickup=maxf(x.pick,available)
			if slots<=0 or pickup>available:
				if stored>1: pickup=maxf(pickup,available+TO_PIER)
				available=pickup
				slots=hourly
			pickup=minf(sail,pickup)
			x.born+=(pickup-x.pick)*(1.-rate)
			x.pick=pickup
			x.ready=pickup+TO_PIER
			if exportable(x,pickup): slots-=1
			keep.append(x)
		stock=keep
		var sailing=manifests(orders,stock,sail,result,hulls,busy) if loading!=0 or not candidate.is_empty() or orders.any(func(o):return o.has("daily")) else []
		for batch in sailing:
			busy[batch.hull]=batch.arrive
			if sail==next_sailing(): manifest.append(batch)
			var line=result[batch.order.id]
			line.fuel=int(line.get("fuel",0))+batch.fuel
			if not line.has("fees"): line.fees={}
			line.fees[sail]=int(line.fees.get(sail,0))+batch.fuel
			line.overhead=int(line.get("overhead",0))+int((batch.arrive-sail)/1440.)*(6 if batch.boat=="coaster" else 4)
		# Cargo not selected remains under cooling, with no extra pier storage.
		stored=0
		keep=[]
		for x in stock:
			if x.has("pick") and x.pick<=sail:
				if stored>=room and not x.has("id"): continue
				x.born+=(sail-x.pick)*(1.-rate)
				x.pick=sail
				if sail-x.born<shelf_for(x): stored+=1
			keep.append(x)
		stock=keep
		if report.size()<days:
			var aboard=0
			for loadout in sailing: aboard+=loadout.take.size()
			var remaining=0
			var previous=maxf(now(),sail-1440.)
			var aged_out=0
			var spoiled=0
			for fruit in stock:
				if fruit.get("rot",false): continue
				if fruit.get("ready",0)<=sail and exportable(fruit,sail): remaining+=1
				var cutoff=fruit.born+export_age(fruit)
				var expiry=fruit.born+shelf_for(fruit)
				if previous<cutoff and cutoff<=sail: aged_out+=1
				if previous<expiry and expiry<=sail: spoiled+=1
			for dates in held:
				if previous<dates[0] and dates[0]<=sail: aged_out+=1
				if previous<dates[1] and dates[1]<=sail: spoiled+=1
			var short=0
			for order in orders:
				if last_sailing(order)>sail-1440 and last_sailing(order)<=sail: short+=maxi(0,result[order.id].left)
			report.append([remaining+aboard,aboard,remaining,short,aged_out,spoiled])
		for loadout in sailing:
			var o=loadout.order
			var row=result[o.id]
			occupied[sail]=occupied.get(sail,[])+[o.id]
			row.ships[sail]=row.ships.get(sail,0)+loadout.take.size()
			if row.first==0: row.first=sail
			row.eta=maxf(row.eta,loadout.arrive)
		sail+=1440.
	for o in orders:
		var row=result[o.id]
		if row.left>0:
			row.reason="Short %d by last sailing"%row.left
			if loading==0 and candidate.is_empty() and not o.has("daily"): row.reason="Galley sales active • choose Load first"
			elif next_sailing()>last_sailing(o): row.reason="Last sailing missed"
			elif occupied.has(last_sailing(o)) and occupied[last_sailing(o)].size()>=boats() and o.id not in occupied[last_sailing(o)]: row.reason=_booked(o,occupied[last_sailing(o)],row.left)
			elif not ready: row.reason+=" • Assign farmers and select Dock"
		if o==candidate:
			if berth_problem(o)!="": row.reason=berth_problem(o)
			else:
				var hurt=orders.filter(func(q):return q!=candidate and result[q.id].left>0)
				if not hurt.is_empty(): row.reason="Your signed %s order would come up %d short"%[hurt[0].city,result[hurt[0].id].left]
	return result

func _booked(o:Dictionary,taken:Array,short:int) -> String:
	var who:=[]
	for id in taken: who.append(String(contract(int(id)).get("city","another order")))
	return "Short %d: your %s booked for %s"%[short,"boat is" if boats()==1 else "boats are"," and ".join(who)]

# One turn per buyer before spare boats circle back. Reserve coasters for long routes.
# Only the supplied stock list and remaining counts are consumed.
func batch_for(i:int,kind:String,o:Dictionary,queue:Array,stock:Array,leave:float,rows:Dictionary,rule:Dictionary) -> Dictionary:
	var row:Dictionary=rows[o.id]
	if leave<float(o.get("award_time",0)) or embargo(o,leave) or row.left<=0 or leave>last_sailing(o)+1.: return {}
	if kind=="schooner" and tier(o.port)>0: return {}
	var p:=port(o.port)
	var duration:=voyage_minutes(p,true,kind)
	var fast:bool=rule.get("fast",false) and kind=="coaster" and duration>1440.
	var arrival:=leave+(1440. if fast else duration)
	if arrival>o.due+1.: return {}
	var cap:=mini(row.left,hold_size(kind))
	if rule.get("amount",0)>0: cap=mini(cap,int(rule.amount))
	if o.has("daily"):
		var turn:=floori(leave/1440.)+1-int(o.first_day)
		var shipped:=int(o.crates)-int(row.left)
		if turn<0 or turn>=5 or shipped<turn*int(o.daily): return {}
		cap=mini(cap,(turn+1)*int(o.daily)-shipped)
	if cap<=0: return {}
	var take:=[]
	for x in _spare_first(stock,o,queue,rows):
		if x.get("ready",0)>leave or origin(x)!=o.get("source","port"): continue
		if matches(x,o) and would_land(x,p,leave,kind,fast): take.append(x)
		if take.size()==cap: break
	if take.is_empty(): return {}
	for x in take: stock.erase(x)
	row.left-=take.size()
	return {"order":o,"boat":kind,"hull":i,"take":take,"arrive":arrival,"fast":fast,"fuel":(5 if kind=="coaster" else 0)+(20 if fast else 0)}

func manifests(queue:Array,stock:Array,leave:float,rows:Dictionary,hulls:Array,busy:Dictionary={}) -> Array:
	var free:=[]
	var loads:=[]
	for i in hulls.size():
		if hulls==fleet() and (not in_service(i,leave) or afloat(i,leave) or busy.get(i,0)>leave): continue
		var rule:=orders_for(i) if hulls==fleet() and (floori(leave/1440.)==floori(next_sailing()/1440.) or (floori(leave/1440.)==town.day-1 and _sailed_day!=town.day)) else {}
		if rule.is_empty():
			free.append(i)
			continue
		for o in queue:
			if o.id!=rule.id: continue
			var batch:=batch_for(i,hulls[i],o,queue,stock,leave,rows,rule)
			if not batch.is_empty(): loads.append(batch)
	while not free.is_empty():
		var start:=free.size()
		for o in queue:
			var prefer_sail:=queue.any(func(q):return tier(q.port)>0 and rows[q.id].left>0)
			free.sort_custom(func(a,b):return hulls[a]!=hulls[b] and hulls[a]==("schooner" if prefer_sail else "coaster"))
			for i in free.duplicate():
				var batch:=batch_for(i,hulls[i],o,queue,stock,leave,rows,{})
				if batch.is_empty(): continue
				free.erase(i)
				loads.append(batch)
				break
		if start==free.size(): break
	return loads

## An ordinary order fills up with ordinary fruit before it touches a variety another buyer is waiting for.
func _spare_first(stock:Array,o:Dictionary,queue:Array,rows:Dictionary) -> Array:
	if o.get("strain","")!="": return stock
	var wanted:=queue.filter(func(q):return q.get("strain","")!="" and rows[q.id].left>0).map(func(q):return q.strain)
	if wanted.is_empty(): return stock
	return stock.filter(func(x):return not x.get("strain","") in wanted)+stock.filter(func(x):return x.get("strain","") in wanted)

func _sail() -> void:
	charge_fleet()
	town.civic.dispatch={"day":town.day,"ready":town.crates_at("ship").filter(func(x):return exportable(x,now())).size(),"out":0}
	var queue=open_contracts()
	if loading==0 and not queue.any(func(o):return o.has("daily")):
		_sailed_day=town.day
		town.civic.erase("manifest")
		clear_pier()
		return
	var first=contract(loading)
	if first in queue:
		queue.erase(first)
		queue.push_front(first)
	var rows={}
	for o in queue: rows[o.id]={"left":still_needed(o)}
	var pier=town.crates_at("ship")
	pier.sort_custom(func(a,b):return a.born<b.born)
	# Out on the stroke of 10 am, so they land on it too.
	var departure:=floorf(now()/1440.)*1440.+float(data().sail_hour)*60.
	var loads=manifests(queue,pier,departure,rows,fleet())
	_sailed_day=town.day
	town.civic.erase("manifest")
	if loads.is_empty() and not queue.is_empty() and not pier.is_empty(): news.emit("stayed",{"city":queue[0].city})
	for batch in loads:
		town.civic.dispatch.out+=batch.take.size()
		_depart(batch,departure)
	clear_pier()
	for o in queue:
		if not o.has("daily"): continue
		var periods:=clampi(town.day-int(o.first_day)+1,0,5)
		if o.crates-still_needed(o)<periods*o.daily: _fail(o,"Daily quota missed")

func _depart(batch:Dictionary,leave:float) -> void:
	var take:Array=batch.take
	var c:Dictionary=batch.order
	var arrive=batch.arrive
	for x in take:
		town._move(x, "sea")
	if batch.fuel:
		fleet_bill(batch.fuel,("Express + fuel" if batch.fast else "Fuel")+" • "+c.city)
	c.fuel=int(c.get("fuel",0))+batch.fuel
	c.overhead=int(c.get("overhead",0))+int((arrive-leave)/1440.)*(6 if batch.boat=="coaster" else 4)
	voyages.append({"hull":batch.hull,"fast":batch.fast,"boat":batch.boat,"contract": int(c.id), "city": String(c.city), "sail": leave, "arrive": arrive, "good": take.size(), "bad": 0,
		"ids": take.map(func(x): return int(x.id))})
	if still_needed(c)==0:
		for other in open_contracts():
			if still_needed(other)>0:
				loading=other.id
				break
	news.emit("sailed", {"boat":batch.boat,"city": c.city, "crates": take.size(), "arrive": arrive})
	changed.emit()

func _land(v: Dictionary) -> void:
	voyages.erase(v)
	for id in v.get("ids", []):
		var x: Dictionary = town.crate(int(id))
		if not x.is_empty():
			town._move(x, "landed")
	var c := contract(int(v.contract))
	if c.is_empty():
		return
	for id in v.get("ids",[]):
		if town.crate(int(id)).get("red",false): c["red_unpaid"]=int(c.get("red_unpaid",0))+1
	_sold(int(v.good))
	if c.state == "open" and float(v.arrive) <= float(c.due):
		c.landed = int(c.landed) + int(v.good)
		news.emit("landed", {"city": v.city, "crates": v.good, "contract": c})
		if int(c.landed) >= int(c.crates):
			_complete(c)
	else:
		# Late fruit for a deal that's already gone: the buyer keeps it at the salvage rate.
		c.late = int(c.get("late", 0)) + int(v.good)
		_pay(c, floori(float(v.good) * float(c.price) * float(data().salvage)), "Late fruit, %s" % v.city)
	changed.emit()

func urgent_offer() -> Dictionary:
	var available=open_ports()
	if available.is_empty(): return {}
	var dest:Dictionary=available[_rng.randi()%available.size()]
	var o=_offer_from(dest,dest.buyers[_rng.randi()%dest.buyers.size()],_rng.randi_range(5,15),_rng.randi_range(9,14),0.)
	o.urgent=true
	set_ship_by(o,town.day)
	o.expires=minf(next_sailing(),now()+_rng.randi_range(60,150))
	offers.push_front(o)
	news.emit("urgent",o)
	changed.emit()
	return o

func tick() -> void:
	var t := now()
	if town.day>=2 and town.civic.get("shipping",false) and town.minute>=420 and town.minute<540 and town.civic.get("rush_day",0)!=town.day:
		town.civic.rush_day=town.day
		if _rng.randf()<.4: urgent_offer()
	if _sailed_day != town.day and float(town.minute) >= float(data().sail_hour) * 60.0:
		_sail()
	for v in voyages.duplicate():
		if float(v.arrive) <= t:
			_land(v)
	for c in open_contracts():
		if t > float(c.due):
			_fail(c)
	offers = offers.filter(func(o): return float(o.expires) > t)
	# Fruit left lying about turns: on the ground, in the storehouse, on the pier.
	for x in town.crates:
		if x.at in ["loose","store","cart","ship"] and rotten(x):
			waste(x)
		elif x.at=="hands" and rotten(x): x.rot=true
		elif x.at in ["store","ship"] and town.civic.get("aging_warning",0)!=town.day and stage(x)==2:
			town.civic.aging_warning=town.day
			news.emit("aging",{})

# ---------------------------------------------------------------- upgrades

func upgrade_problem(id: String) -> String:
	if id=="ice" and not owned.has(id): return "Built" if town.facility("ice_hold") else "Build an ice dock in B → Utilities"
	var u := upgrade(id)
	if u.is_empty():
		return "No such thing."
	if owned.has(id):
		return "Already done."
	if rep < int(u.get("rep", 0)):
		return "Buyers won't deal on that until your name is worth %d %s." % [int(u.rep), "star" if int(u.rep) == 1 else "stars"]
	if not town.can_pay(int(u.cost)):
		return "Needs $%d." % int(u.cost)
	return ""

func buy_upgrade(id: String) -> bool:
	if upgrade_problem(id) != "":
		return false
	var u := upgrade(id)
	if not town.wage_ok(int(u.cost), "upgrade "+id): return false
	town.book(-int(u.cost), "materials", String(u.name))
	owned[id] = true
	news.emit("upgrade", u)
	changed.emit()
	return true

# ---------------------------------------------------------------- saving

func save_state() -> Dictionary:
	return {"rep": rep, "offers": offers, "contracts": contracts, "voyages": voyages, "loading": loading, "owned": owned,
		"spot_today": spot_today, "history": history.slice(-12), "next_id": _next_id, "sailed_day": _sailed_day,
		"offered_day": _offered_day, "rng": _rng.state}

func load_state(s: Dictionary) -> void:
	if s.is_empty():
		return
	rep = int(s.get("rep", 0))
	offers = s.get("offers", []).filter(func(o): return tier(o.port)<=1)
	contracts = s.get("contracts", [])
	voyages = s.get("voyages", [])
	loading = int(s.get("loading", 0))
	owned = s.get("owned", {})
	spot_today = int(s.get("spot_today", 0))
	history = s.get("history", [])
	_next_id = int(s.get("next_id", 1))
	_sailed_day = int(s.get("sailed_day", 0))
	_offered_day = int(s.get("offered_day", 0))
	if s.has("rng"):
		_rng.state = int(s.rng)
	for list in [offers, contracts, history]:
		for c in list:
			for k in ["id", "crates", "price", "hours", "landed", "late", "paid", "bonus"]:
				if c.has(k):
					c[k] = int(c[k])
	# Orders from when ships left at 6 pm: same last day, but the 10 am boat lands a little later.
	for c in offers + open_contracts():
		if c.has("ship_by"):
			c.due = maxf(float(c.due), last_sailing(c) + voyage_minutes(port(String(c.port))) + 360.0)
	for v in voyages:
		if is_equal_approx(fmod(float(v.arrive),1440.),720.): v.arrive-=120.
		v.contract = int(v.contract)
		v.good = int(v.good)
		v.ids = Array(v.get("ids", [])).map(func(x): return int(x))
	changed.emit()
