extends RefCounted
## Mirror the same breaks in the tree line for every founder. The canopy
## frames views from each landing and across the middle of the two yards.
## The cell number doubles as a permanent save ID, independent of art or RNG.
const STANDS=[
	Vector2i(16,5),Vector2i(19,7),
	Vector2i(23,4),Vector2i(25,5),Vector2i(23,7),Vector2i(26,8),Vector2i(24,9),
	Vector2i(19,10),Vector2i(17,11),Vector2i(16,13),Vector2i(18,14),Vector2i(16,15),
	Vector2i(22,12),Vector2i(24,13),Vector2i(22,14),
	Vector2i(12,-2),Vector2i(10,-3),Vector2i(14,-3)]
const KINDS=["mango_1","jacaranda_1","flametree_1","raintree_1","palm_1_1","ceiba_1","mango_1"]
const WOOD=4
const MINUTES=90.
const REACH=3.25
var island
var g
var land
var trees={}
var cells=[]
var stands={}
var falling={}

func setup(host):
	island=host
	g=host.g
	land=g.land
	var rng=RandomNumberGenerator.new()
	rng.seed=50416
	for f in g.firms: cells.append({})
	for f in g.firms:
		for side in [-1,1]:
			for tile in STANDS:
				var c=Vector2i(tile.x if side==1 else 15-tile.x,tile.y)
				var p=land.at(f.id,c)-Vector3.UP*.07
				var id=f.id*1024+(c.y+4)*40+c.x+12
				var basis=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.66,.93))
				var kind=KINDS[rng.randi()%KINDS.size()]
				trees[id]={"at":p,"pose":Transform3D(basis,p),"kind":kind}
				# The two rotated grids can share a physical tree. The title
				# check always decides who may cut it and receive the timber.
				for company in g.firms:
					var local=land.cell(company.id,p)
					if land.available(company.id,local): cells[company.id][local]=id
	refresh()

func refresh():
	# On older islands, respect every building on previously cleared land.
	# Migration never pays out for a tree the owner didn't actually fell.
	falling.clear()
	for f in g.firms:
		if not f.get("cleared_trees") is Dictionary:
			f.cleared_trees={}
			for c in cells[f.id]:
				if land.get_at(f,c): f.cleared_trees[cells[f.id][c]]=true
	for group in stands.values():
		group.ids.clear()
	for id in trees:
		var tree=trees[id]
		tree.cut=g.firms.any(func(f):return f.cleared_trees.get(id,false))
		if tree.cut: continue
		if not stands.has(tree.kind): stands[tree.kind]={"ids":[]}
		var group=stands[tree.kind]
		tree.slot=group.ids.size()
		group.ids.append(id)
	for kind in stands:
		var group=stands[kind]
		if group.has("batch"):
			group.batch.visible_instance_count=-1
			group.batch.instance_count=group.ids.size()
			group.batch.visible_instance_count=group.ids.size()
			for id in group.ids:
				group.batch.set_instance_transform(trees[id].slot,trees[id].pose)
		else:
			group.batch=island._batch(island,kind,group.ids.map(func(id):return trees[id].pose))

func parcel_yield(f,parcel):
	var timber=0
	for x in land.PARCEL:
		for z in land.PARCEL:
			var id=cells[f.id].get(parcel+Vector2i(x,z),-1)
			if id>=0 and not trees[id].cut: timber+=WOOD
	return timber

func problem(f,c):
	# A rival founder handles the same clearing step automatically, but
	# only after the site is paid for. A placement preview never fells trees.
	if f.id or not cells[f.id].has(c): return ""
	if trees[cells[f.id][c]].cut: return ""
	return "Tree on this tile   •   Leave Build (B), then E by trunk"

func clear_site(f,b):
	if not f.id: return
	for x in range(b.x,b.x+b.w):
		for z in range(b.z,b.z+b.h):
			var c=Vector2i(x,z)
			if cells[f.id].has(c) and land.owned(f,c):
				_cut(f,cells[f.id][c])

func _cut(f,id):
	var tree=trees[id]
	if tree.cut: return false
	tree.cut=true
	f.cleared_trees[id]=true
	f.wood+=WOOD
	land.revision+=1
	falling[id]=0.
	g.notify("+%d wood   •   %d in stock"%[WOOD,f.wood],f.id)
	g.changed()
	return true

func _closest(f,at,distance):
	if f.plots.size()<=16: return -1
	var best=-1
	var near=distance*distance
	for c in cells[f.id]:
		var id=cells[f.id][c]
		var tree=trees[id]
		if tree.cut: continue
		var d=at.distance_squared_to(tree.at)
		if d<near and land.owned(f,c):
			best=id
			near=d
	return best

func manual_target():
	return _closest(g.firms[0],g.survivor.position,REACH)

func prompt():
	return "E   •   Chop tree   +%d wood"%WOOD if manual_target()>=0 else ""

func chop():
	var id=manual_target()
	return id>=0 and _cut(g.firms[0],id)

func logger_target(f):
	var id=_closest(f,land.center(f.id),INF)
	return trees[id].at if id>=0 else null

func log_trees(dt):
	for f in g.firms:
		if f.plots.size()<=16: continue
		var skill=0
		for w in f.workers:
			if w.job=="logger" and w.get("down",0.)<=g.now: skill+=w.levels.logger
		if not skill: continue
		var id=_closest(f,land.center(f.id),INF)
		if id<0:
			f.logging_minutes=0.
			continue
		f.logging_minutes=f.get("logging_minutes",0.)+dt*skill
		while f.logging_minutes>=MINUTES-.000001 and id>=0:
			_cut(f,id)
			f.logging_minutes=maxf(0.,f.logging_minutes-MINUTES)
			id=_closest(f,land.center(f.id),INF)
		if id<0: f.logging_minutes=0.

func _pose(tree,t):
	var pose=tree.pose
	pose.basis=pose.basis.rotated(Vector3.RIGHT,1.55*t*t)
	pose.origin.y-=smoothstep(.62,1.,t)*6.
	return pose

func animate(dt):
	if not falling: return
	for id in falling.keys():
		var tree=trees[id]
		var group=stands[tree.kind]
		# A short lean, then the crown drops. Keep every other tree batched.
		falling[id]+=dt
		var t=falling[id]
		if t<1.:
			group.batch.set_instance_transform(tree.slot,_pose(tree,t))
			continue
		var last=group.ids.pop_back()
		if last!=id:
			group.ids[tree.slot]=last
			var swapped=trees[last]
			group.batch.set_instance_transform(tree.slot,_pose(swapped,falling.get(last,0.)))
			swapped.slot=tree.slot
		group.batch.visible_instance_count=group.ids.size()
		falling.erase(id)
