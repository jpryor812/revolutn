extends RefCounted
## Contracts, sailings and rot. A crate starts ageing the minute it's cut. Crates taken to the
## dock wait on the pier until Captain Hale sails at 6 pm for whichever contract you're loading.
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

## Deadlines use the ship's normal time (`crewed` false): your shippers only get you paid sooner,
## so losing one can never sink an order you've already signed.
func voyage_minutes(port: Dictionary, crewed := true) -> float:
	var m := float(port.hours) * 60.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage"):
			m *= float(u.voyage)
	# Each Shipper specialist knows a shortcut: a day off every route, never under twelve hours.
	var crews: int = town.specialist("Shipper") if town else 0
	m = maxf(minf(m, 720.0), m - 1440.0 * crews)
	return m * (1.0 - town.fleet_cut()) if town and crewed else m

## How much faster than on land a crate ages in the hold (1 = the same).
func sea_ageing() -> float:
	var f := 1.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage_age"):
			f *= float(u.voyage_age)
	return f

func hold_size() -> int:
	var n:int = int(data().hold)+(4*town.specialist("Engineer") if town else 0)
	for u in upgrades():
		if owned.has(u.id):
			n += int(u.get("hold", 0))
	return n

func boats() -> int:
	return clampi(maxi(int(town.civic.get("boats",1)),2 if town.civic.get("second_boat",false) else 1),1,MAX_BOATS)

## What the second, third and fourth boats cost (data/trade.json).
const MAX_BOATS := 4
const BOAT_NAMES := ["S.S. Modest Profit","S.S. Second Helping","S.S. Third Mortgage","S.S. Forth and Back"]
func boat_price() -> int:
	return int(data().boat_prices[boats()-1]) if boats()<MAX_BOATS else 0

func buy_boat() -> void:
	var cost:=boat_price()
	if cost==0 or town.money<cost or not town.wage_ok(cost,"boat"): return
	town.civic.boats=boats()+1
	town.book(-cost,"civic","Cargo boat, "+BOAT_NAMES[boats()-1])
	changed.emit()

func slots() -> int:
	return boats()*2+int(town.civic.get("partners",0))

func berth_problem(o:Dictionary) -> String:
	var orders=open_contracts()
	if orders.size()>=slots(): return "All %d slots full. "%slots()+("Buy another boat or earn a partner." if boats()<MAX_BOATS else "Finish an order or earn a partner.")
	# Allocate flexible slots to duplicate deadlines, then to overflow.
	var deadlines={}
	var excess=0
	for order in orders+[o]:
		var d=floori(order.due/1440.)+1
		deadlines[d]=deadlines.get(d,0)+1
		if deadlines[d]>boats(): excess+=1
	if excess>int(town.civic.get("partners",0)):
		return ("Boat already carries" if boats()==1 else "All %d boats carry"%boats())+" an order due Day %d. No flexible slot free."%(floori(o.due/1440.)+1)
	return ""

## Shelf life for one crate: the base, the upgrades, and its variety (scripts/town/lab_tree.gd).
func shelf_for(c: Dictionary) -> float:
	return shelf_minutes() + preload("res://scripts/town/lab_tree.gd").shelf_hours(String(c.get("strain", ""))) * 60.0

func age(c: Dictionary) -> float:
	return now() - float(c.get("born", now()))

## 1 fresh off the plant, 0 the moment it turns.
func freshness(c: Dictionary) -> float:
	return clampf(1.0 - age(c) / shelf_for(c), 0.0, 1.0)

func rotten(c: Dictionary) -> bool:
	return c.get("rot", false) or age(c) >= shelf_for(c)

## Hours a crate has left, rounded down. Negative once it has turned.
func hours_left(c: Dictionary) -> int:
	return floori((shelf_for(c) - age(c)) / 60.0)

## Would this crate, sailing tonight to `port`, land sound?
func would_land(c: Dictionary, port: Dictionary, sail := -1.0) -> bool:
	if c.get("rot",false): return false
	var leave := next_sailing() if sail < 0.0 else sail
	var at_sea := voyage_minutes(port) * sea_ageing()
	return (leave - float(c.get("born", now()))) + at_sea < shelf_for(c)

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

