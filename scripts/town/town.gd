extends RefCounted
## The town: money, people and their jobs, banana plants, crates, the cart and the books.
## Pure rules with no scene, so the economy test can play whole days in a second
## (tests/test_economy.gd). scripts/town/town_world.gd shows it in 3D; the overhead view
## reads and commands the same object. Every call, signal and shape: docs/TOWN_API.md.
##
## Places are hilltop-local metres (village_layout.gd). Walking is real: people cross the
## ground at walking speed, and each crate is somewhere at every moment.

const VL = preload("res://scripts/world/village_layout.gd")
const DATA_PATH := "res://data/town.json"
const Shops=preload("res://scripts/town/shops.gd")
const JOBS := ["stand","rum","canoe","arms","idle", "farmer", "shipper", "guard", "logger", "miner", "recruiter", "botanist"]
const JOB_NAMES := {"stand":"Vendor","rum":"Bartender","canoe":"Boatwright","arms":"Dealer","idle": "Free", "farmer": "Farmer", "shipper": "Salesperson", "guard": "Guard", "logger":"Lumberjack","miner":"Miner","recruiter":"Recruiter","botanist":"Botanist"}
const STAGE_NAMES := ["sucker", "growing", "flowering", "ripe"]
const SAVE_VERSION := 3
const Trade = preload("res://scripts/town/trade.gd")

signal money_changed(money: int, change: int, reason: String)
signal person_changed(id: String)          ## hired, job, post, bonked or back on their feet
signal plot_changed(index: int)            ## planted, next stage, picked, stripped
signal crate_changed(id: int)              ## a crate is somewhere new
signal cart_changed                        ## built, sent, unloading, home
signal ledger_changed
## Moments worth a sound, a toast or an objective: see docs/TOWN_API.md for the kinds.
signal happened(kind: String, info: Dictionary)

static var _data := {}

var day := 1
var minute := 360.0
var money := 0
var plot_owned := false
var suckers := 0
## Keep these crates in the storehouse for planting or ammunition.
var reserve := 2
## Deliver surplus fruit by hand or send the cart as soon as loading is complete.
var auto_cart := true
var alarm := false
var civic := {}
var towers := {}
var cover_sites := []
var people: Array = []
var plots: Array = []
var crates: Array = []
var cart := {}
var crafted := {}
var ledger: Array = []

var owed := 0                              # wages still owed from bad days
var paid_day := 0
var sold_today := 0
## Anything with can_afford(cost), spend(cost), add(id, n) and count(id): the Inventory.
var stock = null
## (from, to) -> PackedVector2Array of local points to walk. Straight lines without it.
const General=preload("res://scripts/town/general.gd")
var difficulty:="Normal"
## Bananas it takes to bring a knocked-out worker round (0 = they get up on their own).
var revive_bananas := 0
var paths := Callable()
## (who: Dictionary) -> bool: true while something (the player) stands in the cart's way.
var cart_blocked := Callable()
var _next_crate := 1
var trade: RefCounted = Trade.new(self)  ## contracts, sailings, rot: scripts/town/trade.gd
var _assign_dirty := true


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data

static func price(key: String) -> int:
	return int(data().money[key])

func _init() -> void:
	new_game()

func new_game() -> void:
	var d := data()
	civic = {"fleet":["schooner"],"free_starter":true,"slots":8,"expanded":false,"timber":{}, "awake":0.0, "seed_reserve":true, "name":"J. Peel", "company":"Banana Company", "xp":{}, "seed":[], "daily":false, "bonus_until":0,
		"projects":{}, "fruit":{}, "drops":[], "hat":false, "suit":false, "gear":0, "wire":0, "watch":0, "radio":0,
		"caps":0, "pants":0, "blasters":0, "seal":false, "accepted":false}
	day = 1
	minute = 360.0
	money = int(d.money.start)
	plot_owned = false
	suckers = 0
	alarm = false
	crafted = {}
	ledger = []
	reserve = 2
	auto_cart = true
	owed = 0
	paid_day = 0
	sold_today = 0
	crates = []
	_next_crate = 1
	cart = {"built": false, "state": "none", "s": 0.0, "driver": "", "wait": 0.0, "asked": false}
	people = []
	for i in d.people.size():
		var row: Dictionary = d.people[i]
		var home: Vector2 = VL.HUTS[i % VL.HUTS.size()] + Vector2(3.2, -1.5 + 3.0 * float(i / VL.HUTS.size()))
		var start := VL.PLAZA + Vector2(-9.0 + 2.6 * i, -7.5 - 1.5 * (i % 2)) if i < 6 else home
		people.append({"id": String(row.id), "name": String(row.name), "talent": String(row.talent), "art": String(row.art),
			"tint": String(row.tint), "about": String(row.about), "line": String(row.line), "thanks": String(row.hired),
			"arrives": int(row.get("arrives", 1)), "home": home, "spot": start, "hired": false, "job": "idle", "post": -1,
			"pos": start, "facing": Vector2(0, 1), "state": "idle", "moving": false, "carrying": [], "bonked": 0.0,
			"task": {}, "path": PackedVector2Array(), "worked": false, "gun": String(OWN_GUNS.get(String(row.id), ""))})
	plots = []
	var f := VL.FIELD
	for row in int(d.field.rows):
		for col in int(d.field.columns):
			var at := f.position + Vector2(2.0 + col * (f.size.x - 4.0) / (int(d.field.columns) - 1), 2.0 + row * (f.size.y - 4.0) / (int(d.field.rows) - 1))
			plots.append({"i": plots.size(), "pos": at, "planted": false, "old": false, "growth": 0.0, "stage": -1, "care": 0.0, "bore": 0, "minder": ""})
	for i in d.field.old_plants:
		var p: Dictionary = plots[int(i)]
		p.planted = true
		p.old = true
		p.growth = 1.0 - float(d.growth.old_minutes_left) / float(d.growth.new_minutes)
		p.stage = _stage_of(p)
	_assign_dirty = true
	trade.reset()
	trade.first_offers()

# ---------------------------------------------------------------- money and the books

## Adds (or with a minus, takes) money and writes a line in the books. `kind` is one of
## "plot", "suckers", "horse", "materials", "sales", "wages", "mishap", "plan".
func book(amount: int, kind: String, label: String) -> void:
	money += amount
	ledger.append({"day": day, "minute": int(minute), "kind": kind, "label": label, "amount": amount})
	money_changed.emit(money, amount, label)
	ledger_changed.emit()

func can_pay(amount: int) -> bool:
	return money >= amount

## One day's books: {sales, wages, suckers, materials, mishap, plot, horse, plan, crates_sold,
## earned, running, invested, trading, net, cash}. Costs are positive numbers.
func summary(which := day) -> Dictionary:
	var out := {"dividends":0, "civic":0, "finds":0, "sales": 0, "wages": 0, "suckers": 0, "materials": 0, "mishap": 0, "plot": 0, "horse": 0, "plan": 0}
	for line in ledger:
		if int(line.day) == which:
			var kind := String(line.kind)
			out[kind] = int(out.get(kind, 0)) + (int(line.amount) if kind in ["sales","finds"] else -int(line.amount))
	out["earned"] = out.sales + out.finds
	out["running"] = out.wages + out.dividends + out.suckers + out.materials + out.mishap
	out["invested"] = out.civic + out.plot + out.horse + out.plan
	out["trading"] = out.earned - out.running        # what the day's work made
	out["net"] = out.trading - out.invested
	out["cash"] = money
	out["crates_sold"] = crates.filter(func(c): return c.at == "sold" and int(c.day) == which).size()
	out["crates_fired"] = crates.filter(func(c): return c.at == "fired" and int(c.day) == which).size()
	out["crates_stolen"] = crates.filter(func(c): return c.at == "stolen" and int(c.day) == which).size()
	return out

## What the next crate sells for today, after `sold` already sold.
static func crate_price(sold: int) -> int:
	var m: Dictionary = data().market
	var n := sold
	for i in m.depth.size():
		if n < int(m.depth[i]):
			return int(m.prices[i])
		n -= int(m.depth[i])
	return int(m.prices[-1])

# ---------------------------------------------------------------- buying

func buy_plot() -> bool:
	if plot_owned or not can_pay(price("plot")):
		return false
	plot_owned = true
	book(-price("plot"), "plot", "The banana field")
	happened.emit("plot_bought", {})
	return true

func set_reserve(n: int) -> void:
	civic.seed_reserve = false
	reserve = clampi(n,0,20)

func update_grove() -> void:
	var planted := plants().size()
	if civic.seed_reserve: reserve = maxi(0,4-planted-suckers)
	if planted >= 4 and not civic.projects.has("grove"):
		civic.projects.grove = 6
		happened.emit("grove",{})

func earmark(hybrid := false) -> bool:
	var n := 2 if hybrid else 1
	if not plot_owned or count("store") < n or next_free_plot() < 0 or plants().size() + suckers >= capacity():
		return false
	if hybrid and not expert("farmer"):
		return false
	var selected := crates_at("store").slice(0,n)
	civic.seed.append(hybrid or bool(selected[0].get("gold",false)))
	for c in selected:
		_move(c, "seed")
	suckers += 1
	update_grove()
	return true

