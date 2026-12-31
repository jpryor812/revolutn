extends Node3D
## The village's land: the flat hilltop, its slopes, the creek, the beach and lagoon floor,
## the dock road, and the jungle hills round it all. Plants are in village_jungle.gd, water
## in village_water.gd. Godot coordinates: X = map X, Z = -map Y; the plot is centred on
## (0, -20). The name and group stay "ranch_terrain" because combat and the player use them.

const Sites=preload("res://scripts/world/rival_sites.gd")
var port_materials={}
const Pass := preload("res://scripts/world/ranch_pass.gd")
const RL := preload("res://scripts/world/ranch_layout.gd")
const VL := preload("res://scripts/world/village_layout.gd")
const North = preload("res://scripts/world/north_road.gd")
const Island=preload("res://scripts/world/island.gd")
const REGION := Rect2(-1200., -1900., 2400., 2400.)
const CHUNK := 64.0
const MAP_PATH := "res://data/map_layout.json"
const NATURE := "res://assets/models/nature/"
const MASKS := "res://assets/textures/terrain/village_masks.res"
const MASKS2 := "res://assets/textures/terrain/village_masks2.res"
## World x/z covered by the painted ground masks (tools_dev/bake_masks.gd).
const MASK_AREA := Rect2(-64.0, -120.0, 128.0, 256.0)

## Low meshes for collision hulls and pebbles; WORN are the same stones, eroded, to look at.
const BOULDERS := [
	preload("res://assets/models/nature/chalk.res"), preload("res://assets/models/nature/shale.res"),
	preload("res://assets/models/nature/scree.res"), preload("res://assets/models/nature/butte.res"),
	preload("res://assets/models/nature/fin.res"), preload("res://assets/models/nature/mesa.res")
]
const WORN := [
	preload("res://assets/models/nature/chalk_worn.res"), preload("res://assets/models/nature/shale_worn.res"),
	preload("res://assets/models/nature/scree_worn.res"), preload("res://assets/models/nature/butte_worn.res"),
	preload("res://assets/models/nature/fin_worn.res"), preload("res://assets/models/nature/mesa_worn.res")
]

var layout: Dictionary = {}
## Spring Creek as mapped; only the stretches that still run (outside the hill, inland) are kept.
var creek: PackedVector2Array = []
## Water drawn and carved: Spring Creek's two stretches, then the creek round the hill.
## Each entry: {"points": PackedVector2Array, "width": float, "moat": bool}
var creek_lines: Array = []
var creek_segments: Array = []
var creek_grid: Dictionary = {}
var creek_width := 3.0
# Hand-placed, level tent sites. Randomize occupancy, never the terrain beneath a save.
var glades:Array[Vector2]=[]
var _pads:Dictionary={}
func _clearings():
	for z in range(-1680,81,141):
		for x in range(-1100,1101,149):
			var p:=Vector2(x,z)
			if p.length()<200. or sensitive(p,64.) or Island.river_distance(p)<50:continue
			if absf(ground_height(x-12,z)-ground_height(x+12,z))>4. or absf(ground_height(x,z-12)-ground_height(x,z+12))>4.:continue
			if Sites.reserved(p,23.):continue
			if North.track(p)<26 or North.paths(p)<19 or North.LOT.grow(24).has_point(p): continue
			if near_water(x,z,14.): continue
			var elevation:=ground_height(x,z)
			glades.append(p)
			for i in range(floori((x-23)/32.0),floori((x+23)/32.0)+1):
				for j in range(floori((z-23)/32.0),floori((z+23)/32.0)+1):
					_pads[Vector2i(i,j)]=Vector3(x,z,elevation)

func sensitive(p:Vector2,radius:float)->bool:
	for a in Island.MINES+Island.RIDGES+Island.FARMLAND:
		if p.distance_squared_to(a)<radius*radius:return true
	return false

func clearing_distance(p:Vector2) -> float:
	var pad:Vector3=_pads.get(Vector2i((p/32.).floor()),Vector3.INF)
	return p.distance_to(Vector2(pad.x,pad.y))

var ground_material: ShaderMaterial
var stone_material: ShaderMaterial
var foliage_material: ShaderMaterial
var grass_material: ShaderMaterial
## [centre (Vector2), radius, outskirt?]: trunks and boulders, so other props stay clear of them.
var obstacle_grid={}
func obstructed(p:Vector2,clearance:float)->bool:
	var cell=Vector2i((p/32.).floor())
	var margin=ceili((clearance+8.)/32.)
	for y in range(cell.y-margin,cell.y+margin+1):
		for x in range(cell.x-margin,cell.x+margin+1):
			for o in obstacle_grid.get(Vector2i(x,y),[]):
				if p.distance_squared_to(o[0])<pow(clearance+float(o[1]),2):return true
	return false

var obstacles: Array = []
var local_only := false
var jungle: RefCounted
var built := false
var _hill_noise := FastNoiseLite.new()
var _ridge_noise := FastNoiseLite.new()

func _ready() -> void:
	build()

