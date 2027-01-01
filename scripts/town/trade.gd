extends RefCounted
const Exchange=preload("res://scripts/estate/exchange.gd")
## Charter campaigns dispatch full convoys from the existing physical pier.
## Older campaigns retain their midnight manifest and partial-delivery rules.
const Forecast=preload("res://scripts/town/charter_forecast.gd")
const Charter=preload("res://scripts/town/charter_fleet.gd")
const Auction=preload("res://scripts/town/auction_house.gd")
const US=preload("res://scripts/town/us_network.gd")
const Markets=preload("res://scripts/town/markets.gd")
const Industrial=preload("res://scripts/town/industrial.gd")
const Freight=preload("res://scripts/town/freight.gd")
const DATA_PATH := "res://data/trade.json"
static var _data := {}

signal changed
signal decision(kind: String, info: Dictionary)
signal news(kind: String, info: Dictionary)   ## offer, accepted, sailed, landed, paid, failed, rotted, upgrade

var _town: WeakRef               ## the Town owns this; a weak link back so neither keeps the other alive
var town: RefCounted:
	get: return _town.get_ref() if _town else null
var projecting:=false
var projected_loads:=[]
var _projection_cache:={}
var _projection_version:=0
var rep := 0
var offers: Array = []        ## {id, port, city, buyer, crates, price, hours, due, note, expires}
var contracts: Array = []     ## the same plus {landed, late, state: open|done|failed, paid}
var receipts: Array = []  ## Gateway cargo on rail or waiting for its customer date.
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

func charter() -> bool:
	return town!=null and town.civic.get("charter",false)

# A berth may move on resale. Never reuse a ship identity, including after reload.
func hull_id(i:int) -> int:
	var c:Dictionary=town.civic
	if not c.has("hull_ids"): c.hull_ids=[]
	while c.hull_ids.size()<boats():
		c.last_hull_id=int(c.get("last_hull_id",0))+1
		c.hull_ids.append(c.last_hull_id)
	return int(c.hull_ids[i])

func reset(seed_value := 1910) -> void:
	_last_check=-1
	rep = 0
	offers = []
	contracts = []
	receipts = []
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
	if charter() and town.learned(29): h+=24.
	for u in upgrades():
		if owned.has(u.id):
			h += float(u.get("shelf", 0))
	return h * 60.0

## Charter trips use the full round trip, rounded up to a quarter hour.
func voyage_minutes(port: Dictionary, _crewed := true, kind := "") -> float:
	var m := float(port.hours) * 60.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage"):
			m *= float(u.voyage)
	if kind=="": kind=default_boat(port)
	m*=float(data().fleet[kind].time)
	if charter(): return maxf(15.,ceilf(m/15.)*15.)
	return maxf(1.0, roundf(m / 1440.0)) * 1440.0

## How much faster than on land a crate ages in the hold (1 = the same).
func sea_ageing(kind:="") -> float:
	var f:float = 1.-.5*town.facility_rate("ice_hold") if town and town.facility("ice_hold") and not owned.has("ice") else 1.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage_age"):
			f *= float(u.voyage_age)
	return minf(f,.5) if kind=="liner" else f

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
		if id>0 and (o.get("state","")!="open" or not can_serve(kind,o)): return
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
	if not charter() and i==0 and town.civic.get("free_starter",false) and contracts.is_empty(): return 0
	var upkeep:=int(data().fleet[fleet()[i]].upkeep)
	return upkeep if in_service(i,at) else maxi(1,ceili(upkeep*.1))

func daily_cost(at:float) -> int:
	var cost:=0
	for i in boats(): cost+=hull_cost(i,at)
	if not charter() and town.civic.get("bay","") in ["home","race"]:cost=roundi(cost*.85)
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
	if charter():
		if id=="new_orleans": return 0
		if id=="miami": return 1
	match id:
		"new_orleans","houston": return 1
		"new_york","boston": return 2
		"liverpool": return 3
	return 0

func can_serve(kind:String,o:Dictionary) -> bool:
	return CLASSES.find(kind)>=tier(o.port) or (kind=="coaster" and o.get("legacy_route",false))

func supports(port_id:String) -> bool:
	return fleet().any(func(k):return CLASSES.find(k)>=tier(port_id))

func default_boat(p:Dictionary) -> String:
	for kind in CLASSES:
		if kind in fleet() and CLASSES.find(kind)>=tier(p.id): return kind
	return CLASSES[tier(p.id)]

# New receipts record the paid amount. Legacy boats are conservatively
# valued using the old shop prices, never the much higher industrial price.
func fleet_costs() -> Array:
	var costs:Array=town.civic.get("hull_receipts",[])
	while costs.size()>boats(): costs.pop_back()
	while costs.size()<boats():
		var i:=costs.size()
		costs.append(0 if i==0 and town.civic.get("free_starter",false) else {"schooner":75,"coaster":150}.get(fleet()[i],0))
	town.civic.hull_receipts=costs
	return costs

func fleet_value() -> int:
	return fleet_costs().reduce(func(n,cost):return n+int(cost),0)

func requirement(o:Dictionary) -> String:
	if charter(): return CLASSES[tier(o.port)].capitalize()+" or better"
	var k=tier(o.port)
	if o.get("legacy_route",false): return "Coaster • legacy route"
	var need:=int(port(o.port).get("level",1))
	return CLASSES[k].capitalize()+(" or better" if k<3 else "")+("" if need<=sales_level() else " • Salesperson level %d"%need)

func boat_price(kind:="coaster") -> int:
	return ceili(data().fleet[kind].price*(.85 if town and town.perk("shipyard") else 1.)) if boats()<MAX_BOATS and data().fleet.has(kind) else 0

func boat_problem(kind:String) -> String:
	if not kind in CLASSES: return "Unknown vessel."
	if boats()>=MAX_BOATS: return "All six berths occupied."
	if charter():
		if int(town.civic.get("office_era",0))<CLASSES.find(kind): return "Expand the office to unlock this class."
		var level:=int(data().fleet[kind].level)
		if int(town.civic.get("owner_level",1))<level: return "Founder level %d required."%level
	if town.money<boat_price(kind): return "Insufficient cash."
	return ""

func buy_boat(kind:="coaster") -> void:
	if boat_problem(kind)!="": return
	var cost:=boat_price(kind)
	if cost==0 or town.money<cost or not town.wage_ok(cost,"boat"): return
	fleet_costs().append(cost)
	fleet().append(kind)
	if charter(): hull_id(boats()-1)
	town.book(-cost,"civic",kind.capitalize())
	changed.emit()

func resale(i:int) -> int:
	if i==0 and town.civic.get("free_starter",false): return 0
	return int(fleet_costs()[i])/2

func potential_load(o:Dictionary,hulls:Array) -> int:
	var total=0
	for kind in hulls:
		if not can_serve(kind,o): continue
		var last=minf(last_sailing(o),float(o.due)-voyage_minutes(port(o.port),true,kind))
		var nights=maxi(0,1+floori((last-next_sailing())/voyage_minutes(port(o.port),true,kind)))
		total+=hold_size(kind)*nights
	return mini(total,still_needed(o))

