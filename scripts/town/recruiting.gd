extends RefCounted
## The rules for winning over a specialist: what they care about, how your company is graded, what
## a pitch is worth and what you can promise. Numbers only; competition.gd keeps the state.
##
## A race lasts four days, midnight to midnight; the day they're found is the first. The answer
## comes at midnight after their last round. Each day a company makes up to three pitches and two promises. A pitch
## is worth interest x grade, a salary two points a dollar. Points add up; most points signs them.

const RACE_DAYS := 4
const PITCHES := 3            # a day, for each specialist
const PROMISES_A_DAY := 2
const FINDER := 10            # for the company that found them
const MAX_SALARY := 40
const EMBASSY_PRICE := 340
const EMBASSY_KIT := {"wood":12,"stone":8,"scrap_metal":5}
const PER_DOLLAR := 2         # points for each dollar of daily salary

# ---------------------------------------------------------------- topics and grades

## Plain D/C/B/A thresholds from the estate campaign. Fractional grades
## for research and fleet prestige have their own attainable steps below.
const TOPICS := [
	{"id":"soldiers","name":"Soldiers defeated","at":[20,150,500,1000]},
	{"id":"clean","name":"Defenses without a capture","at":[1,4,8,12]},
	{"id":"villages","name":"Partner villages","at":[1,4,7,11]},
	{"id":"cash","name":"Cash on hand","at":[5000,25000,150000,400000]},
	{"id":"defense","name":"Settlement defense","at":[10,40,100,200]},
	{"id":"varieties","name":"Banana varieties","at":[1,3,5,8]},
	{"id":"grown","name":"Crates grown","at":[1000,10000,50000,150000]},
	{"id":"sold","name":"Crates sold","at":[500,5000,30000,100000]},
	{"id":"contracts","name":"Contracts completed","at":[5,30,100,250]},
	{"id":"boats","name":"Fleet prestige","at":[1,6,12,22]},
	{"id":"people","name":"Population","at":[15,50,120,220]},
	{"id":"happy","name":"Spare happiness","at":[1,5,10,17]}]
const SPECIAL_TARGETS={
	"varieties":[0,1.5,2,2.5,3,3.5,4,5,6,7,8,9],
	"boats":[0,1,2,4,6,8,10,12,14,18,22,28]
}
const GRADES := ["D-", "D", "D+", "C-", "C", "C+", "B-", "B", "B+", "A-", "A", "A+"]
const WORTH := [0.5, 1.0, 1.25, 1.5, 2.0, 2.25, 2.5, 3.0, 3.25, 3.5, 4.0, 4.5]
const INTEREST := ["", "Very low", "Low", "Average", "High", "Very high"]   # worth its place here: 1 to 5
const LIKES := [5, 5, 4, 4, 3, 3, 3, 3, 2, 2, 1, 1]                          # everyone has this mix
## How far from one plain grade to the next a plus and the next minus start.
const PLUS := 0.2
const MINUS := 0.6

static func topic(id: String) -> int:
	for k in TOPICS.size():
		if TOPICS[k].id == id: return k
	return -1

## Use one table for the hint and for the point calculation. Some small
## numbers qualify for multiple grades, so always use the highest one.
static func grade(k:int, amount:float) -> int:
	for level in range(GRADES.size()-1,0,-1):
		if amount>=needed(k,level): return level
	return 0

static func needed(k:int, level:int) -> float:
	var category:Dictionary=TOPICS[k]
	if SPECIAL_TARGETS.has(category.id): return SPECIAL_TARGETS[category.id][level]
	if level<=0: return 0.
	var at:Array=category.at
	if level>=11: return at[3]+ceili((at[3]-at[2])*.5)
	var i:=(level-1)/3
	if i==3: return at[3]
	return at[i]+ceili((at[i+1]-at[i])*[0.,PLUS,MINUS][(level-1)%3])

static func amount_text(k:int,n:float) -> String:
	if TOPICS[k].id=="cash": return "$%d"%n
	return str(int(n)) if n==int(n) else "%.1f"%n

static func next_step(k:int,amount:float) -> String:
	var level:=grade(k,amount)+1
	if level>=GRADES.size(): return "Top marks"
	var target:=needed(k,level)
	return "%s at %s"%[GRADES[grade(k,target)],amount_text(k,target)]

static func pitch_points(interest: int, level: int) -> float:
	return interest * float(WORTH[level])

# ---------------------------------------------------------------- rivals

## Fallback for traits without a measured equivalent in rival accounts.
const STRONG := [[], ["grown", "sold", "contracts", "boats"], ["soldiers", "clean", "cash", "defense"], ["varieties", "happy", "people", "grown"]]
const WEAK := [[], ["happy", "clean"], ["varieties", "contracts"], ["soldiers", "cash"]]

