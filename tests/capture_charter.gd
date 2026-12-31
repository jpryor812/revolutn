extends SceneTree
## Windowed visual check of the charter journal, with disposable save data.
## Run without --headless: Godot --path . --resolution 1440x900 -s res://tests/capture_charter.gd -- --out=DIR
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
	main.save_path = "user://banana_journal_%d.json" % OS.get_process_id()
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
	t.civic.needs_told = true
	t.civic.looted = true
	for id in main.campaign.quests.ORDER:
		main.campaign.quests.state()[id] = "done"
		t.civic.projects[main.campaign.quests.PROJECT[id]] = 5
	t.set_reserve(0)
	for pair in [["beto","guard"],["lupe","guard"],["chencho","farmer"],["tomas","farmer"],["nico","shipper"],["nena","shipper"]]:
		if not t.hire(pair[0], pair[1]): t.assign(pair[0], pair[1])
	t.money = 8000
	t.book(6, "finds", "Collector’s change")
	t.book(8, "sales", "Galley crate")
	c.s.invited = true
	c.s.horse = true
	c.front.state.start = 3
	c.s.last = c.now()
	league.launch()
	if not league.s.heroes.is_empty(): league.discover(league.s.heroes[0], 0)

	t.trade.morning()
	main.story.card.close()
	main.management.enter()
	await create_timer(1.2).timeout
	var panel=main.management.panel
	main.management.set_speed(0)
	panel.TradeMeeting.select(panel,1)
	for title in ["Shipping","Sealed bids","Office","Trade","Specialists","Production","Logistics","Competition","Ledger"]:
		panel.open(title)
		await shot(title.to_lower().replace(" ","_"))
	main.management.leave(true)
	main.story.card.close()
	paused=false
	league.s.next_envoy=[0,999999,999999,999999]
	league.s.envoys=[]
	league.s.firms[1].cash=8000
	league.s.villages[5].entry="economic"
	var q=league.missions.issue(league,1,5,league.now())
	if q:
		var at=main.day.clock.day*1440.+680.
		for field in ["start","home","leave","arrival"]:
			q[field]+=at-q.arrival
		main.day.clock.minute=682.
		league.missions.advance(league)
		var dest=c.scene.point(league.place(8))
		main.survivor.global_position=dest+Vector3(0.,.25,6.)
		for j in 14: await physics_frame
		var actor=league.delegates.actors.get(1)
		if actor:
			var leader=league.markers[8].get_child(0)
			var center=(actor.global_position+leader.global_position)*.5+Vector3.UP*1.25
			var side=(actor.global_position-leader.global_position).cross(Vector3.UP).normalized()
			var cam=Camera3D.new()
			main.add_child(cam)
			cam.current=true
			cam.fov=49.
			print("COUNCIL ",actor.global_position," / ",leader.global_position)
			main.hud.visible=false
			for angle in [1,-1,2,-2,3,-3]:
				for j in 12:
					if main.story.card.is_open: main.story.card.close()
					paused=false
					cam.global_position=center+side.rotated(Vector3.UP,(abs(angle)-1)*.46)*sign(angle)*2.74+Vector3.UP*.32
					cam.look_at(center)
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(out+"/envoy"+str(angle)+".jpg",.92)
	print("CHARTER JOURNAL CAPTURE COMPLETE")
	quit()
