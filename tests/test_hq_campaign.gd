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
	check(g.s.econ.fleet.size()==1 and g.s.vehicles.size()==1,"One schooner and cart")
	for group in g.ui.GROUPS:
		for page in g.ui.GROUPS[group]:
			g.show_page(page)
			for i in 3:await process_frame
			check(g.ui.body.get_child_count()>0 and g.ui.body.size.x<=g.ui.scroll.size.x+2,"Open "+page+" within panel width")
	g.close_page()
	g.set_third(true)
	g.build.choose("scout")
	check(g.build.commit([Vector2(24,-20)]),"Place from third person")
	g.set_third(false)
	g.build.choose("church")
	check(g.build.commit([Vector2(48,-20)]),"Place from overhead")
	g.build.cancel()
	g.economy.sign(g.s.econ.offers[0].id)
	var initial=g.s.cash
	advance(14)
	check(g.sites("scout").size()==1,"Scouting office completed")
	check(g.save_game(),"Manual save")
	var balance=g.s.cash
	advance(36)
	check(g.s.orders>0 and g.s.sales>0,"First export pays")
	check(g.s.villages[0].seen,"Scouts discover first village")
	var result=g.s.orders
	check(g.load_game() and g.s.cash==balance,"Restore in-transit export")
	g.paused=true
	advance(36)
	check(g.s.orders==result and g.s.cash>initial,"Revenue reconciles after reload")
	g.council.visit(0)
	check(g.third and not g.land.visible and g.mission=="village","Bounded village visit")
	g.combat.player.position=Vector3(0,0,-6)
	g.council.interact()
	check(g.ui.pop.visible,"Meet chair")
	dismiss()
	g.council.defend(0)
	check(g.battle and g.combat.running,"Pledge triggers active defense")
	g.combat.resolve(true)
	dismiss()
	check(g.s.villages[0].partner and not g.mission and g.land.visible and not g.battle,"Defense grants partnership and returns home")
	g.start_home("infantry",6)
	advance(1)
	g.combat.resolve(true)
	dismiss()
	check(g.s.wins==1 and not g.battle,"Home victory counted")
	var count=g.s.people.size()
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
