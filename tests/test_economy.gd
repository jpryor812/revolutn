extends SceneTree
## Plays the real town rules (scripts/town/town.gd) through midnight, for five days,
## with several kinds of boss and three levels of shooting. No scene: people walk straight
## lines, and the noon raid is a small model calibrated on real raids (RAID below; the real
## thing is played by tests/test_raid_numbers.gd). Writes the table for docs/ECONOMY.md.
## Run: Godot --headless --path . -s res://tests/test_economy.gd

const Town = preload("res://scripts/town/town.gd")
const Stock = preload("res://scripts/core/inventory.gd")

const STEP := 2.0                 # real seconds per tick
const DAYS := 5
## Shots that land, by player: thumbs vary.
const SKILL := {"poor": 0.22, "fair": 0.42, "good": 0.65}
const RAID := {"seconds": 130.0, "player_shots_per_second": 0.32, "crates_each": 1.4, "headshots": 0.2, "guard_seconds": 48.0, "guard_out": 0.45, "wall": 0.35}

## What each kind of boss does. jobs: in the order people are hired (see data/town.json).
const STYLES := {
	"steady": {"about": "4 farmers, 1 shipper, 1 guard, gradual replanting",
		"jobs": {"chencho": "farmer", "nico": "farmer", "tomas": "farmer", "beto": "farmer", "nena": "shipper", "lupe": "guard"},
		"suckers": 4, "ammo": 1, "walls": 1, "helps": true},
	"careful": {"about": "3 farmers, 1 shipper, 2 guards, walls first, two crates of ammo",
		"jobs": {"chencho": "farmer", "nico": "farmer", "tomas": "farmer", "nena": "shipper", "lupe": "guard", "beto": "guard"},
		"suckers": 4, "ammo": 2, "walls": 3, "helps": true},
	"greedy": {"about": "5 farmers, 1 shipper, nobody on guard, sells every crate it can",
		"jobs": {"chencho": "farmer", "nico": "farmer", "tomas": "farmer", "lupe": "farmer", "beto": "farmer", "nena": "shipper"},
		"suckers": 6, "ammo": 0, "walls": 0, "reserve": 0, "helps": true},
	"all guards": {"about": "6 guards, nobody in the field; sends half back to work on Day 2",
		"jobs": {"chencho": "guard", "nico": "guard", "tomas": "guard", "nena": "guard", "lupe": "guard", "beto": "guard"},
		"later": {"chencho": "farmer", "nico": "farmer", "nena": "shipper"},
		"suckers": 4, "ammo": 1, "walls": 1, "helps": true},
	"trigger-happy": {"about": "as steady, but empties every crate it can reach at the soldiers",
		"jobs": {"chencho": "farmer", "nico": "farmer", "tomas": "farmer", "beto": "farmer", "nena": "shipper", "lupe": "guard"},
		"suckers": 4, "ammo": 6, "walls": 0, "waste": 0.45, "helps": true},
	"sleepy": {"about": "hires two people, never replants, never builds the cart, carries a few crates down by hand",
		"jobs": {"chencho": "farmer", "tomas": "farmer"}, "suckers": 0, "ammo": 1, "walls": 0, "no_cart": true, "helps": true, "contracts": false},
	"broke by noon": {"about": "spends every last dollar on wood before hiring anyone, then has to dig itself out",
		"jobs": {"chencho": "farmer", "nico": "farmer", "lupe": "guard", "nena": "shipper"}, "suckers": 25, "ammo": 1, "walls": 0, "broke": true, "helps": true},
}

var failures := 0
var rng := RandomNumberGenerator.new()

