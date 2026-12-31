extends RefCounted
## Plants the village's jungle: palms on the beach, flowering slopes, a thick tropical
## forest beyond the creek and wooded hills behind it. Rules that gameplay relies on:
## nothing on the hilltop itself (that's the build area), only ankle-high cover along the
## road from the north, and solid trunks everywhere you can walk.
const RL := preload("res://scripts/world/ranch_layout.gd")
const Pass := preload("res://scripts/world/ranch_pass.gd")
const VL := preload("res://scripts/world/village_layout.gd")
const PLANTS := "res://assets/models/nature/plants/"
const CELL := 28.0          # close cells switch level of detail one by one
const FAR_CELL := 72.0      # hillsides, always seen from a distance
const NEAR := 38.0
const MID := 150.0
const GRASS_CELL := 14.0

var land
var r := RandomNumberGenerator.new()
var meshes := {}
var groups := {}            # key -> transforms
var taken := {}             # 4 m grid of trunk positions, for spacing
var counts := {}
var _port=0

func plant(terrain) -> void:
	land = terrain
	r.seed = 1910
	for o in land.obstacles:
		_mark(o[0], float(o[1]))
	_yard()
	_beach()
	_slopes()
	_creekside()
	_forest()
	_hills()
	_highlands()
	if not land.local_only: _frontier()
	# Repeat the hand-planted flowers, palms and shade trees after the wild
	# jungle pass so the original forest keeps its random sequence.
	for i in range(1,1 if land.local_only else 4):
		_port=i
		_yard()
	_port=0
	_flush()
	_grass()
	print("VILLAGE_JUNGLE ", counts)

func _mesh(id: String) -> Mesh:
	if not meshes.has(id):
		meshes[id] = load(PLANTS + id + ".res")
	return meshes[id]

# ---------------------------------------------------------------- placing

func _mark(p: Vector2, radius: float) -> void:
	var key := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	if not taken.has(key):
		taken[key] = []
	taken[key].append([p, radius])

func _free(p: Vector2, gap: float) -> bool:
	var reach := ceili((gap + 3.0) / 4.0)
	var c := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for j in range(-reach, reach + 1):
		for i in range(-reach, reach + 1):
			for o in taken.get(c + Vector2i(i, j), []):
				if p.distance_to(o[0]) < gap + float(o[1]):
					return false
	return true

## How far off the road from the north this is (large elsewhere).
func _lane(p: Vector2) -> float:
	if p.y > -40.0:
		return 100.0
	return absf(Pass.offset(p)) if p.y > Pass.NORTH else absf(p.x)

## How open it must stay here: 0 = anything grows, 1 = nothing taller than your boots.
func _open(p: Vector2) -> bool:
	if Rect2(50,43,130,36).has_point(p):return true
	var lane := _lane(p)
	var local := p - RL.CENTER
	# The road down to the dock and the view over it.
	if local.y > 74.0 and absf(local.x - RL.DOCK_X) < 11.0:
		return true
	if p.y > -40.0:
		return false
	# The land bridge, seen from the funnel.
	if p.y > RL.CENTER.y - RL.HALF.y - 46.0 and absf(p.x) < 15.0:
		return true
	return lane < 12.0

func _put(kind: String, p: Vector2, size: float, far := false, yaw := INF, sink := .06) -> void:
	if not _port and land.Sites.reserved(p):return
	var tilt := Basis(Vector3(r.randfn(), 0, r.randfn()).normalized(), r.randf_range(0, .07))
	var basis := (tilt * Basis(Vector3.UP, r.randf() * TAU if yaw == INF else yaw)).scaled(Vector3(size, size * r.randf_range(.9, 1.12), size))
	var cell := FAR_CELL if far else CELL
	var key := "%s|%d|%d|%d" % [kind, floori(p.x / cell), floori(p.y / cell), int(far)]
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(basis, Vector3(p.x, land.ground_height(p.x, p.y) - sink, p.y)))
	counts[kind] = int(counts.get(kind, 0)) + 1

func _tree(kind: String, p: Vector2, size: float, gap: float, solid := true, far := false, yaw := INF) -> bool:
	if (not _port and land.Sites.reserved(p)) or not _free(p, gap) or (absf(p.x) < 60.0 and _blocks_tower(p, size)):
		return false
	_mark(p, .4)
	_put(kind, p, size, far, yaw, .15)
	if solid:
		land._solid_cylinder(Vector3(p.x, land.ground_height(p.x, p.y) - .3, p.y), (.26 if kind.begins_with("palm") else .42) * size, 4.2)
		land.obstacles.append([p, 1.2, true])
	return true

func _shrub(p: Vector2, wild := true) -> void:
	var roll := r.randf()
	var patch: float = land._hill_noise.get_noise_2d(p.x * 6.0, p.y * 6.0)
	if _open(p):
		if _lane(p) > 4.6 and (p - RL.CENTER).length() > 30.0 and absf(p.x - RL.DOCK_X) > 4.6:
			_put(["fern", "flowers", "fern", "grass"][r.randi() % 4], p, r.randf_range(.45, .7))
		return
	if roll < .13: _put("bougain", p, r.randf_range(.9, 1.6))
	elif roll < .25 + patch * .2: _put("hibiscus", p, r.randf_range(.9, 1.5))
	elif roll < .33: _put("croton", p, r.randf_range(.7, 1.2))
	elif roll < .50: _put("elephant", p, r.randf_range(1.0, 1.9))
	elif roll < .66: _put("fern", p, r.randf_range(1.0, 1.8))
	elif roll < .76: _put("heliconia", p, r.randf_range(.9, 1.4))
	elif roll < .86 and wild: _put("wildbanana", p, r.randf_range(.8, 1.25))
	else: _put("bush", p, r.randf_range(1.0, 2.0))