func sale_problem(i:int) -> String:
	if i<0 or i>=boats() or boats()==1: return "Keep one boat."
	if afloat(i,now()): return "At sea."
	if charter():
		var keep:=fleet().duplicate()
		keep.remove_at(i)
		if planned().size()>mini(4,2*keep.size()): return "Signed orders need these slots."
		for order in planned()+waiting():
			if convoy(order,still_needed(order),INF,keep).is_empty(): return "Keep enough capacity for "+order.city
		return ""
	var remaining=fleet().duplicate()
	remaining.remove_at(i)
	var active=open_contracts()
	if active.size()>remaining.size()*2+int(town.civic.get("partners",0)): return "Signed orders need these slots."
	if deadline_overflow(active,remaining)>int(town.civic.get("partners",0)): return "Signed deadlines need this boat."
	for o in active:
		if not remaining.any(func(k): return can_serve(k,o)): return "Keep a suitable ship for "+o.city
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
	if charter():
		hull_id(i)
		town.civic.hull_ids.remove_at(i)
	fleet_costs().remove_at(i)
	var kind=fleet().pop_at(i)
	if i==0: town.civic.free_starter=false
	if price: town.book(price,"civic","Sold "+kind)
	changed.emit()

func deadline_overflow(orders:Array,hulls:Array) -> int:
	# Same-port orders can share a hull. Only incompatible destinations
	# competing for the same final departure need separate hulls.
	var dates:={}
	for o in orders:
		if o.has("landed") and still_needed(o)==0: continue
		var day:=floori(last_sailing(o)/1440.)
		if not dates.has(day): dates[day]={}
		dates[day][o.port]=o
	var extra:=0
	for ports_due in dates.values():
		var free:=hulls.duplicate()
		free.sort_custom(func(a,b): return CLASSES.find(a)<CLASSES.find(b))
		var jobs:Array=ports_due.values()
		jobs.sort_custom(func(a,b):return tier(a.port)>tier(b.port))
		for order in jobs:
			var i:=free.find_custom(func(kind):return can_serve(kind,order))
			if i<0: extra+=1
			else: free.remove_at(i)
	return extra

## Partner villages taking 3%: the ones that have sent you people (competition.gd `welcome`).
func partner_percent()->int:
	return 2 if town and town.learned(32) else 3

func sharing() -> int:
	var partners:=int(town.civic.get("partners",0))
	return maxi(1 if town.civic.get("bay","") in ["home","race"] else 0,mini(partners,int(town.civic.get("sharing",partners))))

func slots() -> int:
	if charter(): return mini(4,boats()*2)
	return boats()*2+int(town.civic.get("partners",0))

func planned() -> Array:
	var pending:=open_contracts().filter(func(o):return still_needed(o)>0)
	return pending.slice(0,slots()) if charter() else pending

func waiting() -> Array:
	if not charter(): return []
	return open_contracts().filter(func(o):return still_needed(o)>0).slice(slots())

func convoy(o:Dictionary, amount:int, at:=INF, hulls:=fleet(), busy:Dictionary={}) -> Array:
	return Charter.convoy(self,o,amount,at,hulls,busy)

func berth_problem(o:Dictionary) -> String:
	if charter():
		if planned().size()>=slots(): return "All %d plans occupied. A departure frees a slot."%slots()
		if o.is_empty(): return ""
		if convoy(o,int(o.get("daily",o.crates))).is_empty():
			return "One convoy needs %d spaces • %s"%[o.get("daily",o.crates),requirement(o)]
		return ""
	var orders=open_contracts()
	if orders.size()>=slots(): return "All %d slots full. "%slots()+("Buy another boat or earn a partner." if boats()<MAX_BOATS else "Finish an order or earn a partner.")
	if not fleet().any(func(k):return can_serve(k,o)) or sales_level()<int(port(o.port).get("level",1)):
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
	queue.sort_custom(func(a,b):return last_sailing(a)<last_sailing(b))
	queue.append(o)
	var rows:={}
	for c in queue: rows[c.id]={"left":int(c.crates) if is_same(c,o) else still_needed(c)}
	var sail:=next_sailing()
	var busy:={}
	while sail<=last_sailing(o)+1. and rows[o.id].left>0:
		for batch in manifests(queue,[],sail,rows,fleet(),busy,true):
			busy[batch.hull]=batch.arrive
		sail+=1440.
	return int(o.crates)-int(rows[o.id].left)

## Shelf life for one crate: the base, the upgrades, and its variety (scripts/town/lab_tree.gd).
func shelf_for(c: Dictionary) -> float:
	return shelf_minutes() + preload("res://scripts/town/lab_tree.gd").shelf_hours(String(c.get("strain", ""))) * 60.0

func age(c: Dictionary) -> float:
	var elapsed:=now()-float(c.get("born",now()))
	if c.get("at","")=="store" or (charter() and c.get("at","")=="ship"):
		elapsed-=maxf(0.,now()-float(c.get("cooled_at",now())))*(1.-town.storage_rate())
	return maxf(0.,elapsed)

# Export eligibility ends before fruit becomes unusable locally. Cooling only
# slows time spent inside storage. At sea each route has a separate arrival test.
func export_age(c:Dictionary) -> float:
	if charter(): return shelf_for(c)
	var local_buffer:=(float(data().shelf_hours)-Industrial.EXPORT_HOURS)*60.
	return minf(shelf_for(c),shelf_for(c)-local_buffer+(720. if town and town.learned(29) else 0.))

func age_at(c:Dictionary,at:float) -> float:
	if not c.has("at"): return at-float(c.get("born",now()))
	var rate:float=town.storage_rate() if c.at=="store" or (charter() and c.at=="ship") else 1.
	return age(c)+(at-now())*rate

func expiry(c:Dictionary) -> float:
	return now()+export_age(c)-age_at(c,now())

func exportable(c:Dictionary,at:float) -> bool:
	return not c.get("rot",false) and age_at(c,at)<export_age(c)

func stage(c:Dictionary) -> int:
	if rotten(c): return 3
	return clampi(floori(age(c)*3./shelf_for(c)),0,2)

func route_surplus() -> void:
	if charter(): return # Staged crates remain reserved until sailing.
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
	if charter(): return exportable(c,next_sailing() if sail<0. else sail)
	if c.get("rot",false): return false
	var leave := next_sailing() if sail < 0.0 else sail
	if kind=="": kind=default_boat(port)
	var at_sea := (1440. if fast else voyage_minutes(port,true,kind)) * sea_ageing(kind)
	var elapsed:=age_at(c,leave)
	return elapsed<export_age(c) and elapsed+at_sea<shelf_for(c)

func next_sailing() -> float:
	if charter(): return now()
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
	if charter(): c.due=Charter.close_at(c.due)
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
	return ports().filter(func(p): return supports(p.id) and int(p.get("level", 1)) <= lv)

# ---------------------------------------------------------------- salespeople

## A seller at level 3, and each Negotiator specialist, gets new orders an extra day.
func extra_days() -> int:
	if town == null: return 0
	return (1 if sales_level() >= 3 else 0) + town.specialist("Negotiator")

## What an order pays in full. `bonus` is the percentage your salespeople added, fixed when you sign.
func total(c: Dictionary) -> int:
	if Exchange.ranged(c) and not c.has("settled_cents"):
		return roundi(int(c.crates)*Exchange.expected(town,c)/100.)
	return with_bonus(c, int(c.crates))

func with_bonus(c: Dictionary, crates: int) -> int:
	if c.has("price_cents"): return roundi(float(crates)*int(c.price_cents)/100.)
	var base := crates * int(c.price)
	var pay=base+roundi(base*bonus(c)/100.)
	if c.get("capped",false):
		pay=mini(pay,crates*fruit_limit(c.strain))
		if fruit_limit(c.strain)<=6: pay=mini(400,pay)
	return pay

