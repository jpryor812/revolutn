extends RefCounted
## A plan stores offsets and catalog keys only. Never copy stock, prepaid inputs or ammo.
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Road=preload("res://scripts/world/north_road.gd")
const Save=preload("res://scripts/core/save_game.gd")

static func record(b):
	if not is_instance_valid(b.hovered) or not b._town(): return "Aim at a wall or floor first"
	var origin=b.hovered.key
	var plan=[]
	for p in b.grid.all_pieces():
		if not p.player_built or p.def.base_id in Catalog.Services or p.def.shape in ["pump","cottage"]: continue
		var a=Save.key_to_array(p.key)
		a[0]-=origin.x
		a[1]-=origin.y
		if abs(a[0])>3 or abs(a[1])>3: continue
		plan.append({"id":p.def.id,"offset":p.get_meta("offset",[0,0]),"key":a,"rot":p.rotation_steps,"slot":p.slot})
	if not plan: return "No modular pieces within three squares"
	plan.sort_custom(func(x,y):return x.key[2]<y.key[2])
	b._town().civic.blueprint=plan
	return "Saved %d pieces within three squares. F7 previews the copy."%plan.size()

static func orders(b):
	var result=[]
	if not b._town() or not b.target.has("key") or b.target.key==null: return result
	for row in b._town().civic.get("blueprint",[]):
		var def=Catalog.get_def(row.id).duplicate(true)
		if not def or def.base_id in Catalog.Services or def.shape in ["pump","cottage"]: return []
		if b._town().learned(10):
			for k in def.cost: def.cost[k]=maxi(1,roundi(def.cost[k]*.85))
		var a=row.key.duplicate()
		a[0]+=b.target.key.x
		a[1]+=b.target.key.y
		result.append({"def":def,"offset":row.get("offset",[0,0]),"slot":row.slot,"key":Save.key_from_array(row.slot,a),"rot":int(row.rot)})
	return result

static func stamp(b):
	var list=orders(b)
	if not list: return "F6 saves nearby modular pieces. Aim at the new site."
	var cost={}
	for x in list:
		for k in x.def.cost: cost[k]=cost.get(k,0)+int(x.def.cost[k])
	var store=b.supplies(b.target.transform)
	var signature=str(b.target.key,list.size(),cost)
	if b.confirm_plan!=signature:
		b.confirm_plan=signature
		return "%d pieces • %s • F7 again to build here"%[list.size(),store.format_cost(cost)]
	b.confirm_plan=""
	if not store.can_afford(cost): return "Need "+store.format_cost(store.missing(cost))
	var made=[]
	var error=""
	for x in list:
		var xf=b.piece_transform(x.def,x.slot,x.key,x.rot)
		xf.origin+=Vector3(x.offset[0],0,x.offset[1])
		if not b.grid.in_territory(x.slot,x.key) or Road.north(xf.origin) or b.grid.is_occupied(x.slot,x.key) or b._blocked_by_world(x.def,xf) or b._ground_drops_away(x.slot,x.key,xf):
			error="Design needs a clear, level site at home"
			break
		if x.slot=="cell" and (b.grid.over_stairwell(x.key) or b.grid.is_occupied("furniture",x.key)):
			error="Leave space for stairs and furniture"
			break
		if x.def.shape=="stairs":
			var rot=b.rotation_steps
			b.rotation_steps=x.rot
			var clear=b.stair_clear(x.key)
			b.rotation_steps=rot
			if not clear:
				error="Blocked staircase"
				break
		var p=b.spawn_piece(x.def,x.slot,x.key,x.rot)
		p.global_transform=xf
		p.set_meta("offset",x.offset)
		p.set_meta("receipt",receipt(x.def))
		made.append(p)
	if not error and b.grid.unsupported_pieces(): error="Missing support • include foundations in the plan"
	if error:
		for p in made:
			b.grid.unregister(p)
			p.queue_free()
		b.grid.recompute_shelter()
		return error
	store.spend(cost)
	b.history.append(made)
	b.reward_build()
	return "Built %d pieces"%made.size()

static func receipt(def):
	return {"cost":def.cost.duplicate(),"cash":int(def.get("price",0)),"parts":def.get("parts",{}).duplicate()}

static func protected(b,p)->String:
	var t=b._town()
	if not t: return ""
	var id=p.def.base_id
	var dependencies={"vents":["icehouse"],"icehouse":["industrial"]}
	# Dependencies need a physical building. Removing a ruin in a mixed
	# warehouse estate must not strand attachments or consume free slots.
	if id in Catalog.STORE_SIZES and not b.grid.furniture.values().any(func(x):return x!=p and x.def.base_id in Catalog.STORE_SIZES):
		dependencies[id]=["vents","rack","icehouse"]
	if b.grid.furniture.values().any(func(x):return x!=p and x.def.base_id==id): dependencies.erase(id)
	for k in dependencies.get(id,[]):
		if b.grid.furniture.values().any(func(x):return x.def.base_id==k): return "Remove %s first"%Catalog.get_def(k).name
	var drop={"warehouse":t.Industrial.WAREHOUSE-t.Industrial.SHED,"extension":t.Industrial.ANNEX,"depot":t.Industrial.DEPOT,"rack":t.Industrial.RACK,"icehouse":t.Industrial.RACK}
	if id in drop:
		var lost=int(drop[id])
		if p.track_damage:
			var next=t.civic.get("facilities",{}).duplicate()
			if p.get_meta("powered",true): next[id]=maxf(0.,next.get(id,0.)-p.efficiency())
			lost=t.storage_limit()-t.Economy.storage(next)
		if t.storage_free()<lost: return "Ship stock first • need %d free spaces"%lost
	if id in t.Shops.LIST and t.with_job(id): return "Reassign the shopkeeper first"
	if id=="radio_post" and t.with_job("recruiter").size()>=t.civic.get("radios",1) and t.with_job("recruiter"): return "Reassign a recruiter first"
	if p.is_turret() and p.rounds>0: return "Use the loaded fruit before dismantling"
	if id=="cottage" or p.def.get("bed",false):
		var cm=b.get_parent().campaign.community
		var beds=3+cm.extra() if id=="cottage" else 1
		if p.track_damage:
			beds=floori(beds*p.efficiency()) if id=="cottage" else int(p.efficiency()>0.)
		if beds>0 and cm.levels()[5][1]-t.present().size()<beds: return "Build replacement beds before removing occupied housing"
	return ""