func _random(x: float, z0: float, z1: float) -> Vector2:
	return Vector2(r.randf_range(-x, x), r.randf_range(z0, z1))

# ---------------------------------------------------------------- zones

## Local x/z and model (palms), kind, place and size (trees), and the orchard and papayas
## (x, z, mango?). Shared with tools_dev/bake_masks.gd, which darkens the ground under them.
const PALMS := [[-29.6, 17, 0], [-30.0, 3, 2], [-29.6, 29.0, 1], [-30.4, 43.0, 0], [-27.5, 52, 2], [-24, 68, 0], [-7.2, 74.5, 1], [8.6, 75, 0], [25.5, 70, 2], [27.5, 54, 1], [28.4, 40.5, 0], [-8.0, 20.4, 1], [30.6, 8, 1], [-22.6, 47.6, 1], [5.6, 73.2, 1]]
const TREES := [["flametree", -24.5, 60.5, .95], ["mango", 27.6, 62, .85], ["jacaranda", -28.4, 46.8, .85], ["flametree", 30.6, 34.5, .8], ["ceiba", -29.5, -41.5, .72]]
const FRUIT := [[20.0, 27.2, true], [23.4, 26.6, true], [26.8, 27.6, true], [19.6, 30.6, false], [28.0, 30.4, false], [-11.6, -9.0, false], [-11.5, -5.8, false], [-17.4, -3.9, false], [-11.2, 9.2, false], [-26.6, 13.4, false]]

## The few plants on the hilltop itself, all by hand: shade at the edges, colour by the
## walls. The middle stays open for building, and the north end for shooting.
func _yard_point(local:Vector2)->Vector2:
	return land.Sites.world(_port,local)

func _yard() -> void:
	for q in PALMS:
		_tree("palm_%d" % q[2], _yard_point(Vector2(q[0], q[1])), 1.0 + .08 * sin(q[0]), .1)
	for q in TREES:
		_tree(q[0], _yard_point(Vector2(q[1], q[2])), q[3], .1)
	for q in FRUIT:
		_put("mango" if q[2] else "papaya", _yard_point(Vector2(q[0], q[1])), .5 if q[2] else 1.0)
		var orchard=_yard_point(Vector2(q[0], q[1]))
		land._solid_cylinder(Vector3(orchard.x, RL.HILL, orchard.y), .16, 2.2)
	for q in [
			["bougain", -19.0, 52.0, 1.2], ["bougain", -5.1, 53.2, 1.0], ["hibiscus", -18.9, 57.5, 1.1], ["hibiscus", -18.8, 63.0, 1.2], ["croton", -4.9, 57.2, 1.0], ["bougain", -14.6, 65.2, 1.1], ["hibiscus", -9.0, 65.3, 1.0],
			["hibiscus", 21.2, 54.0, 1.1], ["elephant", 21.3, 58.4, 1.5], ["bougain", 21.2, 62.8, 1.3], ["croton", 6.8, 68.4, 1.1], ["bougain", 21.0, 68.4, 1.2], ["elephant", 6.9, 62.5, 1.4],
			["wildbanana", -28.8, 27.0, 1.2], ["wildbanana", -29.0, 13.0, 1.1], ["wildbanana", -29.0, -1.0, 1.2], ["wildbanana", -18.4, -1.6, 1.0], ["bougain", -24.6, 28.6, 1.0], ["hibiscus", -24.4, 14.6, 1.0], ["bougain", -24.8, 5.6, 1.1], ["hibiscus", -24.7, -8.4, 1.0], ["croton", -13.4, 20.4, .9], ["bougain", -14.2, 11.6, 1.0], ["hibiscus", -13.6, 6.5, .9], ["elephant", -14.8, -2.6, 1.3],
			["hibiscus", 9.8, 29.2, .9], ["bougain", 10.2, 33.6, 1.0], ["croton", -9.4, 32.6, .7], ["hibiscus", -6.6, 22.4, .9], ["flowers", 2.8, 28.0, 1.5], ["elephant", 2.4, 42.6, 1.0], ["croton", -2.6, 76.6, .9], ["bougain", -4.9, 79.6, 1.1], ["bougain", 6.9, 79.8, 1.2], ["hibiscus", 4.6, 76.6, .9], ["heliconia", -6.8, 76.8, 1.1], ["heliconia", 8.9, 77.0, 1.2]]:
		var here := Vector2(q[1], q[2])
		if not _busy(here):
			_put(q[0], _yard_point(here), q[3])

## Where somebody works, stands or grows vegetables.
func _busy(here: Vector2) -> bool:
	for rect: Rect2 in VL.SOLID_PLOTS:
		if rect.grow(.9).has_point(here):
			return true
	for id in VL.SPOTS:
		if here.distance_to(VL.SPOTS[id][0]) < 1.7 or here.distance_to(VL.SPOTS[id][1]) < 1.7:
			return true
	return false