func bonus(c: Dictionary) -> int:
	if c.has("price_cents"): return 0
	if c.has("bonus"):return int(c.bonus)
	if c.has("signed") or not town:return 0
	var rare:bool=town.learned(33) and c.get("strain","")!="" and fruit_limit(c.strain)>6
	return town.sales_bonus()+(20 if rare else 0)

## "35 crates × $4 + 8% = $151"
func sum_text(c: Dictionary) -> String:
	if Exchange.ranged(c) and not c.has("settled_cents"):
		return "%d crates × %s   •   est. $%d"%[c.crates,Exchange.caption(c),total(c)]
	if c.has("price_cents"): return "%d crates × $%.2f = $%d"%[c.crates,c.price_cents*.01,total(c)]
	var more := bonus(c)
	if c.get("capped",false): return "%d crates • up to $%d each • $%d total"%[c.crates,fruit_limit(c.strain),total(c)]
	return "%d crates × $%d%s = $%d" % [int(c.crates), int(c.price), " + %d%%" % more if more > 0 else "", total(c)]

# ---------------------------------------------------------------- the morning's offers

## The first five days only Havana and Miami write, with orders one schooner can carry.
const EASY_DAYS := 5

func _roll_offers(fresh := -1) -> void:
	offers = offers.filter(func(o): return float(o.expires) > now())
	var new_ones:int = town.day+int(town.learned(3)) if fresh < 0 else fresh
	for u in upgrades():
		if owned.has(u.id):
			new_ones += int(u.get("offers", 0))
	var open: Array = open_ports()
	if open.is_empty(): return
	var easy: Array = open.filter(func(p): return tier(p.id) == 0)
	var start: bool = town.day <= EASY_DAYS
	var inland:Array=US.refresh(town).keys().filter(func(city):return port(US.gateway(city)) in open)
	for index in new_ones:
		# Every morning at least two (a third of a long list) are level 1 orders your boats have room for.
		var simple: bool = start or index < maxi(2, ceili(new_ones / 3.0))
		var from: Array = easy if simple else open
		var p: Dictionary = from[_rng.randi() % from.size()]
		var destination=""
		if not simple and inland and index%3==2:
			destination=inland[_rng.randi()%inland.size()]
			p=port(US.gateway(destination))
		var buyers: Array = p.buyers
		var fruit:="Gros Michel"
		if index>=2 and index%3==2:
			var known:Array=town.civic.get("varieties",[]).filter(func(v):return v!="Gros Michel")
			if not known.is_empty(): fruit=known[_rng.randi()%known.size()]
		var span:=size_range()
		var size:=_rng.randi_range(span.x,span.y)
		var tier_id:=int(Markets.LEVEL.get(fruit,0))
		if tier_id>=4: size=mini(size,_rng.randi_range(20,100) if tier_id==5 else _rng.randi_range(50,250))
		var band:=Markets.band(fruit)
		var price:=_rng.randi_range(band[0],band[1])
		var ship_by:int=town.day+_rng.randi_range(1,2)+(1 if size>span.y/2 else 0)
		var fresh_offer:=_offer_from(p,String(buyers[_rng.randi()%buyers.size()]),size,price,0.)
		fresh_offer.market=true
		if destination!="":
			fresh_offer.inland=destination
			fresh_offer.city=US.city_name(destination)
			fresh_offer.buyer=fresh_offer.city+" Exchange"
			fresh_offer.price=roundi(fresh_offer.price*US.BONUS)
			fresh_offer.note="Via %s • one rail day • $%d/crate toll"%( [p.city,US.toll(town,destination)] )
		fresh_offer.strain=fruit
		fresh_offer.price+=town.specialist("Chef")*int(tier_id>=4)*3
		set_ship_by(fresh_offer,ship_by+extra_days())
		if simple: _fit(fresh_offer,1 if index==0 else (2 if start else 4))
		if index==0: fresh_offer.crates=mini(fresh_offer.crates,mini(12,maxi(4,town.forecast()/2)))
		# Demand is finite across firms. Shrink to an actual dated market
		# rather than list an unsignable order or reserve on a mere preview.
		var avail:=0
		var last:=int(Markets.arrival(town,fresh_offer))
		for day in range(maxi(town.day+1,last-int(fresh_offer.ship_by)+town.day),last+1):
			avail+=Markets.left(town,fresh_offer.get("inland",p.id),fruit,day)
		fresh_offer.crates=mini(int(fresh_offer.crates),mini(size,avail))
		if fresh_offer.crates<=0: continue
		if fresh_offer.crates>=2000:
			var plan:Dictionary=capacity_plan(fresh_offer)[fresh_offer.id]
			fresh_offer.crates-=int(plan.left)
			if fresh_offer.crates<=0 or berth_problem(fresh_offer)!="": continue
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

## Grow the board with demonstrated output and delivery experience.
func size_range() -> Vector2i:
	var n := contracts.filter(func(c): return c.get("state", "") == "done" and not c.get("starter", false)).size()
	var throughput:=int(town.forecast())
	for estate in town.civic.get("estates",{}).values():
		if estate.get("inactive",false): continue
		throughput+=4*int(estate.get("trees",0))*town.yield_size()
	var ceiling:=clampi(maxi(12+n*8,throughput*2),12,2000)
	return Vector2i(mini(ceiling,6+n*3),ceiling)

## "Ship by day N": the crates must leave on that day's sailing. The buyer pays when they land,
## so the pay day follows from the port's distance.
func set_ship_by(c: Dictionary, day: int) -> void:
	var sail := float(day - 1) * 1440.0 + float(data().sail_hour) * 60.0
	c.ship_by = day
	c.due = sail + voyage_minutes(port(String(c.port)), false) + 1440.*int(c.has("inland")) + 360.0   # six hours' grace at the far end
	c.expires = minf(float(c.expires), sail)

## The day the money arrives if the last crate goes on the ship-by sailing.
func pay_day(c: Dictionary) -> int:
	if c.has("pay_day"): return Exchange.payday(c)
	var sail := float(int(c.get("ship_by", 1)) - 1) * 1440.0 + float(data().sail_hour) * 60.0
	return int((sail + voyage_minutes(port(String(c.port)))-1.) / 1440.0) + 1 + int(c.has("inland"))

## "Ships Day 2 (midnight)   •   Paid Day 3". With a plan (capacity_plan) that works out, these are the days
## the crates will really go and the money really comes, as in the table under it and in the Ledger. The
## buyer's deadline is added only when it's later. Without one: "Ship by Day 3 (midnight)   •   Paid Day 4".
func sailing_date(at:float) -> String:
	if town.civic.has("estate"): return "Day %d"%(1+floori(at/1440.))
	return preload("res://scripts/ui/paper.gd").when(at)

# Private bids expire at an exclusive boundary. A midnight expiration means
# the offer must be signed during the preceding planning turn.
func sign_by(expires:float) -> String:
	if town.civic.has("estate"): return "Day %d"%ceili(expires/1440.)
	return sailing_date(expires)

