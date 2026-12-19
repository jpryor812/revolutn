extends RefCounted
## Contracts, sailings and rot. A crate starts ageing the minute it's cut. Crates taken to the
## dock wait on the pier until the fleet sails at noon, starting with the priority contract. Trips
## take whole days, so boats leave at noon and land (and pay) at noon.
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

## Whole days, at least one: out at noon, in at noon. `crewed` is left from when shippers sped ships up.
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
	var f := 1.0
	for u in upgrades():
		if owned.has(u.id) and u.has("voyage_age"):
			f *= float(u.voyage_age)
	return f

func hold_size(kind:="") -> int:
	if kind=="": kind="coaster" if town and "coaster" in fleet() else "schooner"
	var n:int = int(data().fleet[kind].hold)+(4*town.specialist("Engineer") if town else 0)
	for u in upgrades():
		if owned.has(u.id):
			n += int(u.get("hold", 0))
	return n

const MAX_BOATS := 6
const CLASSES := ["schooner","coaster","freighter","liner"]

func fleet() -> Array:
	return town.civic.get("fleet",["schooner"]) if town else ["schooner"]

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
	return int(data().fleet[kind].price) if boats()<MAX_BOATS and data().fleet.has(kind) else 0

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
func hold_room(o:Dictionary) -> int:
	var queue:=open_contracts()
	queue.sort_custom(func(a,b): return last_sailing(a)<last_sailing(b))
	queue.append(o)
	var left:={}
	for c in queue: left[c.id]=int(c.crates) if is_same(c,o) else still_needed(c)
	var sail:=next_sailing()
	while sail<=last_sailing(o)+1.:
		var free:Array=fleet().duplicate()
		while not free.is_empty():
			var before:=free.size()
			for c in queue:
				if left[c.id]<=0 or sail>last_sailing(c)+1.: continue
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
func would_land(c: Dictionary, port: Dictionary, sail := -1.0, kind := "") -> bool:
	if c.get("rot",false): return false
	var leave := next_sailing() if sail < 0.0 else sail
	var at_sea := voyage_minutes(port,true,kind) * sea_ageing()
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

## Your best salesperson's level decides which ports send telegrams (each port has a `level`).
func sales_level() -> int:
	var best := 1
	if town:
		for p in town.with_job("shipper"):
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
	return base + roundi(base * bonus(c) / 100.0)

func bonus(c: Dictionary) -> int:
	return int(c.get("bonus", 0 if c.has("signed") else (town.sales_bonus() if town else 0)))

## "35 crates × $4 + 8% = $151"
func sum_text(c: Dictionary) -> String:
	var more := bonus(c)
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
		if simple: _fit(fresh_offer, 1 if index == 0 else (2 if start else 4))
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

## "Ship by Day 2 (noon)   •   Paid Day 3"
func terms(c: Dictionary) -> String:
	if not c.has("ship_by"): return "Due " + preload("res://scripts/ui/paper.gd").when(float(c.due))
	return "Ship by Day %d (noon)   •   Paid Day %d" % [int(c.ship_by), pay_day(c)]

## The size of the contract you signed most recently (the starter order before any).
func last_signed_crates() -> int:
	var last: Dictionary = {}
	for c in contracts:
		if last.is_empty() or float(c.get("signed", 0)) >= float(last.get("signed", 0)): last = c
	return int(last.crates) if not last.is_empty() else int(data().starter.crates)

## The first morning: two small sure things from Havana, and one regular order.
##   4 crates on tomorrow's noon ship, paid Day 3 ($20).  8 crates by Day 3, paid Day 4 ($32).
const STARTERS := [[4, 5, 2, "Gulf & Caribbean Fruit Co.", "A trial order. Get it on tomorrow's noon ship."],
	[8, 4, 3, "Havana Grocers' Guild", "Eight crates in two days and we'll talk about more."]]
