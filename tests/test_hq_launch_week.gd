extends "res://tests/test_hq_controls.gd"

func settle():
	for i in 4:await process_frame

func clear_notices(prefix=""):
	for i in 15:
		if not g.ui.pop.visible or (prefix and button(g.ui.pop,prefix)):break
		g.ui.choose(Callable())
	await settle()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	g=load("res://scenes/hq.tscn").instantiate()
	g.save_path="user://launch-week.save"
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	verify(g.now()==0.,"Overhead starts in planning")
	g.s.defense.due=175.
	g.s.defense.orders=true
	g.s.trade_intro="scout"
	g.ui.coach.finish(g)
	g.economy.buy_rig("small")
	g.economy.sign(g.s.econ.offers[0].id)
	g.economy.frame(.01)
	g.ui.frame(0.)
	var hull=g.economy.visuals.ships.front()
	verify("Next shipment" in g.ui.raid_timer.text and "troops" not in g.ui.raid_timer.text,"The next shipment is visible but a future raid is hidden")
	verify("/50 crates" in hull.get_child(1).text and "Full in" in hull.get_child(2).text and "Sails in" in hull.get_child(3).text,"Hull shows load, completion and departure")
	g.land.refresh()
	for on_foot in [false,true]:
		g.set_third(on_foot)
		var carried=false
		for i in 300:
			g.land.frame(.1)
			if g.land.bodies.values().any(func(info):return info.delivery and info.rig.gesture=="carry_crate"):
				carried=true
				break
		verify(g.land.residents.visible and carried,"Crate carried to warehouse, third person = "+str(on_foot))
	g.set_third(false)
	var last=g.s.econ.offers[0].id
	verify(g.s.launch_week.cart=="waiting" and g.save_game() and g.load_game(),"Save and resume before the convoy")
	g.turns.advance(g)
	verify(not g.town.desk.petition and g.s.council.convoy<0,"First convoy reserves the week before building petitions")
	await clear_notices("Later   •   Republic")
	verify(g.s.econ.offers[0].id>last and g.s.week==2,"New offers for turn two")
	verify(g.ui.pop.visible and g.frozen() and g.s.launch_week.cart=="offered","Cart interrupts at the weekly boundary")
	await click(button(g.ui.pop,"Later"))
	g.show_page("Villages")
	await settle()
	verify(button(g.ui.body,"Intercept supply cart")!=null,"Deferred cart remains in Villages")
	g.close_page()
	var scouts=g.s.council.specialist_progress
	g.turns.advance(g)
	await clear_notices("Build   •   Company")
	verify(g.s.race.cards.size()==1 and g.s.launch_week.cart=="missed","No duplicate find and fallback when cart expires")
	await click(button(g.ui.pop,"Build"))
	verify(g.page=="Build" and g.build.requested=="generator","Supply prompt opens generator")
	await clear_notices("Make an offer")
	verify(g.s.race.cards.size()==1 and g.s.race.cards[0].finder==0 and g.s.council.specialist_progress>=scouts,"Lucky evening discovery leaves searches intact")
	await click(button(g.ui.pop,"Make an offer"))
	var file=g.race.specialists.card
	verify(g.page=="Recruiting" and file.is_open and g.frozen(),"Original recruiting page opens with coach")
	for prefix in ["Next","Next","Finish recruiting"]:await click(button(file,prefix))
	verify(file.is_open and file.choose("Offer salary"),"Finder is prompted to qualify before finishing")
	await settle()
	await click(button(file,"+1"))
	verify(g.s.race.cards[0].daily==1,"Real salary control works during lesson")
	await click(button(file,"Finish recruiting"))
	verify(not g.frozen() and g.s.launch_week.lesson==-1,"Finishing promises lesson returns to planning")
	g.close_page()
	verify(g.save_game() and g.load_game(),"Reload after lucky discovery")
	g.show_page("Build")
	await settle()
	g.s.metal=30
	for kind in ["generator","radio"]:
		await click(button(g.ui.lesson_body,"Place "+kind))
		verify(g.build.selected==kind and g.build.commit([Vector2(40,10 if kind=="generator" else 20)]),"Place "+kind+" from coach")
		g.build.cancel()
		g.show_page("Build")
		await settle()
	g.build.update_timers()
	var b=g.s.buildings.back()
	var tag=g.land.structures[b.id].node.get_node_or_null("Completion")
	verify(tag and tag.text=="1 Week Left" and g.build.site_time_left(b)==tag.text and g.build.time_left(55.)=="2 Weeks Left","One construction timer includes queued work without percentages")
	g.close_page()
	for i in 2:
		g.turns.advance(g)
		await clear_notices()
	verify(g.race.powered_towers()==1 and g.s.launch_week.radio,"Generator and tower come online")
	var desk=g.town.desk
	var council=g.s.council
	desk.next=g.now()
	desk.petition={"kind":"church","existing":[],"by":g.now()+72.}
	g.s.defense.due=g.now()+1.
	council.village_event=0.
	council.next_cart=g.now()
	g.turns.advance(g)
	verify(not g.s.get("attack_pending",false) and council.convoy<0 and desk.petition,"An unresolved request defers both a raid and a scout wagon")
	await clear_notices()
	g.place("church",Vector2(96,40))
	g.turns.advance(g)
	verify(g.s.get("attack_pending",false) and not desk.petition and council.convoy<0,"Completing the petition releases the raid, not the wagon")
	await clear_notices()
	g.s.erase("attack_pending")
	g.combat.schedule()
	g.council.report("village")
	verify(council.convoy<0,"A second surprise cannot open after a raid in the same week")
	desk.next=g.now()+168.
	g.turns.advance(g)
	verify(council.convoy>g.now(),"The next free week can offer the delayed convoy")
	print("SUMMARY ",failures," errors")
	quit(failures)