func specialist(role:String) -> int:
	return int(civic.get("specialists",{}).get(role,0))

func add_resident(who:String,at:Vector2) -> Dictionary:
	var i:=people.size()
	var p:Dictionary=people[i%6].duplicate(true)
	p.merge({"name":who,"id":"new"+str(i),"arrives":1,"home":at,"spot":at,"pos":at,"job":"idle","hired":false,"worked":false,"task":{},"carrying":[],"path":PackedVector2Array(),"moving":false,"post":-1,"state":"idle","bonked":0.,"talent":["recruiter","shipper","farmer","guard"][i%4],"line":"I heard the broadcast.","thanks":"Ready for work!","about":"Joined through the radio service."},true)
	p.carrying=[]
	p.gun=""
	for key in ["away","prepaid","for_cart","special","only"]: p.erase(key)
	people.append(p)
	return p

## Running the banana stand is sales work: the same level and the same practice.
static func craft_of(job: String) -> String:
	return "shipper" if job == "stand" else job

func level(p: Dictionary, job: String) -> int:
	job = craft_of(job)
	var base := 2 if p.talent == job or (job=="recruiter" and p.id in ["nena","beto"]) else 1
	return mini(6, base + int(float(civic.xp.get(p.id + job, 0)) / 16.0))   # a quarter of the original pace

func practice(p: Dictionary) -> void:
	var key: String = p.id + craft_of(p.job)
	var before := level(p, p.job)
	civic.xp[key] = int(civic.xp.get(key, 0)) + 1
	if level(p, p.job) > before:
		_assign_dirty = true
		happened.emit("level", {"who":p.name, "job":p.job, "level":before+1})

func expert(job: String) -> bool:
	return with_job(job).any(func(p): return level(p,job) >= 3)

func happiness() -> int:
	var score := 35 + (5 if civic.projects.has("church") else 0) + int(civic.get("amenities",0)) + (12 if int(civic.bonus_until) >= day else 0) - (20 if owed > 0 else 0)
	for value in civic.projects.values():
		score += int(value)
	return clampi(score,0,100)

func threshold(population: int) -> int:
	return mini(95,30 + maxi(0,population-5)*10)

func dividend() -> bool:
	var cost := present().size()
	if not plot_owned or money < cost + wages_due() or int(civic.bonus_until) > day:
		return false
	book(-cost,"dividends","One dollar per citizen")
	civic.bonus_until = day + 1
	return true

func buy_material(id: String, n: int) -> bool:
	if id not in ["wood","cloth","scrap_metal","stone"] or n <= 0 or stock == null or not can_pay(n * price(id) + (0 if plot_owned else price("plot"))):
		return false
	if not wage_ok(n * price(id), "buy "+id): return false
	stock.add(id, n)
	book(-n * price(id), "materials", "%d %s" % [n, "metal" if id == "scrap_metal" else id])
	return true

static func recipe(id: String) -> Dictionary:
	return data().recipes.get(id, {})

static func int_cost(cost: Dictionary) -> Dictionary:
	var out := {}
	for id in cost:
		out[id] = int(cost[id])
	return out

func can_craft(id: String) -> bool:
	return id == "38_revolver" and civic.accepted and not crafted.has(id) and (civic.has("bundle") or (stock != null and stock.can_afford(int_cost(recipe(id).cost))))

## The first Banana Repeater comes from Captain Hale at the dock. Once you own one, the bench copies it.
const REPEATER_PRICE := 20
func craft_problem(id: String) -> String:
	if crafted.has(id):
		var short: Dictionary = stock.missing(int_cost(recipe(id).cost)) if stock else {}
		return "" if short.is_empty() else "You still need %s" % stock.format_cost(short)
	if id == "38_revolver": return "" if can_craft(id) else "Accept the matriarch’s request first"
	return "The first one is sold by Captain Hale at the dock for $%d" % REPEATER_PRICE

func buy_repeater() -> bool:
	if crafted.has("hunting_rifle") or money < REPEATER_PRICE: return false
	if not wage_ok(REPEATER_PRICE, "repeater"): return false
	book(-REPEATER_PRICE, "materials", "Banana Repeater from Captain Hale")
	crafted["hunting_rifle"] = true
	happened.emit("crafted", {"id": "hunting_rifle"})
	return true

## Workbench salvage: a watch gives a gear, a necklace a crystal (generator parts).
func salvage(what: String) -> bool:
	var part: String = {"watch": "gear", "necklace": "crystal"}.get(what, "")
	if part == "" or int(civic.get(what, 0)) <= 0: return false
	civic[what] = int(civic[what]) - 1
	civic[part] = int(civic.get(part, 0)) + 1
	return true

func craft(id: String) -> bool:
	if not can_craft(id):
		return false
	if not civic.erase("bundle"):
		stock.spend(int_cost(recipe(id).cost))
	crafted[id] = true
	happened.emit("crafted", {"id": id})
	return true

# ---------------------------------------------------------------- guns for citizens

## Where people only fight with a gun you gave them: the capital (story.gd sets this). Other
## villages and the sums in tests arm their own guards.
var guns_needed := false
const GUN_ORDER := ["38_revolver", "hunting_rifle"]   # plainest first
## These two bring their own, so the first defense is never fought empty-handed.
const OWN_GUNS := {"lupe": "38_revolver", "beto": "38_revolver"}

func spares(id: String) -> int:
	return int(civic.get("guns", {}).get(id, 0))

## Copies a gun you own, for somebody else to carry.
func craft_spare(id: String) -> bool:
	if not crafted.has(id) or stock == null or craft_problem(id) != "": return false
	stock.spend(int_cost(recipe(id).cost))
	_add_spare(id, 1)
	return true

func _add_spare(id: String, n: int) -> void:
	if not civic.has("guns"): civic.guns = {}
	civic.guns[id] = spares(id) + n

## What this person fights with: "" for empty hands.
func gun_of(p: Dictionary) -> String:
	return String(p.get("gun", "")) if guns_needed else "38_revolver"

## Hands someone a spare. What they had goes back on the shelf; "" only takes theirs back.
func give_gun(who: String, id: String) -> bool:
	var p := person(who)
	if p.is_empty() or p.has("away") or String(p.get("gun", "")) == id or (id != "" and spares(id) <= 0): return false
	if String(p.get("gun", "")) != "": _add_spare(p.gun, 1)
	if id != "": _add_spare(id, -1)
	p.gun = id
	person_changed.emit(who)
	return true

## Their gun stays here when they go or are taken, even if they're already out of reach.
## Returns which one it was.
func drop_gun(p: Dictionary) -> String:
	var had := String(p.get("gun", ""))
	if had != "": _add_spare(had, 1)
	p.gun = ""
	return had

## Every gun you could put in someone's hands: yours, the spares and the ones citizens carry.
func guns_owned() -> int:
	var n := 0
	for id in GUN_ORDER:
		n += spares(id) + (1 if crafted.has(id) else 0)
	return n + people.filter(func(p): return p.hired and String(p.get("gun", "")) != "").size()

func unarmed_guards() -> Array:
	return with_job("guard").filter(func(p): return gun_of(p) == "")

## A new guard takes the best spare off the shelf, if there is one.
func _arm(p: Dictionary) -> void:
	if gun_of(p) != "": return
	for i in range(GUN_ORDER.size() - 1, -1, -1):
		if give_gun(p.id, GUN_ORDER[i]): return
	happened.emit("unarmed", {"who": p.name})

static func cart_cost() -> Dictionary:
	return int_cost(data().cart.cost)

## "" when the cart can be built, else what's missing, in words.
func cart_problem() -> String:
	if cart.built:
		return "You already have one"
	if stock == null or not stock.can_afford(cart_cost()):
		return "Needs %s" % (stock.format_cost(stock.missing(cart_cost())) if stock and stock.has_method("missing") else "materials")
	if not can_pay(price("horse")):
		return "The horse costs $%d" % price("horse")
	return ""

func build_cart() -> bool:
	if cart_problem() != "":
		return false
	stock.spend(cart_cost())
	book(-price("horse"), "horse", "One horse, opinionated")
	cart.built = true
	cart.state = "parked"
	cart.s = 0.0
	cart_changed.emit()
	happened.emit("cart_built", {})
	return true

# ---------------------------------------------------------------- people

func person(id: String) -> Dictionary:
	for p in people:
		if p.id == id:
			return p
	return {}

## Everyone who is in the village today (hired or not).
func present() -> Array:
	return people.filter(func(p): return int(p.arrives) <= day and not p.has("away"))

func hired() -> Array:
	return people.filter(func(p): return p.hired and not p.has("away"))

func with_job(job: String) -> Array:
	return people.filter(func(p): return p.hired and not p.has("away") and p.job == job)

