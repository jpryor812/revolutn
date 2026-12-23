extends RefCounted
## The rules for winning over a specialist: what they care about, how your company is graded, what
## a pitch is worth and what you can promise. Numbers only; competition.gd keeps the state.
##
## A race lasts four days, midnight to midnight; the day they're found is the first. The answer
## comes at 7 the morning after. Each day a company makes up to three pitches and two promises. A pitch
## is worth interest x grade, a salary two points a dollar. Points add up; most points signs them.

const RACE_DAYS := 4
const PITCHES := 3            # a day, for each specialist
const PROMISES_A_DAY := 2
const FINDER := 10            # for the company that found them
const PER_DOLLAR := 2         # points for each dollar of daily salary

# ---------------------------------------------------------------- topics and grades

## `at` is the amount needed for a plain D, C, B and A. To change a topic, change its line here and
## how it's counted in competition.gd `amount()`. (Boats may become fleet prestige: BOATS_BRIEF.md.)
const TOPICS := [
	{"id": "soldiers", "name": "Soldiers defeated", "at": [20, 80, 180, 350]},
	{"id": "camps", "name": "Bandit camps cleared", "at": [1, 4, 8, 14]},
	{"id": "villages", "name": "Partner villages", "at": [1, 2, 3, 4]},
	{"id": "guns", "name": "Guns owned", "at": [2, 6, 11, 17]},
	{"id": "defense", "name": "Village defense", "at": [5, 10, 20, 30]},
	{"id": "varieties", "name": "Banana varieties", "at": [1, 2, 4, 6]},
	{"id": "grown", "name": "Crates grown", "at": [50, 250, 800, 2000]},
	{"id": "sold", "name": "Crates sold", "at": [40, 200, 650, 1700]},
	{"id": "contracts", "name": "Contracts completed", "at": [1, 5, 12, 25]},
	{"id": "boats", "name": "Fleet prestige", "at": [1, 5, 10, 17]},
	{"id": "people", "name": "Population", "at": [6, 12, 20, 30]},
	{"id": "happy", "name": "Spare happiness", "at": [0, 5, 15, 30]}]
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

## Where an amount lands in GRADES.
static func grade(k: int, amount: float) -> int:
	var at: Array = TOPICS[k].at
	if amount < at[0]: return 0
	for i in 3:
		if amount < at[i + 1]:
			var f: float = (amount - at[i]) / float(at[i + 1] - at[i]) + 0.0001
			return 1 + 3 * i + (2 if f >= MINUS else (1 if f >= (0.4 if TOPICS[k].id=="boats" and i==2 else PLUS) else 0))
	return 11 if amount >= at[3] + (at[3] - at[2]) * 0.5 else 10

## The smallest amount that earns this grade.
static func needed(k: int, level: int) -> int:
	var at: Array = TOPICS[k].at
	if level <= 0: return 0
	if level >= 11: return ceili(at[3] + (at[3] - at[2]) * 0.5)
	var i := (level - 1) / 3
	if i == 3: return at[3]
	return ceili(at[i] + (at[i + 1] - at[i]) * [0.0, 0.4 if TOPICS[k].id=="boats" and i==2 else PLUS, MINUS][(level - 1) % 3] - 0.001)

static func amount_text(_k: int, n: int) -> String:
	return str(n)

## What it would take to do better, for the pencil note beside a topic.
static func next_step(k: int, amount: int) -> String:
	for level in range(grade(k, amount) + 1, GRADES.size()):
		if needed(k, level) > amount:
			return "%s at %s" % [GRADES[grade(k, needed(k, level))], amount_text(k, needed(k, level))]
	return "Top marks"

static func pitch_points(interest: int, level: int) -> float:
	return interest * float(WORTH[level])

# ---------------------------------------------------------------- rivals

## The rivals' books aren't simulated in full, so each grows along a line: good at some topics,
## poor at others, a fifth of a grade better each day. (Partner villages are counted for real.)
const STRONG := [[], ["grown", "sold", "contracts", "boats"], ["soldiers", "camps", "guns", "defense"], ["varieties", "happy", "people", "grown"]]
const WEAK := [[], ["happy", "camps"], ["varieties", "contracts"], ["soldiers", "guns"]]

static func rival_grade(i: int, k: int, days: float) -> int:
	var id: String = TOPICS[k].id
	var start := 4.0 if id in STRONG[i] else (1.0 if id in WEAK[i] else 2.5)
	start += 0.25 * (absi(hash("%d/%s" % [i, id])) % 4)
	return clampi(floori(start + maxf(0.0, days) * 0.2), 0, 10)

# ---------------------------------------------------------------- promises

## Half the price is paid with the promise, half when they sign.
const PROMISES := [
	{"id": "job", "name": "Only their favorite job", "cost": 0, "points": 10, "note": "They'll work as a %s and nothing else."},
	{"id": "band", "name": "A brass band at the dock", "cost": 10, "points": 14, "note": "Eleven players, two tunes."},
	{"id": "share", "name": "2% of every contract", "cost": 0, "points": 25, "note": "No price up front. Taken from each contract for as long as they work for you."},
	{"id": "statue", "name": "A statue of them", "cost": 25, "points": 35, "note": "Slightly taller than they are."},
	{"id": "house", "name": "A house of their own", "cost": 50, "points": 50, "note": "With a porch, and somebody else's mango tree."},
	{"id": "boat", "name": "A boat with their name on it", "cost": 90, "points": 65, "note": "A small one, for fishing. It carries no cargo."}]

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
static func least(rate: int) -> int:
	return maxi(2, ceili(rate * 0.5))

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
