extends SceneTree
## Screen layout: compass, mini map, bottom bars, and settlement info only while building.
## Run: godot --headless --path . -s res://tests/test_hud.gd

var failures := 0

func check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	# This fixture exercises the legacy world director. The estate has its own HUD tests.
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(5)
	main._enter_settlement()
	main.day.clock.running = false
	await _frames(10)
	var hud: Node = main.hud
	var p: Node3D = main.survivor
	p.use_device_input = false
	var compass: Control = hud.compass
	var map: Control = hud.minimap

	# --- Compass
	for c in [[Vector3.FORWARD, 0.0], [Vector3.RIGHT, 90.0], [Vector3.BACK, 180.0], [Vector3.LEFT, 270.0]]:
		check(is_equal_approx(compass.bearing(c[0]), c[1]), "bearing %d" % int(c[1]))
	p.orbit.rotation.y = 0.0
	await _frames(3)
	check(absf(wrapf(compass.heading, -180, 180)) < 2.0, "facing north reads 0 (%.1f)" % compass.heading)
	var right: Node = main.director.spawn_squad("assault", 1, p.global_position + Vector3(40, 0, 0), p.global_position, 0.0)[0]
	var far: Node = main.director.spawn_squad("assault", 1, p.global_position + Vector3(0, 0, -260), p.global_position, 0.0)[0]
	right.set_physics_process(false)
	far.set_physics_process(false)
	await _frames(2)
	check(compass.aliens.size() == 1, "one alien in range, the one 260 m off isn't shown (%d)" % compass.aliens.size())
	check(compass.aliens.size() > 0 and absf(compass.aliens[0].offset - 90.0) < 4.0, "an alien to the east is 90 degrees right")
	check(map.view() * Vector2(right.global_position.x, right.global_position.z) > Vector2(map.RADIUS + 30, 0), "and right of you on the mini map")
	p.orbit.rotation.y = -PI / 2  # turn to face it
	await _frames(3)
	check(compass.aliens.size() > 0 and absf(compass.aliens[0].offset) < 6.0, "turn to face it and its dot is in the middle")
	var at: Vector2 = map.view() * Vector2(right.global_position.x, right.global_position.z)
	check(absf(at.x - map.RADIUS) < 6.0 and at.y < map.RADIUS - 30.0, "and it's straight up on the mini map (%s)" % at)
	main.director.despawn(right)
	main.director.despawn(far)

	# --- Objective
	hud.set_objective(Vector3(1, 2, 3))
	check(compass.objective == Vector3(1, 2, 3) and map.objective == Vector3(1, 2, 3), "the objective is on both")
	check(main.objectives.text() != "", "its words are kept for the inventory")

	# --- The painted ground
	for i in 1200:
		if map._task < 0:
			break
		await _frames(1)
		OS.delay_msec(10)
	check(main.graybox == null and map._painted.size() == 1 and map._painted[0][1] == main.world.terrain.REGION, "only the tropical region is painted on the mini map")

	# --- Settlement info only while building
	check(not hud.settlement_bar.visible and not hud.resource_bar.visible and not hud.build_bar.visible, "nothing about the settlement while exploring")
	var bm: Node = main.build_mode
	bm.set_enabled(true)
	await _frames(3)
	check(hud.settlement_bar.visible and hud.resource_bar.visible, "it shows in the build menu")
	var before := int(hud.settlement_bar._values.Defense)
	bm.spawn_by_id("guard_tower", "furniture", Vector3i(0, -20, 0))
	await _frames(3)
	check(int(hud.settlement_bar._values.Defense) == before + 3, "putting up a guard tower changes the number at once")
	check(map._built.size() == 1, "and it's on the mini map")
	var bars: Rect2 = hud.vitals.get_global_rect()
	check(not bars.intersects(map.get_global_rect()) and not bars.intersects(hud.build_bar.get_global_rect()), "bars, map and build menu don't overlap")
	bm.set_enabled(false)
	await _frames(3)
	check(not hud.settlement_bar.visible, "and goes away when you leave")
	var screen := root.get_visible_rect().size
	bars = hud.vitals.get_global_rect()
	check(absf(bars.get_center().x - screen.x * 0.5) < 2.0 and bars.position.y > screen.y * 0.8, "health and focus are bottom middle")
	check(map.get_global_rect().position.x < 60 and map.get_global_rect().end.y > screen.y - 60, "the mini map is bottom left")

	print("HUD TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