func terms(c: Dictionary, plan := {}) -> String:
	if c.has("sail_day"):
		return "%s Day %d • Payment Day %d"%["Sailed" if c.has("departure") else "Sail",Exchange.departure(c),pay_day(c)]
	if charter():
		if c.has("departure"):
			return "Sailed %s • Return %s"%[sailing_date(c.departure),sailing_date(c.return_at)]
		if plan.get("eta",0)>0 and plan.get("left",1)==0:
			return "Sail %s • Return %s"%[sailing_date(plan.first),sailing_date(plan.eta)]
		return "Last sailing %s • Due %s"%[sailing_date(last_sailing(c)),sailing_date(Charter.due(self,c))]
	if plan.get("reason", "-") == "" and float(plan.get("eta", 0)) > 0.0:
		var days: Array = plan.ships.keys().map(func(sail): return floori(float(sail) / 1440.0) + 1)
		days.sort()
		var paid := floori(float(plan.eta) / 1440.0) + 1
		var out := "At sea" if days.is_empty() else "Ships Day %d%s (midnight)" % [days[0], "–%d" % days[-1] if days[-1] > days[0] else ""]
		out += "   •   Paid Day %d" % paid
		if not days.is_empty() and c.has("ship_by") and int(c.ship_by) > int(days[-1]): out += "   •   Deadline: midnight ship on Day %d" % int(c.ship_by)
		return out
	if not c.has("ship_by"): return "Due " + preload("res://scripts/ui/paper.gd").when(float(c.due))
	return "Ship by Day %d (midnight)   •   Paid Day %d" % [int(c.ship_by), pay_day(c)]

## A standing order waits on the board: its days only start counting when you sign.
const STANDING_DAYS := 6
func standing_dates(c: Dictionary) -> void:
	set_ship_by(c, floori(next_sailing() / 1440.0) + STANDING_DAYS)
	c.expires = now() + 60.0 * 1440.0

## An order for one variety only, at a better price. `standing`: for one you haven't bred yet.
static func fruit_limit(fruit:String) -> int:
	return int(Markets.band(fruit)[1])

func variety_offer(strain: String, crates: int, price: int, standing: bool) -> Dictionary:
	var p: Dictionary = port("miami" if strain == "Cavendish" else "havana")
	var c := _offer_from(p, String(p.buyers[0]), crates, price, 0.0, "%s only" % strain)
	c.strain = strain
	c.price=mini(c.price,fruit_limit(strain))
	c.capped=true
	c.market=true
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
## Four crates on tomorrow's midnight ship, then six on the one after.
const STARTERS := [[4, 6, 1, "Gulf & Caribbean Fruit Co.", "A trial order. Get it on the next midnight ship."],
	[6, 6, 2, "Havana Grocers' Guild", "Six more on the following ship and we'll talk about bigger orders."]]

## Starter order `i`, for the midnight ship of `day`. It counts as a lesson: later orders don't grow from it.
func starter(i: int, day: int) -> Dictionary:
	var s: Array = STARTERS[i]
	var c := _offer_from(port("havana"), String(s[3]), int(s[0]), int(s[1]), 0.0, String(s[4]))
	set_ship_by(c, day)
	c.starter = true
	return c

## The midnight ship that can surely carry `n` crates: the next one, unless the trees can't fill it in time.
func sure_day(n: int) -> int:
	var first := floori(next_sailing() / 1440.0) + 1
	var have: int = town.count("loose") + town.count("store") + town.count("cart") + town.count("ship")
	for q in town.plants():
		var ripe: float = town.minutes_left(q)
		while now() + ripe + TO_PIER <= next_sailing():
			have += town.yield_size()
			ripe += town.grow_minutes()
	return first if have >= n else first + 1

func first_offers() -> void:
	if charter():
		hull_id(0)
		Auction.refresh(town)
		return
	for i in STARTERS.size(): offers.append(starter(i, 1 + int(STARTERS[i][2])))
	_offered_day = town.day
	_roll_offers()


func morning() -> void:
	if charter():
		if _offered_day!=town.day: spot_today=0
		_offered_day=town.day
		Auction.refresh(town)
		return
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
	if charter() and town.minute>=1439.: return "Books closed until midnight."
	var o := contract(id)
	if o.is_empty() or contracts.has(o):
		return "That telegram has gone."
	if not o.get("competitive",false) and now()>=o.get("expires",INF): return "Signing window closed."
	if o.get("standing",false) and not String(o.strain) in town.civic.get("varieties",[]): return "Research %s first, in L → Lab"%o.strain
	if charter() and Charter.window(o)>0:
		o=o.duplicate()
		o.due=Charter.due(self,o)
	if charter() and town.civic.get("founding_crew",false) and not contracts.any(func(x):return x.state=="done"):
		var step:String=town.Freight.instruction(town)
		if step!="": return step
	if o.get("emergency",false) and Exchange.spare(town,o)<o.crates:
		return "Reserve %d spare crates through tomorrow's departure."%o.crates
	if o.has("sail_day") and not berth_problem(o):
		var slot=project(7,[o]).plan[o.id]
		if slot.left and slot.get("blocked","") and not "Load " in slot.blocked: return slot.blocked
	var blocked:=Markets.problem(town,o)
	return blocked if blocked!="" else berth_problem(o)

static func origin(crate: Dictionary) -> String:
	return String(crate.get("source","ridge" if crate.get("red",false) else "port"))

func accept(id: int, source:="port") -> bool:
	if sign_problem(id) != "":
		return false
	return _bind_order(contract(id),source)

## Sealed awards are already binding. Surplus awards queue by signature order.
func award(o:Dictionary) -> bool:
	if not charter() or o.is_empty() or contracts.any(func(c):return c.id==o.id): return false
	o.sealed=true
	return _bind_order(o,"port")

func _bind_order(o:Dictionary, source:String) -> bool:
	if charter() and Charter.window(o)>0:
		o.due=Charter.due(self,o)
	if o.get("standing",false): standing_dates(o)
	if o.has("inland") or o.get("competitive",false) or o.get("market",false):
		if not o.has("booking") and not Markets.reserve(town,o): return false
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
		if charter() and (c.get("sealed",false) or c.has("departure")): return
		_fail(c, "cancelled")
		if charter(): Charter.dispatch(self)

func set_loading(id: int) -> void:
	loading = id if contract(id).get("state", "") == "open" else 0
	changed.emit()

## Crates still needed, counting those already at sea that will land sound in time.
func still_needed(c: Dictionary) -> int:
	var coming := 0
	for v in voyages+receipts:
		if int(v.contract) == int(c.id) and float(v.arrive) <= float(c.due):
			coming += int(v.good)
	return maxi(0, int(c.crates) - int(c.landed) - coming)

## The last moment a crate can sail and still land before the deadline.
func last_sailing(c: Dictionary) -> float:
	if charter():
		var group:=convoy(c,int(c.get("daily",c.crates)))
		var cutoff=Charter.due(self,c)-Charter.duration(self,c,group,fleet())-1440.*int(c.has("inland"))
		if c.has("sail_day"): return minf(cutoff,c.sail_day*1440.-2.)
		return cutoff
	if c.has("ship_by"): return (int(c.ship_by)-1)*1440.+float(data().sail_hour)*60.
	var p := port(String(c.port))
	var latest := float(c.due) - voyage_minutes(p, false)
	var day_start := floorf(latest / 1440.0) * 1440.0
	var sail := day_start + float(data().sail_hour) * 60.0
	return sail if sail <= latest else sail - 1440.0

func _pay(c: Dictionary, amount: int, label: String) -> void:
	if amount > 0:
		var key:="contract:%d:%d"%[int(c.id),int(c.paid)]
		if not town.book(amount, "sales", label,key): return
		c.paid = int(c.paid) + amount
		# Account on every gross receipt, including late and salvage proceeds.
		var rate:=int(town.civic.get("dividend_pct",partner_percent()*sharing()))
		if charter(): rate=mini(100,rate+int(town.civic.get("shares",0)))
		var share:=roundi(amount*rate*.01)
		if share>0: town.civic.last_dividend_day=town.day
		c.dividend=int(c.get("dividend",0))+share
		if share>0:
			var booked=town.book(-share,"dividends","Revenue shares • "+c.buyer,key+":partners")
			if booked and town.civic.has("estate"): Freight.reserve_shares(town,amount,share)
		var red:=int(c.get("red_unpaid",0))
		if red>0:
			var red_rate:=1. if c.state=="done" else float(data().salvage)
			var red_sales:=mini(amount,floori(red*int(c.price)*red_rate))
			town.happened.emit("red_contract",{"red":true,"price":red_sales})
			c.red_unpaid=0