func build() -> void:
	if built:
		return
	built = true
	var t0 := Time.get_ticks_msec()
	_load_geography()
	_materials()
	_clearings()
	_building_ports=true
	_build_ground()
	preload("res://scripts/world/village_water.gd").new().build(self)
	_building_ports=false
	_port_heights.clear()
	_build_stones()
	jungle = preload("res://scripts/world/village_jungle.gd").new()
	jungle.plant(self)
	for obstacle in obstacles:
		var key=Vector2i((obstacle[0]/32.).floor())
		if not obstacle_grid.has(key):obstacle_grid[key]=[]
		obstacle_grid[key].append(obstacle)
	add_to_group("ranch_terrain")
	print("RANCH_TERRAIN ready in %d ms | %d water lines | %d solid props" % [Time.get_ticks_msec() - t0, creek_lines.size(), obstacles.size()])

func _load_geography() -> void:
	_hill_noise.seed = 1910
	_hill_noise.frequency = 1.0 / 130.0
	_hill_noise.fractal_octaves = 3
	_ridge_noise.seed = 77
	_ridge_noise.frequency = 1.0 / 190.0
	_ridge_noise.fractal_octaves = 3
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if not parsed is Dictionary:
		push_error("Village terrain requires a valid map_layout.json")
		return
	layout = parsed
	for feature in layout.get("water", []):
		if feature.get("id", "") == "spring_creek":
			creek_width = float(feature.get("width_m", 3.0))
			for point in feature["line"]:
				creek.append(Vector2(float(point[0]), -float(point[1])))
	_route_creek()
	for i in range(creek_segments.size()):
		var a: Vector2 = creek_segments[i][0]
		var b: Vector2 = creek_segments[i][1]
		var low := Vector2(minf(a.x, b.x) - 48, minf(a.y, b.y) - 48)
		var high := Vector2(maxf(a.x, b.x) + 48, maxf(a.y, b.y) + 48)
		for ix in range(floori(low.x / 32), floori(high.x / 32) + 1):
			for iz in range(floori(low.y / 32), floori(high.y / 32) + 1):
				var key := Vector2i(ix, iz)
				if not creek_grid.has(key):
					creek_grid[key] = []
				creek_grid[key].append(i)

## Spring Creek comes down out of the hills in the east into the ring round the plot, and
## leaves it in the west for the lagoon. The part that crossed the hilltop is dropped.
func _route_creek() -> void:
	var run := PackedVector2Array()
	for i in range(creek.size()):
		var p := creek[i]
		var keep := RL.edge_distance(p.x, p.y) >= RL.MOAT_D + 1.0 and RL.inland(p.x, p.y) > -6.0 and not (p.x < -88.0 and p.y > 70.0)
		if keep:
			if run.is_empty() and i > 0 and RL.edge_distance(creek[i-1].x, creek[i-1].y) < RL.MOAT_D + 1.0:
				run.append(_ring_crossing(creek[i-1], p))
			run.append(p)
		elif not run.is_empty():
			if RL.edge_distance(p.x, p.y) < RL.MOAT_D + 1.0:
				run.append(_ring_crossing(creek[i-1], p))
			_add_creek_line(run)
			run = PackedVector2Array()
	if run.size() > 1:
		_add_creek_line(run)
	# The ring, as far as the sea on each side.
	var east := PackedVector2Array()
	var west := PackedVector2Array()
	for q in RL.moat_line():
		if RL.inland(q.x, q.y) < -1.0 or RL.moat_amount(q.x, q.y) < 0.05:
			continue
		if q.x > 0.0:
			east.append(q)
		else:
			west.append(q)
	creek_lines.append({"points": east, "width": RL.MOAT_HALF * 2.0 + 1.2, "moat": true})
	creek_lines.append({"points": west, "width": RL.MOAT_HALF * 2.0 + 1.2, "moat": true})

func _add_creek_line(points: PackedVector2Array) -> void:
	if points.size() < 2:
		return
	creek_lines.append({"points": points, "width": creek_width, "moat": false})
	for i in range(points.size() - 1):
		creek_segments.append([points[i], points[i + 1]])

## Where a creek segment meets the middle of the ring.
func _ring_crossing(a: Vector2, b: Vector2) -> Vector2:
	var lo := 0.0
	var hi := 1.0
	var a_out := RL.edge_distance(a.x, a.y) >= RL.MOAT_D
	for k in range(20):
		var mid := (lo + hi) * 0.5
		var q := a.lerp(b, mid)
		if (RL.edge_distance(q.x, q.y) >= RL.MOAT_D) == a_out:
			lo = mid
		else:
			hi = mid
	return a.lerp(b, (lo + hi) * 0.5)

