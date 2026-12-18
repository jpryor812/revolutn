extends SceneTree
## Isolated, staged final round. Does not read or write the normal save.
func _initialize() -> void:
	start.call_deferred()

func start() -> void:
	var main:Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/banana_auction_preview_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var c:Node=main.company
	var t:RefCounted=c.home
	var league:Node=c.competition
	main.story._accept()
	main.story.beats.merge({"raid_1":true,"welcomed":true},true)
	main.day.first_due=-2.
	main.day.raided=true
	main.day.clock.day=6
	t.day=6
	t.civic.first_defense=true
	t.civic.shipping=true
	t.civic.briefed=true
	for id in main.campaign.quests.ORDER:
		main.campaign.quests.state()[id]="done"
		t.civic.projects[main.campaign.quests.PROJECT[id]]=5
	t.set_reserve(0)
	for pair in [["beto","guard"],["lupe","guard"],["chencho","farmer"],["tomas","shipper"]]:
		t.hire(pair[0],pair[1])
	t.money=180
	c.s.invited=true
	c.s.horse=true
	c.front.state.start=6
	c.front.state.orders.clear()
	c.s.last=c.now()
	league.launch()
	var h:Dictionary=league.s.heroes[0]
	h.found=league.now()-4*league.DAY+20
	h.by=2
	h.ai=[9,9,9,9]
	h.updated=3
	h.bids=[0,8,9,7]
	for i in range(1,4):
		for k in league.Rules.TOPICS.size(): h.pitches[i].append([k,k/3,league.Rules.pitch_points(h.likes[k],league.grade(i,k))])
	league.refresh()
	var bidder:Dictionary=league.s.heroes[1]
	league.discover(bidder,1)
	league.print_news("Preview • Esteban decides in 20 minutes. Make a last-minute pitch, then see K for the botanist.")
	league.ui.show("Offer",0)
	if "--verify" in OS.get_cmdline_user_args():
		var card:Node=main.story.card
		card.choose("Tab: Promises")
		for i in 8: assert(card.choose("Salary: +5"))
		assert(card.choose("Promise A statue"))
		card.close()
		main.day.clock.advance(21)
		assert(h.owner==0)
		print("AUCTION PREVIEW PASS")
		quit()
