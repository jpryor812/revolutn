extends SceneTree
## Full-scene save/load: builds the test shelters in the real main scene, saves,
## scrambles state, loads, and checks everything came back.
## Run: Godot --headless --path . -s res://tests/test_game_save.gd

const PATH := "user://test_saves/game.json"
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var inventory = root.get_node_or_null("Inventory")
	_check("Inventory autoload present", inventory != null)
	if inventory == null:
		quit(1)
		return
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = PATH
	root.add_child(main)
	await process_frame
	main._place_test_shelters()
	inventory.set_counts({"wood": 11, "cloth": 2})
	main.survivor.global_position = Vector3(4, 0.2, 4)
	var before: Dictionary = main.build_grid.stats()
	var pieces_before: int = main.build_grid.all_pieces().size()
	main.save_settlement()

	main.load_settlement.call()  # loading over identical state must not duplicate pieces
	await process_frame
	_check("reload doesn't duplicate pieces", main.build_grid.all_pieces().size() == pieces_before)

	inventory.set_counts({"wood": 999})
	main.build_mode.spawn_by_id("wood_wall", "edge", Vector4i(-5, -5, 0, 0))
	main.survivor.global_position = Vector3(0, 0.2, 9)
	main.load_settlement()
	await process_frame
	_check("piece count matches save (%d)" % pieces_before, main.build_grid.all_pieces().size() == pieces_before)
	_check("extra wall built after save is gone", not main.build_grid.edges.has(Vector4i(-5, -5, 0, 0)))
	_check("shelter stats match", main.build_grid.stats() == before)
	_check("inventory restored", inventory.count("wood") == 11 and inventory.count("cloth") == 2)
	# Compare on the ground plane only: real terrain can settle the player's height a little.
	var spot: Vector3 = main.survivor.global_position
	_check("player moved back", Vector2(spot.x, spot.z).distance_to(Vector2(4, 4)) < 0.05)
	DirAccess.remove_absolute(PATH)
	print("GAME SAVE TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _check(label: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		failures += 1