## Everyone hired who works today is owed their dollar at payday, whatever happens after.
func hire(id: String, job := "idle") -> bool:
	var p := person(id)
	if p.is_empty() or p.has("away") or p.hired or int(p.arrives) > day:
		return false
	if job in Shops.LIST and (not civic.get("shops",{}).has(job) or (p.job!=job and not with_job(job).is_empty())): return false
	if job=="recruiter" and with_job(job).size()>=civic.get("radios",0): return false
	p.hired = true
	p.worked = true
	happened.emit("hired", {"id": id})
	assign(id, job)
	# The first day's wage is paid on the spot; whatever the box can't cover goes on the slate.
	var fee: int = wage(p)
	var paid: int = mini(fee, maxi(money, 0))
	if paid > 0: book(-paid, "wages", "%s's first day" % p.name)
	owed += fee - paid
	p.prepaid = day
	return true

func dismiss(id: String) -> void:
	var p := person(id)
	if p.is_empty() or not p.hired:
		return
	assign(id, "idle")
	drop_gun(p)   # the company's gun stays with the company
	p.hired = false
	person_changed.emit(id)

## Recruiters need a radio tower each.
func radio_free() -> bool:
	return with_job("recruiter").size()<int(civic.get("radios",0))

## The one job a specialist was promised, or "" if they'll do anything. The promise waits until
## there's a place for them in it: a recruiter without a radio tower helps out elsewhere.
func kept_to(p: Dictionary) -> String:
	var job := String(p.get("only", ""))
	return "" if job == "recruiter" and p.job != job and not radio_free() else job

## Post -1 means patrol. Other post IDs belong to completed towers.
func assign(id: String, job: String, post := -1) -> bool:
	var p := person(id)
	if p.is_empty() or p.has("away") or not p.hired or not job in JOBS:
		return false
	if job in Shops.LIST and (not civic.get("shops",{}).has(job) or (p.job!=job and not with_job(job).is_empty())): return false
	if job=="recruiter" and p.job!=job and not radio_free(): return false
	if job == "guard" and post != -1 and (not towers.has(post) or people.any(func(other): return other.id != id and other.post == post)):
		return false
	if p.state == "driving" and job != "shipper":
		return false  # not in the middle of the road
	if kept_to(p) not in ["", craft_of(job)] and job != "idle": return false  # you promised
	_drop_all(p)
	p.task = {}
	p.path = PackedVector2Array()
	p.moving = false
	var fresh: bool = p.job != job
	p.job = job
	p.erase("station")
	if job == "guard" and fresh: _arm(p)
	p.post = -1
	if job == "guard":
		p.post = post
	if p.state != "bonked":
		p.state = "idle"
	_assign_dirty = true
	person_changed.emit(id)
	return true

var rally:=Vector2.INF
## Where the soldiers are coming from while the alarm is on: "road" or "dock".
var threat:="road"
const WATCHES:={"road":"Front path","dock":"Dock"}

## Station a guard on the front path or the dock. They warn you when soldiers come that way.
func watch(id: String, where: String) -> void:
	var p := person(id)
	if p.is_empty() or not WATCHES.has(where): return
	p["watch"] = where
	assign(id,"guard")

## Peel turrets a guard can be stationed at: key -> where they stand (peel_turrets.gd keeps it).
var stations:Dictionary={}

## Station a guard at a turret. They stay by it, and it's theirs in a fight.
func man_turret(id:String,key:String) -> bool:
	var p:=person(id)
	if p.is_empty() or not stations.has(key) or not assign(id,"guard"): return false
	for other in people:
		if other.get("station","")==key: other.erase("station")
	p.station=key
	return true

## The guard on lookout for that direction, or {}. A guard in a tower watches the front path.
func lookout(where: String) -> Dictionary:
	for p in with_job("guard"):
		if p.bonked>0: continue
		if (p.get("watch","road") if p.post==-1 else "road")==where: return p
	return {}

func post_at(p: Dictionary) -> Vector2:
	if alarm and not civic.get("first_defense",true) and not towers.has(p.post):
		return Vector2(-3,-6) if with_job("guard").find(p)%2==0 else Vector2(5,-8)
	if rally.is_finite(): return rally+Vector2.RIGHT*(people.find(p)%4-2)
	if towers.has(int(p.post)):
		return towers[int(p.post)].pos
	if alarm and p.has("shelter"): return p.shelter   # the cover they found, or behind a turret
	if stations.has(p.get("station","")): return stations[p.station]
	# Once the fight starts every guard goes to the side under attack.
	if (threat if alarm else String(p.get("watch","road")))=="dock":
		var n := with_job("guard").find(p)
		return VL.DOCK+Vector2(-4.0+2.5*(n%4),-5.0-1.5*(n/4))
	# Rotate through cover on the village side of the pass.
	if alarm and not cover_sites.is_empty():
		return cover_sites[with_job("guard").find(p) % cover_sites.size()]
	var cover := [Vector2(-3,-8),Vector2(3,-13),Vector2(-6,1),Vector2(2,-4)]
	return cover[(people.find(p) + int(minute / (6 if alarm else 20))) % cover.size()]

## How many plants this person can mind.
func minds(p: Dictionary) -> int:
	if not p.hired or p.job != "farmer":
		return 0
	return tree_capacity(p)

# Preview a prospective assignment without changing the resident's current job.
func tree_capacity(p:Dictionary) -> int:
	return int(data().work.plots_per_farmer)+level(p,"farmer")-1+2*specialist("Agronomist")

## Farmers cut the fruit and walk it to the dock: four crates a trip at level 1, one more a level.
func haul_capacity(p:Dictionary) -> int:
	return 3+level(p,"farmer")

## Salespeople (job id "shipper", from when they ran the ships) talk buyers up: 8% on every new
## contract at level 1, 4% more a level, half as much again at most between them. The best one's
## level also opens bigger ports, and from level 3 new orders get an extra day (trade.gd).
func sales_cut(p:Dictionary) -> int:
	return 4+4*level(p,"shipper")

func sales_bonus() -> int:
	var n:=0
	for p in with_job("shipper"):
		if p.state!="bonked": n+=sales_cut(p)
	return mini(50,n)+10*specialist("Negotiator")

## Minutes for a mature tree to grow its next bunch: six hours, ten minutes sooner for every level
## of every farmer, never under two hours.
const FASTEST_TREE := 120.0
func farmer_levels() -> int:
	var n:=0
	for p in with_job("farmer"): n+=level(p,"farmer")
	return n

func grow_minutes() -> float:
	return maxf(FASTEST_TREE,float(data().growth.new_minutes)-10.*farmer_levels())

## Lumberjacks and miners send a load every 48 hours, four hours sooner for each level.
func load_minutes(p:Dictionary,job:="") -> float:
	var w:Dictionary=data().work
	return float(w.lumber_minutes)-float(w.lumber_faster)*(level(p,job if job!="" else String(p.job))-1)

## Crates kept back in the storehouse: your reserve, plus a little stock for shops and peelers.
func store_target() -> int:
	return reserve+int(civic.get("peelers",0))+Shops.wanted(self)

func cart_speed_bonus(p:Dictionary) -> int:
	return 12*(level(p,"shipper")-1)

func unload_factor(p:Dictionary) -> float:
	return .5 if level(p,"shipper")>=3 else 1.

func guard_skill(p:Dictionary) -> int:
	return level(p,"guard")+specialist("Mercenary")

func guard_accuracy(p:Dictionary) -> float:
	return minf(1.,.1*guard_skill(p))

func guard_interval_factor(p:Dictionary) -> float:
	return .8 if guard_skill(p)>=3 else 1.

func radio_points(p:Dictionary) -> int:
	return mini(3,level(p,"recruiter"))

func job_output(p:Dictionary,job:String) -> String:
	if job=="stand": return "%d–%d customers"%[Shops.crowd(self,p).x,Shops.crowd(self,p).y]
	if job in Shops.LIST: return "%d visits"%Shops.visitors(self)
	match job:
		"farmer": return "%d trees"%tree_capacity(p)
		"shipper": return "+%d%% pay"%sales_cut(p)
		"guard": return "%d%% aim"%roundi(guard_accuracy(p)*100)
		"logger": return "%d wood / %d h"%[int(data().work.lumber_yield),int(load_minutes(p,job)/60.)]
		"miner": return "%d ore / %d h"%[int(data().work.mine_stone)+int(data().work.mine_metal),int(load_minutes(p,job)/60.)]
		"recruiter": return "%d pt%s"%[radio_points(p),"" if radio_points(p)==1 else "s"]
		"botanist": return "%d research"%level(p,"botanist")
	return ""

func plants_minded() -> int:
	_mind()
	return plots.filter(func(q): return q.planted and q.minder != "").size()

func plants() -> Array:
	return plots.filter(func(q): return q.planted)

## A day's pay is a dollar per skill level in the job they're doing: a level 2 guard costs $2.
## A day's pay: $1, plus 50 cents for each level past the first, so a level-up never costs much.
static func wage_at(lv: int) -> float:
	return float(price("wage")) + 0.5 * (maxi(1, lv) - 1)

static func wage_text(amount: float) -> String:
	return ("$%d" % int(amount)) if is_equal_approx(amount, roundf(amount)) else ("$%.2f" % amount)

func wage_exact(p: Dictionary) -> float:
	if p.get("special", false): return 0.0   # a specialist's salary is paid on its own (competition.gd)
	return wage_at(level(p, p.job)) if p.job != "idle" else float(price("wage"))

## Whole dollars, for the few places that need one person's pay as a number (rounded up).
func wage(p: Dictionary) -> int:
	return ceili(wage_exact(p))

