extends SceneTree
var failures := 0

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize():
	run.call_deferred()

func run():
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = "user://briefing_test.json"
	root.add_child(main)
	current_scene = main
	for step in 10: await physics_frame
	main._enter_settlement()
	main.story._accept()
	var t = main.town_world.town
	var panel = main.updates
	var league = main.company.competition
	main.company.s.invited = true
	t.civic.shipping = true
	league.launch()
	t.civic.bid_history = [{"day":1,"results":[{"mine":275,"winner":0,"city":"Miami","crates":24},{"mine":0}]}]
	var hero = league.s.heroes[0]
	hero.owner = 1
	hero.hired = 2
	league.s.heroes[1].found = league.now()
	league.s.heroes[1].by = 0
	panel.post("Yesterday's news")
	panel._morning(2)
	check(panel.visible and panel._report.results.size() == 2 and "$2.75" in panel._report.results[0], "Only participated bids and new signings")
	panel._next.pressed.emit()
	panel.fold(true)
	main.save_settlement()
	panel._advance()
	main.load_settlement()
	for step in 4: await physics_frame
	check(panel.folded and panel._report.seen == 1, "Deferred result and position restored")
	panel.fold(false)
	panel._advance()
	check(panel.shown.has("Yesterday's news") and panel._report.seen == 2, "Results lead to summary")
	t.civic.auctions = [{"passed_by":1,"bid_cents":0}]
	t.civic.proposal = {"seen":false}
	panel._advance()
	for step in 5: await physics_frame
	check(panel.todo and panel._next.text == "Close", "Checklist after summary")
	check(panel.size.x <= 335 and panel.size.y <= panel.get_viewport_rect().size.y - 120, "Checklist fits viewport")
	var captions = []
	for child in panel._list.get_children():
		if child is Button: captions.append(child.text)
	print(captions, panel.size, panel.get_viewport_rect().size)
	check("Offer salary" in captions, "Specialist action")
	for title in ["Trade","Sealed bids","Lab"]:
		check("Open " + title in captions, title + " action")
	main.story.card.close()
	panel._open("Hiring")
	check(panel.folded and main.campaign.section == "Hiring", "Office action defers tasks")
	panel._advance()
	panel._morning(2)
	check(not panel.visible, "Duplicate rollover does not replay")
	print("BRIEFING FAILURES ", failures)
	quit(failures)