## Your best shipper's level decides which ports send telegrams (each port has a `level`).
func shipper_level() -> int:
	var best := 1
	if town:
		for p in town.with_job("shipper"):
			best = maxi(best, int(town.level(p, "shipper")))
	return best

func open_ports() -> Array:
	var lv := shipper_level()
	return ports().filter(func(p): return int(p.get("level", 1)) <= lv)

func board_size() -> int:
	var n := int(data().get("board", 4))
	for u in upgrades():
		if owned.has(u.id):
			n += int(u.get("offers", 0))
	return n

## Each morning: one new telegram (two with the Telegraph Line) while the board has room.
func _roll_offers(fresh := -1) -> void:
	offers = offers.filter(func(o): return float(o.expires) > now())
	var new_ones := int(data().offers_per_day) if fresh < 0 else fresh
	for u in upgrades():
		if owned.has(u.id):
			new_ones += int(u.get("offers", 0))
	var want: int = mini(board_size() + offers.filter(func(o):return o.get("exclusive",false)).size(), offers.size() + new_ones)
	var open: Array = open_ports()
	var tries := 0
	while offers.size() < want and tries < 20 and not open.is_empty():
		tries += 1
		var p: Dictionary = open[_rng.randi() % open.size()]
		var buyers: Array = p.buyers
		# 20–100 crates to start; every completed order lifts the floor by 5 and the ceiling by 15.
		var span := size_range()
		var size := _rng.randi_range(span.x, span.y)
		var price := _rng.randi_range(int(p.price[0]), int(p.price[1]))
		# Ship within 1–2 days (one more for a big order); paid when the fruit lands.
		var ship_by: int = (town.day if town else 1) + _rng.randi_range(1, 2) + (1 if size > (span.x + span.y) / 2 else 0)
		var fresh_offer := _offer_from(p, String(buyers[_rng.randi() % buyers.size()]), size, price, 0.0)
		set_ship_by(fresh_offer, ship_by)
		offers.append(fresh_offer)
		news.emit("offer", fresh_offer)
	changed.emit()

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

## "Ship 8 crates by Day 2   •   Paid Day 3"
func terms(c: Dictionary) -> String:
	if not c.has("ship_by"): return "Due " + preload("res://scripts/ui/paper.gd").when(float(c.due))
	return "Ship by Day %d (6 pm)   •   Paid Day %d" % [int(c.ship_by), pay_day(c)]

## The size of the contract you signed most recently (the starter order before any).
func last_signed_crates() -> int:
	var last: Dictionary = {}
	for c in contracts:
		if last.is_empty() or float(c.get("signed", 0)) >= float(last.get("signed", 0)): last = c
	return int(last.crates) if not last.is_empty() else int(data().starter.crates)

## The first morning: two small sure things from Havana, and one regular order.
##   4 crates on today's ship, paid tomorrow ($20).  8 crates by Day 2, paid Day 3 ($32).
const STARTERS := [[4, 5, 1, "Gulf & Caribbean Fruit Co.", "A trial order. Get it on tonight's ship."],
	[8, 4, 2, "Havana Grocers' Guild", "Eight crates by tomorrow evening and we'll talk about more."]]
func first_offers() -> void:
	var p := port("havana")
	for s in STARTERS:
		var c := _offer_from(p, String(s[3]), int(s[0]), int(s[1]), 0.0, String(s[4]))
		c.price = int(s[1])   # the starters ignore Negotiation and the Accountant
		set_ship_by(c, int(s[2]))
		c.starter = true
		offers.append(c)
	_offered_day = town.day
	_roll_offers(1)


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
	return berth_problem(o)

static func origin(crate: Dictionary) -> String:
	return String(crate.get("source","ridge" if crate.get("red",false) else "port"))

func accept(id: int, source:="port") -> bool:
	if sign_problem(id) != "":
		return false
	var o := contract(id)
	offers.erase(o)
	o["source"]="port" if o.get("exclusive",false) else source
	o.landed = 0
	o.late = 0
	o.state = "open"
	o.paid = 0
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
	_pay(c, int(c.landed) * int(c.price), "%s, %s" % [c.buyer, c.city])
	var share=roundi(int(c.paid)*.05*int(town.civic.get("partners",0)))
	c.dividend=share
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