## Everyone hired, for one day, rounded up to the dollar.
func daily_wages() -> int:
	var total := 0.0
	for p in hired(): total += wage_exact(p)
	return ceili(total - 0.001)

func wages_due() -> int:
	var total := 0.0
	for p in people:
		if p.worked and int(p.get("prepaid", -1)) != day: total += wage_exact(p)
	return owed + ceili(total - 0.001)

## A person is knocked silly: drops what they carry, sits it out, then goes back to work.
func bonk(id: String, seconds := 0.0) -> void:
	var p := person(id)
	if p.is_empty() or p.has("away") or p.state == "bonked":
		return
	if p.state == "driving":
		cart.driver = ""  # the horse waits
	_drop_all(p)
	p.task = {}
	p.path = PackedVector2Array()
	p.moving = false
	p.state = "bonked"
	p.bonked = seconds if seconds > 0.0 else float(data().bonk_seconds)
	person_changed.emit(id)
	happened.emit("bonked", {"id": id})

## While the alarm is on, everyone but the guards takes cover at home.
func set_alarm(on: bool) -> void:
	if alarm == on:
		return
	alarm = on
	for p in people:
		if p.has("away") or p.state in ["bonked", "driving"] or (p.hired and p.job == "guard"):
			continue
		_drop_all(p)
		p.task = {}
		p.path = PackedVector2Array()
		p.moving = false
		p.state = "idle"
	happened.emit("alarm" if on else "all_clear", {})

# ---------------------------------------------------------------- crates

func crate(id: int) -> Dictionary:
	for c in crates:
		if int(c.id) == id:
			return c
	return {}

## at: "loose" (on the ground), "hands", "store", "cart", "soldier"; gone for good: "sold",
## "fired", "stolen".
func crates_at(at: String) -> Array:
	return crates.filter(func(c): return c.at == at)

func count(at: String) -> int:
	return crates_at(at).size()

func _move(c: Dictionary, at: String, pos := Vector2.INF, by := "") -> void:
	c.at = at
	c.by = by
	c.day = day
	if pos.is_finite():
		c.pos = pos
	crate_changed.emit(int(c.id))

func _new_crate(at: String, pos: Vector2, by := "") -> Dictionary:
	var c := {"id": _next_crate, "at": at, "pos": pos, "by": by, "day": day, "born": trade.now()}
	_next_crate += 1
	crates.append(c)
	crate_changed.emit(int(c.id))
	return c

## A crate from the storehouse becomes ten shots. False when there isn't one.
func fire_crate(who := "you") -> bool:
	var have := crates_at("store")
	if have.is_empty() or (who=="guards" and civic.seed_reserve and have.size()<=reserve):
		return false
	_move(have[-1], "fired", Vector2.INF, who)
	happened.emit("crate_fired", {"by": who})
	return true

## Breaks open one particular crate (on the ground, in your arms, on the cart or in the storehouse).
func open_crate(id: int, who := "you") -> bool:
	var c := crate(id)
	if c.is_empty() or not c.at in ["loose", "store", "cart", "hands", "ship"]:
		return false
	_move(c, "fired", Vector2.INF, who)
	happened.emit("crate_fired", {"by": who})
	return true

## The crate in your arms goes into a Peel turret.
func load_crate(id: int, who: String) -> bool:
	var c := crate(id)
	if c.is_empty() or c.at != "hands": return false
	_move(c, "fired", Vector2.INF, who)
	happened.emit("crate_fired", {"by": who})
	return true

func shots_per_crate() -> int:
	return int(data().shots_per_crate)

## The player (or anyone outside the crew) lifts a crate that isn't in someone's hands.
func take_crate(id: int, who := "you") -> bool:
	var c := crate(id)
	if c.is_empty() or not c.at in ["loose", "store", "cart", "ship"]:
		return false
	_move(c, "hands", Vector2.INF, who)
	return true

## Puts a carried crate down: into the cart or storehouse if it's close, else on the ground.
## Returns where it went ("cart", "store", "loose"), or "dock" if it was sold off the pier.
func put_crate(id: int, pos: Vector2) -> String:
	var c := crate(id)
	if c.is_empty():
		return ""
	if cart.built and cart.state == "parked" and pos.distance_to(cart_pos()) < 4.2 and count("cart") < cart_room():
		_move(c, "cart", pos)
		happened.emit("loaded", {"count": count("cart")})
		return "cart"
	if pos.distance_to(VL.STOREHOUSE) < 4.5:
		_move(c, "store", VL.STOREHOUSE)
		happened.emit("stored", {})
		return "store"
	if pos.distance_to(VL.DOCK) < 7.0 and civic.get("shipping", true):
		_sell(c)
		return "dock"
	_move(c, "loose", pos)
	return "loose"

## What handing this crate in at the dock is worth right now (for labels).
func offer(c: Dictionary) -> int:
	if trade.rotten(c):
		return 0
	return trade.next_offer()+premium(c)

func premium(c:Dictionary) -> int:
	# Each bred variety has its own premium (scripts/town/lab_tree.gd); a rival's market lock blocks it.
	var strain:String=c.get("strain","")
	var rare:=preload("res://scripts/town/lab_tree.gd").price(strain)+(3*specialist("Chef") if strain in ["Blue Java","Purple Majesty","Golden Emperor"] else 0) if strain!="" and day>=specialist(strain) else 0
	return rare+(3 if c.get("red",false) else 0)+(4 if c.get("gold",false) else 0)

## A crate reaches the dock: onto the pier for tonight's sailing, or into the galley for $2.
func _sell(c: Dictionary) -> void:
	c.pos = VL.DOCK
	var bonus := premium(c)
	var went: String = trade.receive(c)
	sold_today += 1
	if went != "spoiled" and bonus > 0:
		book(bonus, "sales", c.get("strain","") if c.get("strain","")!="" else ("Red banana" if c.get("red",false) else "Sun Gold"))
	happened.emit("sold", {"price": trade.spot_price() + bonus if went == "sold" else (bonus if went=="pier" else 0), "red": c.get("red",false), "went": went})

## Can a soldier take this crate? Not off a moving cart, and not the last few at the back of
## the storehouse: the goat lives there.
func lootable(c: Dictionary) -> bool:
	if c.is_empty():
		return false
	return c.at == "loose" or (c.at == "cart" and cart.state == "parked") \
		or (c.at == "store" and count("store") > (int(data().raid.goat_guards) if difficulty=="Easy" else 0))

## A soldier helps himself: to a crate, or to the bunch on a plant.
func steal_crate(id: int) -> bool:
	var c := crate(id)
	if not lootable(c):
		return false
	_move(c, "soldier")
	return true

func strip_plant(i: int) -> int:
	var q: Dictionary = plots[i]
	if not q.planted or int(q.stage) < 2 or q.get("due",0) > 0:
		return 0
	q.bore = day
	q.growth = 0.0
	q.care = 0.0
	_restage(q)
	var c := _new_crate("soldier", q.pos)
	c["gold"] = q.get("gold",false)
	c["strain"]=q.get("strain","")
	return int(c.id)

func crate_dropped(id: int, pos: Vector2) -> void:
	var c := crate(id)
	if not c.is_empty() and c.at == "soldier":
		_move(c, "loose", pos)

func crate_lost(id: int) -> void:
	var c := crate(id)
	if not c.is_empty() and c.at == "soldier":
		_move(c, "stolen")
		happened.emit("stolen", {})

func _drop_all(p: Dictionary) -> void:
	for id in p.carrying:
		_move(crate(int(id)), "loose", p.pos + Vector2(0.5, 0.4) * float(p.carrying.find(id) + 1))
	p.carrying = []

# ---------------------------------------------------------------- the field

func _stage_of(q: Dictionary) -> int:
	if not q.planted:
		return -1
	if q.growth >= 1.0:
		return 3
	return 2 if q.growth >= 0.66 else (1 if q.growth >= 0.3 else 0)

func _restage(q: Dictionary) -> void:
	var now := _stage_of(q)
	if now != int(q.stage):
		q.stage = now
		plot_changed.emit(int(q.i))
		if now == 3:
			happened.emit("ripe", {"plot": int(q.i)})

## Plant a carried crate immediately without consuming a farmer's queued seedlings.
func plant_carried(i: int,id: int) -> bool:
	var c := crate(id)
	if c.get("at","") != "hands" or c.by != "you" or not plot_owned: return false
	if not available(i) or plants().size()+suckers >= capacity(): return false
	_move(c,"seed")
	civic.seed.push_front(c.get("gold",false))
	suckers += 1
	return plant_at(i)

func plant_at(i: int) -> bool:
	if not available(i) or suckers <= 0 or not plot_owned:
		return false
	suckers -= 1
	var q: Dictionary = plots[i]
	q.planted = true
	if civic.get("shipping",false): civic.reinvested=true
	q["gold"] = civic.seed.pop_front() if not civic.seed.is_empty() else false
	q["strain"] = String(civic.get("specialists",{}).get("strain",""))   # a tree keeps its variety for life
	q["due"] = day * 1440.0 + minute + 1440.0
	q.growth = 0.0
	q.care = float(data().growth.care_minutes)
	q.stage = 0
	q.bore = 0
	_assign_dirty = true
	plot_changed.emit(i)
	happened.emit("planted", {"plot": i})
	update_grove()
	return true