func _materials() -> void:
	ground_material = load("res://assets/textures/terrain/village_ground.tres").duplicate()
	ground_material.set_shader_parameter("detailed", true)
	if ResourceLoader.exists(MASKS):
		ground_material.set_shader_parameter("masks", load(MASKS))
		ground_material.set_shader_parameter("masks2", load(MASKS2))
		ground_material.set_shader_parameter("mask_area", Vector4(MASK_AREA.position.x, MASK_AREA.position.y, MASK_AREA.size.x, MASK_AREA.size.y))
	for i in range(1,4):
		var material=ground_material.duplicate()
		var origin:Vector2=Sites.ORIGINS[i]
		material.set_shader_parameter("port",Vector3(origin.x,origin.y,Sites.SIGNS[i]))
		var field=VL.rect_world(VL.cultivated(4).grow(.9))
		material.set_shader_parameter("field_rect",Vector4(field.position.x,field.position.y,field.end.x,field.end.y))
		port_materials[i]=material
	stone_material = load("res://assets/textures/terrain/village_ground.tres").duplicate()
	stone_material.set_shader_parameter("stone", true)
	foliage_material = load("res://assets/models/village/foliage.tres")
	grass_material = foliage_material.duplicate()
	grass_material.set_shader_parameter("ground_cover", true)

# ---------------------------------------------------------------- heights

## x: distance to Spring Creek, y: its surface height there.
func _creek_info(x: float, z: float) -> Vector2:
	var best := 10000.0
	var surface := RL.SEA
	var p := Vector2(x, z)
	for id in creek_grid.get(Vector2i(floori(x / 32), floori(z / 32)), []):
		var a: Vector2 = creek_segments[id][0]
		var b: Vector2 = creek_segments[id][1]
		var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), .001), 0, 1)
		var q := a.lerp(b, t)
		var d := p.distance_to(q)
		if d < best:
			best = d
			surface = _creek_surface(q)
	return Vector2(best, surface)

## Level with the ring where it meets it, climbing gently into the hills.
func _creek_surface(q: Vector2) -> float:
	return RL.SEA + maxf(RL.edge_distance(q.x, q.y) - RL.MOAT_D - 6.0, 0.0) * (0.035 if q.x > 0.0 else 0.0)

## Jungle hills: level ground round the creek, then up and up. A winding valley is left for
## the road from the north, and the hills fall away to the lagoon.
func _hills(x: float, z: float) -> float:
	var d := RL.edge_distance(x, z)
	if d < 36.0:
		return 0.0
	var rise := smoothstep(42.0, 135.0, d)
	var ridge := 1.0 - sqrt(pow(_ridge_noise.get_noise_2d(x, z), 2.0) + .006) * 2.0
	var n := _hill_noise.get_noise_2d(x, z)
	var h := rise * (14.0 + 34.0 * ridge * ridge + 16.0 * n)
	h += smoothstep(36.0, 60.0, d) * (1.1 + 2.2 * _hill_noise.get_noise_2d(x * 3.1 + 40.0, z * 3.1))
	if z < -60.0:
		var lane := absf(Pass.offset(Vector2(x, z))) if z > Pass.NORTH else absf(x)
		h *= smoothstep(9.0, 54.0, lane) if z < Pass.RIM else lerpf(1.0, smoothstep(9.0, 54.0, lane), smoothstep(-60.0, Pass.RIM, z))
	h *= smoothstep(2.0, 62.0, RL.inland(x, z))
	h *= smoothstep(5.0, 44.0, _creek_info(x, z).x)
	return maxf(h, 0.0)

# The three port meshes sample the same local metre grid. Keep it only
# during terrain creation, never cache arbitrary gameplay coordinates.
var _building_ports=false
var _port_heights={}
func ground_height(x: float, z: float) -> float:
	if creek.is_empty() and not built:
		_load_geography()
	var i=Sites.site(x,z)
	if i:
		var q=Sites.home_point(i,x,z)
		var blend=Sites.weight(q)
		var clone:float
		if _building_ports:
			if not _port_heights.has(q):_port_heights[q]=base_height(q.x,q.y)
			clone=_port_heights[q]
		else:clone=base_height(q.x,q.y)
		if blend>=1.:return clone
		return lerpf(base_height(x,z),clone,blend)
	return base_height(x,z)

func base_height(x:float,z:float)->float:
	var p=Vector2(x,z)
	var h=14. if absf(x)>380. or z< -820. else original_height(x,z)
	h=Island.height(p,h)
	if _pads.is_empty():return h
	var key:=Vector2i(floori(x/32.),floori(z/32.))
	if _pads.has(key):
		var pad:Vector3=_pads[key]
		h=lerpf(pad.z,h,smoothstep(10.,23.,p.distance_to(Vector2(pad.x,pad.y))))
	return h

func original_height(x:float,z:float)->float:
	var h := Pass.earthworks(x, z, RL.hill_height(x, z) + _hills(x, z) + Pass.rise(x, z))
	h = RL.carve_coast(x, z, h)
	var water := _creek_info(x, z)
	if water.x < 15.0:
		var carved := h
		carved = lerpf(water.y + .7, carved, smoothstep(5.0, 15.0, water.x))
		carved = lerpf(water.y - .6, carved, smoothstep(.6, creek_width * .5 + 1.65, water.x))
		# Spring Creek's banks never cut into the plot's hill; it joins the ring instead.
		h = lerpf(h, minf(h, carved), smoothstep(RL.MOAT_D - 3.0, RL.MOAT_D + 2.0, RL.edge_distance(x, z)))
	h = maxf(RL.carve_moat(x, z, h), Pass.road_bank(x, z))
	var road := RL.road_amount(x, z)
	if road > 0.0:
		var y := z - RL.CENTER.y
		h = lerpf(h, RL.road_height(y), road * (1.0 - smoothstep(118.0, 122.5, y)))
	if x>49. and x<182. and z>39. and z<74.:
		var edge:=maxf(absf(x-115.)-59.,absf(z-56.)-10.)
		h=lerpf(1.15,h,smoothstep(0.,7.,edge))
	if z>= -215.: return h
	return North.height(x,z,h)