## A crate has reached the dock. Returns what happened: "pier", "sold", "spoiled".
func receive(c: Dictionary) -> String:
	if rotten(c):
		town._move(c, "spoiled")
		news.emit("rotted", {"where": "dock"})
		return "spoiled"
	if loading == 0 and spot_today < int(data().spot.per_day):
		spot_today += 1
		town._move(c, "sold")
		_sold(1)
		town.book(spot_price(), "sales", "Galley crate")
		return "sold"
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
func daily_yield(n: int) -> Array:
	var out := []
	for k in n: out.append(0)
	var hands := 0
	for p in town.with_job("farmer"): hands += town.minds(p)
	var plots: Array = town.plants()
	plots.sort_custom(func(a, b): return town.minutes_left(a) < town.minutes_left(b))
	var end := float(town.day - 1 + n) * 1440.0
	for q in plots.slice(0, hands):
		var born: float = now() + town.minutes_left(q)
		while born < end:
			var k: int = floori(born / 1440.0) + 1 - town.day
			if k >= 0 and k < n: out[k] += 1
			born += float(town.data().growth.new_minutes)
	return out

func capacity_plan(candidate:Dictionary={}) -> Dictionary:
	var orders=open_contracts()
	var priority=contract(loading)
	if priority in orders:
		orders.erase(priority)
		orders.push_front(priority)
	if not candidate.is_empty(): orders.append(candidate)
	var result={}
	var limit=now()
	for o in orders:
		var need=int(o.crates) if o==candidate else still_needed(o)
		result[o.id]={"left":need,"eta":0.,"first":0.,"reason":"","ships":{}}
		limit=maxf(limit,last_sailing(o))
		for v in voyages:
			if v.contract==o.id and v.arrive<=o.due:
				result[o.id].eta=maxf(result[o.id].eta,v.arrive)
	var stock=[]
	for x in town.crates_at("ship"): stock.append(x.duplicate())
	var hourly=0
	for worker in town.with_job("farmer"):
		if worker.state!="bonked": hourly+=town.haul_capacity(worker)
	var ready=town.auto_cart and hourly>0 and not town.replanting()
	if ready:
		var reserve=town.store_target()+maxi(0,int(town.civic.get("ration",0))-int(town.civic.get("meals",0)))
		var pipeline=[]
		for at in ["cart","hands","store","loose"]:
			for x in town.crates_at(at):
				if at=="hands" and x.by=="you": continue
				if at=="store" and reserve>0:
					reserve-=1
					continue
				if not rotten(x): pipeline.append(x.duplicate())
		var hands=0
		for p in town.with_job("farmer"): hands+=town.minds(p)
		var plots=town.plants()
		plots.sort_custom(func(a,b):return town.minutes_left(a)<town.minutes_left(b))
		for q in plots.slice(0,hands):
			var born=now()+town.minutes_left(q)
			while born<=limit:
				pipeline.append({"born":born,"strain":q.get("strain","")})
				born+=float(town.data().growth.new_minutes)
		pipeline.sort_custom(func(a,b):return a.born<b.born)
		# Allow one hour per trip at the crew’s carry capacity, plus daily meals.
		var available=now()
		var day=town.day
		var batch=0
		for x in pipeline:
			if floori(x.born/1440.)+1>day:
				day=floori(x.born/1440.)+1
				reserve+=int(town.civic.get("ration",0))
			if reserve>0:
				reserve-=1
				continue
			if batch==0 or x.born>available-60.:
				available=maxf(available,x.born)+60.
				batch=hourly
			batch-=1
			x.ready=available
			stock.append(x)
	stock.sort_custom(func(a,b):return a.born<b.born)
	var sail=next_sailing()
	var occupied={}
	# Each order gets a boat in turn; boats left over go round again for the big ones.
	var turns=[]
	for boat in boats(): turns.append_array(orders)
	while sail<=limit:
		for o in turns:
			if occupied.get(sail,[]).size()>=boats(): break
			var row=result[o.id]
			if row.left==0 or sail>last_sailing(o): continue
			var dest=port(o.port)
			var take=[]
			for x in stock:
				if x.get("ready",0)>sail or origin(x)!=o.get("source","port"): continue
				if matches(x,o) and would_land(x,dest,sail): take.append(x)
				if take.size()>=mini(row.left,hold_size()): break
			if take.is_empty(): continue
			for x in take: stock.erase(x)
			occupied[sail]=occupied.get(sail,[])+[o.id]
			row.ships[sail]=row.ships.get(sail,0)+take.size()
			row.left-=take.size()
			if row.first==0: row.first=sail
			row.eta=maxf(row.eta,sail+voyage_minutes(dest))
		sail+=1440.
	for o in orders:
		var row=result[o.id]
		if row.left>0:
			row.reason="Short %d by last sailing"%row.left
			if next_sailing()>last_sailing(o): row.reason="Last sailing missed"
			elif occupied.has(last_sailing(o)) and occupied[last_sailing(o)].size()>=boats() and o.id not in occupied[last_sailing(o)]: row.reason+=" • Ship booked"
			elif not ready: row.reason+=" • Assign farmers and select Dock"
		if o==candidate:
			if berth_problem(o)!="": row.reason=berth_problem(o)
			elif orders.any(func(q):return q!=candidate and result[q.id].left>0): row.reason="Signed work at risk"
	return result