func _complete(c: Dictionary) -> void:
	if c.state!="open": return
	if c.has("sail_day"): Exchange.clear_order(town,c,0,int(c.landed))
	c.state = "done"
	_pay(c, with_bonus(c, int(c.landed)), "%s, %s" % [c.buyer, c.city])
	if tax(town.day)>0:
		c.export_tax=roundi(c.paid*.1)
		town.book(-c.export_tax,"dividends","Export tax • "+c.buyer)
	if town.civic.get("union","")=="dividends":
		c.worker_dividend=roundi(int(c.paid)*.03)
		town.book(-c.worker_dividend,"dividends","Worker dividend • "+c.buyer)
	var promised=ceili(int(c.paid)*.02*int(town.civic.get("shares",0)))   # Pre-charter saves only.
	if not charter() and promised>0: town.book(-promised,"dividends","Specialist shares • "+c.buyer)
	rep += 1
	_close(c)
	news.emit("paid", c)

func _fail(c: Dictionary, why := "late") -> void:
	if c.state!="open": return
	c.state = "failed"
	c.why = why
	if c.has("booking"): Markets.release(town,c)
	if charter():
		var missing:=maxi(0,int(c.crates)-int(c.landed))
		var cents:=int(c.get("price_cents",roundi(c.price*100.)))
		c.penalty=ceili(float(missing)*cents/1000.)
		if c.penalty: town.book(-c.penalty,"mishap","Short delivery • "+c.buyer,"missed:%d"%c.id)
	elif c.get("competitive",false):
		c.penalty=roundi(int(c.price)*int(c.crates)*.10)
		if c.penalty>0: town.book(-c.penalty,"mishap","Missed bid • "+c.buyer,"missed:%d"%c.id)
	if charter():
		_pay(c,with_bonus(c,c.landed),"Partial delivery • "+c.city)
	else: _pay(c, floori(float(int(c.landed) + int(c.late)) * float(c.price) * float(data().salvage)), "Salvage, %s" % c.city)
	rep = maxi(0, rep - 2)
	_close(c)
	news.emit("failed", c)

func _close(c: Dictionary) -> void:
	if loading == int(c.id):
		var open := planned() if charter() else open_contracts()
		loading = int(open[0].id) if not open.is_empty() else 0
	history.append(c)
	changed.emit()

# ---------------------------------------------------------------- the pier

# Test actual fruit against the same hull, route, freshness and quota rules as departure.
func loading_window() -> bool:
	if charter(): return true
	return town.minute>=840.

func galley_open() -> bool:
	if charter() and not planned().is_empty(): return false
	return loading==0 and not open_contracts().any(func(o):return o.has("daily")) and town.civic.get("sell_extra",true) and spot_today<int(data().spot.per_day)

func loadable(extra:Array) -> Array:
	if charter(): return Charter.stage(self,extra) if not extra.is_empty() else []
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
		elif town.storage_free()>0: town._move(x,"store",town.VL.STOREHOUSE)

## A crate has reached the dock. Returns what happened: "pier", "sold", "spoiled".
func receive_load(crates:Array) -> int:
	if charter(): crates=crates.filter(func(x):return x.at=="rig")
	var selected:={}
	for x in loadable(crates): selected[x.id]=true
	var accepted:=0
	for x in crates:
		if x.at not in ["rig","store","cart","hands"]: continue
		if rotten(x):
			waste(x)
		elif selected.has(x.id):
			town._move(x,"ship",town.VL.DOCK)
			x.cooled_at=now()
			accepted+=1
		elif x.at!="store":
			town._move(x,"store",town.VL.STOREHOUSE)
	if accepted>0:
		Charter.dispatch(self)
		changed.emit()
	return accepted

func receive(c: Dictionary) -> String:
	if charter() and c.at not in ["rig","cart"]: return "blocked"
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
		if charter() and not town.in_storage(c) and town.storage_free()<=0: return "blocked"
		if not charter() and town.count("store")>=town.storage_limit(): return "blocked"
		town._move(c,"store",town.VL.STOREHOUSE)
		return "stored"
	town._move(c, "ship")
	if charter():
		c.cooled_at=now()
		Charter.dispatch(self)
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
	var fruit:String=c.get("strain","")
	if fruit=="": fruit="Gros Michel"
	if o.get("bulk",false): return fruit in ["Gros Michel","Cavendish"]
	var wanted:String=o.get("strain","")
	if wanted=="" and (o.get("market",false) or o.get("competitive",false)): wanted="Gros Michel"
	return wanted=="" or fruit==wanted

## Simulate each candidate separately behind the signed queue. A crate and a
## sailing can each be used once. No changes to the real ledger or loading order.
## Crates the farmers' plants should ripen on each of the next `n` days (index 0 = the rest of today).
## Count picked and potential fruit by calendar day. Shipping has a separate loading cutoff.
const TO_PIER := 60.0   # minutes from the tree to the pier, as in capacity_plan
func daily_yield(n: int) -> Array:
	var out := []
	for k in n:
		out.append(0)
	var plots: Array = town.minded_plants()
	plots.sort_custom(func(a, b): return town.minutes_left(a) < town.minutes_left(b))
	if n>0: out[0]=int(town.civic.get("harvest_today",0))
	for q in plots:
		if town.person(q.minder).get("state","")=="bonked": continue
		var born: float = now() + town.minutes_left(q)
		while true:
			var k: int = maxi(0,floori(born/1440.)-town.day+1)
			if k >= n: break
			out[k] += town.yield_size()
			born += town.growth_period(q) if born<q.get("fed_until",0) else town.grow_minutes()
	return out

func project(days:=6,hypothetical:Array=[],hulls:=fleet(),deliveries:Array=[],route_export:=false) -> Dictionary:
	# A cache hit must depend on state, not only on the time. A signature,
	# reroute, crate opened or ship purchase can happen with time paused.
	var state:Dictionary=town.civic.duplicate()
	# Merely reading the journal must not invalidate every simulated order.
	state.erase("read_tabs")
	state.erase("journal_guide")
	state.erase("briefing")
	# Sealed offers affect the route simulation only when the caller adds
	# them to hypothetical orders. Editing a bid keeps signed forecasts hot.
	state.erase("auctions")
	state.erase("bid_history")
	if state.has("estate"):
		state.estate=state.estate.duplicate()
		state.estate.erase("reviewed")
		# Purchased forecasts can change if a rival books or releases cargo
		# while the clock is stopped. Include only report-covered destinations.
		var reports=state.get("exchange",{}).get("reports",{})
		if reports:
			var commitments=[]
			for i in range(1,town.firms.size()):
				for o in town.firms[i].get("cargo",[]):
					var dest=Exchange.city(o)
					if reports.get(dest,0)>=town.day: commitments.append([i,dest,Exchange.payday(o)])
			state.report_cargo=commitments
	var version:=hash([now(),state,town.crates,town.people,town.plots,town.storage_sites,town.reserve,
		town.auto_cart,town.money,town.alarm,town.owed,town.cart,loading,contracts,voyages,receipts,owned,spot_today])
	if version!=_projection_version:
		_projection_cache.clear()
		_projection_version=version
	var key:=hash([days,hypothetical,hulls,deliveries,route_export])
	if not _projection_cache.has(key):
		_projection_cache[key]=Forecast.run(self,days,hypothetical,hulls,deliveries,route_export)
	return _projection_cache[key].duplicate(true)

