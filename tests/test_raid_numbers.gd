extends SceneTree
## Plays the real Day 1 noon raid several times over, with a player who hits more or less
## often, to see what it really costs. The figures calibrate the small raid model in
## tests/test_economy.gd. Run: Godot --headless --path . -s res://tests/test_raid_numbers.gd

const Driver = preload("res://tests/day_driver.gd")

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	print("TEST: raid numbers")
	var d = Driver.new()
	await d.start(self, "/tmp/test_raid_numbers_%d.json"%OS.get_process_id())
	var main: Node3D = d.main
	var town = d.town
	town.revive_bananas = 0   # nobody walks round with bananas here: guards get up on their own, as before
	main.story._accept()
	for pair in [["chencho", "farmer"], ["ines", "farmer"], ["tomas", "farmer"], ["beto", "farmer"], ["paloma", "shipper"], ["lupe", "guard"]]:
		town.hire(pair[0], pair[1])
	var bag: Node = root.get_node("Inventory")
	bag.add("wood", 20)
	bag.add("scrap_metal", 12)
	main.story.craft("38_revolver")
	town.build_cart()
	main.day.start_waiting()
	await d.until(func(): return main.day.warned, 900.0)
	main.save_settlement("Saved")
	print("  store %d, loose %d, aboard %d at %s" % [town.count("store"), town.count("loose"), town.count("cart"), main.day.clock.label()])
	var rows := {}
	for style in [["nobody, no guard", -2.0, 0], ["nobody helps", -1.0, 1], ["poor", 0.22, 1], ["fair", 0.42, 1], ["good", 0.65, 1]]:
		if "--unguarded" in OS.get_cmdline_user_args() and style[1]!=-2.: continue
		var sum := {"knocked_out": 0.0, "ran": 0.0, "stolen": 0.0, "seconds": 0.0, "thrown": 0.0, "landed": 0.0, "down": 0.0}
		var runs := 2
		for r in runs:
			main.load_settlement(true)
			if style[1] < -1.5:
				town.assign("lupe", "farmer")
			d.rng.seed = 5 + r
			seed(40 + r)
			await d.wait(0.5)
			await d.go(Vector2(0.0, -4.0) if style[1] >= 0.0 else Vector2(-25.0, 40.0), 1.5)
			d.look_at(d.p.global_position + Vector3(0, 1.2, -20))
			for i in int(style[2]):
				main.story.take_ammo()
			var down := [0]
			var on_down := func(): down[0] += 1
			d.p.died_signal.connect(on_down)
			d.thrown = 0
			d.refills = 1
			d.landed = 0
			await d.until(func(): return d.world.raid.active, 60.0)
			var t0: float = main.day.clock.minute
			if style[1] >= 0.0:
				await d.fight(style[1])
			else:
				await d.until(func(): return not d.world.raid.active, 300.0)
				if d.world.raid.active:
					d.stragglers()
			d.p.died_signal.disconnect(on_down)
			check(not d.world.raid.active, "%s: the raid ends by itself" % style[0])
			var report: Dictionary = d.world.raid.report
			sum.seconds += (main.day.clock.minute - t0) * 2.0 / runs
			for k in ["knocked_out", "ran", "stolen"]:
				sum[k] += float(report[k]) / runs
			sum.thrown += float(d.thrown) / runs
			sum.landed += float(d.landed) / runs
			sum.down += float(down[0]) / runs
		rows[style[0]] = sum
	print("\n| who's throwing | knocked out | ran | crates stolen | seconds | thrown | landed | times bonked |")
	print("|---|---|---|---|---|---|---|---|")
	for k in rows:
		var s: Dictionary = rows[k]
		print("| %s | %.1f | %.1f | %.1f | %.0f | %.0f | %.0f | %.1f |" % [k, s.knocked_out, s.ran, s.stolen, s.seconds, s.thrown, s.landed, s.down])
	if rows.has("good"): check(rows["good"].stolen <= rows["nobody helps"].stolen, "throwing well saves fruit")
	if rows.has("nobody helps"): check(rows["nobody helps"].stolen <= 12.0, "even a raid nobody fights leaves something")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.save_path))
	d.stop()
	print("RAID NUMBERS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