func _sail() -> void:
	_sailed_day = town.day
	var served=[]
	var queue=open_contracts()
	var first=contract(loading)
	if first in queue:
		queue.erase(first)
		queue.push_front(first)
	# Every order gets a boat before any gets a second one.
	var again:=false
	for boat in boats():
		if _depart(queue,served,again): continue
		if served.is_empty(): break
		served.clear()
		again=true
		if not _depart(queue,served,again): break

## Loads and sends one boat. False if there was nothing for it to take.
func _depart(queue:Array,served:Array,again:=false) -> bool:
	var c := contract(loading)
	if c.get("state", "") != "open":
		return false
	var pier: Array = town.crates_at("ship")
	if pier.is_empty(): return false
	var leave := now()
	var take=[]
	var p={}
	pier.sort_custom(func(a,b):return a.born<b.born)
	# Follow the same priority as the dashboard. If the selected buyer has
	# no eligible cargo, use a spare sailing for another signed customer.
	for order in queue:
		if order.id in served: continue
		var needed=mini(hold_size(),still_needed(order))
		if needed==0 or leave>last_sailing(order)+1.: continue
		p=port(order.port)
		for x in pier:
			if matches(x,order) and origin(x)==order.get("source","port") and would_land(x,p,leave): take.append(x)
			if take.size()==needed: break
		if not take.is_empty():
			c=order
			break
	if take.is_empty():
		if served.is_empty() and not again: news.emit("stayed", {"city":c.city})
		return false
	served.append(c.id)
	var arrive := leave + voyage_minutes(p)
	for x in take:
		town._move(x, "sea")
	voyages.append({"contract": int(c.id), "city": String(c.city), "sail": leave, "arrive": arrive, "good": take.size(), "bad": 0,
		"ids": take.map(func(x): return int(x.id))})
	if still_needed(c)==0:
		for other in open_contracts():
			if still_needed(other)>0:
				loading=other.id
				break
	news.emit("sailed", {"city": c.city, "crates": take.size(), "arrive": arrive})
	changed.emit()
	return true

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

func tick() -> void:
	var t := now()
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
		if x.at in ["loose", "store", "cart", "ship", "hands"] and not x.get("rot", false) and rotten(x):
			x.rot = true
			town.crate_changed.emit(int(x.id))
			news.emit("rotted", {"where": x.at})

# ---------------------------------------------------------------- upgrades

func upgrade_problem(id: String) -> String:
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
	offers = s.get("offers", [])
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
			for k in ["id", "crates", "price", "hours", "landed", "late", "paid"]:
				if c.has(k):
					c[k] = int(c[k])
	for v in voyages:
		v.contract = int(v.contract)
		v.good = int(v.good)
		v.ids = Array(v.get("ids", [])).map(func(x): return int(x))
	changed.emit()
