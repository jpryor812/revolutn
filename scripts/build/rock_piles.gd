extends RefCounted
## Rock piles on the plain round the ranch's hill, outside the creek: scrap them (build
## mode, select + scrap) for stone. Getting them means leaving the hill. The caved-in
## well on the hilltop is the main early stone. They're world objects, so a scrapped pile
## stays gone in saves (by its world_id).

const BuildableScript := preload("res://scripts/build/buildable.gd")
const Catalog := preload("res://scripts/build/piece_catalog.gd")
const RL := preload("res://scripts/world/ranch_layout.gd")

const COUNT := 8
const CREEK_SHARE := 0.4       # this fraction sit along Spring Creek
const STONE_MIN := 3
const STONE_MAX := 5
const NEAR := RL.MOAT_D + 5.0  # past the creek ring...
const FAR := RL.MOAT_D + 55.0  # ...but within a short walk of it
const CLEAR_OF_BUILDINGS := 14.0

static var _mats: Array = []

## Builds the piles under `parent`. Returns {world_id: body}.
static func spawn(parent: Node3D, terrain: Node, origin: Vector3, buildings: Node3D, avoid: Vector3) -> Dictionary:
	var out := {}
	if terrain == null or not terrain.has_method("ground_height"):
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = 1900   # same piles every run, so saves can name them
	var blocked: Array = [avoid]
	if buildings:
		for child in buildings.get_children():
			if child is Node3D:
				blocked.append((child as Node3D).global_position)
	var creek: PackedVector2Array = terrain.get("creek") if terrain.get("creek") != null else PackedVector2Array()
	var creek_here: Array = []
	for p in creek:
		var d := RL.edge_distance(p.x, p.y)
		if d >= NEAR and d <= FAR:
			creek_here.append(p)
	var made := 0
	var tries := 0
	while made < COUNT and tries < COUNT * 40:
		tries += 1
		var spot: Vector2
		if creek_here.size() >= 2 and rng.randf() < CREEK_SHARE:
			var i := rng.randi() % (creek_here.size() - 1)
			var c: Vector2 = (creek_here[i] as Vector2).lerp(creek_here[i + 1], rng.randf())
			var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.5, 7.0)
			spot = c + off
		else:
			spot = RL.CENTER + Vector2(rng.randf_range(-RL.HALF.x - FAR, RL.HALF.x + FAR), rng.randf_range(-RL.HALF.y - FAR, RL.HALF.y + FAR))
		var edge := RL.edge_distance(spot.x, spot.y)
		if edge < NEAR or edge > FAR or RL.bridge(spot.x, spot.y) > 0.0:
			continue
		# Not in the creek or the lagoon, and not on the road down to the dock.
		if terrain.has_method("near_water") and (terrain.near_water(spot.x, spot.y, 1.0) or RL.inland(spot.x, spot.y) < 3.0 or absf(spot.x - RL.DOCK_X) < 6.0):
			continue
		var pos := Vector3(spot.x, 0, spot.y)
		if blocked.any(func(b: Vector3): return Vector2(b.x - pos.x, b.z - pos.z).length() < CLEAR_OF_BUILDINGS):
			continue
		if out.values().any(func(o: Node3D): return Vector2(o.global_position.x - pos.x, o.global_position.z - pos.z).length() < 9.0):
			continue
		var props = terrain.get("obstacles")  # outskirt trees and boulders
		if props is Array and props.any(func(o): return spot.distance_to(o[0]) < float(o[1]) + 2.0):
			continue
		pos.y = terrain.ground_height(pos.x, pos.z)
		var id := "RockPile_%02d" % made
		var stone := rng.randi_range(STONE_MIN, STONE_MAX)
		var def := Catalog.salvage_def("Rock Pile", {"stone": stone})
		var look := _pile(rng, stone)
		look.name = id
		var body := BuildableScript.new()
		body.name = "Salvage_" + id
		parent.add_child(body)
		body.global_position = pos
		body.rotation.y = rng.randf() * TAU
		body.add_child(look)
		body.adopt(look, def)
		body.world_id = id
		out[id] = body
		made += 1
	return out

## A few lumpy low-poly rocks; bigger piles for more stone.
static func _pile(rng: RandomNumberGenerator, stone: int) -> Node3D:
	if _mats.is_empty():
		for c in [Color("8c8579"), Color("9a8f80"), Color("7a746b"), Color("a39683")]:
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.roughness = 0.95
			_mats.append(m)
	var root := Node3D.new()
	var rocks := stone + 1
	for i in rocks:
		var mesh := SphereMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 4
		var size := rng.randf_range(0.35, 0.7) * (1.25 if i == 0 else 1.0)
		mesh.radius = size * 0.5
		mesh.height = size * rng.randf_range(0.55, 0.85)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mats[rng.randi() % _mats.size()]
		var ring := 0.0 if i == 0 else rng.randf_range(0.35, 0.75)
		var a := rng.randf() * TAU
		mi.position = Vector3(cos(a) * ring, mesh.height * 0.35, sin(a) * ring)
		mi.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		mi.scale = Vector3(rng.randf_range(0.8, 1.3), 1.0, rng.randf_range(0.8, 1.3))
		root.add_child(mi)
	return root
