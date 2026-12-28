extends "res://tests/test_hq_controls.gd"

func snap(label):
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://hq-"+label+".png")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-ferry-auto.save"
	g.save_path="user://test-ferry-manual.save"
	root.add_child(g)
	current_scene=g
	for i in 5:await process_frame
	await click(button(g.ui.pop,"Land at"))
	var pier=g.landing
	var hero=g.combat.player
	verify(g.third and pier.stage=="landing" and g.population()==10,"New founder starts aboard in third person")
	await snap("Approach")
	pier.frame(4.5)
	verify(pier.stage=="hale" and g.combat.can_walk(g.combat.planar(hero.position)),"Safe landing")
	await snap("Pier")
	await key(KEY_E)
	verify(not g.ui.pop.visible,"Remedios is not on the dock")
	await key(KEY_L)
	verify(g.page=="Ledger" and not g.third,"L opens the ledger on arrival")
	await key(KEY_ESCAPE)
	verify(g.third and not g.page,"Esc returns to the pier")
	g.combat.move_dir=Vector3.FORWARD
	for step in 650:
		g.combat.step_hero(1./30.)
		if pier.nearby():break
	g.combat.move_dir=Vector3.ZERO
	verify(pier.nearby() and hero.position.z<19.,"Walk from landing through the village to Doña Remedios")
	await key(KEY_E)
	verify(not g.sites("farm") and not g.sites("warehouse") and not hero.armed,"No farm, storage or revolver on arrival")
	await snap("Charter")
	await click(button(g.ui.pop,"Buy the village"))
	verify(g.s.charter and g.page=="Build" and g.s.cash==7000,"Matriarch sells the land and opens Build")
	await snap("Plantation")
	await click(button(g.ui.body,"Choose site"))
	verify(not g.build.commit(g.build.path(Vector2.ZERO)) and g.s.cash==7000,"No charge for invalid planting")
	var pt=Vector2(-55,9)
	var pixel=g.camera.unproject_position(g.land.ground(pt))
	var move=InputEventMouseMotion.new()
	move.position=pixel
	root.push_input(move,true)
	await process_frame
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=pixel
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)
	await process_frame
	verify(g.sites("farm").size()==4 and g.economy.insights.trees==40 and g.s.cash==6560,"One field placement plants 40 productive trees")
	await snap("Grove")
	await click(button(g.ui.pop,"Meet the arrivals"))
	verify(pier.stage=="incoming" and pier.guests.size()==2,"Two interviewees on the ferry")
	pier.frame(2.2)
	verify(pier.guests.all(func(a):return a.global_position.distance_to(pier.boat.global_position)<2.3),"Passengers ride on the moving boat")
	g.yaw=-.7
	await snap("Ferry")
	pier.frame(4.)
	g.yaw=-.22
	hero.position=pier.position+Vector3(0,.95,20.)
	await snap("Arrivals")
	await key(KEY_E)
	await click(button(g.ui.pop,"Welcome"))
	verify(g.population()==11 and g.s.people.back().role=="idle" and g.s.passengers.size()==1,"First arrival awaits assignment")
	verify(g.save_game() and g.load_game() and pier.guests.size()==1,"Resume between interviews")
	await process_frame
	hero.position=pier.position+Vector3(0,.95,18.)
	await key(KEY_E)
	await click(button(g.ui.pop,"Welcome"))
	await click(button(g.ui.pop,"Open Hiring"))
	verify(g.ui.sidebar.size.x<=root.get_visible_rect().size.x*.505 and not g.third,"Half screen hiring over the estate")
	verify(g.page=="Hiring" and g.population()==12 and button(g.ui.body,"Confirm jobs").disabled,"Hiring requires two jobs")
	var original=g.s.duplicate(true)
	var farmer=g.s.people[0]
	var preview=g.ui.sidebar.estate_preview([farmer,"salesperson"])
	verify(preview.rows[0][2]<preview.rows[0][1] and preview.rows[1][2]!=preview.rows[1][1] and g.s==original,"Hover compares losing field output and gaining sales without changing the roster")
	await snap("Jobs")
	for j in 2:
		var jobs=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.has_meta("person"))
		verify(jobs.size()==12*9,"All twelve residents and nine professions")
		var selected=jobs.filter(func(b):return b.get_meta("person")==g.s.arrivals[j] and b.get_meta("job")==["farmer","builder"][j])
		await click(selected[0])
	verify(g.s.people[-2].role=="farmer" and g.s.people[-1].role=="builder","Hiring actually assigns both workers")
	await click(button(g.ui.body,"Confirm jobs"))
	verify(pier.stage=="workshop" and not hero.armed and not g.s.defense.warned,"Protection briefing precedes the clock")
	await click(button(g.ui.pop,"Walk to"))
	await key(KEY_E)
	verify(not g.ui.pop.visible,"Crafting requires visiting the office")
	# Walk the pier, ramp and avenue instead of bypassing them with P.
	g.combat.move_dir=Vector3.FORWARD
	for i in 700:
		g.combat.step_hero(.025)
		if hero.position.z<=8.5:break
	g.combat.move_dir=Vector3.ZERO
	verify(hero.position.z<=8.5,"The path from the pier to the office is walkable")
	await key(KEY_P)
	await snap("Bench")
	await key(KEY_E)
	await click(button(g.ui.pop,"Craft banana"))
	verify(hero.armed and g.s.crafted and g.s.wood==86 and g.s.metal==43,"Bench consumes materials to equip revolver")
	verify(g.save_game() and g.load_game() and g.page=="Build" and hero.armed,"Save keeps workshop completion and reopens next project")
	for i in 3:await process_frame
	await click(button(g.ui.body,"Build at"))
	verify(g.sites("warehouse").size()==1 and g.economy.road.storage==160,"Warehouse connects the fruit supply")
	await click(button(g.ui.body,"Build at"))
	verify(g.sites("barricade").size()==2 and not pier.opening,"Barricades complete preparation")
	verify(g.ui.pop.visible and g.s.defense.warned and g.s.defense.due==g.now()+1.,"One-hour countdown after preparation")
	await snap("FirstWarning")
	await click(button(g.ui.pop,"Review defenses"))
	verify(g.paused and not g.third and g.page=="Defense","Optional defense planning stops the clock")
	verify(g.save_game() and g.load_game() and g.paused and g.page=="Defense","Resume the briefing without losing preparation time")
	for i in 3:await process_frame
	await click(button(g.ui.body,"Join the guards"))
	verify(g.battle and g.third and not g.frozen() and g.combat.remaining()==6 and hero.position.z<0,"Muster at the north road with six attackers")
	verify(g.combat.friends.filter(func(a):return a.armed).size()==2 and "Aim" in g.combat.context_hint(),"Two starting guards and live tutorial hints")
	await snap("FirstDefense")
	g.combat.hp=45
	verify("H   Eat" in g.combat.context_hint(),"Low health replaces aiming guidance")
	await key(KEY_H)
	verify(g.combat.hp==55,"H heals in the opening fight")
	g.combat.hp=100
	await defend_patrol()
	verify(not g.battle and g.s.wins==1 and g.s.kills==6 and g.s.defense.raids==1,"First defense counts once")
	verify(not g.s.defense.has("tutorial") and not g.s.defense.warned and g.s.defense.due>g.now()+50.,"Regular patrol schedule resumes")
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Open Shipping"))
	verify(g.page=="Shipping" and not g.third,"Shipping follows defense in builder view")
	await key(KEY_ESCAPE)
	await key(KEY_TAB)
	hero.position=g.land.ground(Vector2(0,89))
	await key(KEY_E)
	verify(g.page=="Market","Hale sells supplies from the end of the pier")
	await key(KEY_ESCAPE)
	await key(KEY_TAB)
	verify(not g.third,"Builder view available")
	g.race.arrive()
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Meet at"))
	pier.frame(6.2)
	verify(g.third and pier.stage=="meet" and g.population()==12,"Radio applicants also wait at the dock")
	hero.position=pier.position+Vector3(0,.95,18.)
	await key(KEY_E)
	await click(button(g.ui.pop,"Decline"))
	verify(g.population()==12 and not pier.stage,"Declining an applicant costs no bed")
	g.race.arrive()
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Meet at"))
	pier.frame(6.2)
	hero.position=pier.position+Vector3(0,.95,18.)
	await key(KEY_E)
	await click(button(g.ui.pop,"Welcome aboard"))
	verify(g.population()==13 and g.page=="Hiring" and g.s.people.back().role=="idle","Later arrivals also open all-resident Hiring")
	await key(KEY_ESCAPE)
	# Revisit the planning save and let the patrol reach town on the clock.
	verify(g.load_game() and g.s.defense.get("tutorial",false),"Preparation save still has the first patrol")
	await key(KEY_SPACE)
	g.step(.75)
	verify(not g.battle and g.s.defense.warned,"No early attack during preparation")
	g.step(.25)
	verify(g.battle and g.combat.remaining()==6,"Patrol arrives at the one-hour deadline")
	g.combat.resolve(false)
	verify(not g.s.defense.has("tutorial") and not g.s.wins and button(g.ui.pop,"Inspect damage")!=null,"A lost defense offers repair and recovery without a false victory")
	print("SUMMARY ",failures," errors")
	quit(1 if failures else 0)
