extends SceneTree
## Whole-map gray-box: ground is solid across the map, the canyon is deep, ridges stand up,
## and the plasma wall blocks. Run: Godot --headless --path . -s res://tests/test_graybox.gd

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.include_prototype_map = true
	root.add_child(main)
	for i in range(3):
		await physics_frame
	var gb = main.graybox
	_check("gray-box built", gb != null and gb.heights.size() > 0)
	if gb == null:
		quit(1)
		return
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	# map (x, y) points; Godot z = -y
	var spots := {"Redwater": Vector2(240, 255), "sawmill": Vector2(-400, 600), "Gunsight Pass": Vector2(55, 950),
		"canyon floor": Vector2(-265, 880), "Shard Flats": Vector2(0, 1270), "ranch blend edge": Vector2(360, 100),
		"far east plains": Vector2(450, 1100)}
	var hit_y := {}
	for name in spots:
		var p: Vector2 = spots[name]
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400, -p.y), Vector3(p.x, -200, -p.y))
		var hit := space.intersect_ray(q)
		_check("solid ground at %s" % name, not hit.is_empty())
		if not hit.is_empty():
			hit_y[name] = hit.position.y
	if hit_y.has("canyon floor") and hit_y.has("sawmill"):
		_check("canyon is at least 20 m below the plains", hit_y["sawmill"] - hit_y["canyon floor"] > 20.0)
	var ridge := -1000.0  # highest point on a line across the ridge (its line is jittered)
	for x in range(-40, 90, 2):
		ridge = maxf(ridge, gb.height_at(x, -790))
	var pass_h: float = gb.height_at(55, -950)
	_check("Spine Ridge stands above Gunsight Pass", ridge - pass_h > 6.0)
	var hive: Vector3 = gb.plasma_wall.position
	var q2 := PhysicsRayQueryParameters3D.create(hive + Vector3(0, 30, 400), hive + Vector3(0, 30, 0))
	_check("plasma wall blocks from outside", not space.intersect_ray(q2).is_empty())
	gb.set_plasma_wall_up(false)
	await physics_frame
	var q3 := PhysicsRayQueryParameters3D.create(hive + Vector3(0, 30, 400), hive + Vector3(0, 30, 150))
	_check("dropped plasma wall lets you through", space.intersect_ray(q3).is_empty())
	var bg = main.build_grid
	_check("build area is the 64 x 170 m hilltop claim", bg.territory.size == Vector2(64, 170) and bg.territory.get_center().is_equal_approx(Vector2(0, -20)))
	_check("near the back corner is buildable", bg.in_territory("cell", Vector3i(12, 28, 0)) and not bg.in_territory("cell", Vector3i(17, 28, 0)))
	_check("the funnel's front corners are not (outside the hilltop)", not bg.in_territory("cell", Vector3i(10, -50, 0)) and bg.in_territory("cell", Vector3i(0, -50, 0)))
	_check("level 0 is the hilltop, 6 m up", is_equal_approx(bg.slot_transform("cell", Vector3i(0, 0, 0)).origin.y, 6.0))
	var bm = main.build_mode
	var creek_low := false
	for x in range(-60, 61, 2):  # somewhere along Spring Creek the bed is too low to build on
		for zc in range(-60, 31, 2):
			var key := Vector3i(x, zc, 0)
			if bm._ground_drops_away("cell", key, bg.slot_transform("cell", key)):
				creek_low = true
	_check("dips like the creek bed are refused", creek_low)
	_check("flat ground near the house is fine", not bm._ground_drops_away("cell", Vector3i(-5, 10, 0), bg.slot_transform("cell", Vector3i(-5, 10, 0))))
	print("GRAYBOX TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("  FAIL ", label)
	else:
		print("  ok   ", label)
