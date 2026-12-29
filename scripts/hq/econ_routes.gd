extends RefCounted
## The same weighted metres set round-trip time and drive the cart animation.
## Connect nearby road pieces and compare their travel cost with crossing the field.
const Catalog=preload("res://scripts/hq/catalog.gd")
const SURFACE={"dirt":1.0,"gravel":1.25,"paved":1.5,"rail":5.0,"bridge":1.0}
const RIGS={
	"small":["Donkey cart",450,16,120.,4,"stable"],
	"large":["Team wagon",1400,36,165.,9,"stable"],
	"truck":["Motor truck",7500,100,350.,32,"garage"],
	"train":["Freight train",25000,600,900.,120,"station"]}
var game
var roads=[]
var signature=-1
class TransportGraph extends AStar2D:
	# Rail and paving cost less than one per metre. The default Euclidean
	# estimate overprices them, potentially skipping the fastest detour.
	func _estimate_cost(from_id:int,to_id:int)->float:
		return .2*get_point_position(from_id).distance_to(get_point_position(to_id))

var network=TransportGraph.new()
var rails=TransportGraph.new()
var islands=[]
var points={}
var segments={}
var chain=[]
var track=[]
var vehicle_path=[]
var train_path=[]
var farm_distance=0.
var crop={}
var groves={}
var disconnected=0
var storage=0
var docks=0
var first_pier=Vector2.ZERO
var first_store=Vector2.ZERO
var store_sizes={}
var pack=0
var chill=0
var fleet_access=false

func speed(kind):
	var book=game.s.get("econ",{})
	if kind in ["dirt","gravel"] and book.get("stone",false):return SURFACE.paved
	if kind=="dirt" and book.get("grading",false):return 1.2
	return SURFACE[kind]

func grove_key(b):
	# JSON object keys must be strings across save and reload.
	return str(int(b.id)) if b.has("id") else str(Vector2(b.x,b.z))

func sync(g):
	game=g
	var key=0
	for b in g.s.buildings:
		if b.hp<=0 or b.progress<1:continue
		key=hash([key,b.get("id",0),b.kind,b.x,b.z,b.get("strain",""),b.get("turn",0)])
	key=hash([key,g.s.cleared.size(),speed("dirt")])
	if key==signature:return
	signature=key
	network.clear()
	rails.clear()
	points.clear()
	roads.clear()
	segments.clear()
	store_sizes.clear()
	var groups={}
	for b in g.s.buildings:
		if b.hp<=0 or b.progress<1:continue
		if not groups.has(b.kind):groups[b.kind]=[]
		groups[b.kind].append(g.pos(b))
		if b.kind in ["small_warehouse","warehouse","cold","depot"]:store_sizes[g.pos(b)]=Catalog.size_of(b)
		if not SURFACE.has(b.kind):continue
		var at=g.pos(b)
		var id=roads.size()
		roads.append(b)
		var graph=rails if b.kind=="rail" else network
		graph.add_point(id,at,1./speed(b.kind))
		var cell=Vector2i((at/4.).floor())
		for dx in range(-1,2):
			for dy in range(-1,2):
				for j in points.get(cell+Vector2i(dx,dy),[]):
					if graph.has_point(j) and at.distance_to(graph.get_point_position(j))<6.:
						graph.connect_points(id,j)
		if not points.has(cell):points[cell]=[]
		points[cell].append(id)
	islands.clear()
	for graph in [network,rails]:
		var seen={}
		for seed in graph.get_point_ids():
			if seen.has(seed):continue
			var island=[seed]
			seen[seed]=true
			for node in island:
				for other in graph.get_point_connections(node):
					if seen.has(other):continue
					seen[other]=true
					island.append(other)
			if island.size()>1:islands.append(island)
	fleet_access=groups.has("shipyard")
	chill=groups.get("cold",[]).size()
	storage=groups.get("small_warehouse",[]).size()*250+groups.get("warehouse",[]).size()*500+groups.get("depot",[]).size()*1000+chill*250
	docks=groups.get("dock",[]).size()
	pack=groups.get("packing",[]).size()*240
	crop={}
	groves={}
	disconnected=0
	var packs=groups.get("packing",[])
	var stores=groups.get("small_warehouse",[])+groups.get("warehouse",[])+groups.get("cold",[])+groups.get("depot",[])
	var piers=groups.get("dock",[])
	first_pier=piers[0] if piers else Vector2.ZERO
	first_store=stores[0] if stores else Vector2.ZERO
	farm_distance=0.
	var count=0
	for b in g.s.buildings:
		if b.kind!="farm" or b.progress<1 or b.hp<=0:continue
		var strain=b.get("strain","Gros Michel")
		if strain=="":strain="Gros Michel"
		var best=INF
		for dest in packs:best=minf(best,segment(g.pos(b),dest)[0])
		groves[grove_key(b)]={"fruit":strain,"connected":not is_inf(best),"first":b.get("first_bloom",null)}
		if is_inf(best):
			disconnected+=10
			continue
		crop[strain]=int(crop.get(strain,0))+10
		count+=1
		farm_distance+=best
	farm_distance/=maxi(1,count)
	chain=best_route(stores,piers,false)
	track=best_route(stores,piers,true)
	vehicle_path=loading_path(chain)
	train_path=loading_path(track)

