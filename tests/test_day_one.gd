extends SceneTree
## Day 1 from the pier to the Day 2 telegram, played through in the real game: real walking,
## real E prompts, real cards, real raid, real cart. Takes a few minutes.
## Run: Godot --headless --path . -s res://tests/test_day_one.gd
## With pictures of every beat (slower, needs a window):
##      Godot --path . -s res://tests/test_day_one.gd -- --shots=/some/folder

const Driver = preload("res://tests/day_driver.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const Town = preload("res://scripts/town/town.gd")

var failures := 0
var d
var _goals: Array = []

func check(ok: bool, label: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _goal() -> String:
	return d.main.objectives.current

func _run() -> void:
	print("TEST: day one")
	d = Driver.new()
	await d.start(self, "/tmp/day_one_%d.json" % OS.get_process_id())
	var main: Node3D = d.main
	var town = d.town
	var world = d.world
	var clock: Node = main.day.clock
	main.objectives.changed.connect(func(id): _goals.append(id))

	print(" 6:30, the pier")
	await d.wait(0.5)
	check(clock.label() == "DAY 1  ·  6:30 am", "the day starts at 6:30 (%s)" % clock.label())
	check(town.money == 100, "with $100")
	check(d.here().distance_to(VL.PIER_END) < 3.0, "at the end of the pier (%s)" % d.here())
	check(d.p.weapons.is_empty(), "and no gun")
	check(main.objectives.text().contains("Remedios"), "the first thing to do is meet Doña Remedios")
	check(main.hud.compass.objective.distance_to(VL.at(VL.ELDER)) < 4.0, "and she's marked on the compass")
	await d.picture("pier_arrival", 1.2)
	main.story.crew_book.open(main.story)
	check(not d.card.is_open, "nobody can be hired before there's a field")

	print(" ~7, Doña Remedios")
	check(await d.go(VL.ELDER + Vector2(0.4, 2.2), 0.8), "walks from the pier to the plaza")
	check(clock.minute < 450.0, "in good time (%s)" % clock.label())
	await d.face(VL.ELDER)
	await d.picture("plaza_elder")
	check(await d.use("Remedios"), "E talks to her")
	check(d.card.is_open and paused, "a card opens and time stops")
	await d.picture("elder_card")
	check(await d.choose("Defend the village"), "accept defense request")
	check(town.plot_owned and town.money == 50, "the field is bought for $50 (cash $%d)" % town.money)
	check(town.plants().size()==2 and d.p.ammo.bananas==20, "two surviving trees and the matriarch’s gift")
	var expected_warning: float = main.day.first_due-15.0
	var heard_at := []
	main.day.bugle.connect(func(_count): heard_at.append(clock.minute), CONNECT_ONE_SHOT)
	check(town.suckers == 0 and town.reserve==2,"reserve the first two harvested crates")
	main.story.crew_book.open(main.story)
	await d.picture("crew_hire")
	for pair in [["Don Chencho", "Farmer"], ["Tomás", "Farmer"], ["Lupe", "Guard"]]:
		check(await d.choose_row(pair[0], pair[1]), "%s becomes a %s" % [pair[0], pair[1].to_lower()])
	await d.picture("crew_jobs")
	d.card.close()
	check(not paused, "closing the card lets time run")
	await d.wait(3.0)
	var beto: Dictionary = town.person("beto")
	check(await d.go(beto.pos + Vector2(1.2, 1.0), 0.6, false), "walks over to Beto")
	await d.face(beto.pos)
	check(await d.use("Beto"), "and talks to him in person")
	await d.picture("person_card")
	await d.choose_row("Hire as", "Guard")
	d.card.close()
	check(town.hired().size() == 4 and town.with_job("guard").size() == 2, "four hired, two of them guards")

	print(" the field")
	check(town.plants().size() == 2, "Two original trees")
	await d.go(Vector2(2.0, 17.0), 1.0)
	await d.face(VL.FIELD.get_center())
	await d.picture("field_farmers")

	print(" scrap, gun, cart")
	var wood_before: int = root.get_node("Inventory").count("wood")
	var scrapped := 0
	for tries in 8:
		var at := _wreck_near(main, d.here(), "wood" if tries == 0 else "scrap_metal")
		if at.is_empty() or (root.get_node("Inventory").count("scrap_metal") >= 9 and root.get_node("Inventory").count("wood") >= 14):
			break
		await d.go(at.spot, 0.9)
		await d.face(at.centre)
		if tries == 0:
			await d.picture("scrapping")
		if await d.use("Scrap"):
			scrapped += 1
	check(scrapped >= 1, "takes %d wrecks apart with E (wood %d -> %d, metal %d)" % [scrapped, wood_before, root.get_node("Inventory").count("wood"), root.get_node("Inventory").count("scrap_metal")])
	await d.go(VL.WORKBENCH + Vector2(1.4, 0.6), 0.9)
	await d.face(VL.WORKBENCH)
	await d.picture("workbench")
	check(await d.use("workbench"), "the workbench")
	await d.picture("workbench_card")
	check(await d.choose("Banana Revolver"), "makes the Banana Revolver")
	check(d.p.has_weapon("38_revolver") and d.p.mag == 6 and d.p.reserve == 14, "loaded, with 14 spare (%d / %d)" % [d.p.mag, d.p.reserve])
	await d.picture("gun_in_hand")
	await d.go(VL.CART_YARD + Vector2(2.4, 1.6), 0.9)
	await d.face(VL.CART_YARD)
	check(await d.use("horse cart"), "the cart yard")
	await d.picture("cart_card")
	check(await d.choose("Build the cart"), "builds the cart")
	var _fees: int = int(town.summary().wages)
	check(town.cart.built and town.money == 35 - _fees, "and buys the horse (cash $%d after $%d in first-day wages)" % [town.money, _fees])
	await d.wait(0.5)
	await d.go(VL.CART_YARD + Vector2(6.5, -1.0), 0.8)
	await d.face(VL.CART_YARD + Vector2(-1.0, 1.5))
	await d.picture("cart_built")

	print(" a barricade in B mode, then the first raid")
	await d.go(Vector2(0.0, 0.0), 1.0)
	main.build_mode.set_enabled(true)
	for i in main.build_mode.pieces.size():
		if main.build_mode.pieces[i].id == "barricade":
			main.build_mode.select(i)
	d.p.orbit.rotation.y = 0.0
	d.p.orbit.rotation.x = -0.42
	for look in [0.0, 0.35, -0.35, 0.8, -0.8, 1.3, -1.3]:
		d.p.orbit.rotation.y = look
		await d.wait(0.3)
		if main.build_mode.target.get("reason", "?") == "":
			break
	await d.picture("build_mode")
	var pieces: int = main.build_grid.all_pieces().size()
	if main.build_mode.target.get("reason", "?") != "":
		print("    (build mode says: %s)" % main.build_mode.target.get("reason", "nothing aimed at"))
	main.build_mode.place()
	check(main.build_grid.all_pieces().size() == pieces + 1, "a barricade goes up in build mode")
	main.build_mode.set_enabled(false)
	check(main.day.warned or main.day.start_waiting(), "T waits for the raid")
	check(await d.until(func(): return main.day.warned, 700.0), "dust on the north road (%s)" % clock.label())
	check(not heard_at.is_empty() and absf(heard_at[0] - expected_warning) < 1.0, "15 minutes before dispatch")
	var warning: float = clock.minute
	d.fast(true)
	main.save_settlement("Saved")
	await d.go(Vector2(0.5, -2.0), 1.0)
	d.look_at(VL.at(Vector2(0.0, -30.0)))
	check(await d.until(func(): return world.raid.active, 40.0), "the raid sets out (%s)" % clock.label())
	check(world.raid.standing() == 6, "six collectors")
	check(town.alarm, "the village takes cover")
	check(_goal() == "fight" or await d.until(func(): return _goal() == "fight", 2.0), "the objective says hold the road")
	await d.until(func(): return d.nearest_soldier(48.0) != null, 60.0)
	await d.picture("raid_coming", 0.1)
	_raid_pictures()
	d.refills = 2
	await d.fight(0.55, 260.0)
	check(not world.raid.active, "the raid ends (%s)" % clock.label())
	var report: Dictionary = main.story.raids[-1]
	print("    ", report, "  thrown %d, landed %d, mag %d/%d" % [d.thrown, d.landed, d.p.mag, d.p.reserve])
	check(int(report.knocked_out) == 6 and report.ran==0, "every soldier is accounted for")
	check(clock.minute < 800.0, "well before two")
	await d.picture("raid_over", 0.6)
	if d.p.dead:
		await d.until(func(): return not d.p.dead, 10.0)

	print(" loot the knocked-out soldiers")
	await d.wait(0.5)
	check(_goal() == "loot" or await d.until(func(): return _goal() == "loot", 10.0), "the objective says loot the soldiers (%s)" % _goal())
	var cash_loot: int = town.money
	var bags := 0
	for attempt in 12:
		if town.civic.drops.is_empty(): break
		var bag: Dictionary = town.civic.drops[0]
		for b in town.civic.drops:
			if Vector2(b.x, b.z).distance_to(d.here()) < Vector2(bag.x, bag.z).distance_to(d.here()): bag = b
		await d.go(Vector2(bag.x, bag.z) + Vector2(0.9, 0.6), 0.6, false)
		await d.face(Vector2(bag.x, bag.z))
		if await d.use("Collect"): bags += 1
	check(town.civic.drops.is_empty() and town.money > cash_loot, "loots all six (%d bags, +$%d)" % [bags, town.money - cash_loot])
	await d.picture("looted")

	print(" afternoon: Don Chencho's grove")
	await d.wait(0.5)
	check(_goal() == "ask_chencho" or await d.until(func(): return _goal() == "ask_chencho", 10.0), "the objective says Don Chencho needs help (%s)" % _goal())
	var chencho: Dictionary = town.person("chencho")
	var talked := false
	for attempt in 4:   # he's a farmer: he keeps wandering off to his plants
		await d.go(chencho.pos + Vector2(0.9, 0.7), 0.5, false)
		await d.face(chencho.pos)
		if await d.use("Chencho"):
			talked = true
			break
		if d.card.is_open: d.card.close()
	check(talked, "talks to Don Chencho")
	await d.picture("grove_request")
	check(await d.choose("You're hired") and main.campaign.quests.heard("chencho"), "agrees to replant the grove")
	d.card.close()
	check(not town.civic.shipping, "Captain Hale isn't buying yet")
	clock.speed = 8.0 # A collector may have stolen a bunch, leaving a four-hour regrowth wait.
	check(await d.until(func(): return town.count("store") >= 2, 150.0),"First two available crates saved by shipper")
	clock.speed = 1.0
	main.campaign.open_book()
	for i in 2: check(await d.choose("Set aside one crate"),"Reserve harvested crate")
	d.card.close()
	check(await d.until(func(): return town.civic.projects.has("grove"),90.0),"Farmers finish request when they plant")
	check(await d.until(func(): return main.campaign.quests.done("chencho"), 5.0) and town.civic.shipping, "grove restored: Captain Hale buys")
	# Follow the dock road to avoid the cargo stacked on its west side.
	await d.go(VL.DOCK + Vector2(0,-8),1.2)
	await d.go(world.CAPTAIN + Vector2(1.8, -1.8), 1.0)
	await d.face(world.CAPTAIN)
	await d.picture("dock")
	check(await d.use("Captain"), "Captain Hale trades at the dock")
	await d.picture("dock_card")
	if town.money >= 22: await d.choose("wood")
	d.card.close()

	clock.speed = 12.0
	check(await d.until(func(): return main.day.paid,220.0) and not d.card.is_open,"Automatic wages at six")
	clock.speed = 1.0
	var books: Dictionary = town.summary()
	print("    ", books)
	var expect := 0
	for person in town.hired(): expect += town.wage(person)
	check(int(books.wages) > 0 and int(books.wages) <= expect and town.owed == 0, "wages by level, first day paid on hiring ($%d; full crew costs $%d a day)" % [books.wages, expect])
	check(int(books.sales) == 0, "plant now, sell later: nothing sold on day one")
	check(town.money == 100 + int(books.net), "the ledger adds up to the cash box")
	var at: Vector3 = d.p.global_position
	clock.advance(1440.5-clock.minute)
	await d.wait(.5)
	check(clock.day == 2 and town.day == 2 and not d.card.is_open,"Midnight rollover")
	check(at.distance_to(d.p.global_position)<1.,"No forced move")
	check(_goals.has("gun") and _goals.has("fight"), "the objectives led the way: %s" % [_goals])
	check(d.teleports == 0, "every place could be walked to (%d shortcuts, %d m walked)" % [d.teleports, int(d.walked)])

	print(" back to the warning save")
	main.load_settlement(true)
	await d.wait(0.5)
	check(clock.day == 1 and absf(clock.minute - warning) < 8.0, "the clock is back (%s)" % clock.label())
	check(town.day == 1 and town.hired().size() == 4 and town.cart.built, "so are the money ($%d), the crew and the cart" % town.money)
	check(d.p.has_weapon("38_revolver"), "and the gun")
	check(town.summary().sales == 0 and town.sold_today == 0, "nothing sold yet")
	check(await d.until(func(): return world.raid.active, 60.0), "and the raid is still to come")
	main.save_settlement("Saved")
	main.load_settlement(true)
	await d.wait(0.5)
	check(world.raid.active and world.raid.standing() == 6, "saving mid-raid brings the raid back too")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.save_path))
	d.stop()
	print("DAY ONE TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _wreck_near(main: Node, at: Vector2, want: String) -> Dictionary:
	var best := {}
	var best_d := INF
	for id in main.world_objects:
		var o = main.world_objects[id]
		if not o.visible or not main.interactions.is_wreck(o) or absf(o.global_position.y - 6.0) > 2.5:
			continue
		var edge: Vector2 = main.interactions.nearest_edge(o, at)
		if int(o.scrap_yield().get(want, 0)) < (10 if want == "wood" else 1):
			continue
		var gap := at.distance_to(edge)
		if gap < best_d:
			best_d = gap
			best = {"spot": edge + (at - edge).normalized() * 0.9 if gap > 0.1 else at, "centre": edge}
	return best

## During the fight: a soldier throwing, one seeing stars, one running home.
func _raid_pictures() -> void:
	if d.shots == "":
		return
	await d.wait(4.0)
	await d.picture("raid_fight", 0.0)
	for i in 4000:
		await physics_frame
		if d.world.raid.report.get("knocked_out", 0) > 0:
			break
	for s in d.world.raid.soldiers:
		if is_instance_valid(s.who) and not s.who.is_alive():
			d.posing = true
			d.p.intent.move = Vector2.ZERO
			d.fast(false)
			await d.wait(1.6)
			d.look_at(s.who.global_position + Vector3.UP * 0.3)
			await d.picture("raid_stars", 0.15, 0.4)
			d.posing = false
			break

func _pick_one_by_hand(town) -> void:
	var ripe := false
	for i in 400:
		for q in town.plots:
			if int(q.stage) == 3:
				ripe = true
				await d.go(q.pos + Vector2(0.9, 0.6), 0.5)
				await d.face(q.pos)
				if await d.use("Cut the bunch"):
					check(d.world.carried > 0, "cuts a bunch by hand and carries the crate")
					await d.picture("carrying")
					await d.go(VL.STOREHOUSE + Vector2(-2.0, -1.5), 1.0)
					check(await d.use("storehouse") and d.world.carried == 0 and town.count("store") > 0, "and puts it in the storehouse")
					return
		await d.wait(1.0)
	check(ripe, "a plant ripened in the afternoon")
