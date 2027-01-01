extends RefCounted
## Read only. Never run a forecast, roll a market, or advance the clock to
## collect a measurement. Keep names entered by the player out of the log.
const Finance = preload("res://scripts/estate/finance.gd")

static func fields(row, keys):
	var out = {}
	for key in keys:
		if row.has(key): out[key] = row[key]
	return out

static func buildings(game):
	var pieces = {}
	for obj in game.m.build_grid.all_pieces():
		if obj.is_queued_for_deletion() or not obj.player_built: continue
		var name = str(obj.def.id)
		pieces[name] = pieces.get(name, 0) + 1
	var damage = []
	var work = game.damage.repairs()
	for obj in work:
		damage.append({"id":obj.def.id, "site":game.m.campaign.turrets.key(obj),
			"hp":obj.health, "max":obj.max_health, "efficiency":obj.efficiency()})
	return {"counts":pieces, "damage":damage, "repair_cost":game.damage.quote(work)}

static func farm(t):
	var stock = {}
	for crate in t.crates:
		if crate.at in ["sold","spoiled","fired","stolen"]: continue
		stock[crate.at] = stock.get(crate.at, 0) + 1
	return {"trees":t.plants().size(), "farmer_levels":t.farmer_levels(), "cycle_min":t.grow_minutes(),
		"mature_trees":t.mature_count(), "yield_bonus_pct":t.farmer_levels(),
		"grown":t.crates_grown(), "stored":t.storage_used(), "capacity":t.storage_limit(),
		"stock":stock, "cart":t.civic.get("routes",{}).values().any(func(r):return r.kind=="small" and t.Freight.domestic(r)),
		"driver":t.Freight.has_home_driver(t), "fleet":t.civic.get("fleet",[]),
		"routes":t.civic.get("routes",{}).size(), "at_sea":t.trade.voyages.size()}

static func staff(t):
	var people = {}
	for p in t.present():
		people[p.id] = {"job":p.job, "hired":p.hired, "state":p.state,
			"wage":t.wage_exact(p) if p.hired else 0, "level":t.level(p,p.job) if p.hired and p.job != "idle" else 0}
	return people

static func companies(game):
	var rows = []
	var race = game.league.race
	for i in game.t.firms.size():
		var f = game.t.firms[i]
		var row = race.finances(i)
		row.marks = race.count(i)
		row.balance = game.t.money if i == 0 else f.get("cash",0)
		row.staff = game.t.hired().size() if i == 0 else f.get("roster",[]).size()
		row.ships = game.t.trade.boats() if i == 0 else f.get("fleet",[]).size()
		rows.append(row)
	return rows

static func planning(game):
	var t = game.t
	var s = game.league.s
	var c = t.civic
	var wire = c.get("market_wire",{})
	var partners = s.villages.filter(func(v):return v.owner == 0 and not v.has("picks") and v.get("trouble","") == "").size()
	return {"companies":companies(game), "bill":t.bill(), "owed":t.owed, "overdue":Finance.overdue(t),
		"loans":Finance.accounts(t), "farm":farm(t), "staff":staff(t), "happiness":game.m.campaign.community.happy(),
		"village_owners":s.villages.map(func(v):return v.owner),
		"specialist_owners":s.heroes.map(func(h):return h.owner),
		"village_discoveries":s.villages.filter(func(v):return v.seen[0]).size(),
		"specialist_discoveries":s.heroes.filter(func(h):return h.get("by",-1) == 0).size(),
		"partners":partners, "specialists":s.heroes.filter(func(h):return h.owner == 0).size(), "scouts":game.state.get("scout",{}),
		"research":s.get("tree",{}), "projects":fields(game.state,["coastal","reinforced","piercing"]),
		"market_reports":c.get("exchange",{}).get("reports",{}), "skills":c.get("founder",{}), "marks":s.race.marks[0],
		"buildings":buildings(game), "resources":t.stock.counts,
		"weather_tier":wire.get("tier",0), "events":wire.get("events",[]).filter(func(e):return e.has("printed")),
		"offers":t.trade.offers, "auctions":c.get("auctions",[]),
		"contracts":t.trade.contracts.filter(func(o):return o.state == "open")}

static func closed(game, day):
	var t = game.t
	var rounds = t.civic.get("bid_history",[])
	var bids = rounds[0].results if rounds and int(rounds[0].day) == day else []
	var lines = []
	for entry in t.ledger:
		if int(entry.day) == day: lines.append(fields(entry,["kind","amount","minute"]))
	return {"books":t.summary(day), "lines":lines, "bids":bids,
		"cities":t.civic.get("exchange",{}).get("days",{}).get(str(day),{}),
		"companies":companies(game), "farm":farm(t), "won":game.league.won,
		"lost":game.m.company.front.lost, "happiness":game.m.campaign.community.happy()}

static func forces(game):
	var raid = game.m.town_world.raid
	var troops = []
	for row in raid.soldiers: troops.append(fields(row,["kind","approach","assignment"]))
	for group in raid.reserves.values():
		for row in group:
			troops.append(fields(row,["kind","approach","assignment"]) if row is Dictionary else {"kind":row})
	return {"troops":troops, "major":game.major(game.clock.day), "fronts":game.fronts(game.clock.day),
		"siege":game.siege_kind(game.clock.day), "buildings":buildings(game), "farm":farm(game.t),
		"ammo":game.m.survivor.ammo, "hp":game.m.survivor.health.health}
