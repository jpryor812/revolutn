extends SceneTree
## Stone: the material, the Stone Wall piece, and the rock piles you scrap for it.

const Catalog = preload("res://scripts/build/piece_catalog.gd")
const RockPiles = preload("res://scripts/build/rock_piles.gd")
const InventoryScript = preload("res://scripts/core/inventory.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")

class FlatTerrain extends Node:
	var creek := PackedVector2Array([Vector2(-60, -20), Vector2(0, -15), Vector2(60, -25)])
	func ground_height(_x: float, _z: float) -> float:
		return 2.0

var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var inv = InventoryScript.new()
	inv.reset()
	check(inv.MATERIALS.has("stone"), "stone is a material (from the spreadsheet)")
	check(inv.count("stone") == 0, "a new run starts with no stone (scavenge the well)")
	inv.free()

	var def := Catalog.get_def("stone_wall")
	check(not def.is_empty(), "Stone Wall is a build piece")
	check(def.get("cost", {}).get("stone", 0) == 6, "Stone Wall costs 6 stone")
	check(def.get("category", "") == "Defense", "Stone Wall is in Defense")
	var holder := Node3D.new()
	root.add_child(holder)
	var meshes := Catalog.build_meshes(holder, def)
	check(Catalog.model_for("stone_wall") != null, "Stone Wall uses the Meshy stone model")
	check(holder.get_child_count() == 3, "the 0.4 m stone course is stacked three high to fill 1.2 m")
	check(meshes.size() >= 3, "the stone wall has meshes to highlight")

	var world := Node3D.new()
	root.add_child(world)
	var terrain := FlatTerrain.new()
	world.add_child(terrain)
	var piles := RockPiles.spawn(world, terrain, Vector3(0, 0, -20), null, Vector3(0, 0, -20))
	check(piles.size() == RockPiles.COUNT, "%d rock piles spawn around the ranch (got %d)" % [RockPiles.COUNT, piles.size()])
	var all_stone := true
	var on_ground := true
	var inside := true
	var spaced := true
	var near_spawn := false
	for id in piles:
		var p = piles[id]
		var s: int = p.scrap_yield().get("stone", 0)
		all_stone = all_stone and s >= RockPiles.STONE_MIN and s <= RockPiles.STONE_MAX
		on_ground = on_ground and absf(p.global_position.y - 2.0) < 0.01
		var edge := RL.edge_distance(p.global_position.x, p.global_position.z)
		inside = inside and edge >= RockPiles.NEAR and edge <= RockPiles.FAR
		near_spawn = near_spawn or Vector2(p.global_position.x, p.global_position.z + 20.0).length() < RockPiles.CLEAR_OF_BUILDINGS
		for other in piles:
			if other != id and p.global_position.distance_to(piles[other].global_position) < 9.0:
				spaced = false
	check(all_stone, "each pile scraps for 3-5 stone")
	check(on_ground, "piles sit on the ground")
	check(inside, "piles are on the plain just past the creek ring")
	check(spaced, "piles are at least 9 m apart")
	check(not near_spawn, "no pile right where you spawn")
	var again := RockPiles.spawn(world, terrain, Vector3(0, 0, -20), null, Vector3(0, 0, -20))
	var same := again.size() == piles.size()
	for id in piles:
		same = same and again.has(id) and again[id].global_position.is_equal_approx(piles[id].global_position)
	check(same, "the same piles (same names and places) every run, so saves remember scrapped ones")

	print("STONE TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