## Cuts a tree down for good. The only way to change what a mound grows.
func chop(i: int) -> bool:
	if i < 0 or i >= plots.size() or not plots[i].planted: return false
	plots[i].merge({"planted": false, "old": false, "growth": 0.0, "care": 0.0, "bore": 0, "due": 0, "stage": -1, "strain": "", "gold": false}, true)
	for p in people:
		if int(p.task.get("plot",-1)) == i: p.task = {}
	_assign_dirty = true
	plot_changed.emit(i)
	return true

func tend(i: int) -> bool:
	if i < 0 or i >= plots.size() or not plots[i].planted:
		return false
	plots[i].care = float(data().growth.care_minutes)
	happened.emit("tended", {"plot": i})
	return true

## Cuts a ripe bunch: a crate beside the plant. Returns the crate's id (0 if not ripe).
func harvest(i: int, pos := Vector2.INF) -> int:
	if i < 0 or i >= plots.size() or int(plots[i].stage) != 3:
		return 0
	var q: Dictionary = plots[i]
	q.growth = 0.0
	q.bore = day
	_restage(q)
	var c := _new_crate("loose", pos if pos.is_finite() else q.pos + Vector2(0.9, 0.5))
	c["gold"] = q.get("gold",false)
	c["strain"]=q.get("strain","")
	civic.harvest_today=int(civic.get("harvest_today",0))+1
	civic.grown=int(civic.get("grown",_next_crate-2))+1
	happened.emit("harvested", {"plot": i, "crate": int(c.id)})
	return int(c.id)

## Every crate you ever cut. Saves from before this was counted go by the crates they've numbered.
func crates_grown() -> int:
	return int(civic.get("grown",_next_crate-1))

func capacity() -> int:
	return plots.size() if civic.get("expanded",false) else int(civic.get("slots",8))

func available(i:int) -> bool:
	if i<0 or i>=plots.size() or plots[i].planted: return false
	if capacity()==8 and (i<24 or i%6 not in [2,3]): return false
	if capacity()==16 and (i<24 or i%6 not in [1,2,3,4]): return false
	for tree in plots:
		if tree.planted and tree.pos.distance_to(plots[i].pos)<1.524: return false
	return true

func expansion_price() -> int:
	return price("expansion") if capacity()==8 else 100

func expand() -> void:
	if not plot_owned or capacity()==plots.size() or money<expansion_price()+wages_due(): return
	book(-expansion_price(),"plot","Expand banana field")
	if capacity()==8: civic.slots=16
	else: civic.expanded=true
	civic.reinvested=true
	plot_changed.emit(0)

func buy_seed() -> void:
	if not civic.get("shipping",false) or money<8 or plants().size()+suckers>=capacity(): return
	if not wage_ok(8, "seed"): return
	book(-8,"suckers","Planting crate")
	civic.seed.append(false)
	suckers+=1
	update_grove()

func forecast() -> int:
	var total:=0
	for q in plants():
		var first:=minutes_left(q)
		if first<=1440.: total+=1+floori((1440.-maxf(first,.01))/grow_minutes())
	return total

func next_free_plot() -> int:
	# Beside what's already growing, nearest the plaza first.
	var best := -1
	var best_d := INF
	for q in plots:
		if not available(q.i):
			continue
		var d: float = q.pos.distance_to(Vector2(14.0, 18.0))
		if d < best_d:
			best_d = d
			best = int(q.i)
	return best

## Who minds which plants: everyone keeps the ones they had, then takes the nearest.
func _mind() -> void:
	if not _assign_dirty:
		return
	_assign_dirty = false
	var room := {}
	for p in people:
		room[p.id] = minds(p)
	for q in plots:
		if q.minder != "" and (not q.planted or int(room.get(q.minder, 0)) <= 0):
			q.minder = ""
		elif q.minder != "":
			room[q.minder] -= 1
	for p in people:
		while int(room[p.id]) > 0:
			var best = null
			var best_d := INF
			var mine := plots.filter(func(q): return q.minder == p.id)
			var near: Vector2 = mine[0].pos if not mine.is_empty() else Vector2(14.0, 18.0)
			for q in plots:
				if q.planted and q.minder == "":
					# Plants that can still bear today come first.
					var d: float = q.pos.distance_to(near) - 100.0 * q.growth
					if d < best_d:
						best_d = d
						best = q
			if best == null:
				break
			best.minder = p.id
			room[p.id] -= 1

func minutes_left(q: Dictionary) -> float:
	if float(q.get("due",0)) > 0:
		return maxf(0,float(q.due) - day * 1440.0 - minute)
	var left := (1.0 - float(q.growth)) * grow_minutes()
	var cared := minf(float(q.care), left)
	return cared + (left - cared) / float(data().growth.neglect)

func _grow(minutes: float) -> void:
	var g: Dictionary = data().growth
	var whole := grow_minutes()
	for q in plots:
		if not q.planted:
			continue
		if float(q.get("due",0)) > 0:
			q.growth = clampf(1.0 - minutes_left(q) / 1440.0, 0, 1)
			if q.growth >= 1.0:
				q.due = 0
			_restage(q)
			continue
		var cared: float = minf(q.care, minutes)
		q.care = maxf(q.care - minutes, 0.0)
		if int(q.stage) == 3:
			continue
		q.growth = minf(q.growth + (cared + (minutes - cared) * float(g.neglect)) / whole, 1.0)
		_restage(q)

# ---------------------------------------------------------------- the cart

func cart_room() -> int:
	return int(data().cart.capacity)

static func road_length() -> float:
	var total := 0.0
	for i in range(1, VL.CART_ROAD.size()):
		total += VL.CART_ROAD[i - 1].distance_to(VL.CART_ROAD[i])
	return total

## Point on the cart road `s` metres from the yard.
static func road_at(s: float) -> Vector2:
	var left := maxf(s, 0.0)
	for i in range(1, VL.CART_ROAD.size()):
		var a: Vector2 = VL.CART_ROAD[i - 1]
		var b: Vector2 = VL.CART_ROAD[i]
		var d := a.distance_to(b)
		if left <= d:
			return a.lerp(b, left / d)
		left -= d
	return VL.CART_ROAD[-1]

## Where the cart is (local metres).
func cart_pos() -> Vector2:
	return road_at(float(cart.s))

## Which way it faces (local, unit length).
func cart_heading() -> Vector2:
	var s := float(cart.s)
	var v := (road_at(s + 1.5) - road_at(s - 1.5)).normalized()
	return -v if cart.state == "home" else v

## "" when it can leave now, else why not.
func send_problem() -> String:
	if not civic.get("shipping",true): return "Restore the grove for Don Chencho first"
	if not cart.built:
		return "Build the cart first"
	if cart.state != "parked":
		return "It's already on the road"
	if count("cart") <= 0:
		return "It's empty: carry crates over yourself"
	if _drivers().is_empty():
		return "Nobody to drive it: make someone a salesperson"
	return ""

func _drivers() -> Array:
	return people.filter(func(p): return p.hired and p.job == "shipper" and p.state != "bonked")

## Off to the dock with whatever is on it. A shipper climbs up and drives.
func send_cart() -> bool:
	if send_problem() != "":
		return false
	cart.asked = true
	cart_changed.emit()
	return true

func cancel_send() -> void:
	if cart.state == "parked" and cart.asked:
		cart.asked = false
		cart_changed.emit()

func _drive(dt: float) -> void:
	if not cart.built or cart.state in ["none", "parked"]:
		return
	var driver := person(String(cart.driver))
	if driver.is_empty() or driver.state == "bonked":
		# The horse waits politely until somebody takes the reins again.
		for p in _drivers():
			if p.state != "driving" and (p.task.is_empty() or p.task.kind != "drive"):
				_drop_all(p)
				_start(p, {"kind": "drive", "to": cart_pos(), "left": 0.5})
				break
		return
	match String(cart.state):
		"out", "home":
			if cart_blocked.is_valid() and cart_blocked.call():
				driver.moving = false
				return
			var step := float(data().cart.speed) * (1.0 + cart_speed_bonus(driver)/100.) * dt * (1.0 if cart.state == "out" else 1.25)
			cart.s = clampf(float(cart.s) + (step if cart.state == "out" else -step), 0.0, road_length())
			driver.pos = cart_pos()
			driver.facing = cart_heading()
			driver.moving = true
			if cart.state == "out" and cart.s >= road_length() - 0.01:
				cart.state = "unloading"
				cart.wait = float(data().cart.unload_seconds) * unload_factor(driver)
				driver.moving = false
				cart_changed.emit()
				happened.emit("cart_at_dock", {"crates": count("cart")})
			elif cart.state == "home" and cart.s <= 0.01:
				cart.state = "parked"
				cart.s = 0.0
				cart.asked = false
				cart.driver = ""
				driver.state = "idle"
				driver.task = {}
				driver.moving = false
				driver.pos = cart_pos() + Vector2(1.8, 0.6)
				cart_changed.emit()
				happened.emit("cart_home", {})
		"unloading":
			cart.wait = float(cart.wait) - dt
			if cart.wait <= 0.0:
				var aboard := crates_at("cart")
				if aboard.is_empty():
					cart.state = "home"
					cart_changed.emit()
					happened.emit("load_sold", {})
				else:
					practice(driver)
					cart.wait = float(data().cart.unload_seconds) * unload_factor(driver)
					_sell(aboard[0])