## True where a tall tree would hide the bell tower from the pier, the dock road or the
## causeway: people steer by it.
func _blocks_tower(p: Vector2, size: float) -> bool:
	var local := p - RL.CENTER
	var tower := Vector2(-21.9, 33.0)
	for q in [[Vector2(1, 133), 3.2], [Vector2(0, 118), 3.4], [Vector2(-1, 100), 5.0], [Vector2(0, -96), 6.6], [Vector2(1, -70), 7.7]]:
		var from: Vector2 = q[0]
		var way := tower - from
		var along := (local - from).dot(way) / way.length_squared()
		if along < .02 or along > .97:
			continue
		var off := absf((local - from).cross(way.normalized()))
		# Sight line to a third of the way up the tower, against this tree's top.
		var line: float = lerpf(q[1], 13.0, along)
		if off < 5.2 and land.ground_height(p.x, p.y) + 9.5 * size > line:
			return true
	return false

## Trees keep company with their own kind: 0..1, slowly changing from place to place.
func _grove(p: Vector2) -> float:
	return clampf(.5 + 1.15 * land._hill_noise.get_noise_2d(p.x * 2.6 + 500.0, p.y * 2.6), 0.0, 1.0)

func _beach() -> void:
	for i in 520:
		var x := r.randf_range(-105, 105)
		var s := r.randf_range(4.0, 17.0)
		var p := RL.to_world(Vector2(x, RL.shore_z(x) - s))
		var inland := RL.inland(p.x, p.y)
		if inland < 4.0 or _open(p) or land.near_water(p.x, p.y, 2.0):
			continue
		# Palms lean out over the lagoon. Model 0 leans along its own angle of 11 rad.
		var k := r.randi() % 3
		var lean: float = [11.0, 23.0, 37.0][k]
		if i % 3 == 0:
			_tree("palm_%d" % k, p, r.randf_range(.8, 1.15), 2.6, true, false, lean - PI * .5 + r.randf_range(-.7, .7))
		elif inland > 9.0:
			_put(["flowers", "fern", "bush", "elephant", "hibiscus"][r.randi() % 5], p, r.randf_range(.6, 1.1))

func _slopes() -> void:
	for i in 900:
		var p := _random(75, -135, 100)
		var d := RL.edge_distance(p.x, p.y)
		if d < 4.5 or d > 25.0 or _open(p) or RL.inland(p.x, p.y) < 12.0 or land.near_water(p.x, p.y, 1.5) or _lane(p) < 17.0:
			continue
		var g := _grove(p)
		if g < .5 or r.randf() < .15:
			_tree("palm_%d" % (r.randi() % 3), p, r.randf_range(.75, 1.15), 3.4)
		elif r.randf() < .06:
			_tree("flametree" if g < .75 else "jacaranda", p, r.randf_range(1.0, 1.3), 6.5)
		else:
			_tree("mango" if g < .8 else "raintree", p, r.randf_range(.6, .95), 5.0)
	for i in 5200:
		var p := _random(66, -135, 105)
		var d := RL.edge_distance(p.x, p.y)
		if d < 1.0 or d > 27.0 or RL.bridge(p.x, p.y) > .6 or RL.inland(p.x, p.y) < 12.0 or land.near_water(p.x, p.y, .8) or land._track_distance(p) < 3.6:
			continue
		# Thick toward the creek, flowering clumps near the top with grass between.
		if r.randf() > lerpf(.30, .85, smoothstep(3.0, 18.0, d)):
			continue
		_shrub(p, d > 8.0)

func _creekside() -> void:
	for line in land.creek_lines:
		var pts: PackedVector2Array = line["points"]
		var half: float = float(line["width"]) * .5
		for i in pts.size() - 1:
			if absf(pts[i].x) > 150.0:
				continue
			var dir := (pts[i + 1] - pts[i]).normalized()
			for k in maxi(2, int(pts[i].distance_to(pts[i + 1]) * 1.3)):
				var side := 1.0 if r.randf() < .5 else -1.0
				var p := pts[i].lerp(pts[i + 1], r.randf()) + Vector2(-dir.y, dir.x) * side * (half + r.randf_range(-.5, 2.2))
				if RL.inland(p.x, p.y) < 6.0 or _open(p):
					continue
				var roll := r.randf()
				if roll < .34: _put("papyrus", p, r.randf_range(.8, 1.3))
				elif roll < .58: _put("elephant", p, r.randf_range(.9, 1.6))
				elif roll < .80: _put("fern", p, r.randf_range(.8, 1.4))
				else: _put("grass", p, r.randf_range(1.2, 1.9))
			if line["moat"] and r.randf() < .22:
				var q := pts[i] + Vector2(-dir.y, dir.x) * r.randf_range(-1.4, 1.4)
				if RL.inland(q.x, q.y) > 4.0:
					var key := "lily|%d|%d|0" % [floori(q.x / CELL), floori(q.y / CELL)]
					if not groups.has(key): groups[key] = []
					groups[key].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(1.0, 1.6)), Vector3(q.x, RL.SEA + .015, q.y)))

