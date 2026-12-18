extends SceneTree
## Save/load round trip for the build grid, without the full game scene.
## Run: Godot --headless --path . -s res://tests/test_save.gd

const GridScript := preload("res://scripts/build/build_grid.gd")
const BuildableScript := preload("res://scripts/build/buildable.gd")
const Catalog := preload("res://scripts/build/piece_catalog.gd")
const SaveGame := preload("res://scripts/core/save_game.gd")
const PATH := "user://test_saves/roundtrip.json"

var failures := 0
var grid

func _init() -> void:
	grid = GridScript.new()
	for e in [Vector4i(0, 0, 0, 0), Vector4i(0, 1, 0, 0), Vector4i(0, 0, 0, 1)]:
		_spawn("wood_wall", "edge", e, 0)
	_spawn("metal_roof", "cell", Vector3i(0, 0, 1), 0)
	_spawn("bed", "furniture", Vector3i(0, 0, 0), 3)
	grid.scrapped_world["Prop_Car_Rusted_01"] = true
	grid.recompute_shelter()
	var before: Dictionary = grid.stats()
	var inventory := {"wood": 17, "scrap_metal": 5}

	var data := SaveGame.capture(grid, inventory, Vector3(1, 2, 3))
	_check("write succeeds", SaveGame.write(data, PATH) == OK)
	var loaded := SaveGame.read(PATH)
	_check("read returns data", not loaded.is_empty())

	SaveGame.clear(grid)
	_check("clear empties the grid", grid.all_pieces().is_empty() and grid.scrapped_world.is_empty())

	loaded["pieces"].append({"id": "no_such_piece", "slot": "edge", "key": [9, 9, 0, 0], "rot": 0})
	var warnings := SaveGame.restore(loaded, grid, _spawn)
	_check("unknown piece id gives one warning", warnings.size() == 1)
	_check("piece count restored", grid.all_pieces().size() == 5)
	_check("shelter restored", grid.stats() == before and grid.stats().beds_sheltered == 1)
	_check("furniture rotation restored", grid.furniture[Vector3i(0, 0, 0)].rotation_steps == 3)
	_check("scrapped world objects restored", grid.scrapped_world.has("Prop_Car_Rusted_01"))
	_check("inventory restored", SaveGame.inventory_from(loaded) == inventory)
	_check("player position restored", SaveGame.player_position_from(loaded) == Vector3(1, 2, 3))

	var bad := FileAccess.open("user://test_saves/bad.json", FileAccess.WRITE)
	bad.store_string("{\"version\": 99}")
	bad.close()
	_check("future save version is rejected", SaveGame.read("user://test_saves/bad.json").is_empty())

	DirAccess.remove_absolute(PATH)
	DirAccess.remove_absolute("user://test_saves/bad.json")
	SaveGame.clear(grid)
	grid.free()
	print("SAVE TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _spawn(id: String, slot: String, key, rotation: int) -> Object:
	var def := Catalog.get_def(id)
	if def.is_empty():
		return null
	var piece := BuildableScript.new()
	piece.setup(def)
	piece.slot = slot
	piece.key = key
	piece.level = key.z
	piece.rotation_steps = rotation
	grid.register(piece)
	return piece

func _check(label: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		failures += 1