# ---------------------------------------------------------------- work

## Runs the town for `dt` real seconds while `clock_minutes` pass on the clock (0 while the
## clock is held: people keep working, plants and the day wait).
const TIMBER := [Vector2(-27,-15), Vector2(-22,-21), Vector2(17,-23)]
func logging_spot(p: Dictionary) -> Vector2:
	return TIMBER[people.find(p)%TIMBER.size()]

func lumber_left(p: Dictionary) -> float:
	return maxf(0.,load_minutes(p)-float(civic.timber.get(p.id,0)))

func hungry() -> bool:
	return int(civic.get("meals",0))<int(civic.get("ration",0))

func replanting() -> bool:
	return civic.get("replant",false) and plants().size()+suckers<capacity() and next_free_plot()>=0

func route_harvest(plant:bool) -> void:
	civic.replant=plant
	auto_cart=true
	set_reserve(0)

func tick(dt: float, clock_minutes: float) -> void:
	if clock_minutes>0 and hungry() and count("store")>0:
		_move(crates_at("store")[0],"eaten")
		civic.meals=int(civic.get("meals",0))+1
	if civic.get("restore_grove",false) and plants().size()+suckers<4 and count("store")>0: earmark()
	if clock_minutes>0 and replanting() and not alarm and count("store")>reserve:
		earmark()
	if clock_minutes > 0.0:
		if not civic.get("shops",{}).is_empty() and int(minute+clock_minutes)>int(minute): Shops.run(self)
		minute += clock_minutes
		_grow(clock_minutes)
		if not alarm:
			# Salespeople learn every four hours at their desk, like the others.
			if int(minute/240.)>int((minute-clock_minutes)/240.):
				for p in with_job("shipper"):
					if p.state != "bonked": practice(p)
			for digger in with_job("logger")+with_job("miner"):
				if digger.state == "bonked": continue
				var before := float(civic.timber.get(digger.id,0))
				var elapsed := before+clock_minutes
				if int(elapsed/240.)>int(before/240.): practice(digger)   # learn every four hours, not per load
				var period := load_minutes(digger)
				while elapsed >= period and stock:
					elapsed -= period
					if digger.job=="miner":
						stock.add("stone",int(data().work.mine_stone))
						stock.add("scrap_metal",int(data().work.mine_metal))
					else: stock.add("wood",int(data().work.lumber_yield))
					happened.emit("timber",{"who":digger.name,"id":digger.id,"job":digger.job})
				civic.timber[digger.id] = elapsed
	trade.tick()
	_mind()
	for p in people:
		if int(p.arrives) <= day and not p.has("away"):
			_work(p, dt)
	_drive(dt)
	if auto_cart and cart.built and cart.state == "parked" and not cart.asked and not alarm and count("cart") > 0:
		if count("cart") >= cart_room() or not people.any(func(p): return p.task.get("into","")=="cart"):
			send_cart()


func _work(p: Dictionary, dt: float) -> void:
	if p.state == "bonked":
		if revive_bananas > 0 and float(p.bonked) > 0.05: return   # out cold until someone feeds them
		p.bonked = float(p.bonked) - dt*(1.+.25*specialist("Doctor"))
		if p.bonked <= 0.0:
			p.bonked = 0.0
			p.state = "idle"
			person_changed.emit(p.id)
			happened.emit("recovered", {"id": p.id})
		return
	if p.state == "driving":
		return
	if p.id==civic.get("builder","") and not alarm and day*1440.+minute<civic.get("repair_until",0.):
		if p.task.get("kind","")!="repairing":
			_start(p,{"kind":"repairing","to":VL.CHAPEL+Vector2(6.4,0),"left":INF})
		if not _walk(p,dt):
			p.state="repairing"
			p.facing=Vector2.LEFT
		return
	if p.task.get("kind","")=="repairing":
		p.task={}
		p.state="idle"
	if p.task.is_empty():
		var next := _next_task(p)
		if next.is_empty():
			return
		_start(p, next)
	if _walk(p, dt):
		return
	p.state = String(p.task.kind)
	p.task.left = float(p.task.left) - dt
	if p.task.has("face"):
		var to: Vector2 = p.task.face - p.pos
		if to.length() > 0.05:
			p.facing = to.normalized()
	if p.task.left <= 0.0:
		var done: Dictionary = p.task
		p.task = {}
		_finish(p, done)

func _start(p: Dictionary, task: Dictionary) -> void:
	p.task = task
	if task.kind == "guarding" and towers.has(p.post) and not rally.is_finite():
		if p.pos.distance_to(task.to) < 0.3:
			p.path = PackedVector2Array()
			return
		var ladder: Vector2 = towers[p.post].ladder
		p.path = paths.call(p.pos,ladder) if paths.is_valid() else PackedVector2Array([ladder])
		p.path.append(task.to)
		return
	p.path = PackedVector2Array()
	var to: Vector2 = task.to
	if p.pos.distance_to(to) > 0.3:
		p.path = paths.call(p.pos, to) if paths.is_valid() else PackedVector2Array([to])

## Moves along the path. True while still walking.
func _walk(p: Dictionary, dt: float) -> bool:
	if p.path.is_empty():
		p.moving = false
		return false
	var w: Dictionary = data().work
	var left := (float(w.run) if alarm else float(w.walk)) * (0.85 if not p.carrying.is_empty() else 1.0) * dt
	while left > 0.0 and not p.path.is_empty():
		var to: Vector2 = p.path[0] - p.pos
		var d := to.length()
		if d > 0.01:
			p.facing = to / d
		if d <= left:
			p.pos = p.path[0]
			p.path.remove_at(0)
			left -= d
		else:
			p.pos += to / d * left
			left = 0.0
	p.moving = not p.path.is_empty()
	p.state = "walking"
	return p.moving

func _claimed(kind: String, key: String, value) -> bool:
	for p in people:
		if not p.task.is_empty() and p.task.kind == kind and p.task.get(key) == value:
			return true
	return false

## What this person does next, or {} to stand about.
func _next_task(p: Dictionary) -> Dictionary:
	if not p.hired:
		return _hide(p) if alarm else _go(p, p.spot, "idle", 2.0)
	if p.job=="recruiter" and not alarm:
		var i:=with_job("recruiter").find(p)
		if i>=0 and i<civic.get("studio",[]).size():
			var at:Array=civic.studio[i]
			return _go(p,Vector2(at[0],at[1]),"broadcasting",2.)
	if p.job == "guard":
		return _go(p, post_at(p), "guarding", 1.0, Vector2(0, -1))
	if alarm:
		return _hide(p)
	if not p.carrying.is_empty():
		return _deliver(p)
	if p.job in Shops.LIST and civic.get("shops",{}).has(p.job):
		var spot=civic.shops[p.job]
		return _go(p,Vector2(spot[0],spot[1])+Vector2(0,-1.6),"resting",2.)
	match String(p.job):
		"farmer":
			return _farm(p)
		"shipper":
			return _ship(p)
		"logger":
			var stand := logging_spot(p)
			return _go(p,stand + Vector2(.85, .4 + .4 * (people.find(p)/3)), "chopping", 3.0, Vector2(-1,-.4))
		"miner":
			return _go(p,VL.BOULDER+Vector2(1.5,.5*(with_job("miner").find(p))), "chopping", 3.0, Vector2(-1,0))
	return _go(p, p.spot, "idle", 2.0)

func _go(p: Dictionary, to: Vector2, kind: String, stay: float, face := Vector2.ZERO) -> Dictionary:
	var task := {"kind": kind, "to": to, "left": stay}
	if face != Vector2.ZERO:
		task["face"] = to + face
	return task

func _hide(p: Dictionary) -> Dictionary:
	return _go(p, p.home, "hiding", 1.0)

## In front of plot `i`, on the side `p` comes from.
func _beside(p: Dictionary, i: int) -> Vector2:
	var at: Vector2 = plots[i].pos
	var side: float = 0.95 if p.pos.x >= at.x else -0.95
	return at + Vector2(side, 0.35)