func _check(label: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _new_town() -> RefCounted:
	var town = Town.new()
	var stock = Stock.new()
	stock.reset()
	town.stock = stock
	town.civic.accepted = true
	town.civic.bundle = Town.int_cost(Town.recipe("38_revolver").cost)
	# The simulation skips the requests: Nico and Nena are here from the start (in the game
	# they move in once their house is rebuilt), standing in for the six-person crew.
	for id in ["nico", "nena"]: town.person(id).arrives = 1
	return town

## Runs the clock to `until` (game minutes). The boss lends a hand with crates if he helps.
func _until(town, until: float, style: Dictionary, boss: Dictionary) -> void:
	while town.minute < until:
		town.tick(STEP, STEP / 2.0)
		if not town.alarm and town.plot_owned and town.count("store")>0 and town.plants().size()+town.suckers < int(style.get("target",4)):
			if town.earmark(): town.set_reserve(town.reserve-1)
		if style.helps and town.minute > 400.0:
			_lend_a_hand(town, style, boss)

## The player's own two hands: one crate at a time, at a walk with it and a jog back.
func _lend_a_hand(town, style: Dictionary, boss: Dictionary) -> void:
	boss.busy = float(boss.get("busy", 0.0)) - STEP
	if boss.busy > 0.0 or town.alarm:
		return
	if int(boss.get("crate", 0)) > 0:
		town.put_crate(int(boss.crate), boss.to)
		boss.crate = 0
	var to := Vector2.INF
	var from: Array = []
	if town.cart.built and town.cart.state == "parked" and not town.cart.asked and town.count("cart") < town.cart_room():
		to = town.cart_pos()
		from = town.crates_at("store").slice(0, maxi(town.count("store") - int(town.reserve), 0))
	elif not town.cart.built and (town.minute < 690.0 or town.minute > 800.0) and town.minute < 1050.0:
		to = Town.VL.DOCK   # no cart: walk them down to the pier, keeping one to shoot
		from = town.crates_at("store").slice(town.reserve)
	if from.is_empty():
		return
	boss.crate = int(from[0].id)
	boss.to = to
	town.take_crate(boss.crate)
	var walk: float = Town.VL.STOREHOUSE.distance_to(to)
	boss.busy = walk / 2.6 + walk / 5.2 + 3.0

## The noon raid: how many get past the player and the guards, and what they carry off.
func _raid(town, style: Dictionary, skill: float) -> void:
	var left := float(town.raid_size())
	var shots := 0
	if town.crafted.has("38_revolver"):
		shots = 20 if town.day == 1 else 6
		for i in int(style.ammo):
			if town.fire_crate():
				shots += town.shots_per_crate()
	var durability := 50.0 if town.day == 1 else 75.0
	var fired := minf(shots, RAID.seconds * RAID.player_shots_per_second)
	var acc := skill * (1.0 - float(style.get("waste", 0.0)))
	left -= fired * acc * (1.0 + RAID.headshots) * 20.0 / durability
	for g in town.with_job("guard"):
		var guard_shots := 12.0
		if town.count("store") > 0 and town.fire_crate("guards"):
			guard_shots += town.shots_per_crate()
		var time: float = RAID.guard_seconds * (0.5 if rng.randf() < RAID.guard_out else 1.0)
		left -= minf(guard_shots, time / 1.5) * (0.38 + (0.12 if g.talent == "guard" else 0.0)) * 20.0 / durability
	left -= float(style.walls) * RAID.wall
	var thieves := clampi(roundi(left + rng.randf_range(-1.0, 1.0)), 0, town.raid_size())
	# Model the cash collected from the defeated soldiers, one bag per knockout.
	if style.helps:
		for i in clampi(floori(town.raid_size()-maxf(left,0)),0,town.raid_size()):
			town.book(rng.randi_range(1,4),"finds","Recovered coins")
	town.set_alarm(true)
	for i in int(RAID.seconds / STEP):
		town.tick(STEP, STEP / 2.0)
	for i in roundi(thieves * RAID.crates_each):
		var id := 0
		for at in ["loose", "store", "cart"]:
			if id == 0 and town.count(at) > 0 and not (at == "cart" and town.cart.state != "parked"):
				id = int(town.crates_at(at)[0].id)
				if not town.steal_crate(id):
					id = 0
		if id == 0:
			for q in town.plots:
				if id == 0 and q.planted:
					id = town.strip_plant(int(q.i))
		if id > 0:
			town.crate_lost(id)
	# One in three poor shots also ends up hatless.
	if rng.randf() < (0.45 - skill * 0.5) * (1.0 if thieves > 0 else 0.4):
		town.book(-mini(town.money, Town.price("hat")), "mishap", "Buying back your hat")
	town.set_alarm(false)

func _day(town, style: Dictionary, skill: float) -> Dictionary:
	var boss := {}
	style.target = mini(12, 2+town.day*2) if style.suckers > 0 else 2
	town.set_reserve(maxi(0,style.target-town.plants().size()-town.suckers)+int(style.ammo))
	if town.day == 1:
		_until(town, 435.0, style, boss)
		town.buy_plot()
		_wire(town, style)
		if style.get("broke",false): town.buy_material("wood",town.money)
		_until(town, 450.0, style, boss)
		for id in style.jobs:
			town.hire(id, style.jobs[id])
		_until(town, 480.0, style, boss)
		town.stock.add("wood", 30)           # the fallen windmill and a few roof sheets
		town.stock.add("scrap_metal", 16)
		_until(town, 495.0, style, boss)
		_craft_and_build(town, style)
	else:
		_wire(town, style)
		for id in style.get("later", {}):
			town.assign(id, style.later[id])
		for id in ["nico", "nena"]:
			if int(town.person(id).arrives) <= town.day and not town.person(id).hired:
				town.hire(id, "farmer")
	_until(town, 495.0 if town.day == 1 else 720.0, style, boss)
	_craft_and_build(town, style)
	_raid(town, style, skill)
	_until(town,1080,style,boss)
	var pay: Dictionary = town.payday()
	_until(town,1440,style,boss)
	var books: Dictionary = town.summary()
	books["owed"] = pay.owed
	books["store"] = town.count("store") + town.count("loose") + town.count("cart")
	return books

## Reads the morning cables: signs the nearby ports first (Havana, New Orleans), as many as
## the office allows. "sleepy" never signs anything and lives on the galley's $2.
func _wire(town, style: Dictionary) -> void:
	if not style.get("contracts", true):
		return
	var t: RefCounted = town.trade
	var board: Array = t.offers.duplicate()
	board.sort_custom(func(a, b): return int(a.crates) * int(a.price) > int(b.crates) * int(b.price))
	for o in board:
		if t.open_contracts().size() >= t.slots():
			break
		if float(o.hours) <= 40.0 and t.sign_problem(int(o.id)) == "" and t.last_sailing(o) > t.now():
			t.accept(int(o.id))

func _craft_and_build(town, style: Dictionary) -> void:
	if town.can_craft("38_revolver"):
		town.craft("38_revolver")
	if not style.get("no_cart", false) and not town.cart.built and town.cart_problem() == "":
		town.build_cart()

func play(name: String, skill_name: String, seed_value: int) -> Dictionary:
	rng.seed = seed_value
	var style: Dictionary = STYLES[name].duplicate(true)
	var town = _new_town()
	var days: Array = []
	for d in DAYS:
		var books := _day(town, style, SKILL[skill_name])
		books["cash"] = town.money
		days.append(books)
		_invariants(town, name)
		town.next_day()
	town.stock.free()
	return {"days": days, "money": town.money}

var _broken := {}
func _invariants(town, name: String) -> void:
	if town.money < 0:
		_broken["%s: money went negative" % name] = true
	for c in town.crates:
		if not c.at in ["loose", "hands", "store", "cart", "sold", "fired", "stolen","seed", "ship", "sea", "landed", "spoiled"]:
			_broken["%s: crate %d is nowhere (%s)" % [name, c.id, c.at]] = true
	var booked := 0
	for line in town.ledger:
		booked += int(line.amount)
	if booked + Town.price("start") != town.money:
		_broken["%s: the books don't add up" % name] = true

## The proof that there's no dead end: the worst morning we can invent, played by a poor shot
## who starts paying attention. Nothing in the cash box, wages owed, no suckers, every crate
## gone, no cart, no gun, only the two old plants.
func _recovery() -> void:
	for skill in ["poor", "fair"]:
		rng.seed = 77
		var town = _new_town()
		town.plot_owned = true
		town.money = 0
		town.book(0, "mishap", "Everything went wrong")
		town.owed = 6
		town.day = 2
		town.minute = 360.0
		town.stock.set_counts({})
		var style := {"jobs": {}, "suckers": 2, "ammo": 1, "walls": 0, "helps": true}
		for id in ["chencho", "nico"]:
			town.hire(id, "farmer")
		var cash: Array = []
		for d in 5:
			if d == 1:
				town.stock.add("wood", 30)      # the wrecks are still there to scrap: time, not money
				town.stock.add("scrap_metal", 16)
				town.hire("nena", "shipper")
				town.hire("lupe", "guard")
				style.walls = 3                     # and two barricades and a wall out of the same timber
			if town.plants().size()>=6 and town.capacity()==8: town.expand()
			_day(town, style, SKILL[skill])
			cash.append(town.money)
			town.next_day()
		print("  from nothing, %s shot: cash after each day %s" % [skill, cash])
		_check("from $0, wages owed and no crates, a %s shot is back in business in five days (gun %s, cart %s, %d plants, $%d, owed $%d)" % [skill, town.crafted.has("38_revolver"), town.cart.built, town.plants().size(), town.money, town.owed],
			town.money - town.owed >= 10 and town.plants().size() >= 12 and town.crafted.has("38_revolver") and town.cart.built)
		town.stock.free()

func _run() -> void:
	print("TEST: economy")
	var seeds := 2
	var table := {}
	for name in STYLES:
		table[name] = {}
		for skill in SKILL:
			var sum := {"trading": 0.0, "cash1": 0.0, "cash": [0.0, 0.0, 0.0, 0.0, 0.0], "sold": 0.0, "stolen": 0.0, "fired": 0.0, "low": INF, "end_low": INF, "owed": 0, "trades": [0.0, 0.0, 0.0, 0.0, 0.0]}
			for s in seeds:
				var r := play(name, skill, 1900 + s)
				var first: Dictionary = r.days[0]
				sum.trading += float(first.trading) / seeds
				sum.cash1 += float(first.cash)/seeds
				sum.sold += float(first.crates_sold) / seeds
				sum.stolen += float(first.crates_stolen) / seeds
				sum.fired += float(first.crates_fired) / seeds
				for d in DAYS:
					sum.cash[d] += float(r.days[d].cash) / seeds
					sum.trades[d] += float(r.days[d].trading) / seeds
					sum.low = minf(sum.low, r.days[d].cash)
					sum.owed = maxi(sum.owed, int(r.days[d].owed))
				sum.end_low = minf(sum.end_low, r.days[-1].cash)
			table[name][skill] = sum
	print("\n| style | shooting | Day 1: sold | fired | stolen | Day 1 trading | cash after Day 1 | Day 2 | Day 3 | Day 4 | Day 5 |")
	print("|---|---|---|---|---|---|---|---|---|---|---|")
	for name in table:
		for skill in table[name]:
			var t: Dictionary = table[name][skill]
			print("| %s | %s | %.1f | %.1f | %.1f | %+.0f | %.0f | %.0f | %.0f | %.0f | %.0f |" % [name, skill, t.sold, t.fired, t.stolen, t.trading, t.cash[0], t.cash[1], t.cash[2], t.cash[3], t.cash[4]])
	print("")
	for b in _broken:
		_check(b, false)
	_check("the books always add up and money is never negative", _broken.is_empty())
	var normal: Dictionary = table["steady"]["fair"]
	_check("contracts pay off: by Day 3 the steady farm is ahead of the one that never signs", normal.cash[2] > table["sleepy"]["fair"].cash[2])
	_check("cash left for construction ($%.0f in hand)" % normal.cash1, normal.cash1 >= 16.0)
	var stuck: Array = []
	for name in table:
		for skill in table[name]:
			var t: Dictionary = table[name][skill]
			# Stuck = losing money on Days 4 and 5 together without the cash to change course.
			if t.trades[3] + t.trades[4] <= 0.0 and t.cash[4] < 30.0:
				stuck.append("%s/%s" % [name, skill])
	print("  losing money on Days 4 and 5 with under $30 left: ", stuck)
	_check("no style ends up stuck, even one that never changes its ways", stuck.is_empty())
	_recovery()
	var best := {}
	for skill in SKILL:
		for d in [0, DAYS - 1]:
			var top := ""
			for name in table:
				if top == "" or table[name][skill].cash[d] > table[top][skill].cash[d]:
					top = name
			best["%s, Day %d" % [skill, d + 1]] = top
	print("  best style by shooting and day: ", best)
	var winners := {}
	for k in best:
		winners[best[k]] = true
	_check("no single style is always best (%s)" % ", ".join(winners.keys()), winners.size() >= 2)
	_check("ignoring the farm costs you by Day 3", table["all guards"]["fair"].cash[2] < normal.cash[2])
	_check("shooting every crate costs you", table["trigger-happy"]["fair"].cash[4] < table["steady"]["fair"].cash[4])
	print("ECONOMY TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