func capacity_plan(candidate:Dictionary={}, hulls:Array=fleet(), report:Array=[], days:=0, manifest:Array=[], trial_deliveries:Array=[]) -> Dictionary:
	if charter():
		var result:=project(days,[candidate] if candidate else [],hulls,trial_deliveries)
		report.append_array(result.report)
		manifest.append_array(result.manifest)
		return result.plan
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
		for v in voyages+receipts:
			if v.contract==o.id and v.arrive<=o.due:
				result[o.id].eta=maxf(result[o.id].eta,v.get("receipt",v.arrive))
	# Pier cargo is read-only during planning. Only simulated pickups need
	# private copies because their cooling, pickup and ready times advance.
	var stock=town.crates_at("ship")
	var held=[]
	var hourly=0
	for worker in town.field_farmers():
		if worker.state!="bonked": hourly+=town.haul_capacity(worker)
	var room=0
	var ready=town.auto_cart and town.civic.get("routing","shops")!="store" and hourly>0 and not town.replanting() and (not candidate.is_empty() or town.civic.get("shipping",true))
	var arrivals=Freight.forecast(town,limit,true) if ready or days>0 else []
	var flow=[]
	for k in days:
		flow.append({"partners":0,"blocked_home":0,"blocked_partners":0})
	if days>0:
		for lot in arrivals:
			var k=maxi(0,floori(lot.at/1440.)+1-town.day)
			if k>=days: continue
			flow[k].partners+=int(lot.n)
	if ready:
		var released=town.export_stock()
		room=maxi(0,town.storage_limit()-town.count("store")+released.size())
		var reserve=town.store_target()+maxi(0,int(town.civic.get("ration",0))-int(town.civic.get("meals",0)))
		var pipeline=[]
		reserve=maxi(0,reserve-town.count("store"))
		for at in ["cart","hands","store","loose"]:
			for x in (released if at=="store" else town.crates_at(at)):
				if at=="hands" and x.by=="you": continue
				if not rotten(x):
					var item=x.duplicate()
					item.born=now()-age(x)
					item.erase("at")
					pipeline.append(item)
		# Arrivals join the home pipeline only once unloaded, with their
		# accumulated age intact. This is independent of the packing date.
		# Optional what-if lots enter through the same warehouse and hauling constraints.
		for lot in arrivals+trial_deliveries:
			for unit in int(lot.n):
				pipeline.append({"born":lot.born,"unloaded":lot.at,"strain":lot.strain})
		var plots=town.minded_plants().filter(func(q):return town.person(q.minder).get("state","")!="bonked")
		plots.sort_custom(func(a,b):return town.minutes_left(a)<town.minutes_left(b))
		for q in plots:
			var born=now()+town.minutes_left(q)
			while born<=limit:
				for unit in town.yield_size(): pipeline.append({"born":born,"strain":q.get("strain","")})
				born+=town.growth_period(q) if born<q.get("fed_until",0) else town.grow_minutes()
		pipeline.sort_custom(func(a,b):return a.get("unloaded",a.born)<b.get("unloaded",b.born))
		var day=town.day
		for x in pipeline:
			var arrived:float=x.get("unloaded",x.born)
			if floori(arrived/1440.)+1>day:
				day=floori(arrived/1440.)+1
				reserve+=int(town.civic.get("ration",0))+(town.Shops.wanted(town,false) if town.civic.get("routing","shops")!="export" else 0)
			if reserve>0:
				reserve-=1
				continue
			x.pick=maxf(now(),arrived)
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
	if ready: stock.sort_custom(func(a,b):return a.get("pick",a.born)<b.get("pick",b.born))
	var sail=next_sailing()
	var occupied={}
	var busy={}
	while sail<=limit and (days>0 or loading!=0 or not candidate.is_empty() or orders.any(func(o):return o.has("daily"))):
		# Only the warehouse can carry a harvest through the night. One trip
		# takes an hour and the first pickup cannot start before 2 pm.
		var tally=flow[report.size()] if report.size()<days else {}
		var loading_start=sail-600.
		var available=maxf(loading_start,now())
		var slots=0
		var stored=0
		var pickups:=[]
		var released_slots:=0
		var rate=town.storage_rate()
		var keep=[]
		for x in stock:
			if not x.has("pick") or x.pick>=sail:
				keep.append(x)
				continue
			# A partner load needs an actual storage slot before pickup.
			# A cut during loading can bypass storage for an eligible hold.
			if not x.has("id") and (x.pick<loading_start or x.has("unloaded")):
				while released_slots<pickups.size() and pickups[released_slots]<x.pick: released_slots+=1
				if pickups.size()-released_slots>=room:
					if tally and not x.get("carry",false):
						tally["blocked_partners" if x.has("unloaded") else "blocked_home"]+=1
					continue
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
			if exportable(x,pickup):
				slots-=1
				pickups.append(pickup)
			else: pickups.append(INF)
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
			line.overhead=int(line.get("overhead",0))+int(batch.overhead)
		# Cargo not selected remains under cooling, with no extra pier storage.
		stored=0
		keep=[]
		for x in stock:
			if x.has("pick") and x.pick<=sail and x.ready!=INF:
				if stored>=room and not x.has("id"):
					if tally and not x.get("carry",false):
						tally["blocked_partners" if x.has("unloaded") else "blocked_home"]+=1
					continue
				x.carry=true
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
			report.append([remaining+aboard,aboard,remaining,short,aged_out,spoiled,tally])
		for loadout in sailing:
			var o=loadout.order
			var row=result[o.id]
			occupied[sail]=occupied.get(sail,[])+[o.id]
			row.ships[sail]=row.ships.get(sail,0)+loadout.take.size()
			if row.first==0: row.first=sail
			row.eta=maxf(row.eta,loadout.receipt)
		sail+=1440.
	for o in orders:
		var row=result[o.id]
		if row.left>0:
			row.reason="Short %d by last sailing"%row.left
			if loading==0 and candidate.is_empty() and not o.has("daily"): row.reason="Galley sales active • choose Load first"
			elif next_sailing()>last_sailing(o): row.reason="Last sailing missed"
			elif occupied.has(last_sailing(o)) and occupied[last_sailing(o)].size()>=boats() and o.id not in occupied[last_sailing(o)]: row.reason=_booked(o,occupied[last_sailing(o)],row.left)
			elif not ready: row.reason+=" • Check farmers and harvest priority"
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