## True near water: sea, creek or the ring, within `margin` of the water's edge.
func near_river(x: float,z: float,margin: float) -> bool:
	if Island.river_distance(Vector2(x,z))<Island.HALF_WIDTH+margin:return true
	if RL.in_sea(x,z): return false
	return _creek_info(x,z).x <= creek_width*.5+margin or (RL.moat_amount(x,z)>.5 and absf(RL.edge_distance(x,z)-RL.MOAT_D)<=RL.MOAT_HALF+margin)

func near_water(x: float, z: float, margin: float) -> bool:
	if Island.river_distance(Vector2(x,z))<Island.HALF_WIDTH+margin:return true
	var i=Sites.site(x,z)
	if i:
		var q=Sites.home_point(i,x,z)
		if Sites.weight(q)>.9:return near_water(q.x,q.y,margin)
		if ground_height(x,z)<RL.SEA+.15:return true
	if RL.inland(x, z) < margin:
		return true
	if _creek_info(x, z).x < creek_width * 0.5 + margin:
		return true
	return RL.moat_amount(x, z) > 0.5 and absf(RL.edge_distance(x, z) - RL.MOAT_D) < RL.MOAT_HALF + margin

## How deep the water is here (0 on dry ground). Everyone wades slower.
func water_depth(x: float, z: float) -> float:
	var i=Sites.site(x,z)
	if i:return maxf(0.,RL.SEA-ground_height(x,z))
	if Island.river_distance(Vector2(x,z))<Island.HALF_WIDTH+3.:
		return maxf(0.,Island.river_y(z)-ground_height(x,z))
	var surface := 1000.0
	if RL.in_moat(x, z) or RL.in_sea(x, z):
		surface = RL.SEA
	else:
		var info := _creek_info(x, z)
		if info.x < creek_width * 0.5:
			surface = info.y
	if surface > 999.0:
		return 0.0
	return maxf(surface - ground_height(x, z), 0.0)

func wading_at(feet:Vector3) -> bool:
	var depth:=water_depth(feet.x,feet.z)
	return depth > .25 and ground_height(feet.x,feet.z)+depth > feet.y+.25

# ---------------------------------------------------------------- paths

## Worn red-earth paths in hilltop-local x/z: half width, then the points they pass through.
## North of the village the road follows ranch_pass.gd, south of the gate RL.road_x. These
## are painted into MASKS; rebake (tools_dev/bake_masks.gd) after a change.
const TRACKS := [
	[1.9, Vector2(0, 0), Vector2(.9, 5), Vector2(1.7, 10), Vector2(1.7, 15), Vector2(.8, 20), Vector2(0, 26)],
	[2.2, Vector2(-14, 38), Vector2(-9.5, 41.5), Vector2(-4, 47), Vector2(-.6, 52), Vector2(1, 58), Vector2(1, 68), Vector2(1, 81)],
	[1.1, Vector2(-19.3, -11.8), Vector2(-19.8, -7), Vector2(-19.2, -1), Vector2(-19.8, 6), Vector2(-19.3, 13), Vector2(-18.6, 20), Vector2(-16.8, 25.6), Vector2(-12.4, 29.6), Vector2(-7, 31.6)],
	[.75, Vector2(-18, 24.4), Vector2(-21.2, 24)], [.75, Vector2(-19.6, 9.4), Vector2(-21.4, 10.4)], [.75, Vector2(-19.4, -3.6), Vector2(-21.2, -4.2)],
	[.9, Vector2(-10.4, 16.4), Vector2(-6.6, 18.2), Vector2(-2.8, 18), Vector2(.8, 19.4)],
	[.85, Vector2(-10.4, 1.8), Vector2(-6.6, 1.5), Vector2(-3, 3.4), Vector2(.8, 5)],
	[1.7, Vector2(-19.2, 37), Vector2(-14, 38)], [1.6, Vector2(-14, 38), Vector2(-9.6, 35.2), Vector2(-7, 33.4)],
	[1.3, Vector2(-8, 43), Vector2(-11, 47.6), Vector2(-11.8, 53)],
	[1.7, Vector2(3.6, 39), Vector2(8.4, 43), Vector2(13.2, 46), Vector2(14, 51)],
	[1.6, Vector2(12.4, 46.8), Vector2(7, 49.2), Vector2(3, 53), Vector2(1.2, 58)],
	[1.5, Vector2(-5, 38), Vector2(-5.8, 44.6)],
	[.7, Vector2(-19.3, -11.8), Vector2(-14, -13), Vector2(-7, -12.2), Vector2(0, -13)],
	[.8, Vector2(1.6, 12), Vector2(4.4, 12.4)], [.75, Vector2(1.2, 21.2), Vector2(9, 21.2), Vector2(17, 22.2), Vector2(24.6, 24.2)],
	[.9, Vector2(-14, 41.4), Vector2(-16.4, 44.6)],
]
const PLAZA_R := 8.6