func _forest() -> void:
	for i in 3400:
		var p := _random(112, -216, 112)
		var d := RL.edge_distance(p.x, p.y)
		if d < 35.0 or d > 78.0 or _open(p) or land.near_water(p.x, p.y, 2.2):
			continue
		var front := d < 46.0
		var size := r.randf_range(.8, 1.2)
		var g := _grove(p)
		var roll := r.randf()
		if roll < .012:
			_tree("flametree" if g < .5 else "jacaranda", p, r.randf_range(1.3, 1.6), 7.0)
		elif g < .36: _tree("palm_%d" % (r.randi() % 3), p, size * 1.05, 2.7)
		elif g < .56: _tree("mango", p, size, 4.2)
		elif g < .74 or front:
			if _tree("raintree", p, size * 1.1, 6.0):
				_hang(p, 6.8 * size, 3.4 * size)
		else:
			# The giants: they break the skyline.
			if _tree("ceiba", p, size * (1.5 if roll > .7 else 1.05), 6.4):
				_hang(p, 8.6 * size, 3.0 * size)
	for i in 420:
		var p := _random(96, -200, 104)
		var d := RL.edge_distance(p.x, p.y)
		if d > 34.5 and d < 66.0 and not _open(p) and _lane(p) > 14.0 and not land.near_water(p.x, p.y, 2.6) and _free(p, 2.4):
			if i % 3 == 0:
				_put("log", p, r.randf_range(.8, 1.3))
				_mark(p, 1.6)
	for i in 5200:
		var p := _random(98, -214, 108)
		var d := RL.edge_distance(p.x, p.y)
		if d < 34.0 or d > 62.0 or land.near_water(p.x, p.y, 1.0) or RL.inland(p.x, p.y) < 9.0:
			continue
		if r.randf() > lerpf(.95, .35, smoothstep(40.0, 60.0, d)) and _lane(p) > 24.0:
			continue
		_shrub(p)

## Creepers from a big tree's lower branches.
func _hang(p: Vector2, up: float, out: float) -> void:
	for k in 2:
		var q := p + Vector2.from_angle(r.randf() * TAU) * out * r.randf_range(.55, 1.0)
		if _lane(q) > 9.0:
			_put("liana", q, r.randf_range(.8, 1.15), false, INF, -up * r.randf_range(.85, 1.1))

# The outer island uses 64 m canopy batches. All solid trunks exist independently
# of render distance. Stream lower plants only within a short walk of the camera.
const Island=preload("res://scripts/world/island.gd")
const Roads=preload("res://scripts/world/north_road.gd")
const OUTSIDE=Rect2(-295,-600,590,890)
const CROWN=[
	["palm_0","palm_1","palm_2","mango"],
	["mango","mango","flametree","palm_2"],
	["ceiba","raintree","mango","ceiba"],
	["ceiba","jacaranda","mango","ceiba"],
	["palm_2","raintree","flametree","palm_0"],
	["flametree","mango","flametree","palm_1"],
	["jacaranda","ceiba","raintree","jacaranda"]]
const GROUND=[
	["hibiscus","elephant","grass","grass"],
	["flowers","grass","grass","grass"],
	["fern","elephant","heliconia","wildbanana"],
	["fern","bush","grass","grass"],
	["papyrus","fern","elephant","heliconia"],
	["straw","croton","straw","straw"],
	["fern","bush","flowers","bougain"]]
const DENSITY=[.34,.13,.73,.15,.52,.14,.38]
const CANOPY_SIZE=[1.07,.95,1.48,.91,1.13,.85,1.12]
var _protected={}
var _brush={}
var _stream_at=Vector2.INF
var _brush_queue=[]
var _dry_grass:Mesh
var _lianas={}
var _front_rand=RandomNumberGenerator.new()

func _allowed(p:Vector2)->bool:
	if OUTSIDE.has_point(p) or land.Sites.reserved(p,4.) or land.clearing_distance(p)<16.:return false
	var key=Vector2i((p/64.).floor())
	for place in _protected.get(key,[]):
		if p.distance_squared_to(place)<27.*27.:return false
	return true

func _frontier() -> void:
	var area:Rect2=land.REGION.grow(-8.)
	_front_rand.seed=1874
	for group in [Island.MINES,Island.RIDGES,Island.FARMLAND]:
		for p in group:
			var cell=Vector2i((p/64.).floor())
			for y in range(-1,2):
				for x in range(-1,2):
					var key=cell+Vector2i(x,y)
					if not _protected.has(key):_protected[key]=[]
					_protected[key].append(p)
	# Quantized trunk widths share collision resources across the whole island.
	var cylinders={}
	var stands={}
	var trees={}
	for k in 52000:
		var p=area.position+area.size*Vector2(_front_rand.randf(),_front_rand.randf())
		if not _allowed(p):continue
		var region=Island.region(p)
		var grove=_grove(p)
		if _front_rand.randf()>DENSITY[region]*(.26+1.45*grove):continue
		if Roads.paths(p)<5.6 or Island.river_distance(p)<9. or land.near_water(p.x,p.y,2.):continue
		if not _free(p,4.):continue
		var h:float=land.ground_height(p.x,p.y)
		if h<.55:continue
		var kind:String=CROWN[region][clampi(int(grove*3.+_front_rand.randf_range(-.65,1.3)),0,3)]
		var scale_by:float=CANOPY_SIZE[region]*_front_rand.randf_range(.69,1.2)
		if kind=="ceiba" and _front_rand.randf()<.09:scale_by*=1.4
		var base=Vector3(p.x,h-.24,p.y)
		# Keep the same trunk footprint and random sequence for saved games.
		# Salt bends palms seaward, while exposed ridge crowns grow squat.
		var yaw=_front_rand.randf()*TAU
		var stretch=1.
		match region:
			Island.COAST:
				if kind.begins_with("palm"):
					var lean:float=[11.,23.,37.][int(kind.right(1))]
					yaw=lean-signf(p.y)*PI*.5+(yaw-PI)*.24
					stretch=.92+.34*grove
			Island.JUNGLE:stretch=.87+.39*grove
			Island.MOUNTAIN:stretch=1.-.38*smoothstep(46.,100.,h)
			Island.HILLS:stretch=.72+.22*grove
			Island.HIGHLAND:stretch=1.06+.33*grove
		var t=Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3(1.,stretch,1.)*scale_by),base)
		var key=Vector2i((p/64.).floor())
		if not trees.has(key):trees[key]={}
		if not trees[key].has(kind):trees[key][kind]=[]
		trees[key][kind].append(t)
		if region==Island.JUNGLE and kind in ["ceiba","raintree"] and _front_rand.randf()<.55:
			var vine_cell=Vector2i((p/32.).floor())
			if not _lianas.has(vine_cell):_lianas[vine_cell]=[]
			var high=8.6 if kind=="ceiba" else 6.6
			for j in 2:
				var lean=Vector3(2.7,high,0).rotated(Vector3.UP,_front_rand.randf()*TAU)
				_lianas[vine_cell].append(Transform3D(t.basis,base+t.basis*lean))
		_mark(p,.6)
		land.obstacles.append([p,1.2,true])
		var width=clampi(roundi((2.6 if kind.begins_with("palm") else 4.2)*scale_by),2,9)
		if not cylinders.has(width):
			var cyl=CylinderShape3D.new()
			cyl.height=4.8
			cyl.radius=.1*width
			cylinders[width]=cyl
		if not stands.has(key):
			var body=StaticBody3D.new()
			body.set_meta("impact_surface","wood")
			land.add_child(body)
			stands[key]=body
		var stand:StaticBody3D=stands[key]
		var owner=stand.create_shape_owner(stand)
		stand.shape_owner_set_transform(owner,Transform3D(Basis.IDENTITY,base+Vector3.UP*2.1))
		stand.shape_owner_add_shape(owner,cylinders[width])
	_windfalls(stands)
	_falls_banks()
	for key in trees:
		for kind in trees[key]:
			var positions=trees[key][kind]
			counts[kind]=counts.get(kind,0)+positions.size()
			var label="Groves_%s_%s_%s"%[key.x,key.y,kind]
			land._make_multimesh(label,_mesh(kind+"_1"),land.foliage_material,positions,0,105)
			var far=land._make_multimesh(label+"_sky",_mesh(kind+"_2"),land.foliage_material,positions,105,370)
			far.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if land.is_inside_tree() and DisplayServer.get_name()!="headless":
		land.get_tree().process_frame.connect(_update_brush)

