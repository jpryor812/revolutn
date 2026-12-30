extends RefCounted
## The campaign's named tower posts, keyed by persistent estate building id.
## A reservation survives construction and repairs, but the lookout and
## defense bonus only start once the guard and the post are both available.
const Pieces=preload("res://scripts/build/piece_catalog.gd")
const Catalog=preload("res://scripts/hq/catalog.gd")

static func deck_height():
	var size=Pieces.shape_bounds("tower").size
	var footprint=Catalog.ITEMS.tower.size
	return 3.13*.93*minf(footprint.x/size.x,footprint.y/size.z)

static func towers(buildings):
	return buildings.filter(func(b):return b.kind=="tower" and b.hp>0)

static func assignments(guards,buildings,planned=false):
	var open={}
	var guns=[]
	var staffed={}
	for b in buildings:
		if b.hp<=0 or (not planned and b.progress<1.):continue
		if b.kind=="tower":open[int(b.id)]=b
		elif b.kind=="gatling":guns.append(b)
	# A named reservation takes precedence over automatic duty regardless
	# of the order of residents in the hiring ledger.
	for p in guards:
		if p.get("watch","")!="tower":continue
		var key=int(p.get("post",-1))
		if open.has(key):
			staffed[int(p.id)]=open[key]
			open.erase(key)
	var free=open.values()+guns
	for p in guards:
		if not free:break
		if p.get("watch","")=="":staffed[int(p.id)]=free.pop_front()
	return staffed

static func bonus(guards,buildings,planned=false):
	var total=0
	for post in assignments(guards,buildings,planned).values():
		# Guard levels already contribute once, whichever post they occupy.
		if post.kind=="gatling":total+=2
	return total

static func lookout(guards,buildings):
	var staffed=assignments(guards,buildings)
	for p in guards:
		if staffed.get(int(p.id),{}).get("kind","")=="tower":return p
	return {}