## House (with porch), barn and the plaza (local rects). The mini map draws the first two.
const FOOTPRINTS := [Rect2(-18.5, 52.5, 13, 12), Rect2(7.5, 51.5, 13, 17), Rect2(-8, 24, 16, 16)]

## Distance to the nearest path, as if every path were 1.7 m to each side. The edges
## wander, as edges do that nobody drew.
func _track_distance(p: Vector2) -> float:
	var wander := _hill_noise.get_noise_2d(p.x * 24.0, p.y * 24.0)
	if p.y <= Pass.CREST and p.y >= Pass.NORTH:
		return maxf(absf(Pass.offset(p)) + wander * .7, 0.0)
	var q := p - RL.CENTER + Vector2(wander, _hill_noise.get_noise_2d(p.y * 24.0, p.x * 24.0 + 300.0)) * .9
	var best := maxf(q.distance_to(VL.PLAZA) - PLAZA_R + 1.7, 0.0)
	best = minf(best, maxf(q.distance_to(VL.CART_YARD) - 4.3 + 1.7, 0.0))
	if q.y > 80.0:
		best = minf(best, maxf(absf(q.x - RL.road_x(q.y)) - 2.5, q.y - 121.0) + 1.7)
	for line in TRACKS:
		var half: float = line[0]
		for i in range(1, line.size() - 1):
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			if q.x < minf(a.x, b.x) - 9.0 or q.x > maxf(a.x, b.x) + 9.0 or q.y < minf(a.y, b.y) - 9.0 or q.y > maxf(a.y, b.y) + 9.0:
				continue
			var t := clampf((q - a).dot(b - a) / (b - a).length_squared(), 0, 1)
			best = minf(best, q.distance_to(a.lerp(b, t)) - half + 1.7)
	return maxf(best, 0.0)

func _in_building_footprint(p: Vector2, padding := 0.0) -> bool:
	var local := RL.to_local(p.x, p.y)
	for rect in FOOTPRINTS:
		if (rect as Rect2).grow(padding).has_point(local):
			return true
	for hut in VL.HUTS:
		# x and y apart: `<` on vectors only looks at x first.
		if absf(local.x - hut.x) < 3.3 + padding and absf(local.y - hut.y) < 3.3 + padding:
			return true
	for rect in VL.SOLID_PLOTS:
		if (rect as Rect2).grow(padding).has_point(local):
			return true
	return VL.FIELD.grow(padding * 0.5).has_point(local)

## Keep the curved road from the north open between the rocks.
func _in_approach(p: Vector2, margin := 0.0) -> bool:
	return p.y < Pass.CREST + 2.0 and p.y > Pass.NORTH and absf(Pass.offset(p)) < 3.5 + margin

# ---------------------------------------------------------------- ground mesh

var ground_lod=preload("res://scripts/world/island_lod.gd").new()
func _build_ground() -> void:
	add_child(ground_lod)
	for cz in range(ceili(REGION.size.y / CHUNK)):
		for cx in range(ceili(REGION.size.x / CHUNK)):
			var origin := REGION.position + Vector2(cx * CHUNK, cz * CHUNK)
			var centre := origin + Vector2.ONE * CHUNK * .5
			# Retain the full village, coast and a backdrop beyond the playable perimeter.
			if local_only and centre.length_squared()>480.*480.: continue
			var fine := absf(centre.x) < 100. and centre.y < 150.
			if centre.y < -220.: fine = centre.y > -604. and absf(centre.x-North.lane(centre.y)) < 108.
			for i in range(1,4):
				var offset:Vector2=centre-Sites.ORIGINS[i]
				if absf(offset.x)<98. and absf(offset.y)<170.:fine=true
			var res=64 if fine else 16
			if not fine:
				if absf(centre.x-Island.river_x(centre.y))<82. and centre.y>=Island.SOURCE-40 and centre.y<Island.MOUTH:res=32
				for mine in Island.MINES:
					if centre.distance_to(mine)<75:res=64
				if res==16 and sensitive(centre,65.):res=32
			_build_ground_chunk(origin,res)
	ground_lod.finish(ground_material)

# The standalone map normally stops at the home perimeter. Only load
# missing heightfields around the scouted square for the duration of a visit.
func visit_ground(at:Vector2,host:Node3D) -> void:
	var center=((at-REGION.position)/CHUNK).floor()*CHUNK+REGION.position
	for z in range(-5,6):
		for x in range(-5,6):
			var origin=center+Vector2(x,z)*CHUNK
			var mid=origin+Vector2.ONE*CHUNK*.5
			if not REGION.has_point(mid) or mid.length_squared()<=480.*480.: continue
			var distance=mid.distance_to(at)
			_build_ground_chunk(origin,32 if distance<150. else 8,host)