func overland(a,b):
	var dist=a.distance_to(b)
	var n=maxi(1,ceili(dist/3.))
	var total=0.
	for i in n:
		var at=a.lerp(b,(i+.5)/n)
		var tile="%d,%d"%[roundi(at.x/10.),roundi(at.y/10.)]
		var speed=.75
		var zone=game.land.zone(at)
		if zone=="water":return INF
		if not game.s.cleared.has(tile):
			if zone in ["forest","rock"]:speed=.5
		total+=dist/(speed*n)
	return total

func segment(a,b,train=false,freight=false):
	var key=[a,b,train,freight]
	if segments.has(key):return segments[key]
	var graph=rails if train else network
	var connected=false
	var result=[INF if train else overland(a,b),[a,b]]
	# A disconnected stretch near the warehouse must not mask an older road.
	for island in islands:
		if not graph.has_point(island[0]):continue
		var first=island[0]
		var last=first
		for id in island:
			var point=graph.get_point_position(id)
			if point.distance_squared_to(a)<graph.get_point_position(first).distance_squared_to(a):first=id
			if point.distance_squared_to(b)<graph.get_point_position(last).distance_squared_to(b):last=id
		if first==last:continue
		var ids=graph.get_id_path(first,last)
		if ids.size()>1:
			var start=graph.get_point_position(first)
			var end=graph.get_point_position(last)
			var cost=overland(a,start)+overland(end,b)
			if train and (start.distance_to(a)>18. or end.distance_to(b)>18.):cost=INF
			var path=[a,start]
			for i in range(1,ids.size()):
				var next=graph.get_point_position(ids[i])
				cost+=path.back().distance_to(next)*graph.get_point_weight_scale(ids[i])
				path.append(next)
			path.append(b)
			# Dock drivers follow a connected road in preference to a diagonal
			# shortcut through lots. Off-road fallback keeps remote stores usable.
			var reaches=freight and start.distance_to(a)<=18. and end.distance_to(b)<=18. and is_finite(cost)
			if (reaches and not connected) or (reaches==connected and cost<result[0]):
				result=[cost,path]
				connected=reaches
	segments[key]=result
	return result

func best_route(stores,piers,train):
	# Farmers, not drivers, carry crops from packing into storage.
	var result=[INF,[]]
	for store in stores:
		for pier in piers:
			var route=segment(store,pier,train,true)
			if route[0]<result[0]:result=route
	return result

func loading_path(route):
	# Stop the model just outside the selected building's footprint.
	var path=route[1].duplicate()
	if path.size()<2:return path
	var store=path.front()
	var half=store_sizes[store]*.5+Vector2.ONE
	path.pop_front()
	while path.size()>1 and Rect2(store-half,half*2.).has_point(path.front()):path.pop_front()
	var dir=path.front()-store
	var spans=maxf(absf(dir.x)/half.x,absf(dir.y)/half.y)
	if spans>1.:path.push_front(store+dir/spans)
	else:path.push_front(store)
	return path

func hours(rig,level):
	var spec=RIGS[rig.kind]
	var dist=track[0] if rig.kind=="train" else chain[0]
	if rig.partner>=0:
		var village=game.s.villages[int(rig.partner)]
		if not village.partner:return INF
		if rig.kind=="train" and not rig.get("spur",false):return INF
		dist=clampf(float(village.distance),100.,1800.)*(.2 if rig.kind=="train" else 1.)
	if is_inf(dist):return INF
	var pace=spec[3]
	if rig.kind in ["small","large"] and game.s.econ.get("axles",false):pace*=1.2
	# Include the time to hitch, load and unload. A level 2 driver on the
	# starter road makes about 10, 12, 16 or 20 trips per day.
	var stops={"small":2.02,"large":1.86,"truck":1.70,"train":1.66}[rig.kind]
	return maxf(.5,stops+2.*dist/pace-.25*level)
