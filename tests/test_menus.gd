extends SceneTree
## The build menu's numbers, stacked stone walls, the inventory screen (P) and the three
## favorite guns (9 / 0), run in the real game scene.

var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _press(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)

func _shot(name: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			await _frames(30)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(a.trim_prefix("--shots=") + "/" + name + ".png")

func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate() if ResourceLoader.exists("res://scenes/main.tscn") else load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	await _frames(5)
	main._enter_settlement()
	main.day.clock.running = false
	await _frames(20)
	var inv: Node = root.get_node("Inventory")
	var p: Node = main.survivor
	var grid: Node = main.build_grid
	var bm: Node = main.build_mode
	var hud: Node = main.hud
	var screen: Node = main.inventory_screen

	# --- Health ------------------------------------------------------------------
	check(p.health.max_health == 100.0, "you have 100 health")

	# --- Favorites ---------------------------------------------------------------
	p.give_weapon("38_revolver")
	p.give_weapon("hunting_rifle", false)
	p.give_weapon("pump_shotgun", false)
	p.give_weapon("derringer", false)
	p.add_ammo("bananas", 30)
	p.add_ammo("bananas", 20)
	check(p.favorites == ["38_revolver", "hunting_rifle", "pump_shotgun"], "the first three guns become favorites; a fourth doesn't")
	p.cycle_weapon(1)
	check(p.weapon.id == "hunting_rifle", "forward goes to the next favorite")
	p.cycle_weapon(-1)
	check(p.weapon.id == "38_revolver", "back returns to the first")
	p.cycle_weapon(-1)
	check(p.weapon.id == "pump_shotgun", "back from the first wraps to the last")
	p.intent.swap = 1
	p._handle_weapon()
	check(p.weapon.id == "hunting_rifle", "2 picks the second favorite")
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await _press(KEY_0)
		check(p.weapon.id == "pump_shotgun", "pressing 0 goes forward")
		await _press(KEY_9)
		check(p.weapon.id == "hunting_rifle", "pressing 9 goes back")
	check(hud.gun_bar.tiles.size() == 3 and hud.gun_bar.tiles[1].held, "the quick selector shows three, with the rifle lit")
	check(hud.gun_bar.tiles[1].rounds == 55, "its count is loaded plus spare bananas (%d)" % hud.gun_bar.tiles[1].rounds)
	p.set_favorite(0, "derringer")
	check(p.favorites == ["derringer", "hunting_rifle", "pump_shotgun"], "a gun can be put in a chosen place")
	p.set_favorite(0, "hunting_rifle")
	check(p.favorites == ["hunting_rifle", "derringer", "pump_shotgun"], "moving a favorite swaps the two")
	var kit: Dictionary = p.kit_state()
	p.load_kit({})
	check(p.favorites == ["", "", ""], "no guns, no favorites")
	p.load_kit(JSON.parse_string(JSON.stringify(kit)))
	check(p.favorites == ["hunting_rifle", "derringer", "pump_shotgun"], "favorites are saved")
	kit.erase("favorites")
	p.load_kit(kit)
	check(p.favorites[0] == "38_revolver" and not p.favorites.has(""), "older saves get their first three guns")
	await _shot("play")

	# --- Inventory ----------------------------------------------------------------
	main.scavenging.pack = {"cloth": 3, "cans": 2}
	await _press(KEY_P)
	check(screen.is_open and paused, "P opens the inventory and pauses the game")
	check(screen.rows.size() == 4, "weapons lists every gun you carry")
	screen.row = 3
	await _press(KEY_1)
	check(p.favorites[0] == "derringer", "1 puts the chosen gun in quick slot 1")
	await _press(KEY_E)
	check(p.weapon.id == "derringer", "E takes it in hand")
	await _press(KEY_F)
	check(not p.favorites.has("derringer"), "F takes it out of the quick slots")
	screen.row = 0
	screen.refresh()
	await _shot("inv_weapons")
	await _press(KEY_D)
	check(screen.tab == 1 and screen.rows.any(func(r): return r.id == "cloth" and r.tag == "+3 in pack"), "materials show the stockpile and your pack")
	await _shot("inv_materials")
	await _press(KEY_D)
	check(screen.rows.any(func(r): return r.id == "bananas" and r.amount == 50), "ammo lists spare bananas, shared by both guns")
	await _press(KEY_D)
	check(screen.rows.any(func(r): return r.id == "cans" and r.amount == 2), "misc has canned food")
	await _press(KEY_P)
	check(not screen.is_open and not paused, "P closes it and the game carries on")
	main.scavenging.pack = {}

	# --- Stacking stone -----------------------------------------------------------
	var low := Vector4i(0, -20, 0, 0)
	var high: Vector4i = grid.above(low)
	check(not grid.has_support("edge", high), "nothing to stack on yet")
	var first: Node = bm.spawn_by_id("stone_wall", "edge", low)
	check(grid.has_support("edge", high), "a stone wall holds up a second one")
	var second: Node = bm.spawn_by_id("stone_wall", "edge", high)
	check(is_equal_approx(second.global_position.y - first.global_position.y, 1.2), "it stands 1.2 m up, for 2.4 m in all")
	check(second.global_position.distance_to(first.global_position) < 1.21, "right on top of the first")
	var SaveGame = load("res://scripts/core/save_game.gd")
	var keys: Array = SaveGame.capture(grid, {}, Vector3.ZERO).pieces.map(func(e): return SaveGame.key_from_array(e.slot, JSON.parse_string(JSON.stringify(e.key))))
	check(keys.has(low) and keys.has(high), "both are saved")
	var stone_before: int = inv.count("stone")
	bm._take_down(first)
	check(not grid.edges.has(high) and inv.count("stone") == stone_before, "knock out the bottom and the top comes down")
	bm.spawn_by_id("barricade", "edge", low)
	check(not grid.has_support("edge", high), "a barricade can't carry one")
	bm._take_down(grid.edges[low])
	await _frames(3)

	# Aim at a real wall and place one through the build menu.
	inv.set_counts({"stone": 18, "wood": 20, "scrap_metal": 12, "cloth": 6, "leather": 2, "gears": 1})
	var spot: Vector3 = main.world.spawn_position
	var c: Vector2i = grid.cell_of(spot)
	var aim := Vector4i(c.x, c.y - 2, 0, 0)
	bm.spawn_by_id("stone_wall", "edge", aim)
	var at: Vector3 = grid.slot_transform("edge", aim).origin
	p.global_position = Vector3(at.x, at.y + 0.1, at.z + 3.6)
	p.velocity = Vector3.ZERO
	p.orbit.rotation = Vector3(-0.25, 0, 0)
	bm.set_enabled(true)
	for i in bm.pieces.size():
		if bm.pieces[i].id == "stone_wall":
			bm.select(i)
	await _frames(30)
	var cam: Camera3D = p.player_camera
	cam.look_at(at + Vector3.UP * 0.7)
	bm._update_aim()
	check(not bm.target.is_empty() and bm.target.key == grid.above(aim), "aiming a stone wall at one puts it on top (%s)" % [bm.target.get("reason", "no target")])
	check(bm.target.get("reason", "x") == "", "and it can be built there")
	bm.place()
	check(grid.edges.has(grid.above(aim)) and inv.count("stone") == 12, "it's built, for 6 stone")
	await physics_frame  # the new wall joins the physics world
	await physics_frame
	cam.look_at(at + Vector3.UP * 1.8)
	bm._update_aim()
	check(bm.target.get("reason", "") == "Already two high", "a third is refused")

	# --- Build menu numbers -------------------------------------------------------
	await _frames(5)
	check(hud.stats_bar.visible and hud.stats_bar.get_child_count() >= 6, "the build menu shows the settlement's numbers (%d)" % hud.stats_bar.get_child_count())
	var stats: Array = main.SettlementStats.compute(grid, main.day, main.town_world.town)
	var by := {}
	for s in stats:
		by[s.name] = s
	check(by.Money.value == 100 and by.Crew.value == 0 and by.Plants.value == 2 and by.Crates.value == 0, "money, crew, plants and crates")
	check(by.Defense.value == 0, "two stone walls add no defense (%s / %s)" % [by.Defense.value, by.Defense.need])   # the need follows the garrison calendar now
	var tower: Node = bm.spawn_by_id("guard_tower", "furniture", Vector3i(aim.x + 4, aim.y + 4, 0))
	by = _by_name(main.SettlementStats.compute(grid, main.day, main.town_world.town))
	check(by.Defense.value == 3, "a guard tower adds 3 (%d)" % by.Defense.value)
	tower.health = tower.max_health * 0.5
	by = _by_name(main.SettlementStats.compute(grid, main.day, main.town_world.town))
	check(by.Defense.value == 2, "and half that at half health, rounded up (%d)" % by.Defense.value)
	bm.destroy_piece(tower)
	main.town_world.town.hire("lupe", "guard")
	by = _by_name(main.SettlementStats.compute(grid, main.day, main.town_world.town))
	check(by.Defense.value == main.town_world.town.guard_defense(main.town_world.town.person("lupe")) and by.Crew.value == 1, "a guard adds 1, and more at higher levels (%d)" % by.Defense.value)
	check(hud.resource_bar.visible and hud.resource_bar.get_child_count() >= 5, "and big resource counts")
	var P = load("res://scripts/ui/palette.gd")
	var seen := {}
	for id in inv.MATERIALS:
		check(P.RESOURCES.has(id), "%s has a color" % id)
		seen[P.resource(id)] = true
	check(seen.size() == inv.MATERIALS.size(), "every resource's color is different")
	await _shot("build")
	# Time runs while you build.
	main.day.clock.running = true
	var minute: float = main.day.clock.minute
	var scout: Node = main.director.spawn_squad("assault", 1, p.global_position + Vector3(0, 0, -40), p.global_position, 0.0)[0]
	# Test motion on an open road without the scout stopping to engage residents.
	scout.blinkers=1.
	scout.global_position=main.town_world._on_ground(Vector2(0,-32))+Vector3.UP*.1
	scout.errand=[main.town_world._on_ground(Vector2(0,-15))]
	var from: Vector3 = scout.global_position
	for i in 90:
		await physics_frame
	check(main.day.clock.minute > minute, "the clock runs in the build menu")
	check(is_instance_valid(scout) and scout.can_process() and scout.global_position.distance_to(from) > 0.5, "and soldiers keep moving")
	main.director.despawn(scout)
	bm.set_enabled(false)
	check(hud.gun_bar.visible and not hud.stats_bar.visible, "leaving the build menu brings the guns back")

	print("MENU TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _by_name(stats: Array) -> Dictionary:
	var by := {}
	for s in stats:
		by[s.name] = s
	return by