func _build_ground_chunk(origin: Vector2, resolution: int,host:Node3D=null) -> void:
	var spacing := CHUNK / resolution
	# The region's outermost chunks hang a deep skirt behind the backdrop.
	var outer := origin.x <= REGION.position.x or origin.y <= REGION.position.y or origin.x + CHUNK >= REGION.end.x or origin.y + CHUNK >= REGION.end.y
	var drop := 14.0 if outer else 2.5
	var side := resolution + 3   # one ring extra: normals come from it, and it folds down as a skirt
	var h := PackedFloat32Array()
	h.resize(side * side)
	for iz in range(side):
		for ix in range(side):
			h[iz * side + ix] = ground_height(origin.x + (ix - 1) * spacing, origin.y + (iz - 1) * spacing)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var track_uv := PackedVector2Array()
	for iz in range(side):
		for ix in range(side):
			# The skirt's vertices sit on the chunk's edge, 2.5 m down, to hide cracks.
			var cx := clampi(ix, 1, side - 2)
			var cz := clampi(iz, 1, side - 2)
			var skirt := cx != ix or cz != iz
			var y := h[cz * side + cx]
			vertices.append(Vector3((cx - 1) * spacing, y - (drop if skirt else 0.0), (cz - 1) * spacing))
			normals.append(Vector3(h[cz * side + cx - 1] - h[cz * side + cx + 1], 2.0 * spacing, h[(cz - 1) * side + cx] - h[(cz + 1) * side + cx]).normalized())
			var at := Vector2(origin.x + (cx - 1) * spacing, origin.y + (cz - 1) * spacing)
			var copy=Sites.site(at.x,at.y)
			if copy:
				var source=Sites.home_point(copy,at.x,at.y)
				var amount=Sites.weight(source)
				if amount>0.:at=source
			colors.append(_ground_kind(at,y))
			# Signed distances interpolate across the centre of each wheel track.
			var along:=Pass.offset(at)
			var across:=30.
			if at.y < -174.:
				if at.y < -218.: along=at.x-North.lane(at.y)
				if absf(at.x)>160.: along=absf(at.x)-North.flank(at.y,1.).x
				var row:=at.y-North.branch(at.x,0.).y
				across=row-(-300. if row> -342.5 else (-385. if row> -450.5 else -516.))
			var route=North.arterial(at)
			if absf(route.x)<absf(along) or absf(at.x)>490. or at.y< -735.:along=route.x
			if absf(route.y)<absf(across) or absf(at.x)>490. or at.y< -735.:across=route.y
			track_uv.append(Vector2(along,across))
	for iz in range(side - 1):
		for ix in range(side - 1):
			var id := iz * side + ix
			indices.append_array(PackedInt32Array([id, id + 1, id + side, id + 1, id + side + 1, id + side]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = track_uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var visual := MeshInstance3D.new()
	visual.name = "RanchGround_%s_%s" % [origin.x, origin.y]
	visual.mesh = mesh
	visual.material_override = ground_material
	var mid=origin+Vector2.ONE*CHUNK*.5
	for i in range(1,4):
		var off:Vector2=mid-Sites.ORIGINS[i]
		if absf(off.x)<100. and absf(off.y)<190.:visual.material_override=port_materials[i]
	visual.position = Vector3(origin.x, 0, origin.y)
	if resolution < 64:
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var parent=host if host else self
	parent.add_child(visual)
	if not host: ground_lod.record(visual,origin,resolution,arrays,REGION.position)
	var data := PackedFloat32Array()
	for iz in range(1, side - 1):
		data.append_array(h.slice(iz * side + 1, iz * side + side - 1))
	var body := StaticBody3D.new()
	body.name = "Heightfield_%s_%s" % [origin.x, origin.y]
	var collision := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = resolution + 1
	shape.map_depth = resolution + 1
	shape.map_data = data
	collision.shape = shape
	collision.scale = Vector3(spacing, 1, spacing)
	body.position = Vector3(origin.x + CHUNK * .5, 0, origin.y + CHUNK * .5)
	body.add_child(collision)
	parent.add_child(body)

## What the ground is made of, for the shader. r: wet, g: sand, b: jungle floor, a: bare earth.
func _ground_kind(p: Vector2, h: float) -> Color:
	if (absf(p.x)>380. or p.y< -730.) and p.y<130.:
		var river=Island.river_distance(p)
		var bank=1.-smoothstep(6.,13.,river)
		return Color(bank*.8,bank*.7,smoothstep(15.,55.,h)*.75+.18,0.)
	var wet := 0.0
	var sand := 0.0
	var s := RL.inland(p.x, p.y)
	if s < 26.0:
		sand = 1.0 - smoothstep(8.5, 17.0, s + 2.0 * sin(p.x * 0.31) + 1.4 * sin(p.x * 0.13 + p.y * 0.2))
		wet = 1.0 - smoothstep(0.02, 0.34, h - RL.SEA)
	var edge := RL.edge_distance(p.x, p.y)
	if h < 3.0 and s > 4.0 and near_water(p.x, p.y, 3.2):
		var c := _creek_info(p.x, p.y)
		var surface := c.y if c.x < 8.0 else RL.SEA
		wet = maxf(wet, 1.0 - smoothstep(-.05, .5, h - surface))
		sand = maxf(sand, lerpf(0.55, .12, smoothstep(14.0, 40.0, s)) * (1.0 - smoothstep(0.1, .7, h - surface)))
	var track := _track_distance(p) if edge < RL.RAMP + 90.0 else 99.0
	if p.y < -218.: track = North.track(p)
	if p.y < -174.: track=minf(track,North.paths(p)*1.25)
	var bare := 1.0 - smoothstep(1.3, 3.6, track)
	# Grass creeps in along the open road; the jungle floor starts raggedly beside it.
	var litter := smoothstep(2.0, 12.0, edge) * smoothstep(2.6, 6.5, track + 1.6 * sin(p.x * .7 + p.y * .4) + 1.1 * sin(p.y * .9 - p.x * .3))
	if p.y < -218.: litter *= smoothstep(30.,48.,p.distance_to(North.CENTER))
	return Color(wet, sand, litter * (1.0 - sand), bare)

# ---------------------------------------------------------------- stones

func _rock(batches: Array, xf: Transform3D, tall: bool, solid: bool) -> void:
	var index := absi(hash(xf.origin)) % 3 + (3 if tall else 0)
	batches[index].append(xf)
	if not solid:
		return
	var mesh: ArrayMesh = BOULDERS[index]
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shape := ConvexPolygonShape3D.new()
	shape.points = Transform3D(xf.basis, Vector3.ZERO) * points
	var body := StaticBody3D.new()
	body.name = "BigRock" if tall else "Boulder"
	body.set_meta("impact_surface", "stone")
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.position = xf.origin
	body.add_child(collider)
	add_child(body)

# Short fans of broken limestone and ferns at the toe of the earthworks.
# No bodies, and nothing on the ramp, shooting platform or wagon track.
func _bank_details(batches: Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 6203
	var fronds := []
	for bank in Pass.BANKS:
		var center := RL.to_world(bank[0])
		for i in 24:
			var dir := Vector2.from_angle(i*TAU/24. + r.randf_range(-.09,.09))
			if dir.dot(bank[3]) > .46 or r.randf() < .32: continue
			var radius: float = bank[2]+bank[1]/1.9
			var p := center+dir*(radius+r.randf_range(-.38,.15))
			if absf(Pass.offset(p)) < 2.6: continue
			var h := ground_height(p.x,p.y)
			if h > RL.HILL+bank[1]-.65: continue
			var width := r.randf_range(.28,.62)
			var turn := Basis(Vector3.UP,-dir.angle())
			var slab := turn.scaled_local(Vector3(width*.81,width*.67,width*1.48))
			batches[i%3].append(Transform3D(slab,Vector3(p.x,h-.12,p.y)))
			for j in 4:
				var q := p+dir*r.randf_range(.34,1.28)+dir.orthogonal()*r.randf_range(-.55,.55)
				if absf(Pass.offset(q)) < 2.55: continue
				var at := Vector3(q.x,ground_height(q.x,q.y)-.05,q.y)
				var size := r.randf_range(.08,.24)
				var rot := Basis(Vector3.UP,r.randf()*TAU)
				if j==0:
					fronds.append(Transform3D(rot.scaled(Vector3.ONE*(.50+size)),at))
				else:
					batches[j%3].append(Transform3D(rot.scaled(Vector3(1.,.8,1.4)*size),at))
	if not fronds.is_empty():
		var fern = preload("res://assets/models/nature/plants/fern_1.res")
		var plants := _make_multimesh("BankFerns",fern,foliage_material,fronds,0,72)
		plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Mossy volcanic boulders: the cover along the road from the north, some in the jungle,
## some half in the creek and along the headland shores.
func _build_stones() -> void:
	var batches: Array = [[], [], [], [], [], []]
	Pass.stones(self, batches)
	_bank_details(batches)
	var r := RandomNumberGenerator.new()
	r.seed = 190047
	var place := func(p: Vector2, size: float, solid: bool) -> void:
		if Sites.reserved(p) or sensitive(p,23.) or Rect2(50,43,130,36).has_point(p):return
		var tall := r.randf() < .3 and size > 1.2
		var basis := Basis.from_euler(Vector3(r.randf_range(-.2, .2), r.randf() * TAU, r.randf_range(-.2, .2))) \
			.scaled(Vector3(size * r.randf_range(1., 1.3), size * (r.randf_range(.9, 1.2) if tall else r.randf_range(.55, .8)), size * r.randf_range(.8, 1.1)))
		_rock(batches, Transform3D(basis, Vector3(p.x, ground_height(p.x, p.y) + size * .2, p.y)), tall, solid)
		if solid:
			obstacles.append([p, size * 1.1, true])
	for i in range(170):
		var p := RL.CENTER + Vector2(r.randf_range(-120, 120), r.randf_range(-165, 85))
		var edge := RL.edge_distance(p.x, p.y)
		if edge < RL.MOAT_D + 6.0 or near_water(p.x, p.y, 2.5) or _in_approach(p, 6.0) or _track_distance(p) < 8.0:
			continue
		for k in range(r.randi_range(1, 3)):
			place.call(p + Vector2(r.randfn(0, 1.4), r.randfn(0, 1.4)) * float(k), r.randf_range(.7, 2.0) / (1.0 + k * .7), true)
	for i in 1250:
		var p:=Vector2(r.randf_range(-1150,1150),r.randf_range(-1820,168))
		if clearing_distance(p)<14. or North.reserved(p) or North.paths(p)<5 or North.track(p)<12 or North.LOT.grow(12).has_point(p) or near_water(p.x,p.y,3.): continue
		place.call(p,r.randf_range(1.1,2.5),true)
	# Rocky shore at the headlands and a few stones at the creek mouths.
	for i in range(260):
		var x := r.randf_range(70.0, 225.0) * (1.0 if i % 2 else -1.0)
		var p := RL.to_world(Vector2(x, RL.shore_z(x) + r.randf_range(-4.0, 2.5)))
		if absf(x) < 92.0 and r.randf() < .75:
			continue
		place.call(p, r.randf_range(.5, 2.6), false)
	for line in creek_lines:
		var pts: PackedVector2Array = line["points"]
		var half: float = float(line["width"]) * .5
		for i in range(0, pts.size() - 1):
			for k in range(2 if line["moat"] else 5):
				var dir := (pts[i + 1] - pts[i]).normalized()
				var p := pts[i].lerp(pts[i + 1], r.randf()) + Vector2(-dir.y, dir.x) * (half + r.randfn(-.3, .55)) * (1.0 if r.randf() < .5 else -1.0)
				if RL.bridge(p.x, p.y) > 0.2 and RL.edge_distance(p.x, p.y) < 60.0:
					continue
				var size := r.randf_range(.1, .3) if k else r.randf_range(.2, .62)
				place.call(p, size, false)
	for line in TRACKS:
		for i in range(1, line.size() - 1):
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var d := (b - a).normalized()
			for k in int(a.distance_to(b) * 5.0):
				var q := a.lerp(b, r.randf()) + Vector2(-d.y, d.x) * (float(line[0]) + absf(r.randfn(.12, .42))) * (1.0 if r.randf() < .5 else -1.0)
				if q.distance_to(VL.PLAZA) > 9.6 and not _in_building_footprint(RL.to_world(q), .2) and not VL.FIELD.has_point(q):
					var p := RL.to_world(q)
					if _track_distance(p) > 1.3:
						place.call(p, r.randf_range(.035, .13), false)
	for k in 620:
		var z := r.randf_range(-212.0, Pass.CREST) if k % 3 else r.randf_range(62.0, 100.0)
		var side := (1.0 if r.randf() < .5 else -1.0) * (absf(r.randfn(0.0, .5)) + (1.7 if z < 0.0 else 3.0))
		var p := Vector2((Pass.x_at(z) if z < 0.0 else RL.road_x(z - RL.CENTER.y)) + side, z)
		if not near_water(p.x, p.y, .5):
			place.call(p, r.randf_range(.04, .17), false)
	for i in range(BOULDERS.size()):
		var cells := {}
		for xf: Transform3D in batches[i]:
			var small := xf.basis.x.length() < .42
			var key := [small, floori(xf.origin.x / 72.), floori(xf.origin.z / 72.)]
			if not cells.has(key):
				cells[key] = []
			cells[key].append(xf)
		for key in cells:
			if key[0]:
				var chips := _make_multimesh("Chips_%d" % i, BOULDERS[i], stone_material, cells[key], 0, 60)
				chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				_make_multimesh("Boulders_%d_%s_%s" % [i, key[1], key[2]], WORN[i], stone_material, cells[key], 0, 110)
				var far := _make_multimesh("FarBoulders_%d_%s_%s" % [i, key[1], key[2]], BOULDERS[i], stone_material, cells[key], 110, 500)
				far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------- helpers

func _make_multimesh(label: String, mesh: Mesh, material: Material, transforms: Array, begin: float = 0, end: float = 0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var centre := Vector3.ZERO
	for transform in transforms:
		centre += transform.origin
	if not transforms.is_empty():
		centre /= float(transforms.size())
	for i in range(transforms.size()):
		var local: Transform3D = transforms[i]
		local.origin -= centre
		mm.set_instance_transform(i, local)
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.position = centre
	node.material_override = material
	node.visibility_range_begin = begin
	node.visibility_range_end = end
	node.visibility_range_begin_margin = 5
	node.visibility_range_end_margin = 5
	add_child(node)
	return node

func _solid_cylinder(at: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.set_meta("impact_surface", "wood")
	var collider := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	collider.shape = cyl
	body.position = at + Vector3(0, height * .5, 0)
	body.add_child(collider)
	add_child(body)
