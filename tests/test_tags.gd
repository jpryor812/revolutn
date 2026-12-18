extends SceneTree
## Checks that Blender custom properties (piece_id, salvage) survive glTF import as node metadata.
## Run: Godot --headless --path . -s res://tests/test_tags.gd

func _init() -> void:
	var root: Node = load("res://tests/fixtures/tag_test.glb").instantiate()
	var wall: Dictionary = root.find_child("Wall_Plank_01").get_meta("extras", {})
	var car: Dictionary = root.find_child("Junk_Car").get_meta("extras", {})
	var ok: bool = wall.get("piece_id") == "wood_wall" and car.get("salvage") == "scrap_metal:6,plastic:2"
	print("TAG IMPORT TEST: ", "PASS" if ok else "FAIL  wall=%s car=%s" % [wall, car])
	root.free()
	quit(0 if ok else 1)