func first_offers() -> void:
	var p := port("havana")
	for s in STARTERS:
		var c := _offer_from(p, String(s[3]), int(s[0]), int(s[1]), 0.0, String(s[4]))
		c.price = int(s[1])   # the starters ignore Negotiation and the Accountant
		set_ship_by(c, int(s[2]))
		c.starter = true
		offers.append(c)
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
## Days are counted noon to noon, as the boats see them: index 0 is what can still make today's
## sailing (nothing once it has gone), index 1 everything after that up to tomorrow's, and so on.
const TO_PIER := 60.0   # minutes from the tree to the pier, as in capacity_plan
func daily_yield(n: int) -> Array:
	var out := []
	for k in n: out.append(0)
	var hands := 0
	for p in town.with_job("farmer"): hands += town.minds(p)
	var plots: Array = town.plants()
	plots.sort_custom(func(a, b): return town.minutes_left(a) < town.minutes_left(b))
	var noon := float(town.day - 1) * 1440.0 + float(data().sail_hour) * 60.0
	for q in plots.slice(0, hands):
		var born: float = now() + town.minutes_left(q)
		while true:
			var k: int = maxi(0 if next_sailing() <= noon else 1, ceili((born + TO_PIER - noon) / 1440.0))
			if k >= n: break
			out[k] += 1
			born += town.grow_minutes()
	return out

func capacity_plan(candidate:Dictionary={}, hulls:Array=fleet()) -> Dictionary:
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
				born+=town.grow_minutes()
		pipeline.sort_custom(func(a,b):return a.born<b.born)
		# Allow one hour per trip at the crew’s carry capacity, plus daily meals.
		var available=now()
		var day=town.day
		var batch=0
		for x in pipeline:
			if floori(x.born/1440.)+1>day:
				day=floori(x.born/1440.)+1
				reserve+=int(town.civic.get("ration",0))+town.Shops.stand_crates(town)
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
	while sail<=limit and (loading!=0 or not candidate.is_empty()):
		for loadout in manifests(orders,stock,sail,result,hulls):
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
			if loading==0 and candidate.is_empty(): row.reason="Galley sales active • choose Load first"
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
func manifests(queue:Array,stock:Array,leave:float,rows:Dictionary,hulls:Array) -> Array:
	var free=hulls.duplicate()
	var loads=[]
	while not free.is_empty():
		var start=free.size()
		for o in queue:
			if rows[o.id].left<=0 or leave>last_sailing(o)+1.: continue
			var p=port(o.port)
			var kinds=["coaster","schooner"]
			if queue.any(func(q): return tier(q.port)>0 and rows[q.id].left>0): kinds.reverse()
			for kind in kinds:
				if kind not in free or (kind=="schooner" and tier(o.port)>0): continue
				var arrival=leave+voyage_minutes(p,true,kind)
				if arrival>o.due+1.: continue
				var take=[]
				var cap=mini(rows[o.id].left,hold_size(kind))
				for x in stock:
					if x.get("ready",0)>leave or origin(x)!=o.get("source","port"): continue
					if matches(x,o) and would_land(x,p,leave,kind): take.append(x)
					if take.size()==cap: break
				if take.is_empty(): continue
				for x in take: stock.erase(x)
				free.erase(kind)
				rows[o.id].left-=take.size()
				loads.append({"order":o,"boat":kind,"take":take,"arrive":arrival})
				break
			if free.is_empty(): break
		if start==free.size(): break
	return loads

func _sail() -> void:
	_sailed_day=town.day
	var queue=open_contracts()
	if loading==0: return
	var first=contract(loading)
	if first in queue:
		queue.erase(first)
		queue.push_front(first)
	var rows={}
	for o in queue: rows[o.id]={"left":still_needed(o)}
	var pier=town.crates_at("ship")
	pier.sort_custom(func(a,b):return a.born<b.born)
	# Out on the stroke of noon, so they land on it too.
	var noon:=floorf(now()/1440.)*1440.+float(data().sail_hour)*60.
	var loads=manifests(queue,pier,noon,rows,fleet())
	if loads.is_empty() and not queue.is_empty() and not pier.is_empty(): news.emit("stayed",{"city":queue[0].city})
	for batch in loads: _depart(batch,noon)

func _depart(batch:Dictionary,leave:float) -> void:
	var take:Array=batch.take
	var c:Dictionary=batch.order
	var arrive=batch.arrive
	for x in take:
		town._move(x, "sea")
	voyages.append({"boat":batch.boat,"contract": int(c.id), "city": String(c.city), "sail": leave, "arrive": arrive, "good": take.size(), "bad": 0,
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
	# Orders from when ships left at 6 pm: same last day, but the noon boat lands a little later.
	for c in offers + open_contracts():
		if c.has("ship_by"):
			c.due = maxf(float(c.due), last_sailing(c) + voyage_minutes(port(String(c.port))) + 360.0)
	for v in voyages:
		v.contract = int(v.contract)
		v.good = int(v.good)
		v.ids = Array(v.get("ids", [])).map(func(x): return int(x))
	changed.emit()