# Broken basalt shelves and low ferns either side of the cataract. They
# follow the channel curve so the upper and lower reaches share a shoreline.
func _falls_banks():
	var rng=RandomNumberGenerator.new()
	rng.seed=142
	var faces=[[],[],[]]
	var ferns=[]
	for side in [-1.,1.]:
		for i in 114:
			var z=-1100.+rng.randfn(0.,10.)
			var distance=rng.randf_range(6.2,16.)
			var x=Island.river_x(z)+side*distance
			var y:float=land.ground_height(x,z)
			var size=rng.randf_range(.38,1.3)
			var angle=rng.randf()*TAU
			var scale_by=Vector3(1.2,.6,1.6)*size
			var rock=Basis(Vector3.UP,angle).scaled(scale_by)
			faces[i%3].append(Transform3D(rock,Vector3(x,y-.18,z)))
			if distance>9.:
				var bank=x+side*rng.randf_range(1.2,5.2)
				var root=Vector3(bank,land.ground_height(bank,z)-.14,z)
				ferns.append(Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*size*1.35),root))
	for j in 3:
		land._make_multimesh("RiverStone",land.WORN[j],land.stone_material,faces[j],0,205)
	land._make_multimesh("BankFern",_mesh("fern_1"),land.foliage_material,ferns,0,108)

# A windfall is a physical obstacle. Keep one shared rounded collider profile
# and fit the long axis to the slope so either end meets the forest floor.
func _windfalls(stands:Dictionary):
	var batches={}
	var trunk=CapsuleShape3D.new()
	trunk.radius=.35
	trunk.height=4.51
	for key in stands:
		if _front_rand.randf()>.61:continue
		var p=Vector2(key)*64.+Vector2(_front_rand.randf(),_front_rand.randf())*64.
		if not land.REGION.grow(-9.).has_point(p) or not _allowed(p) or not _free(p,2.8):continue
		if Island.region(p) not in [Island.JUNGLE,Island.HIGHLAND,Island.RIVER]:continue
		if Roads.paths(p)<8. or land.near_water(p.x,p.y,4.) or land.sensitive(p,30.):continue
		var dir=Vector2.from_angle(_front_rand.randf()*TAU)
		var a:Vector2=p-dir*2.
		var b:Vector2=p+dir*2.
		var rise:float=land.ground_height(b.x,b.y)-land.ground_height(a.x,a.y)
		if absf(rise)>1.4:continue
		var mid=Vector3(p.x,land.ground_height(p.x,p.y)-.06,p.y)
		var rotation=Basis(Vector3.UP,-dir.angle())*Basis(Vector3.BACK,atan(rise*.25))
		var local=Transform3D(rotation,mid)
		if not batches.has(key):batches[key]=[]
		batches[key].append(local)
		var body:StaticBody3D=stands[key]
		var owner=body.create_shape_owner(body)
		body.shape_owner_set_transform(owner,local*Transform3D(Basis(Vector3.BACK,PI*.5),Vector3.UP*.36))
		body.shape_owner_add_shape(owner,trunk)
		land.obstacles.append([p,2.4,true])
	for key in batches:
		land._make_multimesh("Windfall",_mesh("log_0"),land.foliage_material,batches[key],0,125)
	counts.log=counts.get("log",0)+batches.size()