# Capacity checks and live loads share the scheduler. Empty holds are
# simulated numerically when signing, without allocating imaginary crates.
func batch_for(i:int,kind:String,o:Dictionary,queue:Array,stock:Array,leave:float,rows:Dictionary,rule:Dictionary,room:=-1,capacity_only:=false) -> Dictionary:
	var row:Dictionary=rows[o.id]
	if leave<float(o.get("award_time",0)) or embargo(o,leave) or row.left<=0 or leave>last_sailing(o)+1.: return {}
	if not can_serve(kind,o): return {}
	var p:=port(o.port)
	var duration:=voyage_minutes(p,true,kind)
	var fast:bool=rule.get("fast",false) and kind=="coaster" and duration>1440.
	var arrival:=leave+(1440. if fast else duration)-1.
	var earliest:=arrival+1440.*int(o.has("inland"))
	if earliest>o.due+1.: return {}
	var offset:=int(o.crates)-int(o.get("landed",0))-int(row.left)
	var calendar:Dictionary=town.civic.get("orders_booked",{}).get(o.get("booking",""),{}).get("slots",{})
	if not calendar and not o.has("booking") and (o.has("inland") or o.get("market",false) or o.get("competitive",false)):
		calendar=Markets.plan(town,o)
	var cap:=mini(row.left,hold_size(kind) if room<0 else room)
	if rule.get("amount",0)>0: cap=mini(cap,int(rule.amount))
	if o.has("daily"):
		var turn:=floori(leave/1440.)+1-int(o.first_day)
		var shipped:=int(o.crates)-int(row.left)
		if turn<0 or turn>=5 or shipped<turn*int(o.daily): return {}
		cap=mini(cap,(turn+1)*int(o.daily)-shipped)
	if cap<=0: return {}
	var take:=[]
	var schedule:=[]
	var keys:=calendar.keys()
	keys.sort_custom(func(a,b):return int(a.get_slice("/",2))<int(b.get_slice("/",2)))
	var reserved:=0
	for k in keys:
		var n:=int(calendar[k])
		if n<=offset:
			offset-=n
			continue
		var date:=maxf(earliest,int(k.get_slice("/",2))*1440.-1.)
		var count:=mini(cap-reserved,n-offset)
		offset=0
		reserved+=count
		schedule.append({"at":date,"end":reserved})
		if reserved==cap: break
	if schedule.is_empty(): schedule.append({"at":earliest,"end":cap})
	if not capacity_only:
		var part:=0
		var source=o.get("source","port")
		var sea:=(arrival-leave)*sea_ageing(kind)
		var windows:={}
		var stamp:=now()
		for x in _spare_first(stock,o,queue,rows):
			if x.get("ready",0)>leave or origin(x)!=source or x.get("rot",false) or not matches(x,o): continue
			var strain=x.get("strain","")
			if not windows.has(strain): windows[strain]=[export_age(x),shelf_for(x)]
			var limits=windows[strain]
			var elapsed:=leave-float(x.born)
			if x.get("at","")=="store": elapsed=age_at(x,leave)
			elif x.has("at") and x.born>stamp: elapsed=leave-stamp
			if elapsed>=limits[0]: continue
			if part+1<schedule.size() and take.size()>=schedule[part].end: part+=1
			var extra:=float(schedule[part].at)-arrival
			if elapsed+sea+extra>=limits[1]: continue
			take.append(x)
			if take.size()==cap: break
		if take.is_empty(): return {}
		# Compact the unselected cargo in one stable pass. Synthetic
		# forecast crates may have identical values but separate identities.
		if take.size()==stock.size(): stock.clear()
		else:
			for x in take: x._loaded=true
			var kept:=0
			for x in stock:
				if x.erase("_loaded"): continue
				stock[kept]=x
				kept+=1
			stock.resize(kept)
		cap=take.size()
		schedule.resize(part+1)
		while schedule.size()>1 and schedule[-2].end>=cap: schedule.pop_back()
		schedule[-1].end=cap
	row.left-=cap
	return {"order":o,"boat":kind,"hull":i,"take":take,"count":cap,"arrive":arrival,"receipt":schedule.back().at,"schedule":schedule,"fast":fast,"fuel":(5 if kind=="coaster" else 0)+(20 if fast else 0),"overhead":int(data().fleet[kind].upkeep)*roundi((arrival-leave)/1440.)}

func manifests(queue:Array,stock:Array,leave:float,rows:Dictionary,hulls:Array,busy:Dictionary={},capacity_only:=false) -> Array:
	if charter(): return Charter.manifests(self,queue,stock,leave,rows,hulls,busy,capacity_only)
	var free:=[]
	var loads:=[]
	var live_fleet:=hulls==fleet()
	var cutoffs:={}
	var stamp:=now()
	var previous:=-INF
	var ordered:=true
	for fruit in stock:
		var strain=fruit.get("strain","")
		if not cutoffs.has(strain): cutoffs[strain]=export_age(fruit)
		fruit._expiry=float(fruit.born)+float(cutoffs[strain])
		if fruit.get("at","")=="store" or (fruit.has("at") and fruit.born>stamp): fruit._expiry=expiry(fruit)
		if fruit._expiry<previous: ordered=false
		previous=fruit._expiry
	if not ordered: stock.sort_custom(func(a,b):return a._expiry<b._expiry)
	for fruit in stock: fruit.erase("_expiry")
	for i in hulls.size():
		if busy.get(i,0)>leave or (live_fleet and (not in_service(i,leave) or afloat(i,leave))): continue
		var rule:=orders_for(i) if live_fleet and (floori(leave/1440.)==floori(next_sailing()/1440.) or (floori(leave/1440.)==town.day-1 and _sailed_day!=town.day)) else {}
		if rule.is_empty():
			free.append(i)
			continue
		for o in queue:
			if o.id!=rule.id: continue
			var batch:=batch_for(i,hulls[i],o,queue,stock,leave,rows,rule,-1,capacity_only)
			if not batch.is_empty(): loads.append(batch)
	free.sort_custom(func(a,b):return CLASSES.find(hulls[a])<CLASSES.find(hulls[b]))
	while not free.is_empty():
		var start:=free.size()
		for o in queue:
			for i in free.duplicate():
				var batch:=batch_for(i,hulls[i],o,queue,stock,leave,rows,{},-1,capacity_only)
				if batch.is_empty(): continue
				free.erase(i)
				loads.append(batch)
				var room:=hold_size(hulls[i])-int(batch.count)
				for other in queue:
					if room<=0: break
					if other.port!=o.port or other.id==o.id: continue
					var pooled:=batch_for(i,hulls[i],other,queue,stock,leave,rows,{},room,capacity_only)
					if pooled.is_empty(): continue
					room-=int(pooled.count)
					pooled.fuel=0
					pooled.overhead=0
					loads.append(pooled)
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
	if charter():
		Charter.dispatch(self)
		return
	charge_fleet()
	var stamp:=now()
	var cutoffs:={}
	var fresh:=0
	var pier=town.crates_at("ship")
	for x in pier:
		var fruit=x.get("strain","")
		if not cutoffs.has(fruit): cutoffs[fruit]=export_age(x)
		if not x.get("rot",false) and stamp-x.born<cutoffs[fruit]: fresh+=1
	town.civic.dispatch={"day":town.day,"ready":fresh,"out":0}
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
	# Roll over once, after the previous day’s final receipts.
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
	if projecting:
		batch.leave=leave
		projected_loads.append(batch)
	var take:Array=batch.take
	var c:Dictionary=batch.order
	Exchange.register(town,c,0,take.size())
	var arrive=batch.arrive
	for x in take:
		town._move(x, "sea")
	if batch.fuel:
		fleet_bill(batch.fuel,("Express + fuel" if batch.fast else "Fuel")+" • "+c.city)
	c.fuel=int(c.get("fuel",0))+batch.fuel
	c.overhead=int(c.get("overhead",0))+int(batch.get("overhead",0))
	voyages.append({"schedule":batch.schedule,"receipt":batch.receipt,"hull":batch.hull,"fast":batch.fast,"boat":batch.boat,"contract": int(c.id), "city": String(c.city), "sail": leave, "arrive": arrive, "good": take.size(), "bad": 0,
		"ids": take.map(func(x): return int(x.id))})
	if charter(): voyages.back().hull_id=hull_id(batch.hull)
	if still_needed(c)==0:
		for other in open_contracts():
			if still_needed(other)>0:
				loading=other.id
				break
	news.emit("sailed", {"id":c.id,"departure":leave,"boat":batch.boat,"city": c.city, "crates": take.size(), "arrive": arrive})
	changed.emit()

