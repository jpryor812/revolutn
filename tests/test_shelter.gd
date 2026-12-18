extends SceneTree
## Headless checks for the build grid's shelter and support rules.
## Run: Godot --headless --path . -s res://tests/test_shelter.gd

const GridScript := preload("res://scripts/build/build_grid.gd")
const BuildableScript := preload("res://scripts/build/buildable.gd")
const Catalog := preload("res://scripts/build/piece_catalog.gd")

var failures := 0
var grid

func _init() -> void:
	_single_cell()
	_two_cell_room()
	_half_walls_do_not_count()
	_wall_splits_rooms()
	_support_and_collapse()
	_fresh()
	grid.free()
	print("SHELTER TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _fresh() -> void:
	if grid:
		for p in grid.all_pieces():
			p.free()
		grid.free()
	grid = GridScript.new()

func _put(id: String, slot: String, key) -> Object:
	var piece := BuildableScript.new()
	piece.setup(Catalog.get_def(id))
	piece.slot = slot
	piece.key = key
	piece.level = key.z
	grid.register(piece)
	return piece

func _check(label: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		failures += 1

func _single_cell() -> void:
	_fresh()
	_put("metal_roof", "cell", Vector3i(0, 0, 1))
	_put("wood_wall", "edge", Vector4i(0, 0, 0, 0))
	_put("wood_wall", "edge", Vector4i(0, 1, 0, 0))
	grid.recompute_shelter()
	_check("roof + 2 walls is not shelter", not grid.sheltered.has(Vector3i(0, 0, 0)))
	_put("wood_doorway", "edge", Vector4i(0, 0, 0, 1))
	grid.recompute_shelter()
	_check("roof + 3 walls (doorway counts) is shelter", grid.sheltered.has(Vector3i(0, 0, 0)))
	_fresh()
	for e in [Vector4i(0, 0, 0, 0), Vector4i(0, 1, 0, 0), Vector4i(0, 0, 0, 1)]:
		_put("wood_wall", "edge", e)
	grid.recompute_shelter()
	_check("3 walls without roof is not shelter", grid.sheltered.is_empty())

func _two_cell_room() -> void:
	_fresh()
	_put("metal_roof", "cell", Vector3i(0, 0, 1))
	_put("metal_roof", "cell", Vector3i(1, 0, 1))
	for e in [Vector4i(0, 0, 0, 0), Vector4i(1, 0, 0, 0), Vector4i(0, 1, 0, 0), Vector4i(2, 0, 0, 1)]:
		_put("wood_wall", "edge", e)
	grid.recompute_shelter()
	_check("2x1 room with 4 of 6 walls is not shelter", grid.sheltered.is_empty())
	_put("wood_window", "edge", Vector4i(1, 1, 0, 0))
	grid.recompute_shelter()
	_check("2x1 room with 5 of 6 walls is shelter", grid.sheltered.size() == 2 and grid.room_count == 1)

func _half_walls_do_not_count() -> void:
	_fresh()
	_put("metal_roof", "cell", Vector3i(0, 0, 1))
	_put("wood_wall", "edge", Vector4i(0, 0, 0, 0))
	_put("wood_wall", "edge", Vector4i(0, 1, 0, 0))
	_put("barricade", "edge", Vector4i(0, 0, 0, 1))
	grid.recompute_shelter()
	_check("barricade does not count as a wall", grid.sheltered.is_empty())

func _wall_splits_rooms() -> void:
	_fresh()
	# Room A at (0,0) fully walled; open shed B at (1,0) shares A's east wall.
	_put("metal_roof", "cell", Vector3i(0, 0, 1))
	_put("metal_roof", "cell", Vector3i(1, 0, 1))
	for e in [Vector4i(0, 0, 0, 0), Vector4i(0, 1, 0, 0), Vector4i(0, 0, 0, 1), Vector4i(1, 0, 0, 1)]:
		_put("wood_wall", "edge", e)
	grid.recompute_shelter()
	_check("walled room next to open shed is shelter", grid.sheltered.has(Vector3i(0, 0, 0)))
	_check("open shed is not shelter", not grid.sheltered.has(Vector3i(1, 0, 0)))

func _support_and_collapse() -> void:
	_fresh()
	_check("floating roof has no support", not grid.has_support("cell", Vector3i(0, 0, 1)))
	var wall = _put("wood_wall", "edge", Vector4i(0, 0, 0, 0))
	_check("roof on a wall is supported", grid.has_support("cell", Vector3i(0, 0, 1)))
	_put("metal_roof", "cell", Vector3i(0, 0, 1))
	_check("roof next to a roof is supported", grid.has_support("cell", Vector3i(1, 0, 1)))
	_put("metal_roof", "cell", Vector3i(1, 0, 1))
	_check("upper wall on a roof is supported", grid.has_support("edge", Vector4i(0, 0, 1, 0)))
	_put("barricade", "edge", Vector4i(5, 5, 0, 0))
	_check("barricade cannot hold a roof", not grid.has_support("cell", Vector3i(5, 5, 1)) or grid.slabs.has(Vector3i(5, 4, 1)))
	_check("everything supported while wall stands", grid.unsupported_pieces().is_empty())
	grid.unregister(wall)
	_check("removing the wall drops both roofs", grid.unsupported_pieces().size() == 2)
	wall.free()