func _update_brush():
	if not is_instance_valid(land) or not land.is_inside_tree():return
	var camera=land.get_viewport().get_camera_3d()
	if not camera:return
	var at=Vector2(camera.global_position.x,camera.global_position.z)
	if at.distance_squared_to(_stream_at)>64.:
		_stream_at=at
		for key in _brush.keys():
			if at.distance_squared_to(Vector2(key)*32.+Vector2(16,16))>136.*136.:
				for node in _brush[key]:node.queue_free()
				_brush.erase(key)
		_brush_queue.clear()
		var center=Vector2i((at/32.).floor())
		for y in range(-3,4):
			for x in range(-3,4):
				var key=center+Vector2i(x,y)
				if _brush.has(key):continue
				var origin=Vector2(key)*32.+Vector2(16,16)
				if OUTSIDE.grow(-24.).has_point(origin) or not land.REGION.has_point(origin):continue
				var dist=at.distance_squared_to(origin)
				if dist<108.*108.:_brush_queue.append([dist,key])
		_brush_queue.sort_custom(func(a,b):return a[0]>b[0])
	var until=Time.get_ticks_usec()+1600
	while _brush_queue and Time.get_ticks_usec()<until:
		_sprout(_brush_queue.pop_back()[1])

# Small plantain plots prefer level ground. Reject the whole plot at roads,
# steep banks and clearings so the rows never end abruptly against a path.
func _plantains(center:Vector2,plants:Dictionary,rng:RandomNumberGenerator):
	# The river farms straddle the reed, valley and dry grass boundaries.
	# Continue their rows across those boundaries and leave the village
	# clearing open for the flag, buildings and defenders.
	var nearby=false
	for farm:Vector2 in Island.FARMLAND:
		if center.distance_squared_to(farm)<68.*68.:
			nearby=true
			break
	if not nearby and (Island.region(center)!=Island.FARMS or rng.randf()>.48):return
	if not _allowed(center) or Roads.paths(center)<12.:return
	var angle=.18 if nearby else rng.randf_range(-.55,.55)
	var rows=[]
	var height:float=land.ground_height(center.x,center.y)
	for x in range(-2,3):
		for z in range(-3,4):
			var p=center+Vector2(3.1*x,2.6*z).rotated(angle)
			if not _allowed(p) or Roads.paths(p)<5. or land.near_water(p.x,p.y,2.):return
			var h:float=land.ground_height(p.x,p.y)
			if h<.55 or absf(h-height)>1.9:return
			if not _free(p,1.2):continue
			var basis=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.48,.68))
			rows.append(Transform3D(basis,Vector3(p.x,h-.04,p.y)))
	if rows.size()>=28:plants["wildbanana"]=rows

func _sprout(key:Vector2i):
	_brush[key]=[]
	var origin=Vector2(key)*32.
	var rng=_front_rand
	rng.seed=hash(key)^1910
	var plants={}
	if _lianas.has(key):plants["liana"]=_lianas[key]
	var center=origin+Vector2(rng.randf_range(12.,20.),rng.randf_range(12.,20.))
	_plantains(center,plants,rng)
	var cultivated=plants.has("wildbanana")
	# Mix sunlit breaks with dense clumps beneath the largest canopies.
	for n in 62:
		var point=origin+Vector2(rng.randf(),rng.randf())*32.
		if cultivated and point.distance_squared_to(center)<121.:continue
		if not _allowed(point) or Roads.paths(point)<4.4:continue
		var region=Island.region(point)
		var grove=_grove(point)
		var bank=Island.river_distance(point)
		var density=.36+grove*.73 if region in [Island.RIVER,Island.JUNGLE] else .10+grove*.46
		if region==Island.RIVER and bank<15.:density=1.
		if rng.randf()>density:continue
		var kind=GROUND[region][rng.randi()%4]
		if region==Island.RIVER:
			if bank<15.:kind="papyrus"
			elif kind=="papyrus":kind="fern"
		if kind=="straw" and _dry_grass==null:_dry_grass=_oats()
		# Reed beds trace bends in the water. Wind-blown grass grows in long
		# uneven drifts instead of repeating circular clumps on open slopes.
		var drift=kind in ["straw","grass","papyrus"]
		var clearance=4.5 if kind in ["wildbanana","elephant","bush"] else 3.4
		var angle=.55+grove*.8
		for j in (7 if drift else rng.randi_range(2,5)):
			var p:Vector2
			if kind=="papyrus":
				p.y=point.y+rng.randf_range(-3.,3.)
				p.x=Island.river_x(p.y)+signf(point.x-Island.river_x(point.y))*rng.randf_range(7.7,11.5)
			elif drift:
				p=point+Vector2(rng.randf_range(-3.8,3.8),rng.randf_range(-.9,.9)).rotated(angle)
			else:
				p=point+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.2,1.9)
			if not _allowed(p) or Roads.paths(p)<clearance:continue
			if Island.river_distance(p)<7.5 or land.near_water(p.x,p.y,.6):continue
			var h=land.ground_height(p.x,p.y)
			if h<.45:continue
			var size=rng.randf_range(.55,1.22)
			if kind=="grass" or kind=="straw":size*=1.35
			if region==Island.MOUNTAIN:size*=.72
			if not plants.has(kind):plants[kind]=[]
			plants[kind].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),Vector3(p.x,h-.06,p.y)))
	for kind in plants:
		if kind != "liana":
			plants[kind] = plants[kind].filter(func(xf):return not _in_yard(Vector2(xf.origin.x,xf.origin.z)))
			if plants[kind].is_empty():continue
		var model=kind+("_1" if kind in ["grass","wildbanana","elephant","bush"] else "_0")
		var mm=land._make_multimesh("Shrub_"+kind,_dry_grass if kind=="straw" else _mesh(model),land.foliage_material,plants[kind],0,82)
		mm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_brush[key].append(mm)

