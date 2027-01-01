extends RefCounted
## The town: money, people and their jobs, banana plants, crates, the cart and the books.
## Pure rules with no scene, so the economy test can play whole days in a second
## (tests/test_economy.gd). scripts/town/town_world.gd shows it in 3D; the overhead view
## reads and commands the same object. Every call, signal and shape: docs/TOWN_API.md.
##
## Places are hilltop-local metres (village_layout.gd). Walking is real: people cross the
## ground at walking speed, and each crate is somewhere at every moment.

const VL = preload("res://scripts/world/village_layout.gd")
const CompanyTrade=preload("res://scripts/town/company_trade.gd")
const Shops=preload("res://scripts/town/shops.gd")
const JOBS := ["stand","rum","canoe","arms","bakery","chips","idle", "farmer", "shipper", "guard", "logger", "miner", "recruiter", "botanist"]
const JOB_NAMES := {"bakery":"Baker","chips":"Fryer","stand":"Vendor","rum":"Bartender","canoe":"Boatwright","arms":"Dealer","idle": "Idle", "farmer": "Farmer", "shipper": "Salesperson", "guard": "Guard", "logger":"Lumberjack","miner":"Miner","recruiter":"Recruiter","botanist":"Botanist","scout":"Scout"}
const STAGE_NAMES := ["sucker", "growing", "flowering", "ripe"]
const SAVE_VERSION := 5
const Freight = preload("res://scripts/town/freight.gd")
const Industrial = preload("res://scripts/town/industrial.gd")
const Trade = preload("res://scripts/town/trade.gd")

signal money_changed(money: int, change: int, reason: String)
signal person_changed(id: String)          ## hired, job, post, bonked or back on their feet
signal plot_changed(index: int)            ## planted, next stage, picked, stripped
signal crate_changed(id: int)              ## a crate is somewhere new
signal cart_changed                        ## built, sent, unloading, home
signal closing_books
signal ledger_changed
## Moments worth a sound, a toast or an objective: see docs/TOWN_API.md for the kinds.
signal happened(kind: String, info: Dictionary)


var day := 1
var minute := 360.0
var money := 0
var plot_owned := false
var suckers := 0
## Keep these crates in the storehouse for planting or ammunition.
var reserve := 2
## Send surplus stock to the dock by vehicle when a driver is available.
var auto_cart := true
var alarm := false
var civic := {}
# Live references to the league. Company saves it once, outside the town.
var firms:Array = []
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
	return Economy.data()

static func price(key: String) -> int:
	return int(data().money[key])

func _init() -> void:
	new_game()