func _land(v: Dictionary) -> void:
	if v not in voyages: return
	voyages.erase(v)
	var first:=0
	for part in v.get("schedule",[{"at":v.arrive,"end":v.good}]):
		var lot:=v.duplicate()
		lot.erase("schedule")
		lot.arrive=part.at
		lot.receipt=part.at
		lot.good=int(part.end)-first
		lot.ids=v.get("ids",[]).slice(first,int(part.end))
		first=int(part.end)
		lot.hull=-1
		if part.at<=v.arrive: _receive(lot)
		else:
			receipts.append(lot)
			for id in lot.ids:
				var x:Dictionary=town.crate(int(id))
				if x: town._move(x,"transit")

func _receive(v:Dictionary):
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
		if c.has("booking"): Markets.deliver(town,c,int(v.good))
		if c.has("inland"): c.tolls=int(c.get("tolls",0))+US.toll(town,c.inland,0,int(v.good),true)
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
	var band:=Markets.band("Gros Michel")
	var o=_offer_from(dest,dest.buyers[_rng.randi()%dest.buyers.size()],_rng.randi_range(5,15),_rng.randi_range(band[0],band[1]),0.)
	o.market=true
	o.strain="Gros Michel"
	o.urgent=true
	set_ship_by(o,town.day+1)
	o.expires=minf(next_sailing(),now()+_rng.randi_range(60,150))
	offers.push_front(o)
	news.emit("urgent",o)
	changed.emit()
	return o

var _last_check:=-1
var next_expiry:=INF

## One set of rate and shelf calculations per pass. Absolute expiry is also
## the forecast's next event when a quiet warehouse has no active workers.
func _age_charter(stamp:float) -> void:
	next_expiry=INF
	var rate:float=town.storage_rate()
	var windows:={}
	var issue_warning:bool=town.civic.get("aging_warning",0)!=town.day
	for x in town.crates:
		if x.at not in ["loose","store","cart","ship","rig","hands"]: continue
		var strain:String=x.get("strain","")
		if not windows.has(strain): windows[strain]=shelf_for(x)
		var stored:bool=x.at in ["store","ship"]
		var age_now:float=stamp-float(x.born)
		if stored: age_now-=maxf(0.,stamp-float(x.get("cooled_at",stamp)))*(1.-rate)
		var remaining:float=windows[strain]-age_now
		if x.get("rot",false) or remaining<=0.:
			if x.at=="hands": x.rot=true
			else: waste(x)
		else:
			next_expiry=minf(next_expiry,stamp+remaining/(rate if stored else 1.))
			if issue_warning and stored and age_now*3.>=windows[strain]*2.:
				town.civic.aging_warning=town.day
				issue_warning=false
				news.emit("aging",{})

func tick() -> void:
	var t := now()
	var stock_check:=_last_check!=floori(t) or t>=next_expiry or projecting
	if not charter() and town.day>=2 and town.civic.get("shipping",false) and town.minute>=420 and town.minute<540 and town.civic.get("rush_day",0)!=town.day:
		town.civic.rush_day=town.day
		if _rng.randf()<.4: urgent_offer()
	if not charter() and _sailed_day != town.day and town.minute<1.:
		_sail()
	for v in voyages.duplicate():
		if float(v.arrive) <= t:
			_land(v)
	for v in receipts.duplicate():
		if float(v.arrive)<=t:
			receipts.erase(v)
			_receive(v)
	for c in open_contracts():
		if c.has("sail_day") and not c.has("departure") and t>=c.sail_day*1440.-1.:
			_fail(c,"missed sailing")
		elif t>float(c.due) or (charter() and t>=float(c.due)):
			_fail(c)
	if charter():
		if town.minute>=1439.:
			if not projecting: Auction.close_day(town)
			town.CompanyTrade.collect(town)
			if town.civic.get("fleet_paid",0)!=town.day: charge_fleet()
		elif town.civic.get("fleet_due",0)>0 and town.money>=town.civic.fleet_due: fleet_bill(0,"Fleet arrears")
		if not projecting: Auction.refresh(town)
		# Deliveries also dispatch synchronously. Recheck stranded pier
		# reservations at most once per game minute while no cargo moves.
		if _last_check!=floori(t) or projecting:
			_last_check=floori(t)
			Charter.dispatch(self)
	# The physical clock may reach minute 1440 before next_day increments
	# the day number. Keep expiring private offers for the pass-to-auction step.
	if not charter(): offers = offers.filter(func(o): return float(o.expires) > t)
	if charter():
		if stock_check: _age_charter(t)
		return
	# Fruit left lying about turns: on the ground, in the storehouse, on the pier.
	for x in town.crates:
		if x.at in ["loose","store","cart","ship","rig"] and rotten(x):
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
	town.book(-int(u.cost), "plan", String(u.name))
	owned[id] = true
	news.emit("upgrade", u)
	changed.emit()
	return true

# ---------------------------------------------------------------- saving

func save_state() -> Dictionary:
	return {"fleet_version":2,"rep": rep, "offers": offers, "contracts": contracts, "voyages": voyages, "receipts":receipts, "loading": loading, "owned": owned,
		"spot_today": spot_today, "history": history.slice(-12), "next_id": _next_id, "midnight":true, "sailed_day": _sailed_day,
		"offered_day": _offered_day, "rng": _rng.state}

func load_state(s: Dictionary) -> void:
	if s.is_empty():
		return
	rep = int(s.get("rep", 0))
	offers = s.get("offers", []).duplicate(true)
	contracts = s.get("contracts", []).duplicate(true)
	voyages = s.get("voyages", []).duplicate(true)
	receipts = s.get("receipts", []).duplicate(true)
	loading = int(s.get("loading", 0))
	owned = s.get("owned", {})
	spot_today = int(s.get("spot_today", 0))
	history = s.get("history", [])
	_next_id = int(s.get("next_id", 1))
	_sailed_day = int(s.get("sailed_day", 0))
	if not s.has("midnight"):
		_sailed_day=town.day
		# Keep paid and underway voyages intact. Give open offers their next full loading window.
		for o in offers+open_contracts():
			if o.has("ship_by"):
				o.ship_by+=1
				if o.has("first_day"): o.first_day+=1
				o.due+=840.
	_offered_day = int(s.get("offered_day", 0))
	if s.has("rng"):
		_rng.state = int(s.rng)
	for list in [offers, contracts, history]:
		for c in list:
			for k in ["id", "crates", "price", "hours", "landed", "late", "paid", "bonus"]:
				if c.has(k):
					c[k] = int(c[k])
				if c.has("price_cents"): c.price=int(c.price_cents)*.01
	# Orders from when ships left at 6 pm: same last day, but the midnight boat lands a little later.
	for c in offers + open_contracts():
		if s.has("fleet_version"): break
		if c in contracts and tier(c.port)>1: c.legacy_route=true
		if c.has("ship_by"):
			c.due = maxf(float(c.due), last_sailing(c) + voyage_minutes(port(String(c.port))) + 360.0)
	for v in voyages:
		if not s.has("midnight") and is_equal_approx(fmod(float(v.arrive),1440.),720.): v.arrive-=120.
		v.contract = int(v.contract)
		var order=contract(v.contract)
		if order.has("sail_day"): v.arrive=Exchange.return_time(order,v.arrive)
		v.good = int(v.good)
		v.ids = Array(v.get("ids", [])).map(func(x): return int(x))
	changed.emit()