static func rival_grade(i: int, k: int, days: float) -> int:
	var id: String = TOPICS[k].id
	var start := 4.0 if id in STRONG[i] else (1.0 if id in WEAK[i] else 2.5)
	start += 0.25 * (absi(hash("%d/%s" % [i, id])) % 4)
	return clampi(floori(start + maxf(0.0, days) * 0.2), 0, 10)

# ---------------------------------------------------------------- promises

## Half the price is paid with the promise, half when they sign.
const PROMISES := [
	{"id":"job","name":"Only their favorite job","cost":0,"points":10,"note":"They'll work as a %s and nothing else."},
	{"id":"band","name":"A brass band at the dock","cost":20,"points":14,"note":"Eleven players, two tunes."},
	{"id":"statue","name":"A statue of them","cost":50,"points":35,"note":"Slightly taller than they are."},
	{"id":"house","name":"A house of their own","cost":100,"points":50,"note":"With a porch, and somebody else's mango tree."},
	{"id":"boat","name":"A boat with their name on it","cost":180,"points":65,"note":"A small one, for fishing. It carries no cargo."},
	{"id":"share","name":"1% of gross contract payments","cost":0,"points":90,"note":"$10 per $1,000. At $18,000 of sales, that matches the boat."}]

## The estate's seven company benefits map to the exploration cast, who
## keep their existing preferred jobs and individual arrival bonuses.
const PROFESSIONS={
	"Agronomist":"farmer","Chef":"farmer","Architect":"logger","Engineer":"miner",
	"Mercenary":"guard","Accountant":"shipper","Negotiator":"shipper",
	"Botanist":"botanist","Scientist":"botanist","Recruiter":"recruiter","Doctor":"recruiter"}
const EFFECTS={
	"farmer":"+10% plantation output","logger":"15% faster lumberjack loads",
	"guard":"+1 settlement defense with guards on duty","shipper":"+5% on new private contracts",
	"botanist":"15% less research time","recruiter":"15% faster radio recruiting",
	"miner":"15% faster mining loads"}

static func teach(civic:Dictionary,role:String) -> bool:
	var key:String=PROFESSIONS[role]
	if not civic.has("profession_perks"): civic.profession_perks={}
	if civic.profession_perks.has(key): return false
	civic.profession_perks[key]=true
	return true

## The existing office houses the embassy desk. Recheck the complete cost
## on confirmation, since another project can use those supplies.
static func embassy_problem(t) -> String:
	if t.civic.get("embassy",false) or t.facility("embassy"): return "Open"
	if int(t.civic.get("owner_level",0))<5: return "Level 5 required"
	if t.money<EMBASSY_PRICE: return "Needs $%d"%EMBASSY_PRICE
	if not t.stock or not t.stock.can_afford(EMBASSY_KIT): return "Missing materials"
	return ""

static func open_embassy(t) -> bool:
	if embassy_problem(t)!="" or not t.wage_ok(EMBASSY_PRICE,"embassy"): return false
	t.civic.embassy=true
	t.stock.spend(EMBASSY_KIT)
	t.book(-EMBASSY_PRICE,"civic","Embassy desk","embassy")
	return true

static func promise(id: String) -> Dictionary:
	for p in PROMISES:
		if p.id == id: return p
	return {}

static func down(id: String) -> int:
	return ceili(int(promise(id).cost) / 2.0)

static func rest(id: String) -> int:
	return int(promise(id).cost) - down(id)

# ---------------------------------------------------------------- the person

const JOBS := ["farmer", "shipper", "guard", "logger", "miner", "recruiter", "botanist"]
## The job each profession wants.
const WANTS := {"Recruiter": "recruiter", "Mercenary": "guard", "Botanist": "botanist", "Negotiator": "shipper", "Agronomist": "farmer",
	"Engineer": "miner", "Doctor": "recruiter", "Accountant": "shipper", "Architect": "logger", "Scientist": "botanist", "Chef": "farmer"}
const BONUS := {
	"repeater": "Owns a Banana Repeater",
	"revolver": "Owns a Banana Revolver",
	"savings": "Brings $40 in savings",
	"toolbox": "Brings 15 wood and 15 metal",
	"cousin": "Brings a cousin who needs a job"}

## One to five, from what they'd earn anywhere ($4 to $9 a day).
static func stars(rate: int) -> int:
	return clampi(rate - 3, 1, 5)

## The least they'll work for.
static func least(_rate: int) -> int:
	return 1

## An expert's level in their own job, by stars.
const EXPERT := [4, 5, 7, 8, 10]
static func expert(rate: int) -> int:
	return EXPERT[stars(rate) - 1]

## Their own job by their stars, a second one they're fair at, and the rest at 1.
static func levels(role: String, rate: int) -> Dictionary:
	var out := {}
	for job in JOBS: out[job] = 1
	var own: String = WANTS[role]
	var others := JOBS.filter(func(job): return job != own)
	out[others.pick_random()] = randi_range(2, maxi(2, stars(rate)))
	out[own] = expert(rate)
	return out
