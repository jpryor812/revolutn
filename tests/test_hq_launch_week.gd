extends "res://tests/test_hq_controls.gd"

func settle():
	for i in 4:await process_frame

func advance(to):
	while g.now()<to:
		if g.ui.pop.visible:g.ui.pop.hide()
		g.step(.25)

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	g=load("res://scenes/hq.tscn").instantiate()
	g.save_path="user://launch-week.save"
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	verify(g.day.rate(g)==4.,"Overhead starts at 4×")
	g.s.defense.due=175.
	g.s.defense.orders=true
	g.s.trade_intro="scout"
	g.ui.coach.finish(g)
	g.economy.buy_rig("small")
	g.economy.sign(g.s.econ.offers[0].id)
	g.economy.frame(.01)
	g.ui.frame(0.)
	var hull=g.economy.visuals.ships.front()
	verify("Next shipment" in g.ui.raid_timer.text and "troops" in g.ui.raid_timer.text,"Troop and departure clocks appear together")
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
	var day=g.s.launch_week.morning
	var last=g.s.econ.offers[0].id
	advance(day+5.75)
	verify(g.s.econ.offers[0].id==last,"No premature replacement of morning offers")
	advance(day+6)
	verify(g.s.econ.offers[0].id>last and "New contracts" in g.ui.alert.text,"New contracts and flash at 06:00")
	advance(day+11.75)
	verify(g.s.launch_week.cart=="waiting" and g.save_game() and g.load_game(),"Save and resume before the convoy")
	advance(day+12)
	await settle()
	verify(g.ui.pop.visible and g.frozen() and g.s.launch_week.cart=="offered","Cart interrupts at noon")
	await click(button(g.ui.pop,"Later"))
	g.show_page("Villages")
	await settle()
	verify(button(g.ui.body,"Intercept supply cart")!=null,"Deferred cart remains in Villages")
	g.close_page()
	advance(day+19.75)
	var scouts=g.s.council.specialist_progress
	advance(day+20)
	await settle()
	verify(g.s.race.cards.size()==1 and g.s.race.cards[0].finder==0 and g.s.council.specialist_progress>=scouts,"Lucky evening discovery leaves searches intact")
	await click(button(g.ui.pop,"Make an offer"))
	var file=g.race.specialists.card
	verify(g.page=="Recruiting" and file.is_open and g.frozen(),"Original recruiting page opens with coach")
	for prefix in ["Next","Next","+1"]:await click(button(file,prefix))
	verify(g.s.race.cards[0].daily==1,"Real salary control works during lesson")
	await click(button(file,"Finish lesson"))
	verify(not g.frozen() and g.s.launch_week.lesson==-1,"Finishing promises lesson resumes the clock")
	g.close_page()
	verify(g.save_game() and g.load_game(),"Reload after lucky discovery")
	advance(day+36)
	await settle()
	verify(g.s.race.cards.size()==1 and g.s.launch_week.cart=="missed","No duplicate find and fallback when cart expires")
	await click(button(g.ui.pop,"Build"))
	verify(g.page=="Build" and g.build.requested=="generator","Supply prompt opens generator")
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
	verify(tag and "h " in tag.text and "m" in tag.text,"Construction timer includes queued work")
	g.close_page()
	advance(day+60)
	verify(g.race.powered_towers()==1 and g.s.launch_week.radio,"Generator and tower come online")
	print("SUMMARY ",failures," errors")
	quit(failures)