func _farm(p: Dictionary) -> Dictionary:
	var w: Dictionary = data().work
	var mine := plots.filter(func(q): return q.planted and q.minder == p.id)
	var ripe := mine.filter(func(q): return int(q.stage) == 3 and not _claimed("harvesting", "plot", int(q.i)))
	if ripe.is_empty():  # nobody's plant, but it's ripe
		ripe = plots.filter(func(q): return int(q.stage) == 3 and q.minder == "" and not _claimed("harvesting", "plot", int(q.i)))
	if not ripe.is_empty():
		var q: Dictionary = _nearest(p.pos, ripe)
		return {"kind": "harvesting", "plot": int(q.i), "to": _beside(p, q.i), "left": float(w.harvest), "face": q.pos}
	var planting := people.filter(func(x): return not x.task.is_empty() and x.task.kind == "planting").size()
	if suckers > planting and plot_owned:
		var open := plots.filter(func(q): return available(q.i) and not _claimed("planting", "plot", int(q.i)))
		if not open.is_empty():
			open.sort_custom(func(a, b): return a.pos.distance_to(Vector2(14, 18)) < b.pos.distance_to(Vector2(14, 18)))
			var q: Dictionary = open[0]
			return {"kind": "planting", "plot": int(q.i), "to": _beside(p, q.i), "left": float(w.plant), "face": q.pos}
	var haul := _fetch(p)
	if not haul.is_empty():
		return haul
	if plot_owned:
		var thirsty := mine.filter(func(q): return q.care < float(data().growth.care_wanted) and int(q.stage) < 3 and q.get("due",0) <= 0)
		if not thirsty.is_empty():
			var q: Dictionary = _nearest(p.pos, thirsty)
			return {"kind": "tending", "plot": int(q.i), "to": _beside(p, q.i), "left": float(w.tend), "face": q.pos}
	var rest: Vector2 = mine[0].pos + Vector2(1.6, 0.8) if not mine.is_empty() else VL.FIELD.position + Vector2(8.0 + 2.0 * people.find(p), VL.FIELD.size.y + 1.0)
	return _go(p, rest, "resting", 3.0)

func _ship(p: Dictionary) -> Dictionary:
	if cart.built and cart.state == "parked" and cart.asked and not _claimed("drive", "kind", "drive"):   # an old cart still needs a driver
		var reach := cart_pos()
		var closest := true
		for q in _drivers():
			if q != p and q.pos.distance_to(reach) < p.pos.distance_to(reach) - 0.1 and q.carrying.is_empty():
				closest = false
		if closest:
			return {"kind": "drive", "to": reach + Vector2(1.4, 0.8), "left": 0.8}
	return _go(p, VL.CART_YARD + Vector2(3.0 + people.find(p), 2.5) if cart.built else VL.DOCK + Vector2(-3.0 - people.find(p) * 0.8, -3.0), "resting", 2.0)

func _arms(p: Dictionary) -> int:
	if p.job=="farmer": return haul_capacity(p)
	return int(data().work.carry)

## The cart only helps while someone can drive it; otherwise farmers walk the fruit down.
func cart_ready() -> bool:
	return cart.built and not with_job("shipper").is_empty()

## Fruit waits in the storehouse until you've signed a first contract.
func delivering() -> bool:
	return auto_cart and civic.get("shipping",true) and not trade.contracts.is_empty()

## Room left on a parked cart, counting crates already on their way to it.
func _cart_space() -> int:
	if not cart_ready() or cart.state != "parked" or cart.asked:
		return 0
	var coming := 0
	for p in people:
		if not p.task.is_empty() and p.task.get("into", "") == "cart":
			coming += p.carrying.size()
	return cart_room() - count("cart") - coming

## Goes to pick something up: a loose crate, or one from the store to go on the cart.
func _fetch(p: Dictionary) -> Dictionary:
	var loose := crates_at("loose").filter(func(c): return not people.any(func(q): return q != p and not q.task.is_empty() and q.task.get("crates", []).has(int(c.id))))
	if p.job=="farmer" and not loose.is_empty():
		var first: Dictionary = _nearest(p.pos, loose)
		loose.sort_custom(func(a, b): return a.pos.distance_to(first.pos) < b.pos.distance_to(first.pos))
		var ids: Array = loose.slice(0, _arms(p)).map(func(c): return int(c.id))
		return {"kind": "lifting", "crates": ids, "to": first.pos + Vector2(0.5, 0.3), "left": float(data().work.lift), "face": first.pos}
	if not delivering(): return {}
	if hungry() or replanting(): return {}
	var spare := count("store") - store_target()
	var lifting := 0
	for q in people:
		if not q.task.is_empty() and q.task.kind == "loading":
			lifting += int(q.task.take)
	spare = (mini(spare, _cart_space()) if cart_ready() and cart.state == "parked" and not cart.asked else spare) - lifting
	if spare > 0 and p.job == "farmer":
		return {"kind": "loading", "take": mini(spare, _arms(p)), "to": VL.STOREHOUSE + Vector2(-1.0, -1.2), "left": float(data().work.lift), "face": VL.STOREHOUSE}
	return {}

func _deliver(p: Dictionary) -> Dictionary:
	# Straight onto the cart when it's there and the ammunition shelf is full.
	var stored := count("store")
	if hungry() or replanting() or not delivering(): return {"kind":"stowing","into":"store","to":VL.STOREHOUSE,"left":float(data().work.drop),"face":VL.STOREHOUSE}
	if stored >= store_target() or p.get("for_cart", false):
		if _cart_space() >= p.carrying.size():
			return {"kind": "stowing", "into": "cart", "to": cart_pos() + Vector2(1.5, 0.9), "left": float(data().work.drop), "face": cart_pos()}
		return {"kind":"stowing","into":"dock","to":VL.DOCK,"left":float(data().work.drop),"face":VL.DOCK}
	return {"kind": "stowing", "into": "store", "to": VL.STOREHOUSE + Vector2(-1.0, -1.2), "left": float(data().work.drop), "face": VL.STOREHOUSE}

static func _nearest(at: Vector2, list: Array) -> Dictionary:
	var best: Dictionary = list[0]
	for x in list:
		if x.pos.distance_squared_to(at) < best.pos.distance_squared_to(at):
			best = x
	return best

func _finish(p: Dictionary, task: Dictionary) -> void:
	if task.kind in ["stowing","tending","planting","harvesting"]:
		practice(p)
	match String(task.kind):
		"harvesting":
			harvest(int(task.plot), p.pos + Vector2(0.0, 0.6))
		"planting":
			plant_at(int(task.plot))
		"tending":
			tend(int(task.plot))
		"lifting":
			for id in task.crates:
				var c := crate(int(id))
				if not c.is_empty() and c.at == "loose" and c.pos.distance_to(p.pos) < 4.0:
					_move(c, "hands", Vector2.INF, p.id)
					p.carrying.append(int(id))
			# One further off: fetch it on the same trip.
			if p.carrying.size() < _arms(p) and not p.carrying.is_empty():
				var rest: Array = task.crates.filter(func(id): return crate(int(id)).get("at", "") == "loose")
				if not rest.is_empty():
					_start(p, {"kind": "lifting", "crates": rest, "to": crate(int(rest[0])).pos + Vector2(0.5, 0.3), "left": float(data().work.lift), "face": crate(int(rest[0])).pos})
			p["for_cart"] = false
		"loading":
			for c in crates_at("store").slice(0, int(task.take)):
				if count("store") > store_target():
					_move(c, "hands", Vector2.INF, p.id)
					p.carrying.append(int(c.id))
			p["for_cart"] = true
		"stowing":
			var into := String(task.into)
			if into == "dock":
				if auto_cart:
					for id in p.carrying: _sell(crate(id))
					p.carrying = []
					p["for_cart"] = false
				return
			if into == "cart" and (cart.state != "parked" or cart.asked):
				return  # it left without this one: to the storehouse instead
			for id in p.carrying:
				_move(crate(int(id)), into, VL.STOREHOUSE if into == "store" else cart_pos())
			var n: int = p.carrying.size()
			p.carrying = []
			p["for_cart"] = false
			happened.emit("stored" if into == "store" else "loaded", {"count": n})
		"drive":
			if cart.state == "parked" and not cart.asked: return
			if cart.state == "parked":
				cart.state = "out"
				cart.asked = false
				happened.emit("cart_sent", {"crates": count("cart")})
			cart.driver = p.id
			p.state = "driving"
			cart_changed.emit()

# ---------------------------------------------------------------- evening and morning

## 11:59 pm: pays everyone who worked today, and anything still owed, as far as the cash goes.
## Once the dock is open, a night you can't pay in full costs you one worker, picked at random, for
## good. That settles the debt. Before then (the tutorial) what's missing just carries over.
func payday() -> Dictionary:
	if paid_day == day:
		return {"due": 0, "paid": 0, "owed": owed}
	var due := wages_due()
	var paid := mini(due, money)
	if paid > 0:
		book(-paid, "wages", "Wages")
	owed = due - paid
	paid_day = day
	if owed > 0 and loses_workers and civic.get("shipping",false): _walk_out()
	for p in people:
		p.worked = false
	if civic.daily:
		dividend()
	happened.emit("payday", {"due": due, "paid": paid})
	return {"due": due, "paid": paid, "owed": owed}

var loses_workers := false   # the capital only (set by story.gd)
func _walk_out() -> void:
	var staff := hired().filter(func(p): return not p.get("special", false))   # they've been paid
	if staff.is_empty(): return
	var p: Dictionary = staff.pick_random()
	var missing := owed
	if p.state == "driving":
		cart.driver = ""
		p.state = "idle"
	dismiss(p.id)
	p.arrives = 999999   # nobody brings them back
	p.task = {}
	p.path = PackedVector2Array()
	owed = 0
	_assign_dirty = true
	happened.emit("walked_out", {"name": p.name, "id": p.id, "missing": missing})