func new_game() -> void:
	research_spots.clear()
	storage_sites.clear()
	storage_faces.clear()
	var d := data()
	civic = {"charter":true,"office_era":0,"crate_opening":0,"tracking_start":360.,"fleet":["schooner"],"free_starter":true,"slots":16,"grove_target":16,"expanded":false,"timber":{}, "awake":0.0, "seed_reserve":true, "name":"J. Peel", "company":"Banana Company", "xp":{}, "seed":[], "daily":false, "bonus_until":0,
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
		p.growth = 1.0
		p.stage = _stage_of(p)
	_assign_dirty = true
	Industrial.migrate(self,SAVE_VERSION)
	trade.reset()
	trade.first_offers()

# ---------------------------------------------------------------- money and the books

## Adds (or with a minus, takes) money and writes a line in the books. `kind` is one of
## "plot", "suckers", "horse", "materials", "sales", "wages", "mishap", "plan".
func book(amount: int, kind: String, label: String, tx_id:="") -> bool:
	if tx_id!="" and civic.transactions.has(tx_id): return false
	if tx_id!="": civic.transactions[tx_id]=true
	var uid:="event:"+tx_id if tx_id!="" else "line:%d"%ledger.size()
	money += amount
	ledger.append({"id":uid,"day": day, "minute": int(minute), "kind": kind, "label": label, "amount": amount})
	money_changed.emit(money, amount, label)
	ledger_changed.emit()
	return true

func can_pay(amount: int) -> bool:
	return money >= amount

## One day's books: {sales, wages, suckers, materials, mishap, plot, horse, plan, crates_sold,
## earned, running, invested, trading, net, cash}. Costs are positive numbers.
func summary(which := day) -> Dictionary:
	var out := {"finance":0,"fleet_cost":0,"dividends":0, "civic":0, "finds":0, "sales": 0, "wages": 0, "suckers": 0, "materials": 0, "mishap": 0, "plot": 0, "horse": 0, "plan": 0}
	for line in ledger:
		if int(line.day) == which:
			var kind := String(line.kind)
			out[kind] = int(out.get(kind, 0)) + (int(line.amount) if kind in ["sales","finds","finance"] else -int(line.amount))
	out["earned"] = out.sales + out.finds
	out["running"] = out.fleet_cost + out.wages + out.dividends + out.suckers + out.materials + out.mishap
	out["invested"] = out.civic + out.plot + out.horse + out.plan
	out["trading"] = out.earned - out.running        # what the day's work made
	out["net"] = out.trading - out.invested + out.finance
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
	reserve = clampi(n,0,mini(storage_limit(),20))

func update_grove() -> void:
	var planted := plants().size()
	var target:=int(civic.get("grove_target",4))
	if civic.seed_reserve: reserve = maxi(0,target-planted-suckers)
	if planted >= target and not civic.projects.has("grove"):
		civic.projects.grove = 6
		happened.emit("grove",{})

func earmark(hybrid := false) -> bool:
	var n := 2 if hybrid else 1
	if not plot_owned or count("store") < n or next_free_plot() < 0 or plants().size() + suckers >= capacity():
		return false
	if hybrid and not expert("farmer"):
		return false
	var selected := crates_at("store").filter(func(x): return seed_room(x.get("strain",""))).slice(0,n)
	if selected.size()<n: return false
	civic.seed.append({"gold":hybrid or bool(selected[0].get("gold",false)),"strain":selected[0].get("strain","")})
	for c in selected:
		_move(c, "seed")
	suckers += 1
	update_grove()
	return true

func specialist(role:String) -> int:
	return int(civic.get("specialists",{}).get(role,0))

# Only the playable capital gets this roster. Outposts, saved towns and
# forecast copies supply their own people.
func start_company() -> void:
	if civic.has("founding_crew"): return
	civic.founding_crew=true
	var ids:=["chencho","tomas","lupe","beto"]
	var names:=["Alma Vega","Rafael Cruz","Luz Herrera","Julio Mora","Rosa Peña","Camilo Sol","Olivia Ríos","Pablo Ortiz"]
	for i in names.size():
		var at:Vector2=VL.HUTS[i%4]+Vector2(3.4,2.6*(i/4)-1.3)
		var p:=add_resident(names[i],at)
		p.about="Founding crew"
		p.line="The whole village turned out to save the grove."
		ids.append(p.id)
	for i in ids.size():
		var p:=person(ids[i])
		p.talent=Economy.CREW[i]
		p.hired=true
		p.job=p.talent
		p.worked=true
	_assign_dirty=true

func add_resident(who:String,at:Vector2) -> Dictionary:
	var i:=people.size()
	var p:Dictionary=people[i%6].duplicate(true)
	p.merge({"name":who,"id":"new"+str(i),"arrives":day,"home":at,"spot":at,"pos":at,"job":"idle","hired":false,"worked":false,"task":{},"carrying":[],"path":PackedVector2Array(),"moving":false,"post":-1,"state":"idle","bonked":0.,"talent":["recruiter","shipper","farmer","guard"][i%4],"line":"I heard the broadcast.","thanks":"Ready for work!","about":"Joined through the radio service."},true)
	p.carrying=[]
	p.gun=""
	for key in ["away","prepaid","for_cart","special","only","shift","station","turret","shelter"]: p.erase(key)
	people.append(p)
	return p

## Running the banana stand is sales work: the same level.
static func craft_of(job: String) -> String:
	return "shipper" if job in Shops.LIST else job

const Economy=preload("res://scripts/town/company_rules.gd")
const MAX_LEVEL := Economy.MAX_LEVEL
## Training is saved separately for each job. Leader adds one effective level without raising pay.
func level(p: Dictionary, job: String) -> int:
	return mini(MAX_LEVEL, own_level(p, job) + (1 if lead() >= 3 else 0))

## The level they're paid for.
func own_level(p: Dictionary, job: String) -> int:
	job = craft_of(job)
	var base := 2 if p.talent == job or (job=="recruiter" and (p.id=="beto" or (p.id=="nena" and not civic.has("crew")))) else 1
	return maxi(1,clampi(base + int(float(civic.xp.get(p.id + job, 0)) / 16.0), 1, MAX_LEVEL)-ceili(float(civic.get("recovery",{}).get(p.id,0))/5.))   # 16 to a level

## Someone new, at this level in their best job and level 1 in the rest.
func arrive_with(p: Dictionary, talent: String, lv: int) -> void:
	p.talent = talent
	civic.xp[p.id + talent] = 16 * (lv - 2)

## Your Leader skill. San Plátano keeps a copy (community.gd `scan`).
func lead() -> int:
	return maxi(int(civic.get("skills", {}).get("Leader", 0)), int(civic.get("lead", 0)))

func expert(job: String) -> bool:
	return with_job(job).any(func(p): return level(p,job) >= 3)

func learned(i:int)->bool:
	return civic.get("founder",{}).has(str(i))

func happiness() -> int:
	var score := 35 + int(civic.get("amenities",0)) + (12 if int(civic.bonus_until) >= day else 0) - (20 if owed > 0 and civic.get("grace_day",-1)!=day else 0)
	if learned(22):score+=2*int(civic.get("civic_parks",0))
	for project in civic.projects:
		if project=="church" and civic.has("repair_until"): continue
		score += int(civic.projects[project])
	return clampi(score,0,100)

func threshold(population: int) -> int:
	return mini(95,30 + maxi(0,population-5)*10)

func dividend_cost() -> int:
	return 2*present().size()

func dividend() -> bool:
	var cost := dividend_cost()
	if not plot_owned or money < cost + wages_due() or int(civic.bonus_until) > day:
		return false
	book(-cost,"dividends","Two dollars per citizen")
	civic.bonus_until = day + 1
	return true

# Whole dollars only. Bank tenths so small orders earn the same discount.
func material_bill(id:String,n:int) -> int:
	return material_quote({id:n})

# One supplier order can span several materials. Round the discount on each
# line, then apply the engineer's carried credit across the whole purchase.
func material_quote(order:Dictionary) -> int:
	var subtotal=0
	var full=0
	for id in order:
		var line=int(order[id])*price(id)
		full+=line
		subtotal+=line-(roundi(line*.15) if learned(1) else 0)
	var engineer=perk("engineer")
	return subtotal-((full*engineer+int(civic.get("material_credit",0)))/10 if engineer and full else 0)

func buy_material(id: String, n: int) -> bool:
	if id not in ["wood","cloth","scrap_metal","stone"] or n <= 0 or stock == null or not can_pay(material_bill(id,n) + (0 if plot_owned else price("plot"))):
		return false
	var cost=material_bill(id,n)
	if not wage_ok(cost, "buy "+id): return false
	if perk("engineer"): civic.material_credit=(int(civic.get("material_credit",0))+n*price(id)*perk("engineer"))%10
	stock.add(id, n)
	book(-cost, "materials", "%d %s" % [n, "metal" if id == "scrap_metal" else id])
	return true

const TRINKET_PRICE := 20   # a necklace or a crystal from Captain Hale
func buy_trinket(id: String) -> bool:
	if id not in ["necklace", "crystal"] or money < TRINKET_PRICE or not wage_ok(TRINKET_PRICE, "buy "+id): return false
	civic[id] = int(civic.get(id, 0)) + 1
	book(-TRINKET_PRICE, "materials", id.capitalize()+" from Hale")
	return true

## What Captain Hale pays: [how many he takes at a time, dollars]. Always less than he charges.
const SALES := {"wood": [2, 1], "cloth": [2, 1], "scrap_metal": [1, 1], "stone": [1, 2], "necklace": [1, 4], "gear": [1, 4], "watch": [1, 4]}

## Sells `lots` of that. Returns the dollars, or -1.
func sell_material(id: String, lots := 1) -> int:
	if not SALES.has(id) or lots <= 0: return -1
	var n: int = lots * int(SALES[id][0])
	if id in ["necklace", "gear", "watch"]:
		if int(civic.get(id, 0)) < n: return -1
		civic[id] = int(civic[id]) - n
	elif stock == null or not stock.spend({id: n}): return -1
	var pay: int = lots * int(SALES[id][1])
	book(pay, "finds", "Sold %d %s to Hale" % [n, "metal" if id == "scrap_metal" else id])
	return pay

static func recipe(id: String) -> Dictionary:
	return data().recipes.get(id, {})

static func int_cost(cost: Dictionary) -> Dictionary:
	var out := {}
	for id in cost:
		out[id] = int(cost[id])
	return out

func can_craft(id: String) -> bool:
	if id=="hunting_rifle" and learned(6):return not crafted.has(id) and stock!=null and stock.can_afford(int_cost(recipe(id).cost))
	return id == "38_revolver" and civic.accepted and not crafted.has(id) and (civic.has("bundle") or (stock != null and stock.can_afford(int_cost(recipe(id).cost))))

## The first Banana Repeater comes from Captain Hale at the dock. Once you own one, the bench copies it.
const REPEATER_PRICE := 40
func craft_problem(id: String) -> String:
	if crafted.has(id) or (id=="hunting_rifle" and learned(6)):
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
	if id!="38_revolver" or not civic.erase("bundle"):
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
		n += spares(id) + (1 if crafted.has(id) and not civic.get("lost_"+id,false) else 0)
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
	if civic.get("charter",false): return "Buy and staff a donkey cart in Logistics"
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
	if not valid_job(job): return false
	var p := person(id)
	if p.is_empty() or p.has("away") or p.hired or int(p.arrives) > day:
		return false
	if job in Shops.LIST and (not civic.get("shops",{}).has(job) or (p.job!=job and not with_job(job).is_empty())): return false
	if job=="recruiter" and with_job(job).size()>=civic.get("radios",0): return false
	if shift_left(p)>0: return false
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

func dismiss(id: String,forced:=false) -> void:
	var p := person(id)
	if p.is_empty() or not p.hired:
		return
	if not forced and shift_left(p)>0: return
	assign(id, "idle",-1,true)
	if forced: p.erase("shift")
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
	if civic.get("charter",false): return job
	return "" if job == "recruiter" and p.job != job and not radio_free() else job

func valid_job(job:String) -> bool:
	return job in JOBS or (job=="scout" and civic.has("estate"))

static func scout_half_days(lv:int) -> int:
	return maxi(2,20-lv)

func scouted_today(p:Dictionary) -> bool:
	return civic.has("estate") and civic.estate.get("scout_days",{}).get(p.id,-1)==day

## During planning roles remain editable until work is performed.
## In the exploration campaign corrections keep the original deadline.
func shift_left(p:Dictionary) -> int:
	if civic.has("estate"): return 1440 if scouted_today(p) else 0
	if p.job=="idle": return 0
	var elapsed=day*1440+minute-float(p.get("shift",-2000))
	return ceili(1440-elapsed) if elapsed>=15 and elapsed<1440 else 0

func lock_reason(p:Dictionary) -> String:
	if scouted_today(p): return "Already scouted today. Available tomorrow."
	return "Job locked for "+span(shift_left(p)) if shift_left(p)>0 else ""

func assign(id: String, job: String, post := -1, forced:=false) -> bool:
	var p := person(id)
	if p.is_empty() or p.has("away") or not p.hired or not valid_job(job):
		return false
	if job in Shops.LIST and (not civic.get("shops",{}).has(job) or (p.job!=job and not with_job(job).is_empty())): return false
	if job=="recruiter" and p.job!=job and not radio_free(): return false
	if job == "guard" and post != -1 and (not towers.has(post) or people.any(func(other): return other.id != id and other.post == post)):
		return false
	if not forced and p.job!=job and shift_left(p)>0: return false
	if p.state == "driving" and job != "shipper" and not forced:
		return false  # not in the middle of the road
	if kept_to(p) not in ["", craft_of(job)] and job != "idle": return false  # you promised
	if Freight.assigned(self,p):
		if job=="farmer": return true
		if not Freight.assign(self,civic.drivers[id],"") and not forced: return false
	_drop_all(p)
	p.task = {}
	p.path = PackedVector2Array()
	p.moving = false
	if traveling(p): civic.erase("companion")
	var fresh: bool = p.job != job
	if job=="idle": p.erase("shift")
	elif fresh and not forced and day*1440+minute-float(p.get("shift",-2000))>=1440:
		p.shift=day*1440+minute
	if fresh and p.job=="scout" and civic.has("estate"): civic.estate.get("searches",{}).erase(p.id)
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
func traveling(p:Dictionary) -> bool:
	return p.get("id","")!="" and p.id==civic.get("companion","") and p.hired and p.job=="guard" and not p.has("away")

func home_guards() -> Array:
	return with_job("guard").filter(func(g):return not traveling(g))

func lookout(where: String) -> Dictionary:
	for p in home_guards():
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
	# On a two-sided attack, keep mobile guards near the flag on both flanks.
	if alarm and threat=="forest":
		var n:=home_guards().find(p)
		return VL.PLAZA+Vector2(-7 if n%2==0 else 7,((n/2)%3-1)*3)
	# Once the fight starts every guard goes to the side under attack.
	if (threat if alarm else String(p.get("watch","road")))=="dock":
		var n := with_job("guard").find(p)
		return VL.DOCK+Vector2(-4.0+2.5*(n%4),-5.0-1.5*(n/4))
	# Rotate through cover on the village side of the pass.
	if alarm and not cover_sites.is_empty():
		return cover_sites[with_job("guard").find(p) % cover_sites.size()]
	var cover := [Vector2(-3,-8),Vector2(3,-13),Vector2(-6,1),Vector2(2,-4)]
	return cover[(people.find(p) + int(minute / (6 if alarm else 20))) % cover.size()]

## The plants this person looks after. There's no limit: the farmers share the whole field evenly.
func minds(p: Dictionary) -> int:
	if not p.hired or p.job != "farmer" or Freight.assigned(self,p) or p.state=="bonked" or p.has("away"):
		return 0
	var crew := field_farmers()
	return ceili(plants().size() / float(maxi(1, crew.size())))

## Crates anyone carries in one trip from the trees to the storehouse or the dock.
const ARMFUL := 6
func haul_capacity(_p:Dictionary) -> int:
	return maxi(ARMFUL,yield_size())

## Salespeople (job id "shipper", from when they ran the ships) talk buyers up: 2% a level on every new
## contract, all of them added together. The best one's level also opens bigger ports, and from
## level 3 new orders get an extra day (trade.gd).
func sales_cut(p:Dictionary) -> int:
	return level(p,"shipper")

func sales_active(p:Dictionary) -> bool:
	return p.job=="shipper" and p.state not in ["bonked","driving"] and (civic.has("estate") or day*1440+minute-float(p.get("shift",-2000))>=15)

# Accumulate salesperson minutes in dated buckets. Empty early days count as zero.
func record_sales_time(minutes:float) -> void:
	if not civic.has("sales_hours"): civic.sales_hours={}
	var key:=str(day)
	var levels:=0
	for p in with_job("shipper"):
		if p.state not in ["bonked","driving"]: levels+=level(p,"shipper")
	civic.sales_hours[key]=float(civic.sales_hours.get(key,0.))+minutes*levels
	civic.sales_hours.erase(str(day-8))

func sales_bonus() -> int:
	if civic.get("charter",false):
		return Economy.sales(civic.get("sales_hours",{}),day,minute)+(5 if learned(0) else 0)+(5 if civic.get("profession_perks",{}).has("shipper") else 0)
	var n:=0
	for p in with_job("shipper"):
		if p.state!="bonked" and sales_active(p): n+=sales_cut(p)
	return n+(5 if learned(0) else 0)+10*specialist("Negotiator")+3*perk("trade")

func field_farmers() -> Array:
	return with_job("farmer").filter(func(p): return p.state!="bonked" and not Freight.assigned(self,p))

const FASTEST_TREE := Industrial.MIN_CYCLE
func farmer_levels(picking_only:=false) -> int:
	var n:=0
	# Only picking needs hands in the field. Driving keeps the grower's bonus.
	for p in with_job("farmer"):
		if p.state=="bonked": continue
		if (picking_only or not civic.has("estate")) and Freight.assigned(self,p): continue
		n+=level(p,"farmer")
	return n

func growth_label() -> String:
	if civic.has("estate"): return "%d mature   •   %d crates/tree   •   Farmers +%d%% yield"%[mature_count(),Economy.DAILY_CRATES*yield_size(),farmer_levels()]
	var levels:=farmer_levels()
	var bonus:=levels*Economy.MINUTES_PER_LEVEL
	var period:=grow_minutes()
	if period<=FASTEST_TREE:
		return "%d farmer levels   •   −%d min   •   %s minimum per tree"%[levels,bonus,span(period)]
	return "6 h − %d min = %s per tree   •   %d farmer levels × %d min"%[bonus,span(period),levels,Economy.MINUTES_PER_LEVEL]

static func span(minutes:float) -> String:
	return "%d h %02d min"%[int(minutes)/60,int(minutes)%60] if int(minutes)%60 else "%d hours"%(int(minutes)/60)

func perk(id:String) -> int:
	return civic.get("benefits",[]).count(id)

static func productivity_for(surplus:int) -> int:
	return Economy.productivity(surplus)

func productivity() -> int:
	return int(civic.get("productivity",0))+(10 if trade.now()<float(civic.get("champion_until",0)) else 0)

# The packing floor at the original storehouse is part of the landing charter.
# The same limits are used by workers and by the journal.
func packing_capacity() -> int:
	return Economy.packing(learned(14))

func farm_distance() -> float:
	var distance:=0.
	var trees:=plants()
	for q in trees:
		var nearest:float=INF if storage_sites else q.pos.distance_to(VL.STOREHOUSE)
		for site in storage_sites: nearest=minf(nearest,q.pos.distance_to(site))
		distance+=nearest
	return distance/maxi(1,trees.size())

func farmer_capacity() -> int:
	return Economy.field_limit(field_farmers().size(),farmer_levels(true),farm_distance())

func grow_minutes() -> float:
	if civic.has("estate"): return Economy.DAY
	if civic.get("charter",false): return Economy.cycle(farmer_levels())
	var scale:=1.-minf(.2,.02*floori(plants().size()/4.)) if learned(13) else 1.
	return scale*maxf(FASTEST_TREE,Industrial.CYCLE-5.*(field_farmers().size()+farmer_levels()+4*specialist("Agronomist")))/(1.+.01*productivity()+.05*perk("grow"))

## Lumberjacks and miners send a load every 48 hours, four hours sooner for each level.
func load_minutes(p:Dictionary,job:="") -> float:
	var w:Dictionary=data().work
	var role:String=job if job!="" else String(p.job)
	return Economy.timber(w,role,level(p,role),productivity(),civic.get("profession_perks",{}))

## Crates kept back in the storehouse: your reserve, plus a little stock for shops and peelers.
func export_stock() -> Array:
	var stock=crates_at("store")
	var extra=maxi(0,stock.size()-store_target())
	if extra==0: return []
	# During a freight forecast this sort runs once per loading attempt.
	# Age, cooling and shelf life are constant during a single sort.
	var expires={}
	for c in stock: expires[c.id]=trade.expiry(c)
	stock.sort_custom(func(a,b):return expires[a.id]<expires[b.id])
	var at=trade.now()
	return stock.filter(func(x):return not x.get("rot",false) and expires[x.id]>at).slice(0,extra)

func store_target() -> int:
	var need:=reserve+int(civic.get("peelers",0))
	if civic.get("routing","shops")!="export" or trade.open_contracts().is_empty(): need+=Shops.wanted(self)
	return mini(storage_limit(),need)

func cart_speed_bonus(p:Dictionary) -> int:
	return 12*(level(p,"shipper")-1)

func unload_factor(p:Dictionary) -> float:
	return .5 if level(p,"shipper")>=3 else 1.

func guard_skill(p:Dictionary) -> int:
	return level(p,"guard")+specialist("Mercenary")

## 20% of throws land at level 1, and 5% more for every level after that.
func guard_accuracy(p:Dictionary) -> float:
	return minf(1.,.2+.05*(guard_skill(p)-1))

## What a guard adds to the village's defense: 1, then one more at levels 3, 5, 7 and 9.
func guard_defense(p:Dictionary) -> int:
	if traveling(p): return 0
	return Economy.guard(level(p,"guard"))

func guard_interval_factor(p:Dictionary) -> float:
	return .8 if guard_skill(p)>=3 else 1.

## Hours a recruiter saves at a staffed radio tower.
func radio_hours(p:Dictionary) -> int:
	return maxi(0,(level(p,"recruiter")-1)*8)

## What someone does in a job, in a few words. `lv` looks at another level than the one they're at.
func job_output(p:Dictionary,job:String,lv:=0) -> String:
	if lv==0: lv=level(p,job)
	if job=="stand" and not civic.get("charter",false): return "%d–%d customers"%[10+5*(lv-1),10+5*(lv-1)+Shops.SPREAD]
	if job in Shops.LIST: return "%d visits"%Shops.visitors(self,job,lv)
	match job:
		"farmer": return "+%d%% yield"%lv if civic.has("estate") else "-%d min"%(Economy.MINUTES_PER_LEVEL*lv) if civic.get("charter",false) else "%d/day"%(65+15*lv)
		"shipper": return "+%d%% avg"%lv
		"guard": return "%d%% aim  •  +%d"%[roundi(100.*minf(1.,.2+.05*(lv+specialist("Mercenary")-1))),1+(lv-1)/2]
		"logger","miner": return "%.1f days/load"%(load_minutes(p,job)/1440.) if civic.has("estate") else "Every "+span((float(data().work.lumber_minutes)-float(data().work.lumber_faster)*(lv-1))/(1.+.01*productivity()))
		"scout": return "%.1f days"%(scout_half_days(lv)*.5)
		"recruiter": return "−%.1f days"%((lv-1)/3.) if civic.has("estate") else "−%d hours"%(8*(lv-1))
		"botanist": return "−%d days"%(3*(lv-1))
	return ""

func plants_minded() -> int:
	_mind()
	return plots.filter(func(q): return q.planted and q.minder != "").size()

## The plants your farmers look after, the only ones a forecast counts on.
func minded_plants() -> Array:
	_mind()
	return plots.filter(func(q): return q.planted and q.minder != "")

func plants() -> Array:
	return plots.filter(func(q): return q.planted)

## Ordinary workers earn $4 plus $2 per level of their current job.
static func wage_at(lv: int) -> float:
	return Economy.wage(lv)

static func wage_text(amount: float) -> String:
	return ("$%d" % int(amount)) if is_equal_approx(amount, roundf(amount)) else ("$%.2f" % amount)

func wage_exact(p: Dictionary) -> float:
	if p.get("special", false): return 0.0   # a specialist's salary is paid on its own (competition.gd)
	return wage_at(own_level(p, p.job)) if p.job != "idle" else float(price("wage"))

## Whole dollars, for the few places that need one person's pay as a number (rounded up).
func wage(p: Dictionary) -> int:
	return ceili(wage_exact(p))

## Everyone hired, for one day, rounded up to the dollar.
func daily_wages() -> int:
	var total := 0.0
	for p in hired(): total += wage_exact(p)
	return ceili(total - 0.001)

func wages_due() -> int:
	if paid_day==day: return owed
	var total := 0.0
	for p in people:
		if p.worked and not p.has("away") and int(p.get("prepaid", -1)) != day: total += wage_exact(p)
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
	_assign_dirty=true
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
	# Allocation order is monotonic, even when archived units leave gaps.
	var index:=crates.bsearch_custom(id,func(c,key):return int(c.id)<key)
	if index<crates.size() and int(crates[index].id)==id: return crates[index]
	return {}

## at: "loose" (on the ground), "hands", "store", "cart", "soldier"; gone for good: "sold",
## "fired", "stolen".
func facility(id:String) -> bool:
	return civic.get("facilities",{}).has(id)

func facility_rate(id:String) -> float:
	return minf(1.,float(civic.get("facilities",{}).get(id,0)))

func storage_limit() -> int:
	return Economy.storage(civic.get("facilities",{}))

func storage_rate() -> float:
	if storage_limit()==0 or not civic.facilities.get("powered",true): return 1.
	if facility("icehouse"):
		var boost=1. if learned(11) else facility_rate("industrial")
		return 1.-.25*(1.+boost)*facility_rate("icehouse")
	return 1.-.1*facility_rate("vents")

func set_facilities(next:Dictionary) -> void:
	if civic.get("facilities",{})==next: return
	for x in crates: settle_age(x)
	civic.facilities=next.duplicate(true)
	reserve=mini(reserve,storage_limit())
	# Damaged racks block intake. Existing stock remains available to move
	# or sell, while power loss immediately changes its ageing rate.
	trade.changed.emit()

func settle_age(x:Dictionary) -> void:
	if x.at!="store" and not (x.at=="ship" and civic.get("charter",false)): return
	var stamp:float=trade.now()
	x.born+=maxf(0.,stamp-float(x.get("cooled_at",stamp)))*(1.-storage_rate())
	x.cooled_at=stamp

func fertilize() -> bool:
	if not facility("compost") or count("spoiled")<4: return false
	var targets:=plants().filter(func(q):return q.get("fed_until",0)<=trade.now())
	if targets.is_empty(): return false
	for x in crates_at("spoiled").slice(0,4): _move(x,"composted")
	for q in targets.slice(0,roundi(8*facility_rate("compost"))): q.fed_until=trade.now()+1440.
	return true

func growth_period(q:Dictionary) -> float:
	if civic.get("charter",false): return grow_minutes()*(.75 if learned(25) and q.get("due",0)>0 else 1.)
	return grow_minutes()/(1.15 if q.get("fed_until",0)>trade.now() else 1.)

func crates_at(at: String) -> Array:
	return crates.filter(func(c): return c.at == at)

func count(at: String) -> int:
	return crates_at(at).size()

const HOME_STOCK = ["store","ship","hands","loose","cart","rig"]

# A crate earmarked at the dock remains in the warehouse account until dispatch.
func in_storage(x:Dictionary) -> bool:
	if x.at=="store": return true
	if civic.has("estate") and x.get("reserved","")=="seed" and x.at=="hands": return false
	if not civic.get("charter",false): return x.get("reserved","")=="store"
	return x.at in ["ship","cart","rig"] or (x.at=="hands" and (x.by!="you" or x.get("reserved","")!=""))

func storage_used() -> int:
	var used:=0
	for x in crates:
		if in_storage(x): used+=1
	return used

func _move(c: Dictionary, at: String, pos := Vector2.INF, by := "") -> void:
	# Moving from storage to a worker, cart or pier isn't a second harvest.
	# Only departure removes staged stock from the warehouse account.
	if c.at in HOME_STOCK and at not in HOME_STOCK and at!="sea":
		var key="crate_waste" if at=="spoiled" else "crate_used"
		civic[key]=int(civic.get(key,0))+1
	settle_age(c)
	if at!="hands": c.erase("reserved")
	if at=="store":
		if not in_storage(c) and storage_free()==0:
			at="loose"
			pos=VL.STOREHOUSE+Vector2(1.8,0)
		else: c.cooled_at=trade.now()
	if at=="ship": c.cooled_at=trade.now()
	c.at = at
	c.by = by
	c.day = day
	if pos.is_finite():
		c.pos = pos
	crate_changed.emit(int(c.id))

func _new_crate(at: String, pos: Vector2, by := "") -> Dictionary:
	if at=="store" and storage_free()==0: at="loose"
	return _append_crate(at,pos,by)

## Storage capacity must already be checked. Freight reserves a whole load at once.
func _append_crate(at: String, pos: Vector2, by := "") -> Dictionary:
	var c := {"packed":trade.now(),"origin":"home","batch":"home:%d"%_next_crate,"route":"","cooled_at":trade.now(),"id": _next_crate, "at": at, "pos": pos, "by": by, "day": day, "born": trade.now()}
	_next_crate += 1
	crates.append(c)
	crate_changed.emit(int(c.id))
	return c

## A crate from the storehouse becomes ammunition. False when there isn't one.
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
var research_spots:Array=[]
var storage_sites:Array=[]
var storage_faces:Dictionary={}

func near_store(pos:Vector2) -> bool:
	return (not civic.has("estate") and pos.distance_to(VL.STOREHOUSE)<4.5) or storage_sites.any(func(site):return pos.distance_to(site)<4.)

func put_crate(id: int, pos: Vector2) -> String:
	var c := crate(id)
	if c.is_empty():
		return ""
	if cart.built and cart.state == "parked" and pos.distance_to(cart_pos()) < 4.2 and count("cart") < cart_room():
		_move(c, "cart", pos)
		happened.emit("loaded", {"count": count("cart")})
		return "cart"
	if near_store(pos) and (storage_free()>0 or (c.get("reserved","")=="store" and count("store")<storage_limit())):
		_move(c, "store", VL.STOREHOUSE)
		happened.emit("stored", {})
		return "store"
	# One you just paid Hale for isn't handed straight back to him for $2.
	if not civic.get("charter",false) and pos.distance_to(VL.DOCK) < 7.0 and civic.get("shipping", true) and not (c.get("bought", false) and trade.loading == 0):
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
	# Research premiums are earned through variety contracts only.
	return 0+(3 if c.get("red",false) else 0)+(4 if c.get("gold",false) else 0)

## A crate reaches the dock: onto the pier for tonight's sailing, or into the galley for $2.
func _sell(c: Dictionary) -> void:
	c.pos = VL.DOCK
	var bonus := 0 if c.get("premium_paid",false) else premium(c)
	var went: String = trade.receive(c)
	if went in ["stored","blocked"]: return
	sold_today += 1
	if went != "spoiled" and bonus > 0:
		c.premium_paid=true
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
	q.ripe_minutes=0.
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
	if not available(i,c.get("strain","")) or not seed_room(c.get("strain","")): return false
	_move(c,"seed")
	civic.seed.push_front({"gold":c.get("gold",false),"strain":c.get("strain","")})
	suckers += 1
	return plant_at(i)

func plant_at(i: int) -> bool:
	if not available(i,queued_strain()) or suckers <= 0 or not plot_owned:
		return false
	suckers -= 1
	var q: Dictionary = plots[i]
	q.planted = true
	q.old=false
	if civic.has("estate"): q.bloom_day=day+1
	q.ripe_minutes=0.
	if civic.get("shipping",false): civic.reinvested=true
	var seed=civic.seed.pop_front() if not civic.seed.is_empty() else false
	q["gold"]=seed.gold if seed is Dictionary else seed
	q["strain"]=seed.strain if seed is Dictionary else ""
	q["due"] = day * 1440.0 + minute + (grow_minutes() if civic.get("charter",false) else 1440.)*(.75 if learned(25) else 1.)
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

# Seed fruit can go directly from the opening grove to the two empty mounds.
# It cannot enter storage, be sold or be loaded onto a ship without a warehouse.
func seed_pick() -> bool:
	if civic.has("estate"): return false
	if not plot_owned or storage_limit()!=0 or plants().size()>=16: return false
	if not civic.has("estate"): return not civic.get("shipping",false)
	# Several farmers can arrive at different ripe trees in the same frame.
	# Reserve each empty mound once, including picked fruit en route to it.
	var in_transit:=crates.filter(func(x):return x.at in ["hands","loose"] and x.get("reserved","")=="seed").size()
	return plants().size()+suckers+in_transit<16

func mature_count() -> int:
	return plants().filter(func(q): return q.get("bloom_day",0)<=day).size()

func daily_factor(q:Dictionary) -> float:
	var factor:=Economy.daily_yield(farmer_levels())*Economy.crop_factor(productivity(),civic.get("benefits",[]),civic.get("profession_perks",{}))
	if learned(13): factor*=1.+minf(.2,.002*plants().size())
	if learned(27): factor*=1.15
	if q.get("fed_until",0)>trade.now(): factor*=1.15
	return factor

# One harvest per planning date. Keep the fraction for each variety and
# route the same physical crates through storage and staffed transport.
func daily_harvest() -> void:
	if not civic.has("estate") or civic.get("harvest_day",0)>=day or not plot_owned: return
	civic.harvest_day=day
	for q in plants():
		if q.get("bloom_day",0)>day or q.bore==day: continue
		if not storage_free(): break
		q.growth=1.
		_restage(q)
		var id:=harvest(q.i)
		if id: _move(crate(id),"store",storage_sites[0] if storage_sites else VL.STOREHOUSE)
	trade.changed.emit()

func daily_potential() -> float:
	if civic.has("estate"):
		var fractions:Dictionary=civic.get("crop_fraction",{}).duplicate()
		var count:=0
		for q in plants():
			if q.get("bloom_day",0)>day or q.bore==day: continue
			var fruit:String=q.get("strain","")
			var amount:=yield_size()*daily_factor(q)+float(fractions.get(fruit,0.))
			var whole:=floori(amount+1e-6)
			fractions[fruit]=maxf(0.,amount-whole)
			count+=whole
		return count
	return plants().size()*yield_size()*1440./grow_minutes()

func storage_free() -> int:
	return maxi(0,storage_limit()-storage_used())

# Decide the entire bunch atomically. Riders already walking to the dock
# count against both hold and order capacity. Reserving never creates fruit.
func harvest_plan(q:Dictionary,n:int) -> Array:
	var plan:=[]
	if civic.get("charter",false):
		if seed_pick() and n==1: return ["seed"]
		if n>storage_free(): return []
		# All fruit enters a warehouse before hauling.
		for i in n: plan.append("store")
		return plan
	if delivering() and not trade.galley_open() and not replanting() and grove_short()<=0:
		var pending:=crates.filter(func(x):return x.get("reserved","")=="ship")
		var proposed:=[]
		for i in n: proposed.append({"id":-1-i,"born":trade.now(),"strain":q.get("strain","")})
		var slots:=maxi(0,trade.loadable(pending+proposed).size()-pending.size())
		for i in mini(slots,n): plan.append("ship")
	if storage_free()<n-plan.size(): return []
	while plan.size()<n: plan.append("store")
	return plan

func harvest(i: int, pos := Vector2.INF,worker:Dictionary={}) -> int:
	if civic.has("estate") and (civic.get("harvest_day",0)!=day or not worker.is_empty()): return 0
	if i < 0 or i >= plots.size() or int(plots[i].stage) != 3:
		return 0
	var q: Dictionary = plots[i]
	var amount:=yield_size()
	var fraction:=0.
	var fruit:String=q.get("strain","")
	if civic.get("charter",false):
		# Opening fruit always supplies a single intact planting crate.
		if q.old and q.bore==0 and not civic.get("shipping",false):
			amount=1
		else:
			var factor:=Economy.crop_factor(productivity(),civic.get("benefits",[]),civic.get("profession_perks",{}))
			if learned(13): factor*=1.+minf(.2,.002*plants().size())
			if learned(27): factor*=1.15
			if q.get("fed_until",0)>trade.now(): factor*=1.15
			if civic.has("estate"): factor=daily_factor(q)
			var output:=amount*factor+float(civic.get("crop_fraction",{}).get(fruit,0.))
			amount=floori(output+1e-6)
			fraction=maxf(0.,output-amount)
		if not civic.has("estate"): amount=mini(amount,packing_capacity()-int(civic.get("harvest_today",0)))
		if not worker.is_empty(): amount=mini(amount,farmer_capacity()-int(civic.get("field_today",0)))
		amount=mini(amount,1 if seed_pick() else storage_free())
		if amount<=0: return 0
	var plan:=harvest_plan(q,amount)
	if plan.is_empty(): return 0
	if civic.get("charter",false):
		if not civic.has("crop_fraction"): civic.crop_fraction={}
		civic.crop_fraction[fruit]=fraction
		if not worker.is_empty(): civic.field_today=int(civic.get("field_today",0))+amount
	elif learned(27) and randf()<.15:
		var bonus:=harvest_plan(q,plan.size()+1)
		if not bonus.is_empty(): plan=bonus
	q.growth=0.
	if civic.get("charter",false):
		var elapsed:=fmod(float(q.get("ripe_minutes",0.)),grow_minutes())
		q.growth=elapsed/grow_minutes()
	q.bore=day
	q.ripe_minutes=0.
	_restage(q)
	var first:=_next_crate
	var history:Array=civic.get("pick_times",[])
	civic.grown=crates_grown()+plan.size()
	civic.harvest_today=int(civic.get("harvest_today",0))+plan.size()
	for j in plan.size():
		var c:=_new_crate("loose",pos if pos.is_finite() else q.pos+Vector2(.9,.5))
		c.gold=q.get("gold",false)
		c.strain=q.get("strain","")
		c.batch="home:%d"%first
		if not worker.is_empty():
			_move(c,"hands",Vector2.INF,worker.id)
			worker.carrying.append(c.id)
			c.reserved=plan[j]
		elif j==0:
			c.reserved=plan[j]
		else:
			if plan[j]=="ship": trade.receive(c)
			else: _move(c,"store",VL.STOREHOUSE)
		history.append(trade.now())
	while history[0]<=trade.now()-2880.: history.pop_front()
	civic.pick_times=history
	happened.emit("harvested",{"plot":i,"crate":first,"count":plan.size()})
	return first

## Every crate you ever cut. Saves from before this was counted go by the crates they've numbered.
func crates_grown() -> int:
	return int(civic.get("grown",_next_crate-1))

func general_capacity() -> int:
	return clampi(int(civic.get("slots",4)),4,Industrial.GENERAL_LIMIT)

func dedicated(strain:String) -> int:
	return Industrial.DEDICATED if strain not in ["","Gros Michel"] and strain in civic.get("varieties",[]) else 0

func capacity() -> int:
	var total:=general_capacity()
	var seen:={}
	for strain in civic.get("varieties",[]):
		if not seen.has(strain): total+=dedicated(strain)
		seen[strain]=true
	return total

func queued_strain() -> String:
	return civic.seed[0].get("strain","") if not civic.seed.is_empty() and civic.seed[0] is Dictionary else ""

# Dedicated rights follow the variety, so removing a tree never strands a
# different variety in a reserved physical mound. Count queued seeds too.
func seed_room(strain:String,include_queue:=true) -> bool:
	var counts:={}
	for q in plants():
		var fruit:String=q.get("strain","")
		counts[fruit]=int(counts.get(fruit,0))+1
	if include_queue:
		for i in suckers:
			var fruit:String=civic.seed[i].get("strain","") if i<civic.seed.size() and civic.seed[i] is Dictionary else ""
			counts[fruit]=int(counts.get(fruit,0))+1
	if counts.get(strain,0)<dedicated(strain): return true
	var occupied:=0
	for fruit in counts: occupied+=maxi(0,int(counts[fruit])-dedicated(fruit))
	return occupied<general_capacity()

func available(i:int,strain:="*") -> bool:
	if i<0 or i>=plots.size() or plots[i].planted: return false
	if i/6 < 8-VL.depth(capacity(),i%6): return false
	if strain!="*" and not seed_room(strain,false): return false
	for tree in plots:
		if tree.planted and tree.pos.distance_to(plots[i].pos)<1.524: return false
	return true

func expansion_price() -> int:
	return int(Industrial.EXPANSIONS.get(general_capacity(),0))

func expand() -> void:
	var cost:=expansion_price()
	if not plot_owned or cost<=0 or money<cost+wages_due(): return
	book(-cost,"plot","Expand banana field")
	civic.slots=general_capacity()+4
	civic.reinvested=true
	plot_changed.emit(0)

const DAILY_YIELDS=Industrial.YIELDS
func yield_size() -> int:
	if civic.get("charter",false): return DAILY_YIELDS[int(civic.yield_level)]
	return Industrial.YIELDS[int(civic.yield_level)]

func yield_price() -> int:
	var next:=int(civic.yield_level)+1
	return Industrial.YIELD_COSTS[next] if next<Industrial.YIELDS.size() else 0

func upgrade_yield() -> bool:
	var cost:=yield_price()
	if not plot_owned or cost<=0 or money<cost+wages_due(): return false
	civic.yield_level+=1
	civic.reinvested=true
	book(-cost,"plot","Commercial harvest ×%d"%yield_size())
	trade.changed.emit()
	return true

const CRATE_PRICE := 30   # a banana crate from Captain Hale

## A crate from Hale, straight into your hands: plant it, store it or ship it. Its id, or 0.
func crate_cost(fruit:String) -> int:
	return (roundi(CRATE_PRICE*.85) if learned(1) else CRATE_PRICE)*(1+mini(3,int(preload("res://scripts/town/lab_tree.gd").VARIETIES.get(fruit,{}).get("row",0))))

func buy_into_storage(fruit:="") -> bool:
	if not plot_owned or not storage_free(): return false
	var id:=buy_crate(fruit)
	if not id: return false
	_move(crate(id),"store",storage_sites[0] if storage_sites else VL.STOREHOUSE)
	return true

func buy_crate(fruit:="") -> int:
	if fruit!="" and not fruit in civic.get("varieties",[]): return 0
	var cost=crate_cost(fruit)
	if not civic.get("shipping",false) or money<cost or not wage_ok(cost,"crate"): return 0
	civic.grown=crates_grown()   # a bought crate isn't one you grew
	book(-cost,"suckers","Banana crate from Hale")
	var c := _new_crate("hands",VL.DOCK,"you")
	c.bought = true
	c.origin = "hale"
	civic.crate_received=int(civic.get("crate_received",0))+1
	c.strain=fruit
	return int(c.id)

## The same from the overhead map, where you've no hands: it's set aside for a mound you clicked.
func buy_seed() -> void:
	if not civic.get("shipping",false) or money<crate_cost("") or plants().size()+suckers>=capacity(): return
	if not seed_room("") or not wage_ok(crate_cost(""), "seed"): return
	book(-crate_cost(""),"suckers","Planting crate")
	civic.seed.append(false)
	suckers+=1
	update_grove()

func yield_next_day(q:Dictionary, horizon:=1440.) -> int:
	if civic.has("estate"): return floori(yield_size()*daily_factor(q)) if q.get("bloom_day",0)<=day else 0
	var due:=minutes_left(q)
	var n:=0
	var fresh:=due>0.000001 and bool(civic.get("charter",false))
	while due<horizon-0.000001 or (fresh and due<=horizon+0.000001):
		n+=yield_size()
		if civic.get("charter",false):
			due+=grow_minutes()-fmod(float(q.get("ripe_minutes",0.)),grow_minutes()) if due==0 else grow_minutes()
			continue
		due+=growth_period(q) if trade.now()+due<q.get("fed_until",0) else grow_minutes()
	return n

func forecast() -> int:
	if civic.has("estate"): return int(daily_potential())
	var total:=0
	for q in plants(): total+=yield_next_day(q)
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
	if not civic.get("charter",false) and float(q.get("due",0)) > 0:
		return maxf(0,float(q.due) - day * 1440.0 - minute)
	var left := (1.0 - float(q.growth)) * growth_period(q)
	if civic.get("charter",false): return left
	var cared := minf(float(q.care), left)
	return cared + (left - cared) / float(data().growth.neglect)

func _grow(minutes: float) -> void:
	if civic.has("estate"):
		if minutes==0.:
			for q in plants():
				if q.get("bloom_day",0)<=day and q.bore!=day:
					q.growth=1.
					q.due=0.
					_restage(q)
		return
	var g: Dictionary = data().growth
	var base:=grow_minutes()
	for q in plots:
		if not q.planted:
			continue
		if civic.get("charter",false):
			q.care=maxf(q.care-minutes,0.)
			var elapsed:=minutes
			if q.stage!=3:
				# A coarse forecast tick can cross a bloom. Keep those minutes
				# toward the next cycle exactly as a minute-by-minute game does.
				var period:=base*(.75 if q.get("due",0)>0 and learned(25) else 1.)
				var remaining:float=(1.-q.growth)*period
				if elapsed+.000001<remaining:
					q.growth+=elapsed/period
					if q.get("due",0)>0: q.due=day*1440.+minute+remaining-elapsed
					_restage(q)
					continue
				elapsed=maxf(0.,elapsed-remaining)
				q.growth=1.
				q.due=0
				_restage(q)
			if q.bore>0 or not q.old:
				elapsed+=float(q.get("ripe_minutes",0.))
				if elapsed>=base:
					civic.missed_blooms=int(civic.get("missed_blooms",0))+floori(elapsed/base)
				q.ripe_minutes=fmod(elapsed,base)
			continue
		if float(q.get("due",0)) > 0:
			q.growth = clampf(1.0 - minutes_left(q) / (1080. if learned(25) else 1440.), 0, 1)
			if q.growth >= 1.0: q.due = 0
			_restage(q)
			continue
		var cared: float = minf(q.care, minutes)
		q.care = maxf(q.care - minutes, 0.0)
		if int(q.stage) == 3: continue
		q.growth = minf(q.growth + (cared + (minutes - cared) * float(g.neglect)) / growth_period(q), 1.0)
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
					cart.wait = float(data().cart.unload_seconds) * unload_factor(driver)
					_sell(aboard[0])

# ---------------------------------------------------------------- work

## Runs the town for `dt` real seconds while `clock_minutes` pass on the clock (0 while the
## clock is held: people keep working, plants and the day wait).
const TIMBER := [Vector2(-27,-15), Vector2(-22,-21), Vector2(17,-23)]
# Local standing point and resource for each worker. TownWorld picks
# accessible sites beside the actual trunks and rock faces on this map.
var woodland:={"logger":[],"miner":[]}

func forest_task(p:Dictionary) -> Dictionary:
	var sites:Array=woodland[p.job]
	if sites.is_empty(): return {}
	var index:=with_job(p.job).find(p)
	var spot:Array=sites[posmod(index,sites.size())]
	return _go(p,spot[0],"chopping",3.,spot[1]-spot[0])

func logging_spot(p: Dictionary) -> Vector2:
	return TIMBER[people.find(p)%TIMBER.size()]

func lumber_left(p: Dictionary) -> float:
	return maxf(0.,load_minutes(p)-float(civic.timber.get(p.id,0)))

func hungry() -> bool:
	return int(civic.get("meals",0))<int(civic.get("ration",0))

## Trees the grove still needs before it's restored (Don Chencho's request), not counting any a farmer
## is already carrying to its mound.
func grove_short() -> int:
	if not civic.get("restore_grove",false): return 0
	return int(civic.get("grove_target",4))-plants().size()-suckers-people.filter(func(p): return p.task.has("seedling")).size()

## A farmer with fruit in their arms takes it straight to an empty mound while the grove is short.
func _replant(p: Dictionary) -> Dictionary:
	if p.job!="farmer" or not plot_owned or grove_short()<=0: return {}
	var open:=plots.filter(func(q): return available(q.i) and not _claimed("planting","plot",int(q.i)))
	if open.is_empty(): return {}
	var q:=_nearest(p.pos,open)
	return {"kind":"planting","plot":int(q.i),"to":_beside(p,q.i),"left":float(data().work.plant),"face":q.pos,"seedling":int(p.carrying[0])}

func replanting() -> bool:
	return civic.get("replant",false) and plants().size()+suckers<capacity() and next_free_plot()>=0 and (seed_room("") or crates_at("store").any(func(x):return seed_room(x.get("strain",""))))

func route_harvest(plant:bool) -> void:
	civic.replant=plant
	civic.routing="plant" if plant else "shops"
	auto_cart=true
	set_reserve(0)

# Visual activity during untimed planning. Keep the economic job, cargo,
# and navigation path separate so waiting never produces resources.
var strolls:Dictionary={}
func _stroll(p:Dictionary,dt:float) -> void:
	if not strolls.has(p.id): strolls[p.id]={"wait":float(people.find(p)%5),"path":PackedVector2Array(),"step":people.find(p)}
	var walk:Dictionary=strolls[p.id]
	p.moving=false
	if walk.wait>0.:
		walk.wait-=dt
		return
	if not walk.path or p.pos.distance_to(walk.path[0])>35.:
		walk.step+=1
		var target:Vector2=p.spot
		if p.job=="farmer" and plants():
			var trees:=plants()
			target=_beside(p,trees[walk.step%trees.size()].i)
		elif p.job=="shipper" and storage_sites and walk.step%2:
			target=storage_sites[0]+Vector2(2,3)
		else:
			target+=Vector2.from_angle(walk.step*2.4)*3.
		walk.path=paths.call(p.pos,target) if paths.is_valid() else PackedVector2Array([target])
	var work_path=p.path
	p.path=walk.path
	_walk(p,dt)
	walk.path=p.path
	p.path=work_path
	if not walk.path: walk.wait=3.+float(walk.step%4)

func tick(dt: float, clock_minutes: float) -> void:
	# Planning may last indefinitely, including while walking around town.
	# Keep the current path intact for the next turn or the live defense.
	if civic.has("estate") and clock_minutes<=0. and not alarm:
		for p in people:
			# Movement on foot never credits timber, ore or training.
			if p.job in woodland and p.hired and not p.has("away") and p.arrives<=day and p.state not in ["bonked","driving"] and p.carrying.is_empty() and (not p.task or p.task.kind=="chopping"):
				_work(p,dt)
			elif p.hired and p.arrives<=day and not p.has("away") and p.state not in ["bonked","driving"] and p.carrying.is_empty() and p.job in ["idle","farmer","shipper","scout","guard"] and p.get("post",-1)==-1:
				_stroll(p,dt)
			elif p.moving: p.moving=false
			# Helping someone up with E sets the recovery timer to 0.01.
			# Apply that interaction immediately without advancing work.
			if p.state=="bonked" and p.bonked<=.05 and not p.has("away"): _work(p,dt)
		return
	if clock_minutes>0 and hungry() and count("store")>0:
		_move(crates_at("store")[0],"eaten")
		civic.meals=int(civic.get("meals",0))+1
	if not civic.has("estate") and grove_short()>0 and count("store")>0: earmark()
	if not civic.has("estate") and clock_minutes>0 and replanting() and not alarm and count("store")>reserve:
		earmark()
	if clock_minutes > 0.0:
		if int(minute+clock_minutes)>int(minute):
			if not civic.get("shops",{}).is_empty(): Shops.run(self)
			trade.route_surplus()
			if civic.get("auto_compost",true): fertilize()
		if civic.get("charter",false):
			record_sales_time(clock_minutes)
			preload("res://scripts/town/job_training.gd").advance(self,clock_minutes)
		minute += clock_minutes
		_grow(clock_minutes)
		if not alarm:
			for digger in with_job("logger")+with_job("miner"):
				if digger.state == "bonked": continue
				var elapsed := float(civic.timber.get(digger.id,0))+clock_minutes
				var period := load_minutes(digger)
				while elapsed >= period and stock:
					elapsed -= period
					if digger.job=="miner":
						stock.add("stone",int(data().work.mine_stone))
						stock.add("scrap_metal",int(data().work.mine_metal))
					else: stock.add("wood",int(data().work.lumber_yield))
					happened.emit("timber",{"who":digger.name,"id":digger.id,"job":digger.job})
				civic.timber[digger.id] = elapsed
	if clock_minutes>0: Freight.tick(self)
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
		p.bonked = float(p.bonked) - dt*(1.+.25*(specialist("Doctor")+perk("clinic")))
		if p.bonked <= 0.0:
			p.bonked = 0.0
			_assign_dirty=true
			p.state = "idle"
			person_changed.emit(p.id)
			happened.emit("recovered", {"id": p.id})
		return
	if p.state == "driving" or Freight.assigned(self,p):
		return
	if traveling(p): return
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
	if not civic.get("charter",false) and learned(14) and p.job=="farmer" and not p.carrying.is_empty():left*=2.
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
	if not p.hired or (civic.get("founding_crew",false) and not civic.accepted):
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
	if civic.has("estate") and p.job in woodland:
		return forest_task(p)
	if p.job in Shops.LIST and civic.get("shops",{}).has(p.job):
		var spot=civic.shops[p.job]
		return _go(p,Vector2(spot[0],spot[1])+Vector2(0,-1.6),"resting",2.)
	match String(p.job):
		"botanist":
			var worker:=with_job("botanist").find(p)
			if worker>=0 and worker<research_spots.size()*2:
				var spot=research_spots[worker/2]
				var offset:Vector2=spot[1].orthogonal()*(.43 if worker%2 else -.43)
				return _go(p,spot[0]+offset,"researching",3.,spot[1])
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
	if civic.has("estate"): return _go(p,p.spot,"idle",2.)
	if civic.get("founding_crew",false) and not civic.projects.has("grove") and not civic.get("restore_grove",false):
		return _go(p,p.spot,"idle",2.)
	var w: Dictionary = data().work
	var mine := plots.filter(func(q): return q.planted and q.minder == p.id)
	var ripe := mine.filter(func(q): return int(q.stage) == 3 and not _claimed("harvesting", "plot", int(q.i)))
	if ripe.is_empty():  # nobody's plant, but it's ripe
		ripe = plots.filter(func(q): return int(q.stage) == 3 and q.minder == "" and not _claimed("harvesting", "plot", int(q.i)))
	if civic.get("charter",false):
		if (storage_free()==0 and not (seed_pick() and grove_short()>0)) or int(civic.get("harvest_today",0))>=packing_capacity() or int(civic.get("field_today",0))>=farmer_capacity():
			ripe.clear()
	elif not ripe.is_empty() and storage_free()<yield_size():
		ripe=ripe.filter(func(q):return not harvest_plan(q,yield_size()).is_empty())
	if not ripe.is_empty():
		var q: Dictionary = _nearest(p.pos, ripe)
		return {"kind": "harvesting", "plot": int(q.i), "to": _beside(p, q.i), "left": float(w.harvest), "face": q.pos}
	var planting := people.filter(func(x): return not x.task.is_empty() and x.task.kind == "planting" and not x.task.has("seedling")).size()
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

## Pre-charter carts require a driver too.
func cart_ready() -> bool:
	return cart.built and not with_job("shipper").is_empty()

## Fruit waits in the storehouse until you've signed a first contract.
func delivering() -> bool:
	if not auto_cart or civic.get("routing","shops")=="store" or not civic.get("shipping",true) or trade.contracts.is_empty(): return false
	if trade.galley_open(): return true
	if not trade.loading_window(): return false
	var demand:=0
	for o in trade.open_contracts(): demand+=trade.still_needed(o)
	var cap:=0
	for i in trade.boats():
		if trade.in_service(i,trade.next_sailing()) and not trade.afloat(i,trade.next_sailing()) and trade.orders_for(i).get("id",0)>=0:
			cap+=trade.hold_size(trade.fleet()[i])
	return count("ship")<mini(demand,cap)

func morning_stock() -> Array:
	var available=export_stock()
	return available.slice(0,int(trade.data().spot.per_day)-trade.spot_today) if trade.galley_open() else trade.loadable(available)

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
	if civic.get("charter",false) and storage_free()==0 and grove_short()<=0: return {}
	if storage_free()==0 and grove_short()<=0:
		loose=trade.loadable(loose) if delivering() else []
	if p.job=="farmer" and not loose.is_empty():
		var first: Dictionary = _nearest(p.pos, loose)
		loose.sort_custom(func(a, b): return a.pos.distance_to(first.pos) < b.pos.distance_to(first.pos))
		var ids: Array = loose.slice(0, _arms(p)).map(func(c): return int(c.id))
		return {"kind": "lifting", "crates": ids, "to": first.pos + Vector2(0.5, 0.3), "left": float(data().work.lift), "face": first.pos}
	if not delivering(): return {}
	if civic.get("charter",false): return {}
	if hungry() or replanting(): return {}
	var spare := morning_stock().size()
	var lifting := 0
	for q in people:
		if not q.task.is_empty() and q.task.kind == "loading":
			lifting += int(q.task.take)
	spare = (mini(spare, _cart_space()) if cart_ready() and cart.state == "parked" and not cart.asked else spare) - lifting
	if spare > 0 and p.job == "farmer":
		var task := _shelf_task(p, "loading", data().work.lift)
		task.take = mini(spare, _arms(p))
		return task
	return {}

## The receiving clerk unloads on the left. Farmers use the open front
## of the middle and right bays, facing the shelf rather than its braces.
func _shelf_task(p: Dictionary, kind: String, duration: float) -> Dictionary:
	var stop := VL.STOREHOUSE + Vector2(0, -1.04)
	var face:=Vector2.DOWN
	if civic.get("charter",false) and storage_sites:
		stop=storage_sites[0]
		for door in storage_sites:
			if p.pos.distance_squared_to(door)<p.pos.distance_squared_to(stop): stop=door
		face=storage_faces.get(stop,face)
	for other in people:
		if other != p and other.task.get("to") == stop:
			stop+=face.orthogonal()*.755
			break
	var task := _go(p, stop, kind, duration, face)
	if kind == "stowing": task.into = "store"
	return task

func _deliver(p: Dictionary) -> Dictionary:
	var seedling := _replant(p)
	if not seedling.is_empty(): return seedling
	# Straight onto the cart when it's there and the ammunition shelf is full.
	var stored := count("store")
	if civic.get("charter",false): return _shelf_task(p, "stowing", data().work.drop)
	if hungry() or replanting() or not delivering(): return _shelf_task(p, "stowing", data().work.drop)
	if (stored >= store_target() or p.get("for_cart", false)) and (trade.galley_open() or not trade.loadable(p.carrying.map(func(id):return crate(id))).is_empty()):
		if _cart_space() >= p.carrying.size():
			return {"kind": "stowing", "into": "cart", "to": cart_pos() + Vector2(1.5, 0.9), "left": float(data().work.drop), "face": cart_pos()}
		return {"kind":"stowing","into":"dock","to":VL.DOCK,"left":float(data().work.drop),"face":VL.DOCK}
	return _shelf_task(p, "stowing", data().work.drop)

static func _nearest(at: Vector2, list: Array) -> Dictionary:
	var best: Dictionary = list[0]
	for x in list:
		if x.pos.distance_squared_to(at) < best.pos.distance_squared_to(at):
			best = x
	return best

func _finish(p: Dictionary, task: Dictionary) -> void:
	match String(task.kind):
		"harvesting":
			harvest(int(task.plot), p.pos + Vector2(0.0, 0.6),p)
		"planting":
			if task.has("seedling"):   # the crate in their arms
				var c := crate(int(task.seedling))
				if not available(int(task.plot)) or c.is_empty() or not p.carrying.has(int(task.seedling)): return
				p.carrying.erase(int(task.seedling))
				_move(c, "seed")
				civic.seed.push_front({"gold":c.get("gold",false),"strain":c.get("strain","")})
				suckers += 1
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
			for c in morning_stock().slice(0, int(task.take)):
				if count("store") > store_target():
					_move(c, "hands", Vector2.INF, p.id)
					p.carrying.append(int(c.id))
			p["for_cart"] = true
		"stowing":
			var into := String(task.into)
			if into == "dock":
				if auto_cart:
					for id in p.carrying: _sell(crate(id))
					p.carrying = p.carrying.filter(func(id):return crate(id).at=="hands")
					p["for_cart"] = false
				return
			if into == "cart" and (cart.state != "parked" or cart.asked):
				return  # it left without this one: to the storehouse instead
			for id in p.carrying:
				if into=="store" and count("store")>=storage_limit(): break
				_move(crate(int(id)), into, VL.STOREHOUSE if into == "store" else cart_pos())
			var n: int = p.carrying.size()
			p.carrying = p.carrying.filter(func(id):return crate(id).at=="hands")
			n-=p.carrying.size()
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

## midnight: pays everyone who worked today, and anything still owed, as far as the cash goes.
## Three distressed paydays pause partner harvests. Departures never forgive debt.
func payday() -> Dictionary:
	if paid_day == day:
		return {"due": 0, "paid": 0, "owed": owed}
	var due := wages_due()
	if not civic.get("charter",false) and learned(4) and due>money and not civic.has("loan_due"):
		book(500,"finds","Founder loan")
		civic.loan_due=650
		civic.loan_start=day
	elif int(civic.get("loan_due",0))>0:
		var installment=mini(maxi(0,money-due),mini(65,int(civic.loan_due)))
		if installment>0:book(-installment,"materials","Founder loan repayment")
		civic.loan_due-=installment
	var paid := mini(due, maxi(0,money))
	if paid > 0:
		book(-paid, "wages", "Wages","payroll:%d"%day)
	owed = due - paid
	paid_day = day
	if civic.get("union","")=="training" and owed==0:
		for p in hired():
			if civic.get("recovery",{}).get(p.id,0)>0 and p.job!="idle" and p.worked and p.state!="bonked":
				civic.recovery[p.id]=maxi(0,int(civic.recovery[p.id])-1)
	var crisis:=preload("res://scripts/town/payroll.gd").settle(self)
	if owed>0 and learned(2) and day-int(civic.get("grace_day",-5))>=5:
		civic.grace_day=day
	elif crisis and owed>0 and loses_workers and civic.get("shipping",false): _walk_out()
	for p in people:
		p.worked = false
	if civic.daily:
		dividend()
	happened.emit("payday", {"due": due, "paid": paid})
	return {"due": due, "paid": paid, "owed": owed}

var loses_workers := false   # the capital only (set by story.gd)
func _walk_out() -> void:
	var staff := hired().filter(func(p): return not p.get("special",false) and not p.has("away"))
	if staff.size()<=1: return
	staff.reverse()
	var p: Dictionary = {}
	for candidate in staff:
		if candidate.state in ["driving","bonked"] or not candidate.carrying.is_empty() or Freight.assigned(self,candidate): continue
		if not civic.get("briefed",false) and candidate.id in ["chencho","tomas","nico","nena"]: continue
		p=candidate
		break
	if p.is_empty(): return
	var missing := owed
	civic.departure={"name":p.name,"reason":"unpaid wages","day":day}
	dismiss(p.id,true)
	p.arrives = 999999   # nobody brings them back
	p.task = {}
	p.path = PackedVector2Array()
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
	closing_books.emit()
	# The paid contract retains its manifest totals. Delivered units no
	# longer participate in world rendering, storage scans or freshness.
	crates=crates.filter(func(c): return c.at not in ["landed","seed","eaten","composted"])
	day += 1
	civic.harvest_today=0
	civic.field_today=0
	minute = 0.0
	sold_today = 0
	for p in people:
		p.worked = p.hired
		if p.state == "bonked" and not p.has("away"): p.bonked = 0.01   # nobody stays out cold past midnight
	_grow(0.0)
	if civic.get("charter",false): CompanyTrade.morning(self)
	trade.tick()
	# The first event of the new day can be a partner delivery. Take the
	# opening count after dispatch but before unloading those carts.
	civic.crate_opening=count("store")
	civic.crate_transit=crates.filter(func(x):return x.at in HOME_STOCK and x.at!="store").size()
	civic.crate_used=0
	civic.crate_waste=0
	civic.crate_received=0
	Freight.tick(self)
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
	if civic.has("estate"): q.bloom_day=day+1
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
		"people": people.map(func(p): return {"id": p.id,"name":p.name,"art":p.art,"tint":p.tint, "hired": p.hired, "shift":p.get("shift",-2000), "job": p.job, "post": p.post, "watch": p.get("watch","road"), "station": p.get("station",""), "gun": String(p.get("gun","")), "talent": p.talent, "special": p.get("special",false), "only": p.get("only",""), "pos": v.call(p.pos), "driving": p.state == "driving","for_cart":p.get("for_cart",false),
			"bonked": p.bonked, "carrying": p.carrying.duplicate(), "worked": p.worked, "arrives": p.arrives, "prepaid": int(p.get("prepaid", -1))}),
		"plots": plots.filter(func(q): return q.planted).map(func(q): return {"fed_until":q.get("fed_until",0),"ripe_minutes":q.get("ripe_minutes",0),"i": q.i, "old": q.old, "growth": q.growth, "care": q.care, "bore": q.bore, "bloom_day":q.get("bloom_day",0), "gold":q.get("gold",false), "strain":q.get("strain",""), "due":q.get("due",0)}),
		"crates": crates.map(func(c): return {"reserved":c.get("reserved",""),"packed":c.get("packed",c.born),"origin":c.get("origin","home"),"route":c.get("route",""),"batch":c.get("batch","home:%d"%c.id),"premium_paid":c.get("premium_paid",false),"cooled_at":c.get("cooled_at",trade.now()),"bought":c.get("bought",false),"red":c.get("red",false),"gold":c.get("gold",false),"strain":c.get("strain",""), "id": c.id, "at": c.at, "pos": v.call(c.pos), "by": c.by, "day": c.day, "born": c.get("born", 0.0), "rot": c.get("rot", false)})}

