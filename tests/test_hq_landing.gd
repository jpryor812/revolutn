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
	await click(button(g.ui.pop,"I’ll meet"))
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
	await snap("Offer")
	await click(button(g.ui.pop,"Farmer"))
	verify(g.population()==11 and g.s.people.back().role=="farmer" and g.s.passengers.size()==1,"First hire has a job")
	verify(g.save_game() and g.load_game() and pier.guests.size()==1,"Resume between interviews")
	await process_frame
	hero.position=pier.position+Vector3(0,.95,18.)
	await key(KEY_E)
	await click(button(g.ui.pop,"Welcome"))
	await click(button(g.ui.pop,"Builder"))
	verify(g.population()==12 and g.s.people.back().role=="builder" and not pier.opening and not g.mission,"Return to estate play without a mission")
	verify(g.ui.pop.visible and g.s.defense.warned and g.s.defense.due==g.now()+1.,"Hale warns of the first collection after both hires")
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
	await key(KEY_L)
	await key(KEY_TAB)
	hero.position=g.land.ground(Vector2(0,89))
	await key(KEY_E)
	verify(g.page=="Market","Hale sells supplies from the end of the pier")
	await key(KEY_L)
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
