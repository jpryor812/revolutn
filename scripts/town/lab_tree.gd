extends RefCounted
## The banana lab: a research tree of nine real varieties. Botanists earn research points each
## morning (one per level, plus hired Botanist and Scientist specialists). You pick the variety to
## research toward; once it is bred, new harvests can grow it. Each variety changes what a crate
## fetches at the dock and how long it keeps. State lives in the league save: s.tree.
const VARIETIES := {
	"Gros Michel":   {"tier": "Start",     "row": 0, "col": 1.0, "needs": [], "cost": 0,
		"price": 0, "shelf": 0, "note": "The classic export banana. Every grove starts here."},
	"Cavendish":     {"tier": "Common",    "row": 1, "col": 0.5, "needs": ["Gros Michel"], "cost": 30,
		"price": 0, "shelf": 24, "note": "Tough skin. Keeps a day longer, so farther ports stay in reach."},
	"Plantain":      {"tier": "Common",    "row": 1, "col": 1.5, "needs": ["Gros Michel"], "cost": 30,
		"price": 1, "shelf": 12, "note": "A cooking banana. Keeps well and sells a little higher."},
	"Lady Finger":   {"tier": "Rare",      "row": 2, "col": 0.0, "needs": ["Cavendish"], "cost": 60,
		"price": 3, "shelf": -6, "note": "Small and sweet. Grocers pay more, but it bruises sooner."},
	"Red Dacca":     {"tier": "Rare",      "row": 2, "col": 1.0, "needs": ["Cavendish", "Plantain"], "cost": 70,
		"price": 2, "shelf": 12, "note": "Red-skinned and hardy. A little more money and half a day longer."},
	"Pisang Raja":   {"tier": "Rare",      "row": 2, "col": 2.0, "needs": ["Plantain"], "cost": 60,
		"price": 4, "shelf": -12, "note": "The king banana. Pays well, but turns half a day sooner."},
	"Blue Java":     {"tier": "Very rare", "row": 3, "col": 0.5, "needs": ["Lady Finger", "Red Dacca"], "cost": 110,
		"price": 6, "shelf": 0, "note": "The ice-cream banana. Hotels place exclusive orders for it."},
	"Purple Majesty":{"tier": "Very rare", "row": 3, "col": 1.5, "needs": ["Red Dacca", "Pisang Raja"], "cost": 110,
		"price": 5, "shelf": 48, "note": "Keeps two extra days: Liverpool and the long routes come within reach."},
	"Golden Emperor":{"tier": "Legendary", "row": 4, "col": 1.0, "needs": ["Blue Java", "Purple Majesty"], "cost": 180,
		"price": 12, "shelf": 24, "note": "Legendary. Hotels pay a fortune, and every rival wants your cuttings."}}
## Codex's hotel-order system knows these three by name; breeding one here completes it there too.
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
	if known(s, name):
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
static func sources(t: RefCounted, botanists: int, scientists: int) -> Array:
	var out: Array = []
	for p in t.with_job("botanist"):
		out.append(["%s  •  Botanist level %d" % [p.name, t.level(p, "botanist")], t.level(p, "botanist")])
	if botanists > 0: out.append(["Botanist specialist × %d" % botanists, 12 * botanists])
	if scientists > 0: out.append(["Scientist specialist × %d" % scientists, 8 * scientists])
	return out

static func per_day(t: RefCounted, botanists: int, scientists: int) -> int:
	var n := 0
	for row in sources(t, botanists, scientists): n += int(row[1])
	return n

## The morning's research. Returns the variety bred today, or "".
static func advance(s: Dictionary, points: int) -> String:
	var st := state(s)
	var target: String = st.target
	if target == "" or not open(s, target) or points <= 0:
		return ""
	var now: int = progress(s, target) + points
	st.progress[target] = mini(now, int(VARIETIES[target].cost))
	if now < int(VARIETIES[target].cost):
		return ""
	st.known.append(target)
	st.target = ""
	for name in VARIETIES:   # aim at the next open variety, cheapest first
		if open(s, name) and (st.target == "" or int(VARIETIES[name].cost) < int(VARIETIES[st.target].cost)):
			st.target = name
	return target

static func days_left(s: Dictionary, name: String, points: int) -> int:
	if points <= 0: return -1
	return ceili(float(int(VARIETIES[name].cost) - progress(s, name)) / float(points))