## Puts a saved town back. Anything a soldier had in his arms is back on the ground.
func load_state(s: Dictionary) -> void:
	new_game()
	if s.is_empty():
		return
	civic.merge(s.get("civic",{}).duplicate(true),true)
	if not s.get("civic",{}).has("grove_target"): civic.grove_target=4
	if int(s.get("version",1))<5: civic.charter=false
	if not s.get("civic",{}).has("crate_opening"): civic.erase("crate_opening")
	if int(s.get("version",1))<4 and not s.get("civic",{}).has("slots"): civic.slots=8
	if not s.get("civic",{}).has("fleet"):
		civic.fleet=[]
		civic.free_starter=false
		for i in clampi(maxi(int(civic.get("boats",1)),2 if civic.get("second_boat",false) else 1),1,6):
			civic.fleet.append("coaster")
		civic.erase("boats")
		civic.erase("second_boat")
	day = int(s.get("day", 1))
	minute = float(s.get("minute", 360.0))
	if not s.get("civic",{}).has("tracking_start"): civic.tracking_start=trade.now()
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
		ledger.append({"id":String(line.get("id","")),"day": int(line.day), "minute": int(line.minute), "kind": String(line.kind), "label": String(line.label), "amount": int(line.amount)})
	for c in s.get("crates", []):
		var at := String(c.at)
		crates.append({"reserved":c.get("reserved",""),"bought":c.get("bought",false),"packed":float(c.get("packed",c.get("born",(int(c.day)-1)*1440.))),"origin":c.get("origin","home"),"route":c.get("route",""),"batch":c.get("batch","home:%d"%int(c.id)),"premium_paid":c.get("premium_paid",false),"cooled_at":c.get("cooled_at",trade.now()),"red":c.get("red",false),"gold":c.get("gold",false),"strain":c.get("strain",""), "id": int(c.id), "at": "loose" if at == "soldier" else at, "pos": Vector2(c.pos[0], c.pos[1]), "by": String(c.by), "day": int(c.day), "born": float(c.get("born", (int(c.day) - 1) * 1440.0)), "rot": bool(c.get("rot", false))})
	crates.sort_custom(func(a,b):return a.id<b.id)
	Industrial.migrate(self,int(s.get("version",1)))
	for q in plots:
		q.merge({"planted": false, "old": false, "growth": 0.0, "stage": -1}, true)
	# Keep original indices, even when an old plantation exceeds today's limit.
	for row in s.get("plots", []):
		var id:=int(row.i)
		if id<0 or id>=plots.size(): continue
		var q: Dictionary = plots[id]
		q.merge({"fed_until":row.get("fed_until",0),"ripe_minutes":row.get("ripe_minutes",0),"planted": true, "old": bool(row.old), "growth": float(row.growth), "care": float(row.care), "bore": int(row.bore),"bloom_day":int(row.get("bloom_day",0)), "gold":row.get("gold",false), "strain":String(row.get("strain",civic.get("specialists",{}).get("strain",""))), "due":row.get("due",0)}, true)
		q.stage = _stage_of(q)
	update_grove()
	if s.has("trade"):
		trade.load_state(s.trade)
		if not civic.get("charter",false) and not trade.loading_window(): trade.clear_pier()
	var c: Dictionary = s.get("cart", {})
	for key in cart:
		if c.has(key):
			cart[key] = c[key]
	for row in s.get("people", []):
		var p := person(String(row.id))
		if p.is_empty() and String(row.id).begins_with("new"): p=add_resident(row.name,VL.PLAZA)
		if p.is_empty():
			continue
		p.merge({"hired": bool(row.hired), "job": "farmer" if row.job=="hauler" else String(row.job), "shift":row.get("shift",-2000), "post": int(row.post), "watch": String(row.get("watch","road")),
			"gun": String(row.get("gun", "38_revolver" if bool(row.hired) and row.job=="guard" else OWN_GUNS.get(String(row.id), ""))), "pos": Vector2(row.pos[0], row.pos[1]),
			"bonked": float(row.bonked), "worked": bool(row.worked), "arrives": int(row.arrives), "prepaid": int(row.get("prepaid", -1))}, true)
		if String(row.get("station","")) != "": p.station = String(row.station)
		else: p.erase("station")
		for key in ["talent", "special", "only", "name","art","tint"]:
			if row.has(key): p[key] = row[key]
		p.for_cart=row.get("for_cart",false)
		p.carrying = row.get("carrying", []).map(func(id): return int(id))
		p.state = "driving" if row.get("driving", false) else ("bonked" if p.bonked > 0.0 else "idle")
	for x in crates:  # crates in the player's hands when saved: put down where they were
		if x.at == "hands" and person(String(x.by)).is_empty():
			x.erase("reserved")
			x.at = "loose"
	_assign_dirty = true
	if int(s.get("version",1))<4 and (not with_job("botanist").is_empty() or civic.get("varieties",[]).size()>1 or civic.has("seed_packages")):
		civic.legacy_lab=true
	for q in plots:
		plot_changed.emit(int(q.i))
	for p in people:
		person_changed.emit(p.id)
	cart_changed.emit()
	money_changed.emit(money, 0, "loaded")
	ledger_changed.emit()
