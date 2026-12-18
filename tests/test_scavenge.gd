extends SceneTree
## Scavenging: loot tables, containers, the pack, unloading at the ranch, drops, saves.
## Run: Godot --headless --path . -s res://tests/test_scavenge.gd

const Scavenging = preload("res://scripts/loot/scavenging.gd")

class StubPlayer extends Node3D:
	signal died_signal
	var active := true
	var dead := false
	var reserve := 10
	var player_camera = null
	var last_input := "keyboard"

class StubSettlement extends RefCounted:
	var food := 5.0

var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _new_scav(player: Node3D, settlement) -> Node:
	var layout = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_layout.json"))
	var s = Scavenging.new()
	root.add_child(s)
	s.setup(layout, player, func(_x, _z): return 1.0, settlement, null, Vector3(0, 0, -20))
	return s

func _run() -> void:
	var inv = root.get_node("Inventory")
	inv.reset()
	var player := StubPlayer.new()
	root.add_child(player)
	player.global_position = Vector3(5000, 0, 5000)   # far from every site
	var town := StubSettlement.new()
	var scav = _new_scav(player, town)
	var layout = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_layout.json"))

	# Loot tables
	var known := true
	var covered := true
	for site in layout.locations:
		var id := String(site.id)
		if site.get("squad") != null or id in ["camp", "homestead"]:
			covered = covered and not scav.site_loot(id).is_empty()
		for item in scav.site_loot(id).get("table", {}):
			known = known and (inv.MATERIALS.has(item) or item in ["ammo_38", "cans"])
	check(covered, "every site with aliens (plus the camp and homestead) has loot")
	check(known, "every loot item is a material, .38 rounds or canned food")
	check(scav.site_loot("ranch").is_empty() and scav.site_loot("hive").is_empty(), "nothing to search at the ranch or the Hive")
	var a: Dictionary = scav.roll_contents("redwater", "redwater_03")
	check(not a.is_empty() and a == scav.roll_contents("redwater", "redwater_03"), "a container holds the same things every run")
	check(scav.site_loot("blackrock_mine").table.has("uranium") and scav.site_loot("shard_flats").table.has("alien_metal"), "uranium at the mine, alien metal at the fragment fields")

	# Containers appear near a site, not before
	scav._spawn_near()
	check(scav.containers.is_empty(), "no containers until you get near a site")
	player.global_position = Vector3(240, 1, -255)   # Redwater
	scav._spawn_near()
	var town_boxes: Array = scav.containers.keys().filter(func(k): return String(k).begins_with("redwater_"))
	check(town_boxes.size() == 14, "Redwater gets its 14 containers when you arrive (got %d)" % town_boxes.size())
	var inside := true
	for k in town_boxes:
		var p: Vector3 = scav.containers[k].global_position
		inside = inside and absf(p.x - 240) <= 110 and absf(p.z + 255) <= 55
	check(inside, "they're inside the town's footprint")

	# Searching: what fits goes in the pack, the rest stays; ammo goes in the gun
	var box = scav.containers[town_boxes[0]]
	box.contents = {"scrap_metal": 30, "gunpowder": 4, "ammo_38": 12}
	scav.pack = {"stone": 5}                       # 10 of 40 already used
	var taken: Dictionary = scav.take_from(box)
	check(player.reserve == 22, ".38 rounds go straight into your reserve")
	check(scav.pack_weight() <= scav.capacity(), "the pack never goes over its limit (%.1f / %d)" % [scav.pack_weight(), int(scav.capacity())])
	check(not box.contents.is_empty() and box.searched, "what didn't fit stays in the container")
	var kept := true
	for item in {"scrap_metal": 30, "gunpowder": 4}:
		kept = kept and int(taken.get(item, 0)) + int(box.contents.get(item, 0)) == {"scrap_metal": 30, "gunpowder": 4}[item]
	check(kept, "nothing is lost between pack and container")

	# Unloading at the ranch
	var stone_before: int = inv.count("stone")
	scav.pack = {"stone": 3, "cans": 2}
	player.global_position = Vector3(10, 1, -30)
	check(scav.in_ranch(player.global_position), "the ranch claim counts as home")
	scav._unload_at_ranch()
	check(inv.count("stone") == stone_before + 3 and scav.pack.is_empty(), "walking into the ranch unloads the pack into the stockpile")
	check(is_equal_approx(town.food, 7.0), "canned food goes to the settlement's stored food")

	# Alien tissue
	scav.data["alien_tissue_drop_chance"] = 1.0
	var corpse := Node3D.new()
	root.add_child(corpse)
	corpse.global_position = Vector3(240, 1, -255)
	player.global_position = Vector3(260, 1, -255)
	scav.on_alien_died(corpse)
	check(scav._pickups.size() == 1, "a dead alien can leave alien tissue")
	player.global_position = Vector3(240, 1, -255)
	scav._update_pickups(0.016)
	check(int(scav.pack.get("alien_tissue", 0)) == 1, "walking over it picks it up")

	# Dying drops the pack
	scav.pack = {"gears": 2, "alien_tissue": 1}
	player.died_signal.emit()
	var satchel = null
	for k in scav.containers:
		if String(k).begins_with("satchel_"):
			satchel = scav.containers[k]
	check(scav.pack.is_empty() and satchel != null and satchel.contents == {"gears": 2, "alien_tissue": 1}, "dying leaves your pack where you fell")

	# Save and load
	scav.pack = {"wood": 4}
	var state: Dictionary = scav.save_state()
	var json_state = JSON.parse_string(JSON.stringify(state))   # as it would come back from disk
	var scav2 = _new_scav(player, town)
	scav2.load_state(json_state)
	check(scav2.pack == {"wood": 4}, "the pack is saved")
	player.global_position = Vector3(240, 1, -255)
	scav2._spawn_near()
	var box2 = scav2.containers.get(box.container_id)
	check(box2 != null and box2.searched and box2.contents == box.contents, "a searched container stays searched, with what was left in it")
	var satchel2 = null
	for k in scav2.containers:
		if String(k).begins_with("satchel_"):
			satchel2 = scav2.containers[k]
	check(satchel2 != null and satchel2.contents == {"gears": 2, "alien_tissue": 1}, "a dropped pack is still there after loading")

	print("SCAVENGE TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
