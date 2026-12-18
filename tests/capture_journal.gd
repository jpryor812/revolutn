extends SceneTree
## Windowed pictures of every management page in a staged Chapter 2 game.
## Run without --headless: Godot --path . --resolution 1440x900 -s res://tests/capture_journal.gd -- --out=DIR
var out := "user://journal"
var main: Node

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	start.call_deferred()

func shot(id: String) -> void:
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out + "/" + id + ".jpg", .86)

func start() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/banana_journal_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main._enter_settlement()
	var c: Node = main.company
	var t: RefCounted = c.home
	var league: Node = c.competition
	main.story._accept()
	main.story.beats.merge({"raid_1": true, "welcomed": true}, true)
	main.day.first_due = -2.
	main.day.raided = true
	main.day.clock.day = 3
	t.day = 3
	t.civic.first_defense = true
	t.civic.shipping = true
	t.civic.briefed = true
	t.civic.looted = true
	for id in main.campaign.quests.ORDER:
		main.campaign.quests.state()[id] = "done"
		t.civic.projects[main.campaign.quests.PROJECT[id]] = 5
	t.set_reserve(0)
	for pair in [["beto","guard"],["lupe","guard"],["chencho","farmer"],["tomas","farmer"],["nico","shipper"],["nena","shipper"]]:
		if not t.hire(pair[0], pair[1]): t.assign(pair[0], pair[1])
	t.money = 180
	t.book(6, "finds", "Collector’s change")
	t.book(8, "sales", "Galley crate")
	c.s.invited = true
	c.s.horse = true
	c.front.state.start = 3
	c.s.last = c.now()
	league.launch()
	if not league.s.heroes.is_empty(): league.discover(league.s.heroes[0], 0)
	if not t.trade.offers.is_empty(): t.trade.accept(t.trade.offers[0].id)
	await create_timer(.5).timeout
	main.management.enter()
	await create_timer(1.2).timeout
	var panel: Node = main.management.panel
	for page in panel.TABS:
		panel.open(page)
		await shot("tab_" + String(page).to_lower())
		if page == "Settlement":
			panel.scroll.scroll_vertical = 520
			await shot("tab_settlement_lower")
	panel.hide()
	for page in ["Heroes", "Map"]:
		league.ui.show(page)
		await shot("k_" + page.to_lower())
		main.story.card.close()
	if not league.s.heroes.is_empty():
		league.ui.show("Offer", 0)
		await shot("k_offer")
		league.s.heroes[0].bids[0] = 8
		league.ui.hero_tab = "Selling Points"
		main.story.card.refresh()
		await shot("k_selling_points")
		main.story.card.close()
	# The morning list after a night's sleep.
	main.management.leave(true)
	main.updates.post("Captain Hale sailed for New Orleans with 6 crates.")
	main.updates.post("New telegram: Havana wants 8 crates at $5 (Shipping tab).")
	main.updates.post("Imperial Fruit found Flora Pardo. Public bids open for five days.")
	main.updates._morning(t.day + 1)
	await shot("updates")
	main.updates.show_todo()
	await shot("updates_todo")
	main.updates.close()
	# The radio tower sheet, the village courting card and the build menu.
	main.management.enter()
	await create_timer(1.0).timeout
	main.management.panel.open("Radio")
	await shot("radio")
	main.management.panel.hide()
	main.management.set_build(true)
	main.management.build.select(main.management.build.pieces.find_custom(func(d): return d.id == "peeler"))
	main.management.desk.choose(0)
	await shot("build_food_row")
	main.management.set_build(false)
	main.management.leave(true)
	league.ui.show("Council", 0)
	await shot("village")
	main.story.card.close()
	main.build_mode.set_enabled(true)
	await shot("build_on_foot")
	quit(0)
