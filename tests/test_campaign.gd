extends SceneTree
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var main: Node
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1

func shot(id: String) -> void:
	if DisplayServer.get_name()=="headless": return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(960,600)
	img.save_jpg("/tmp/banana-"+id+".jpg",.88)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/test_campaign_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main.founder.text = "Mango"
	main.firm.text = "Tropic Express"
	main._enter_settlement()
	var game: Node = main.campaign
	var world: Node3D = main.town_world
	var town: RefCounted = world.town
	var clock: Node = main.day.clock
	var p: Node3D = main.survivor
	var card: CanvasLayer = main.story.card
	await process_frame
	check(town.plants().size()==2 and p.health.max_health==100 and town.civic.name=="Mango","Fresh town")
	clock.advance(300)
	await physics_frame
	await physics_frame
	check(not main.day.raided and main.day.next_event().is_empty(),"No raid before agreement")
	p.global_position = VL.at(VL.ELDER)+Vector3(0,.15,2)
	main.story.talk_elder()
	await shot("contract")
	check(card.choose("Defend the village"),"Contract choice")
	var due: float = main.day.first_due
	check(due+main.day.FIRST_WALK==clock.minute+60 and p.ammo.bananas==20 and clock.REAL_SECONDS_PER_GAME_MINUTE==.5,"One hour and 20 bananas")
	main.story._accept()
	check(p.ammo.bananas==20 and town.money==50,"Cannot claim supplies twice")
	p.global_position = VL.at(VL.WORKBENCH)+Vector3.UP*.1
	main.story.open_workbench()
	check(not card.choose("Rifle") and not town.craft("hunting_rifle"),"Rifle locked in UI and rules")
	check(card.choose("Revolver") and p.mag==6 and p.reserve==14,"20 total after bench")
	p.health.apply(25)
	game.eat()
	check(p.health.health==85 and p.reserve==13,"Eating trades one for 10 HP")
	main.story.crew_book.open(main.story)
	check(card.choose("Lupe Mirabal: Guard"),"Guard hired through crew")
	await shot("skills")
	card.close()
	check(town.person("lupe").post==-1 and not town.assign("lupe","guard",0),"No imaginary post")
	main.build_mode.spawn_by_id("guard_tower","furniture",Vector3i(-3,-15,0))
	var post: int = town.towers.keys()[0]
	check(town.assign("lupe","guard",post) and game.pick_tree(post)==0,"Place post; towers have no banana tree")
	for i in 100: town.tick(.25,0)
	check(town.person("lupe").pos.distance_to(town.towers[post].pos)<.3,"Guard reaches built post")
	main.save_settlement()
	main.load_settlement()
	check(town.person("lupe").post==post and game.fruit(post)==0 and is_equal_approx(main.day.first_due,due) and p.health.health==85 and p.reserve==13,"Restore guard, health, ammo and clock")
	clock.advance(due-clock.minute-.01)
	check(main.day.warned and not main.day.raided,"No early wave")
	clock.advance(.02)
	check(main.day.raided and world.raid.active,"Raid on schedule")
	var foe: Node3D = world.raid.soldiers[0].who
	p.orbit.rotation.y = 0
	p.orbit.rotation.x = -.25
	p.global_position = VL.at(Vector2(8,22))+Vector3.UP*.2
	for s in world.raid.soldiers:
		s.who.global_position = p.global_position + Vector3(randf_range(-4,4),0,-5)
		s.who.take_damage(10000.)
	check(town.civic.drops.size()==world.raid.sent,"Every soldier leaves goods")
	await create_timer(.6).timeout
	check(not foe.leaving and foe.rig.bareheaded,"Dizzy and bareheaded")
	await shot("dizzy")
	await create_timer(3.8).timeout
	check(foe.leaving and foe.velocity.length()>1 and main.story.has("raid_1"),"Retreat and unlock requests")
	var bag: Dictionary = town.civic.drops.front()
	game.collect(bag)
	check(bag.loot in ["watch","necklace"] and town.civic[bag.loot]==1,"One valuable recovered")
	game.open_book()
	await shot("requests")
	check(game.current()=="chencho" and not game.quests.heard("chencho"),"The grove comes first")
	card.close()
	main.story.talk_person("chencho")
	check(card.choose("I'll do it") and game.quests.heard("chencho"),"Chencho's request")
	card.close()
	game.open_book()
	check(card.choose("Settlement"),"Settlement tab")
	check(not card.choose("Buy a full crate"),"No crate purchases")
	card.close()
	for tree in town.plants():
		check(tree.stage == 3,"Original tree ready")
		town.put_crate(town.harvest(tree.i),VL.STOREHOUSE)
		check(absf(town.minutes_left(tree)-240)<.01,"Fresh four-hour countdown")
	game.open_book()
	check(town.earmark() and town.suckers==1 and town.count("store")==1,"Commit whole crate")
	card.close()
	check(town.plant_at(town.next_free_plot()) and not town.civic.projects.has("grove"),"First replant")
	var grow: Dictionary = town.plants().filter(func(q): return not q.old)[0]
	check(absf(town.minutes_left(grow)-1440)<.01,"One day to grow")
	main.story.pick_up(town.crates_at("store")[0].id)
	var next: int = town.next_free_plot()
	main.interactions.plant_carried(next)
	check(town.plots[next].planted and not world.carried and town.suckers == 0 and town.civic.projects.has("grove") and town.reserve==0,"Second planting completes grove immediately")
	clock.advance(240.01)
	await physics_frame
	await physics_frame
	for tree in town.plants():
		if tree.old: town.put_crate(town.harvest(tree.i),VL.STOREHOUSE)
	town.stock.add("wood",100)
	town.stock.add("scrap_metal",100)
	check(town.count("store")==2,"Both trees bear again on day one")
	town.hire("tomas","farmer")
	town.hire("chencho","farmer")
	await create_timer(.5).timeout
	check(game.quests.done("chencho") and town.civic.shipping,"Grove and two farmers: Captain Hale docks")
	check(game.quests.done("remedios"),"Chapel already open")
	game.quests.agree("alcazar")
	check(not game.quests._house_ready() and town.present().size()==4,"Cannot move in without beds")
	main._place_test_shelters()
	main.build_mode.spawn_by_id("bed","furniture",Vector3i(4,3,0))
	check(main.build_grid.homes.is_empty(),"No open walls")
	main.build_mode.spawn_by_id("wood_wall","edge",Vector4i(3,3,0,1))
	check(game.capital_beds().is_empty(),"Homes outside the family lot do not count")
	for edge in [Vector4i(-13,-5,0,0),Vector4i(-12,-5,0,0),Vector4i(-13,-4,0,0),Vector4i(-13,-5,0,1),Vector4i(-11,-5,0,1)]:
		main.build_mode.spawn_by_id("wood_wall","edge",edge)
	main.build_mode.spawn_by_id("wood_doorway","edge",Vector4i(-12,-4,0,0))
	for x in [-13,-12]:
		main.build_mode.spawn_by_id("wood_floor","cell",Vector3i(x,-5,0))
		main.build_mode.spawn_by_id("metal_roof","cell",Vector3i(x,-5,1))
		main.build_mode.spawn_by_id("bed","furniture",Vector3i(x,-5,0))
	check(game.quests._house_ready(),"Two beds in a finished room on the lot")
	game.quests.finish("alcazar")
	check(town.present().size()==6 and town.person("nena").job=="shipper","Family moves into custom room and ships")
	check(not town.earmark(true),"Cross locked without skill")
	town.hire("chencho","farmer")
	for i in 8: town.practice(town.person("chencho"))
	check(town.earmark(true) and town.count("store")==0,"Skilled grower uses two crates")
	town.plant_at(town.next_free_plot())
	var gold: Dictionary = town.plants().filter(func(q): return q.get("gold",false))[0]
	check(town.civic.projects.has("pump") and game.quests.has_water(),"Clean water")
	check(not main.company.unlocked(),"Jobs lesson before Chapter 2")
	game.start_staffing()
	main.story.card.close()
	for pair in [["lupe","guard"],["beto","guard"],["nico","shipper"],["tomas","logger"]]:
		if not town.hire(pair[0],pair[1]): town.assign(pair[0],pair[1])
	check(main.company.unlocked() and not main.company.s.invited,"Two requests and staffing unlock company")
	var cash: int = town.money
	check(town.dividend() and not town.dividend() and town.money==cash-6,"One payout per resident")
	town.civic.daily=true
	town.book(100,"finds","Test grant")
	for k in ["hospital","pool","founder","fruit"]: game.complete(k)
	game.toggle("hat")
	game.toggle("suit")
	await shot("grove")
	p.global_position = VL.at(Vector2(13,19))+Vector3.UP*.2
	for q in town.plants():
		if q.old:
			q.growth = 1.0
			town._restage(q)
	town.harvest(town.plants()[0].i)
	await shot("harvest")
	main.save_settlement()
	main.load_settlement()
	check(town.present().size()==6 and town.civic.suit and town.civic.projects.size()==8 and not town.civic.drops.is_empty(),"Projects, clothing and drops saved")
	gold = town.plots[gold.i]
	town.next_day()
	town.tick(0,town.minutes_left(gold)+.01)
	check(gold.stage==3,"Next day maturation")
	var id: int = town.harvest(gold.i)
	var before: int = town.money
	town.put_crate(id,VL.DOCK)
	check(town.money==before+town.trade.next_offer()+4 or town.money==before+4,"Sun Gold premium")
	town.payday()
	check(town.summary().dividends==6 and town.summary().wages>=6,"Wages and daily dividends ($%d)"%town.summary().wages)
	main.build_mode.destroy_piece(main.build_grid.furniture[Vector3i(-3,-15,0)])
	check(town.person("lupe").post==-1,"Guard returns to patrol")
	print("CAMPAIGN FAILURES ",failures)
	quit(1 if failures else 0)