# Warm seed heads and olive stems in the rain shadow. Keep the original grass
# mesh's wind weights and texture coordinates.
func _oats()->ArrayMesh:
	var arr=_mesh("grass_1").surface_get_arrays(0)
	var colors:PackedColorArray=arr[Mesh.ARRAY_COLOR]
	var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	for i in colors.size():
		var hue=Color(.18,.12,.039).lerp(Color(.87,.54,.12),smoothstep(0.,.61,vertices[i].y))
		hue.a=colors[i].a
		colors[i]=hue
	arr[Mesh.ARRAY_COLOR]=colors
	var oats=ArrayMesh.new()
	oats.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return oats

func _highlands() -> void:
	const North = preload("res://scripts/world/north_road.gd")
	for i in 5500:
		var p := Vector2(r.randf_range(-289,258),r.randf_range(-600,-219))
		var d := absf(p.x-North.lane(p.y))
		if d<8 or North.paths(p)<5.5 or North.LOT.grow(6).has_point(p): continue
		if land.clearing_distance(p)<15 or North.reserved(p): continue
		if d>55 and p.distance_to(North.CENTER)>65:
			if i%5==0 or (i%3==0 and sin(p.x*.086)+cos(p.y*.093)>1.):
				_tree(["raintree","mango","ceiba","flametree","palm_2"][r.randi_range(0,4)],p,r.randf_range(.74,1.18),4.3,true)
			elif i%3==0 and North.paths(p)>10: _put("clump",p,r.randf_range(.5,.85),true,INF,1.)
		elif _free(p,4.8):
			_tree(["mango","ceiba","raintree","palm_1","flametree"][i%5],p,r.randf_range(.65,1.18),4.,true)
	# Use a separate stream so existing trees and cover keep their positions.
	var verge:=RandomNumberGenerator.new()
	verge.seed=1840
	var old_state:=r.state
	for k in North.FORKS.size():
		var kinds=[["heliconia","croton","fern"],["papyrus","fern","elephant"],["flowers","bougain","croton"]][k]
		for i in 48:
			var x:=verge.randf_range(-218.,218.)
			var side:=1. if i%2 else -1.
			for j in 5:
				var p:=North.branch(x+verge.randf_range(-2.5,2.5),North.FORKS[k])
				p.y+=side*verge.randf_range(3.6,7.)
				if North.track(p)<5 or North.paths(p)<3.3 or North.LOT.grow(5).has_point(p): continue
				_put(kinds[verge.randi_range(0,2)],p,verge.randf_range(.46,.87))
	r.state=old_state
	for i in 1200:
		var z := r.randf_range(-435,-221)
		var p := North.trail(z)+Vector2(r.randf_range(6.5,19.)*(-1 if i%2 else 1),0)
		if North.paths(p)>4.5 and not North.reserved(p) and not North.LOT.grow(4).has_point(p): _put(["fern","bush","heliconia","croton"][i%4],p,r.randf_range(.6,1.2))

func _hills() -> void:
	for i in 2600:
		var p := Vector2(r.randf_range(-190, 190), r.randf_range(-218, 190))
		var d := RL.edge_distance(p.x, p.y)
		if d > 84.0 and RL.inland(p.x, p.y) > 12.0 and not _open(p) and land._creek_info(p.x, p.y).x > 6.0 and _lane(p) > 22.0:
			_put("clump", p, r.randf_range(.55, .95), true, INF, 1.4)
	for i in 9000:
		var p := Vector2(r.randf_range(-318, 380), r.randf_range(-218, 288))
		var d := RL.edge_distance(p.x, p.y)
		if d < 76.0 or RL.inland(p.x, p.y) < 7.0 or _open(p) or land._creek_info(p.x, p.y).x < 4.0:
			continue
		var g := _grove(p)
		var roll := r.randf()
		var size := r.randf_range(.95, 1.45)
		if d > 190.0:
			if _free(p, 5.6):
				_mark(p, 2.2)
				_put("clump", p, r.randf_range(.9, 1.5), true, INF, 1.2)
			if roll < .22: _tree("palm_%d" % (r.randi() % 3), p + Vector2(4, 3), size, 1.0, false, true)
			continue
		if roll < .008: _tree("flametree" if g < .5 else "jacaranda", p, size * 1.25, 6.0, false, true)
		elif g < .34: _tree("palm_%d" % (r.randi() % 3), p, size, 3.0, false, true)
		elif g < .60: _tree("mango", p, size, 4.4, false, true)
		elif g < .78: _tree("raintree", p, size, 5.4, false, true)
		else: _tree("ceiba", p, size * (1.45 if roll > .72 else 1.0), 5.8, false, true)

# ---------------------------------------------------------------- drawing

# Far hillside stands have no collision. Keep their original transforms to
# reopen village clearings if a saved map supplies different flag positions.
var _hillside_batches := []
var _yards := {}

func _in_yard(p: Vector2) -> bool:
	for center: Vector2 in _yards.get(Vector2i((p/64.).floor()), []):
		if p.distance_squared_to(center) < 17.*17.: return true
	return false