## Everything due tonight: this town's wages plus `extra_due` (specialists, San Plátano).
var extra_due := Callable()
func bill() -> int:
	return wages_due() + (int(extra_due.call()) if extra_due.is_valid() else 0)

## Spending money you need for wages takes two clicks: the first only warns you. Returns true when
## it's fine to spend. Off in headless runs unless a test turns it on.
var warn_low_cash := DisplayServer.get_name() != "headless"
var _warned := {"what": "", "until": 0}
func wage_ok(cost: int, what: String) -> bool:
	var tonight := bill()
	if not warn_low_cash or cost <= 0 or tonight <= 0 or money < cost or money - cost >= tonight: return true
	var now := Time.get_ticks_msec()
	if _warned.what == what and now < int(_warned.until):
		_warned.what = ""
		return true
	_warned = {"what": what, "until": now + 8000}
	happened.emit("low_cash", {"left": money - cost, "bill": tonight})
	return false

## Midnight rolls the books forward. Nobody moves or drops a load.
func next_day() -> Dictionary:
	payday()
	day += 1
	civic.harvest_today=0
	minute = 0.0
	sold_today = 0
	for p in people:
		p.worked = p.hired
		if p.state == "bonked" and not p.has("away"): p.bonked = 0.01   # nobody stays out cold past midnight
	_grow(0.0)
	trade.morning()
	happened.emit("morning",{})
	return {}

## Tutorial and scheduled garrisons. River warnings come from DayCycle.
func raid_size(which := 0) -> int:
	var d:=which if which>0 else day
	if which==0 and civic.accepted and not civic.get("first_defense",true): return 6
	return General.total(data().raid.general,d,difficulty)

## Extra men the General sends because you look rich: cash, fruit in store and on the pier,
## company upgrades, plants and guard towers.
func wealth_men() -> int:
	var g: Dictionary = data().raid.growth
	var worth: int = money + 4 * (count("store") + count("ship")) + 30 * int(trade.owned.size())
	return floori(float(maxi(worth, 0)) / float(g.wealth_per_man)) + floori(float(plants().size()) / float(g.plants_per_man)) \
		+ towers.size() * int(g.towers_per_man)

func raid_kinds(n: int, which := 0) -> Array:
	return General.kinds(data().raid.general,raid_size(which),n)

## A fire bottle lands on plant `i`: it's cut back to a stump and needs burn_hours to bear again.
## Crates lying on the ground nearby are scorched and turn.
func burn_plot(i: int) -> bool:
	var q: Dictionary = plots[i]
	if not q.planted:
		return false
	q.growth = 0.0
	q.care = 0.0
	q.due = day * 1440.0 + minute + float(data().raid.kinds.burn_hours) * 60.0
	q.burnt = day
	_restage(q)
	for c in crates:
		if c.at == "loose" and c.pos.distance_to(q.pos) < 3.0:
			c.rot = true
			crate_changed.emit(int(c.id))
	plot_changed.emit(i)
	happened.emit("burned", {"plot": i})
	return true

## A banana rocket hits the storehouse: two crates are pulp.
func blast_store() -> int:
	var hit := 0
	for c in crates_at("store"):
		if hit >= 2:
			break
		if not c.get("rot", false):
			c.rot = true
			crate_changed.emit(int(c.id))
			hit += 1
	happened.emit("store_hit", {"crates": hit})
	return hit

# ---------------------------------------------------------------- saving

func save_state() -> Dictionary:
	var v := func(p: Vector2) -> Array: return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	return {"civic": civic.duplicate(true), "version": SAVE_VERSION, "day": day, "minute": minute, "money": money, "plot_owned": plot_owned, "suckers": suckers,
		"reserve": reserve, "auto_cart": auto_cart, "crafted": crafted.keys(), "ledger": ledger.duplicate(true),
		"trade": trade.save_state(), "owed": owed, "paid_day": paid_day, "sold_today": sold_today, "next_crate": _next_crate,
		"cart": cart.duplicate(),
		"people": people.map(func(p): return {"id": p.id,"name":p.name, "hired": p.hired, "job": p.job, "post": p.post, "watch": p.get("watch","road"), "station": p.get("station",""), "gun": String(p.get("gun","")), "talent": p.talent, "special": p.get("special",false), "only": p.get("only",""), "pos": v.call(p.pos), "driving": p.state == "driving",
			"bonked": p.bonked, "carrying": p.carrying.duplicate(), "worked": p.worked, "arrives": p.arrives, "prepaid": int(p.get("prepaid", -1))}),
		"plots": plots.filter(func(q): return q.planted).map(func(q): return {"i": q.i, "old": q.old, "growth": q.growth, "care": q.care, "bore": q.bore, "gold":q.get("gold",false), "strain":q.get("strain",""), "due":q.get("due",0)}),
		"crates": crates.map(func(c): return {"red":c.get("red",false),"gold":c.get("gold",false),"strain":c.get("strain",""), "id": c.id, "at": c.at, "pos": v.call(c.pos), "by": c.by, "day": c.day, "born": c.get("born", 0.0), "rot": c.get("rot", false)})}

## Puts a saved town back. Anything a soldier had in his arms is back on the ground.
func load_state(s: Dictionary) -> void:
	new_game()
	if s.is_empty():
		return
	civic.merge(s.get("civic",{}),true)
	if not s.get("civic",{}).has("fleet"):
		civic.fleet=[]
		civic.free_starter=false
		for i in clampi(maxi(int(civic.get("boats",1)),2 if civic.get("second_boat",false) else 1),1,6):
			civic.fleet.append("coaster")
		civic.erase("boats")
		civic.erase("second_boat")
	day = int(s.get("day", 1))
	minute = float(s.get("minute", 360.0))
	money = int(s.get("money", money))
	plot_owned = bool(s.get("plot_owned", false))
	suckers = int(s.get("suckers", 0))
	reserve = int(s.get("reserve", reserve))
	auto_cart = bool(s.get("auto_cart", true)) if int(s.get("version",1)) >= 2 else true
	
	owed = int(s.get("owed", 0))
	paid_day = int(s.get("paid_day", 0))
	sold_today = int(s.get("sold_today", 0))
	_next_crate = int(s.get("next_crate", 1))
	for id in s.get("crafted", []):
		crafted[String(id)] = true
	for line in s.get("ledger", []):
		ledger.append({"day": int(line.day), "minute": int(line.minute), "kind": String(line.kind), "label": String(line.label), "amount": int(line.amount)})
	for c in s.get("crates", []):
		var at := String(c.at)
		crates.append({"red":c.get("red",false),"gold":c.get("gold",false),"strain":c.get("strain",""), "id": int(c.id), "at": "loose" if at == "soldier" else at, "pos": Vector2(c.pos[0], c.pos[1]), "by": String(c.by), "day": int(c.day), "born": float(c.get("born", (int(c.day) - 1) * 1440.0)), "rot": bool(c.get("rot", false))})
	for q in plots:
		q.merge({"planted": false, "old": false, "growth": 0.0, "stage": -1}, true)
	if not civic.has("expanded"): civic.expanded=true
	if not civic.has("slots"): civic.slots=16
	for row in s.get("plots", []):
		var q: Dictionary = plots[int(row.i)]
		q.merge({"planted": true, "old": bool(row.old), "growth": float(row.growth), "care": float(row.care), "bore": int(row.bore), "gold":row.get("gold",false), "strain":String(row.get("strain",civic.get("specialists",{}).get("strain",""))), "due":row.get("due",0)}, true)
		q.stage = _stage_of(q)
	update_grove()
	if s.has("trade"):
		trade.load_state(s.trade)
	var c: Dictionary = s.get("cart", {})
	for key in cart:
		if c.has(key):
			cart[key] = c[key]
	for row in s.get("people", []):
		var p := person(String(row.id))
		if p.is_empty() and String(row.id).begins_with("new"): p=add_resident(row.name,VL.PLAZA)
		if p.is_empty():
			continue
		p.merge({"hired": bool(row.hired), "job": "farmer" if row.job=="hauler" else String(row.job), "post": int(row.post), "watch": String(row.get("watch","road")),
			"gun": String(row.get("gun", "38_revolver" if bool(row.hired) and row.job=="guard" else OWN_GUNS.get(String(row.id), ""))), "pos": Vector2(row.pos[0], row.pos[1]),
			"bonked": float(row.bonked), "worked": bool(row.worked), "arrives": int(row.arrives), "prepaid": int(row.get("prepaid", -1))}, true)
		if String(row.get("station","")) != "": p.station = String(row.station)
		else: p.erase("station")
		for key in ["talent", "special", "only"]:
			if row.has(key): p[key] = row[key]
		p.carrying = row.get("carrying", []).map(func(id): return int(id))
		p.state = "driving" if row.get("driving", false) else ("bonked" if p.bonked > 0.0 else "idle")
	for x in crates:  # crates in the player's hands when saved: put down where they were
		if x.at == "hands" and person(String(x.by)).is_empty():
			x.at = "loose"
	_assign_dirty = true
	for q in plots:
		plot_changed.emit(int(q.i))
	for p in people:
		person_changed.emit(p.id)
	cart_changed.emit()
	money_changed.emit(money, 0, "loaded")
	ledger_changed.emit()
