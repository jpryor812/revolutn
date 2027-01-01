extends RefCounted
## Shows what a night's defense costs the business without telegraphing
## which approaches or troop types the government will use.
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Turrets=preload("res://scripts/town/peel_turrets.gd")

static func reassess(g):
	# A settled morning value fixes pressure for the day. Buying something
	# just before combat cannot reduce the number of troops sent.
	var worth=g.league.race.finances(0).value
	g.state.pressure=[10000,50000,150000,400000,800000].filter(func(n):return worth>=n).size()

static func begin(g):
	g.state.watch={"shots":0,"hits":0,"ammo":0,"capacity":g.t.storage_limit(),"damage":{}}
	for piece in g.m.build_grid.all_pieces():
		if piece.track_damage: g.state.watch.damage[key(piece)]=piece.health

static func key(piece):
	return str(piece.def.id,"/",piece.slot,"/",piece.key)

static func fired(_piece,_user,rounds,hit,g):
	if not g.t.civic.has("estate") or not g.state.get("night",0) or not g.state.has("watch"): return
	var watch=g.state.watch
	watch.shots+=1
	watch.hits+=int(bool(hit))
	watch.ammo+=rounds

static func finish(g,report):
	var watch=g.state.get("watch",{})
	if not watch: return
	var damage=[]
	for piece in g.m.build_grid.all_pieces():
		if piece.track_damage and piece.health<watch.damage.get(key(piece),piece.health): damage.append(piece)
	var lost=maxi(0,watch.capacity-g.t.storage_limit())
	var headline="Guard KOs   %d   ·   %d crates stolen"%[report.get("guard_kos",0),report.stolen]
	if watch.shots: headline+="   ·   Turrets   %d direct hits / %d shots   ·   %d ammo"%[watch.hits,watch.shots,watch.ammo]
	var impact=""
	if damage:
		impact="%d damaged   ·   %s"%[damage.size(),g.damage.materials(g.damage.quote(damage))]
		if lost: impact+="   ·   %d storage lost"%lost
	g.state.last_watch={"day":g.t.day,"headline":headline,"impact":impact}
	g.state.erase("watch")

static func coverage(g):
	var sites=[]
	var guns=[]
	for piece in g.m.build_grid.furniture.values():
		if piece.is_queued_for_deletion() or piece.health<=0: continue
		if piece.def.base_id in Catalog.STORE_SIZES: sites.append(piece)
		if piece.is_turret() and piece.efficiency()>0:
			if piece.def.base_id=="auto_peel" and not g.m.campaign.community.live.has(piece): continue
			guns.append(piece)
	var covered=0
	for store in sites:
		for gun in guns:
			if gun.global_position.distance_to(store.global_position)<=Turrets.reach(gun):
				covered+=1
				break
	return "%d / %d warehouses in turret range"%[covered,sites.size()] if sites else "No warehouse built"