func open_squares(centers: Array) -> void:
	_yards.clear()
	for center: Vector2 in centers:
		var cell := Vector2i((center/64.).floor())
		for x in range(-1,2):
			for y in range(-1,2):
				var key := cell + Vector2i(x,y)
				if not _yards.has(key): _yards[key] = []
				_yards[key].append(center)
	for group in _hillside_batches:
		var n := 0
		for xf: Transform3D in group[0]:
			if _in_yard(Vector2(xf.origin.x,xf.origin.z)): continue
			for node: MultiMeshInstance3D in [group[1],group[2]]:
				var local := xf
				local.origin -= node.position
				node.multimesh.set_instance_transform(n,local)
			n += 1
		for node: MultiMeshInstance3D in [group[1],group[2]]:
			node.multimesh.visible_instance_count = n
	# Refresh existing streamed vegetation as well as future cells.
	for cell in _brush.values():
		for node in cell: node.queue_free()
	_brush.clear()
	_stream_at = Vector2.INF

func _flush() -> void:
	for key: String in groups:
		var part := key.split("|")
		var kind := part[0]
		var at: Array = groups[key]
		var label := "Plants_" + key.replace("|", "_")
		var far := part[3] == "1"
		if kind in ["grass", "flowers", "papyrus", "lily"]:
			var id := "grass_1" if kind == "grass" else kind + "_0"
			var mm: MultiMeshInstance3D = land._make_multimesh(label, _mesh(id), land.foliage_material, at, 0, 70)
			mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif kind in ["liana", "log", "papaya"]:
			var one: MultiMeshInstance3D = land._make_multimesh(label, _mesh(kind + "_0"), land.foliage_material, at, 0, 110)
			if kind == "liana":
				one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif kind == "clump":
			# The old solid mass of leaves reached the ground. Give close
			# stands actual trunks and air under the crown, even off the trail.
			var grove: String = ["mango_1","raintree_1","mango_1","flametree_1","raintree_1","palm_1_1"][absi(hash(key))%6]
			var trunks := []
			for xf: Transform3D in at:
				var p := Vector2(xf.origin.x,xf.origin.z)
				if Roads.paths(p)<4. or land.clearing_distance(p)<15.: continue
				if absi(hash(p))%4 == 0: continue
				xf.origin.y = land.ground_height(p.x,p.y)-.16
				trunks.append(xf)
			if trunks.is_empty(): continue
			var trees = land._make_multimesh(label, _mesh(grove), land.foliage_material, trunks, 0, 108)
			trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var skyline = land._make_multimesh(label+"_sky", _mesh("clump_0"), land.foliage_material, trunks, 108)
			skyline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_hillside_batches.append([trunks,trees,skyline])
		elif ResourceLoader.exists(PLANTS + kind + "_2.res"):
			var near := 0.0
			if not far:
				near = NEAR
				var lod0: MultiMeshInstance3D = land._make_multimesh(label, _mesh(kind + "_0"), land.foliage_material, at, 0, NEAR)
				lod0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# The mid-detail tree throws the near tree's shadow: same shape, a quarter of the work.
				var shade: MultiMeshInstance3D = land._make_multimesh(label + "_shade", _mesh(kind + "_1"), land.foliage_material, at, 0, NEAR)
				shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			var middle = land._make_multimesh(label + "_mid", _mesh(kind + "_1"), land.foliage_material, at, near, MID)
			var lod2: MultiMeshInstance3D = land._make_multimesh(label + "_far", _mesh(kind + "_2"), land.foliage_material, at, MID, 0)
			lod2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if far: _hillside_batches.append([at,middle,lod2])
		else:
			var lod0: MultiMeshInstance3D = land._make_multimesh(label, _mesh(kind + "_0"), land.foliage_material, at, 0, 30)
			lod0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lod1: MultiMeshInstance3D = land._make_multimesh(label + "_mid", _mesh(kind + "_1"), land.foliage_material, at, 30, 170)
			lod1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Short bright grass on the hilltop and slopes, longer toward the edges, none on paths,
## the plaza, the field or under buildings.
func _grass() -> void:
	var short := _mesh("grass_0")
	var tall := _mesh("grass_1")
	var flowers := _mesh("flowers_0")
	for cz in range(floori(-176.0 / GRASS_CELL), floori(98.0 / GRASS_CELL) + 1):
		for cx in range(-5, 5):
			var lists := [[], [], []]
			for k in 620:
				var p := (Vector2(cx, cz) + Vector2(r.randf(), r.randf())) * GRASS_CELL
				var d := RL.edge_distance(p.x, p.y)
				if d > 64.0 or RL.inland(p.x, p.y) < 12.0 or land.near_water(p.x, p.y, .7):
					continue
				var path: float = land._track_distance(p)
				if path < 2.1 + r.randf() * .9 or land._in_building_footprint(p, .2):
					continue
				var patch := .5 + .5 * sin(p.x * .34 + sin(p.y * .21) * 2.0) * cos(p.y * .29)
				if r.randf() > .45 + .55 * patch:
					continue
				var kind := 0
				if r.randf() < smoothstep(-3.0, 6.0, d) * .55 and _lane(p) > 9.0: kind = 1
				elif r.randf() < (.05 if path > 4.0 else .16) * patch: kind = 2
				var size := r.randf_range(.65, 1.25) * (1.0 if kind != 1 else .85)
				lists[kind].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * size), Vector3(p.x, land.ground_height(p.x, p.y) - .015, p.y)))
			for k in 3:
				if lists[k].is_empty():
					continue
				var mm: MultiMeshInstance3D = land._make_multimesh("Grass_%d_%d_%d" % [k, cx, cz], [short, tall, flowers][k], land.grass_material, lists[k], 0, 52)
				mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
