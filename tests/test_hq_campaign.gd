extends SceneTree
var g
var errors=0
func check(ok,name):
	print("PASS " if ok else "FAIL ",name)
	if not ok:errors+=1
func _initialize():run.call_deferred()
func dismiss():
	g.ui.pop.hide()
	g.pending.clear()
func talk():
	for down in [true,false]:
		var ev=InputEventKey.new()
		ev.keycode=KEY_E
		ev.pressed=down
		root.push_input(ev,true)
	await process_frame

func advance(n):
	for j in int(n*4):
		g.step(.25)
		dismiss()
func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.save_path="user://integration-%d.save"%OS.get_process_id()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	g.paused=true
	check(g.ready_game and g.population()==12 and g.sites("farm").size()==4,"Starting village and four blocks")
	check(g.s.beds==12 and g.s.food>=12 and g.s.water>=12,"Initial services")
	check(g.s.econ.fleet.size()==1 and g.s.vehicles.is_empty() and g.s.metal==0,"One schooner, no cart and no metal")
	for group in g.ui.GROUPS:
		for page in g.ui.GROUPS[group]:
			g.show_page(page)
			for i in 3:await process_frame
			check(g.ui.body.get_child_count()>0 and g.ui.body.size.x<=g.ui.scroll.size.x+2,"Open "+page+" within panel width")
	g.close_page()
	g.set_third(true)
	g.build.choose("well")
	check(g.build.commit([Vector2(40,10)]),"Place from third person")
	g.set_third(false)
	g.build.choose("church")
	check(g.build.commit([Vector2(20,-3)]),"Place from overhead")
	g.build.cancel()
	g.economy.buy_rig("small")
	g.economy.sign(g.s.econ.offers[0].id)
	# Keep the scripted home battle below separate from the three-week survey.
	g.s.defense.due=g.now()+120.
	var opening_cost=g.wages()+g.economy.bill()
	var initial=g.s.cash
	advance(14)
	check(not g.sites("scout") and g.council.c.search>0,"Scout searches without an office")
	g.show_page("Villages")
	var labels=g.ui.body.find_children("*","Label",true,false)
	check(labels.any(func(label):return " wk left" in label.text),"Live village survey uses weeks")
	g.close_page()
	check(g.save_game(),"Manual save")
	var balance=g.s.cash
	advance(72)
	check(g.s.orders>0 and g.s.sales>0,"First export pays")
	check(g.ui.next_task()[0]=="Shipping","A fulfilled order prompts another sale")
	g.ui.flash_time=0.
	g.ui.turn_refresh=0.
	g.ui.frame(0.)
	check(g.ui.turn_button.text=="Sign contracts","A new contract prompt stays visible on the map")
	g.ui.turn_button.pressed.emit()
	check(g.page=="Shipping","Action prompt opens the order book")
	check(not g.ui.next_task() or g.ui.next_task()[0]!="Shipping","Opening Shipping acknowledges the sale")
	g.close_page()
	check(g.s.villages[0].seen,"Scouts discover first village")
	var result=g.s.orders
	var closing=g.s.cash
	check(closing==initial+313-3*opening_cost,"One $313 starter order pays against three weeks of wages and fleet bills")
	check(g.load_game() and g.s.cash==balance,"Restore in-transit export")
	g.paused=true
	advance(72)
	check(g.s.orders==result and g.s.cash==closing and g.s.sales==313,"Revenue reconciles after reload")
	g.council.visit(0)
	check(g.third and not g.land.visible and g.mission=="village","Bounded village visit")
	g.combat.player.position=Vector3(0,0,-6)
	await talk()
	check(g.ui.pop.visible,"Meet chair")
	dismiss()
	g.council.defend(0)
	check(g.battle and g.combat.running,"Pledge triggers active defense")
	g.combat.resolve(true)
	check(not g.s.villages[0].partner and g.mission=="village" and g.combat.site.chair.visible and not g.battle,"Defense ends at the village matriarch without charging a share")
	g.combat.player.position=Vector3(0,0,12)
	await talk()
	check(not g.ui.pop.visible,"Walk back to the matriarch before discussing the pact")
	g.leave_site()
	g.council.visit(0)
	g.combat.player.position=Vector3(0,0,-6)
	await talk()
	var sign=g.ui.dialog.find_children("*","Button",true,false).filter(func(b):return "contract revenue" in b.text)
	check(g.ui.pop.visible and sign.size()==1,"Can return to sign after leaving without repeating the fight")
	if sign:sign[0].pressed.emit()
	check(g.s.villages[0].partner and not g.mission and g.land.visible and g.page=="Villages" and g.council.choosing==0,"Offer revenue to open the resident list")
	var pop=g.population()
	var local=g.s.villages[0].population
	var picks=g.s.villages[0].picks
	for j in [0,1,2,3]:
		for frame in 3:await process_frame
		var name=picks[j].name
		var choices=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.text.ends_with(name))
		check(choices.size()==1 and choices[0].disabled==(j==1),"Resident picker offers each candidate and disables a second expert")
		if choices and not choices[0].disabled:choices[0].pressed.emit()
	check(picks[0].on and not picks[1].on,"Only one expert may move")
	var expert=picks[0].name
	for frame in 3:await process_frame
	var submit=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Welcome new citizens"))
	check(submit.size()==1 and not submit[0].disabled and g.ui.body.size.x<=g.ui.scroll.size.x+2,"Resident list fits the panel and allows confirmation")
	if submit:submit[0].pressed.emit()
	check(g.page=="Hiring" and g.s.people[-3].name.begins_with(expert) and g.s.people[-3].skills.values().max()==3,"Hire the selected expert with the advertised skills")
	g.close_page()
	check(g.population()==pop+3 and g.s.villages[0].population==local-3 and g.s.villages[0].migrants==2,"Move part of the village workforce")
	g.start_home("infantry",6)
	advance(1)
	g.combat.resolve(true)
	dismiss()
	check(g.s.wins==1 and not g.battle,"Home victory counted")
	var count=g.s.people.size()
	g.race.open_contest(false)
	g.race.r.cards[0].daily=40
	g.race.decide(g.race.r.cards[0])
	check(g.population()==count+1 and g.s.people.back().salary==40,"Builder specialist joins at agreed wage")
	dismiss()
	g.race.r.marks=range(25)
	g.s.cash=500000
	g.race.launch()
	check(g.s.cash==0 and g.combat.running and g.combat.friends.size()==g.workers_available(),"Palace mobilization and stake")
	g.combat.resolve(true)
	check(g.s.race.win=="Your company","Winning revolution")
	dismiss()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.save_path))
	print("SUMMARY ",errors," errors")
	quit(errors)
