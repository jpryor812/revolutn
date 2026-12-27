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
	await click(button(g.ui.pop,"Open Shipping"))
	verify(g.page=="Shipping" and g.third,"Review contracts on foot")
	await key(KEY_L)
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
	print("SUMMARY ",failures," errors")
	quit(1 if failures else 0)
