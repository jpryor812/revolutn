extends SceneTree
var errors = 0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	play.call_deferred()

func play():
	var main = load("res://scenes/standalone.tscn").instantiate()
	main.save_path = "user://village_progress_test.json"
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main._enter_settlement()
	var game = main.estate
	var league = game.league
	var t = game.t
	var race = league.race
	var clock = game.clock
	var tree = league.Lab.state(league.s)
	var first = tree.target
	var money = t.money
	game.fund(first)
	check(money==t.money,"Research requires a working lab")
	t.set_facilities({"research_bench":1})
	var p=t.with_job("farmer").back()
	p.job="botanist"
	main.management.panel.open("Lab")
	var days = league.Lab.remaining(t,league.s,first)
	game.fund(first)
	game.fund(first)
	check(league.Lab.remaining(t,league.s,first)==days-1 and t.money==money-100,"One grant advances one staffed lab day")
	main.management.leave(true)
	# Set up an incumbent and challenge its share from the desk.
	var v=league.s.villages[1]
	league.find_village(v,1)
	league.settle_village(v,1)
	league.find_village(v,0)
	t.book(1100000,"finds","Test capital")
	check(v.seen[0] and v.owner==1 and not game.possible(v),"Scouting can uncover a rival pact")
	v.hired=clock.day-6
	v.support[0]=90
	check(league.Councils.offer(league,v,0,10),"Challenge with 10 percent")
	if v.has("vote"):
		v.vote.until=league.now()
		league.Councils.settle(league,v)
		check(v.owner==-1 and v.get("mandate",false) and game.possible(v),"Vote grants first claim, not a free pact")
	# Isolate the final objective by crediting the completed achievements.
	race.state.marks[0]=range(25)
	race.launch(0)
	check(race.state.attempt.get("who",-1)==0,"Independence funded")
	if not race.state.attempt:
		quit(1)
		return
	race.action("exports")
	var deadline=int(race.state.attempt.end)
	clock.day=int(deadline/1440)-1
	clock.minute=1320.
	t.day=clock.day
	t.minute=clock.minute
	race.tick()
	check(race.state.attempt.wave and not main.expedition.camps,"Final watch takes place at home")
	clock.advance(60)
	var raid=main.town_world.raid
	check(raid.active and raid.soldiers.any(func(a):return a.kind=="heavy"),"Final assault uses the village garrison")
	for i in 300:
		if not raid.active: break
		for row in raid.soldiers:
			if is_instance_valid(row.who) and row.who.is_alive(): row.who.take_damage(10000.)
		await physics_frame
	check(not raid.active and race.state.attempt.gate,"Holding home satisfies the final defense")
	clock.day=int(deadline/1440)
	clock.minute=deadline%1440
	race.tick()
	check(league.won and race.state.winner==0,"Victory without an expedition")
	print("VILLAGE PROGRESS FAILURES ",errors)
	quit(errors)
