extends SceneTree
var g
var errors=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:errors+=1

func hire():
	g.race.open_contest(false)
	var c=g.s.race.cards.front()
	g.race.adjust(c,18)
	g.race.decide(c)
	check(c.winner=="Your company" and g.race.Perks.has(g.s,c.role),"First signing unlocks "+c.role)
	g.ui.pop.hide()
	g.pending.clear()

func _initialize():run.call_deferred()

func weekly_skills():
	var game=load("res://scenes/hq.tscn").instantiate()
	game.intro=false
	root.add_child(game)
	game.s.level=15
	game.ui.open_skills()
	var tree=game.ui.skills
	var sim=game.economy
	for i in range(20,30):tree.learn(str(i))
	check(sim.shelf_life()==96 and sim.shelf_life(true)==120,"Preservationist adds one full week to both storage types")
	check("exclusive" in tree.skill_effect(0) and "$1.25" in tree.skill_effect(3) and "one extra week" in tree.skill_effect(29),"Weekly skill text matches the contract and storage rules")
	game.ui.close_skills()
	for id in sim.e.blooms:sim.e.blooms[id]=24.
	var desk=game.town.desk
	desk.petition={"kind":"church","existing":[],"by":72.}
	game.place("church",Vector2(90,25))
	game.town.petition()
	var plan=sim.project(3)
	check(plan[1].picked>plan[2].picked and plan[2].picked>0,"Only the next weekly harvest includes the petition bonus in the forecast")
	for week in [1,2]:
		for i in 96:game.step(.25)
		check(plan[week].picked==sim.e.today.picked,"Petition forecast matches actual harvest in Week %d"%(week+1))
	# Let the focus overlay attach its deferred vignette before tearing down the scene.
	await process_frame
	game.free()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	await weekly_skills()
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	var sim=g.economy
	var b=g.build
	var r=g.race
	var costs={"band":300,"statue":750,"house":1500,"boat":2700,"share":0,"job":0}
	for id in costs:
		check(2*r.Rules.promise_cost(r.Rules.promise(id))==costs[id],"Full promise amount for "+id)
	var original=sim.e.offers[0]
	var price=sim.price(original)
	sim.sign(original.id)
	var crop=sim.insights.reachable*4.
	var well=b.C.ITEMS.well
	var full=well.cash
	var prior=g.s.cash
	var home=g.place("cottage",Vector2(20,-3))
	home.hp=50.
	b.repair(home)
	var repair_cost=prior-g.s.cash
	hire()
	check(repair_cost>0 and home.repair.bill.cash==repair_cost,"Existing repair keeps its cost")
	b.scrap(home)
	check(g.s.cash==prior,"Pre-perk repair refunded at original cost")
	var discounted=roundi(full*.9)
	g.s.cash=discounted
	check(b.can_afford(well,1) and b.price(well,1).begins_with("$%d "%discounted),"Build quote and affordability agree")
	b.choose("well")
	var placed=b.commit([Vector2(40,10)])
	check(placed and g.s.cash==0,"Builders charge the discounted cash price")
	if placed:b.scrap(g.s.buildings.back())
	check(g.s.cash==discounted,"Dismantling never refunds more than paid")
	g.s.cash=prior
	check(b.queue_upgrade("grading","Grade",sim.upgrade_cost("grading"),16.) and g.s.cash==prior-198,"Discount applies to queued construction")
	b.cancel_upgrade(g.s.upgrades.front())
	check(g.s.cash==prior,"Cancelled upgrade returns discounted charge")
	hire()
	check(original.price==price and is_equal_approx(sim.price(original),roundi(price*1.05*100.)/100.),"New offers improve to the nearest cent while the signed order keeps its price")
	hire()
	check(crop>0 and is_equal_approx(sim.insights.crop,crop*g.s.bonus*1.10),"Plantation output increases immediately")
	hire()
	check(r.Perks.guard_accuracy(g.s,2)==35 and r.Perks.guard_accuracy(g.s,10)==75,"Guard and turret accuracy gain five points")
	hire()
	check(g.town.research_days("Cavendish",3)==20 and g.town.research_days("Cavendish",10,1)==3,"Lab reduces remaining project length after staff bonuses")
	hire()
	check(g.council.survey_hours("village",1)==72.,"Introductory village still takes three weeks")
	g.council.c.contacts=1
	g.council.c.leads=1
	check(is_equal_approx(g.council.survey_hours("village",1),230.4) and is_equal_approx(g.council.survey_hours("specialist",10),144.),"Both subsequent searches are 20% shorter")
	hire()
	check(is_equal_approx(r.recruit_hours(1),142.8),"Each recruiter takes 15% less time")
	hire()
	check(g.s.race.perks.size()==7 and b.cash_cost(well)==discounted,"Repeated profession does not stack")
	var path="user://specialist-perks.save"
	g.s.race.erase("perks")
	check(g.write_save(path) and g.load_game(path) and g.s.race.perks.size()==7 and is_equal_approx(sim.insights.crop,crop*g.s.bonus*1.10),"Existing saves rebuild bonuses from signings before forecasting")
	print("SUMMARY ",errors," errors")
	quit(errors)
