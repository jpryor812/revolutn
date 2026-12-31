extends RefCounted
## The banana lab: a research tree of nine real varieties. Botanists earn research points each
## morning. Charter research keeps fractional progress when a team changes. You pick the variety to
## research toward; once it is bred, new harvests can grow it. Each variety changes what a crate
## fetches at the dock and how long it keeps. State lives in the league save: s.tree.
const VARIETIES := {
	"Gros Michel":   {"tier": "Start",     "row": 0, "col": 1.0, "needs": [], "cost": 0,
		"price": 0, "shelf": 0, "note": "The classic export banana. Every grove starts here."},
	"Cavendish":     {"tier": "Common",    "row": 1, "col": 0.5, "needs": ["Gros Michel"], "cost": 30,
		"price": 0, "shelf": 24, "note": "Tough skin. Keeps a day longer, so farther ports stay in reach."},
	"Plantain":      {"tier": "Common",    "row": 1, "col": 1.5, "needs": ["Gros Michel"], "cost": 30,
		"price": 1, "shelf": 12, "note": "A cooking banana. Keeps well and sells a little higher."},
	"Lady Finger":   {"tier": "Rare",      "row": 2, "col": 0.0, "needs": ["Cavendish"], "cost": 50,
		"price": 3, "shelf": -6, "note": "Small and sweet. Grocers pay more, but it bruises sooner."},
	"Red Dacca":     {"tier": "Rare",      "row": 2, "col": 1.0, "needs": ["Cavendish", "Plantain"], "cost": 50,
		"price": 2, "shelf": 12, "note": "Red-skinned and hardy. A little more money and half a day longer."},
	"Pisang Raja":   {"tier": "Rare",      "row": 2, "col": 2.0, "needs": ["Plantain"], "cost": 50,
		"price": 4, "shelf": -12, "note": "The king banana. Pays well, but turns half a day sooner."},
	"Blue Java":     {"tier": "Very rare", "row": 3, "col": 0.5, "needs": ["Lady Finger", "Red Dacca"], "cost": 75,
		"price": 6, "shelf": 0, "note": "The ice-cream banana. Hotels pay extra for it."},
	"Purple Majesty":{"tier": "Very rare", "row": 3, "col": 1.5, "needs": ["Red Dacca", "Pisang Raja"], "cost": 75,
		"price": 5, "shelf": 48, "note": "Keeps two extra days: Liverpool and the long routes come within reach."},
	"Golden Emperor":{"tier": "Legendary", "row": 4, "col": 1.0, "needs": ["Blue Java", "Purple Majesty"], "cost": 100,
		"price": 12, "shelf": 24, "note": "Legendary. Hotels pay a fortune, and every rival wants your cuttings."}}
## High-value fruit for hotel buyers.
const HOTEL := ["Blue Java", "Purple Majesty", "Golden Emperor"]

static func price(strain: String) -> int:
	return int(VARIETIES.get(strain, {}).get("price", 0))

static func shelf_hours(strain: String) -> float:
	return float(VARIETIES.get(strain, {}).get("shelf", 0))

static func state(s: Dictionary) -> Dictionary:
	if not s.has("tree"):
		s.tree = {"known": ["Gros Michel"], "target": "Cavendish", "progress": {}, "last": []}
	return s.tree

static func known(s: Dictionary, name: String) -> bool:
	return name in state(s).known

## Every parent bred, and not bred itself yet.
static func open(s: Dictionary, name: String) -> bool:
	if not VARIETIES.has(name) or known(s, name):
		return false
	for parent in VARIETIES[name].needs:
		if not known(s, parent):
			return false
	return true

static func progress(s: Dictionary, name: String) -> int:
	return int(state(s).progress.get(name, 0))

static func choose(s: Dictionary, name: String) -> void:
	if open(s, name):
		state(s).target = name

## Research points each morning, with where they come from: [[label, points], ...].
static func sources(t: RefCounted) -> Array:
	var out: Array = []
	if not t.facility("research_bench") and not t.civic.get("legacy_lab",false): return []
	for p in t.with_job("botanist"):
		if p.arrives>t.day or p.state in ["bonked","driving"]: continue
		out.append(["%s  •  Botanist level %d" % [p.name, t.level(p, "botanist")], t.level(p, "botanist")])
	if out.is_empty(): return []
	if t.perk("lab"): out.append(["Village greenhouse",3*t.perk("lab")])
	var base=0
	for row in out: base+=row[1]
	var bonus=floori(base*(t.productivity()+15*int(t.learned(26)))/100.+float(t.civic.get("lab_fraction",0)))
	if bonus>0: out.append(["Happiness + breeding" if t.learned(26) else "Happiness",bonus])
	return out

static func per_day(t: RefCounted) -> int:
	var n := 0
	for row in sources(t): n += int(row[1])
	return n

## Charter time is in exploration days. Each additional job level above
## level one saves three days. The work already done keeps its original units.
static func research_days(t,name:String) -> int:
	if not VARIETIES.has(name) or name=="Gros Michel" or not t.facility("research_bench"): return 0
	var active:=0
	var bonus:=0
	for p in t.with_job("botanist"):
		if p.arrives>t.day or p.state in ["bonked","driving"]: continue
		active+=1
		bonus+=maxi(0,t.level(p,"botanist")-1)
	if active==0:return 0
	bonus+=t.perk("lab")
	var days=duration_days(name,bonus,t.learned(26),t.civic.get("profession_perks",{}).has("botanist"))
	return ceili(days/t.facility_rate("research_bench"))

static func duration_days(name:String,bonus:int,breeding:bool,expert:bool) -> int:
	var duration:=float(maxi(1,20+10*int(VARIETIES[name].row)-3*bonus))
	if breeding: duration/=1.15
	if expert: duration*=.85
	return maxi(1,roundi(duration))

static func remaining(t,s:Dictionary,name:String) -> int:
	var duration:=research_days(t,name)
	if duration<=0:return -1
	var ratio:=float(state(s).progress.get(name,0.))/float(VARIETIES[name].cost)
	return maxi(0,ceili((1.-ratio)*duration-.000001))

static func charter_day(t,s:Dictionary,day:int) -> String:
	var tree:=state(s)
	if int(tree.get("last_day",-1))>=day:return ""
	tree.last_day=day
	var target:String=tree.target
	var duration:=research_days(t,target)
	if duration<=0: return ""
	return advance(s,float(VARIETIES[target].cost)/duration)

## The morning's research. Returns the variety bred today, or "".
static func advance(s: Dictionary, points: float) -> String:
	var st := state(s)
	var target: String = st.target
	if target == "" or not open(s, target) or points <= 0:
		return ""
	var now:=float(st.progress.get(target,0.))+points
	st.progress[target] = minf(now, float(VARIETIES[target].cost))
	if now+.000001 < int(VARIETIES[target].cost):
		return ""
	st.progress[target]=VARIETIES[target].cost
	st.known.append(target)
	st.target = ""
	for name in VARIETIES:   # aim at the next open variety, cheapest first
		if open(s, name) and (st.target == "" or int(VARIETIES[name].cost) < int(VARIETIES[st.target].cost)):
			st.target = name
	return target

static func days_left(s: Dictionary, name: String, points: int) -> int:
	if points <= 0: return -1
	return ceili(float(int(VARIETIES[name].cost) - progress(s, name)) / float(points))
