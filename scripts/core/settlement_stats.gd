extends RefCounted
## The village's numbers for the build menu's top bar. Each one is
## {name, value, need, note}; it's short when value < need (need 0 = nothing to meet).

## Defense comes from pieces that help you fight back ("defense" in data/pieces.json, so far
## the Guard Tower), less as they're damaged, and from people on guard. This much is wanted
## for each soldier expected at noon.
const POINTS_PER_SOLDIER := 1
## A guard adds 1, and one more for every two levels (town.gd `guard_defense`). Nobody holds a road empty-handed.
static func guard_points(town: RefCounted) -> int:
	var total := 0
	for p in town.home_guards():
		if p.state=="bonked": continue
		if town.gun_of(p) != "": total += int(town.guard_defense(p))
	return total

static func defense(grid: Node, town: RefCounted = null, north:=false) -> int:
	var total := 0.0
	var extra := 1 if town and town.lead() >= 2 else 0   # the Leader skill: every building gives one more
	for piece in grid.all_pieces():
		if piece.player_built and preload("res://scripts/world/north_road.gd").north(piece.global_position)==north and piece.get_meta("powered", true):
			var gives := int(piece.def.get("defense", 0))
			if town and piece.def.get("base_id","")=="guard_tower":
				if town.home_guards().any(func(p):return int(p.post)==hash(str(piece.key))): gives+=2
			if town and piece.def.get("base_id","")=="auto_peel" and town.count("store")==0 and int(town.civic.get("turret_stock",0))<=0: continue
			if town and piece.def.get("base_id","") in ["hand_peel","mortar"]:
				if piece.rounds<(5 if piece.def.base_id=="mortar" else 1): continue
				var key="%d,%d"%[roundi(piece.global_position.x*2.),roundi(piece.global_position.z*2.)]
				if town.home_guards().any(func(p):return p.state!="bonked" and (p.get("station","")==key or p.get("turret")==piece)): gives+=2
			if gives > 0: gives += extra
			total += float(gives) * (piece.efficiency() if town and town.civic.has("estate") else clampf(piece.health / maxf(piece.max_health, 1.0), 0.0, 1.0))
	if town:
		total += guard_points(town)
	return ceili(total)

static func attackers(day: Node, town: RefCounted) -> int:
	return 0 if day.raided and not (day.world and day.world.raid.active) else town.raid_size()

static func compute(grid: Node, day: Node, town: RefCounted, co: Node=null) -> Array:
	if co and co.s.met and co.at_north():
		var n: int=int((day.world.raid.targets if day.world.raid.active else co.front.day_plan()).get("ridge",0)) if day.world.raid.active or not day.raided or day.night_pending() else 0
		return [
			{"name":"Money","value":town.money,"need":0,"note":"shared by both villages"},
			{"name":"Crew","value":co.north.hired().size(),"need":co.s.offer.jobs if co.s.signed else 0,"note":"wages $%d tonight"%co.payroll_due()},
			{"name":"Red trees","value":co.s.grove.filter(func(t):return t>=0).size(),"need":0,"note":"12 plots"},
			{"name":"Crates","value":co.s.fruit,"need":0,"note":"northern depot"},
			{"name":"Defense","value":defense(grid,co.north,true),"need":n*POINTS_PER_SOLDIER,"note":"%d expected today"%n},
			{"name":"Beds","value":co.beds(),"need":2,"note":"in finished rooms"}]
	if co and co.main.campaign:   # the build menu: the village's needs, one point per citizen
		var rows: Dictionary = {}
		for r in co.main.campaign.community.levels(): rows[r[0]] = r
		var out: Array = []
		for key in ["Citizens", "Food", "Water", "Defense", "Happiness", "Beds"]:
			out.append({"name": key, "value": int(rows[key][1]), "need": int(rows[key][2]), "note": String(rows[key][3])})
		return out
	var shelter: Dictionary = grid.stats()
	var coming := attackers(day, town)
	if co and (coming>0 or day.night_pending()): coming=int((day.world.raid.targets if day.world.raid.active else co.front.day_plan()).get("port",0))
	var want := coming * POINTS_PER_SOLDIER
	var plants: int = town.plants().size()
	return [
		{"name": "Money", "value": town.money, "need": 0, "note": "in the cash box"},
		{"name": "Crew", "value": town.hired().size(), "need": 0, "note": "wages $%d tonight" % town.wages_due()},
		{"name": "Plants", "value": plants, "need": 0, "note": "%d minded" % town.plants_minded()},
		{"name": "Crates", "value": town.count("store"), "need": 0, "note": "in the storehouse"},
		{"name": "Defense", "value": defense(grid, town), "need": want, "note": "want %d for %d soldiers" % [want, coming] if coming > 0 else "no troops expected today"},
		{"name": "Shelter", "value": int(shelter.rooms), "need": 0, "note": "closed rooms built"},
		{"name": "Water", "value": 1 if town.civic.get("quests", {}).get("lupe", "") == "done" else 0, "need": 1,
			"note": "the well is working" if town.civic.get("quests", {}).get("lupe", "") == "done" else "none: rebuild the well"},
	]
