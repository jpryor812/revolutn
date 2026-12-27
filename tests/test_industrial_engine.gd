extends SceneTree
## Seed the real league immediately before launch. No scripted cash or orders.
## Accelerated sampling, not a timed human playthrough. Every 2 h includes both bid cutoffs.
var failures=0
func _initialize(): run.call_deferred()
func run():
	var start=Time.get_ticks_msec()
	seed(1910)   # Hold world layout fixed before applying each business seed.
	var seeds=[1910,1923,1946,1959,1975,1881,1894,1906,1938,1968]
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/banana_engine_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for j in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	for j in 3: await physics_frame
	m.story.card.close()
	var t=m.expedition.t
	var home=t.save_state().duplicate(true)
	var state=m.company.s.duplicate(true)
	var clock=m.day.clock
	var day=clock.day
	var minute=clock.minute
	# Restore the same starting state between campaigns. Reuse terrain only.
	for value in seeds:
		clock.day=day
		clock.minute=minute
		t.load_state(home.duplicate(true))
		m.company.s.clear()
		m.company.s.merge(state.duplicate(true))
		m.company.competition.restore()
		play(value,m)
	print("ENGINE seconds ",(Time.get_ticks_msec()-start)*.001," failures ",failures)
	quit(failures)

func play(value,m):
	var g=m.company.competition
	var t=m.expedition.t
	m.company.s.invited=true
	t.civic.shipping=true
	seed(value)
	g.launch()
	var clock=m.day.clock
	var race=g.race
	m.story.card.close()
	var marks=[{},{},{},{}]
	var declaration=0
	var finish=0
	for d in range(2,66):
		clock.day=d
		t.day=d
		clock.minute=0
		t.minute=0
		g.morning(d)
		for hour in range(0,24,2):
			clock.minute=hour*60
			t.minute=clock.minute
			if hour==10: g.race.morning(d)
			g.tick()
			if race.state.attempt and not declaration:
				declaration=d
				if race.state.attempt.who==0: failures+=1
				else: marks[race.state.attempt.who].cash=marks[race.state.attempt.who].get("cash",d)
			if g.won:
				finish=d
				break
		for i in range(1,4):
			var f=g.s.firms[i]
			var stats=race.finances(i)
			var dates=marks[i]
			if f.cash>=500000 and not dates.has("cash"): dates.cash=d
			if stats.value>=5000000 and not dates.has("value"): dates.value=d
			if race.eligible(i) and not dates.has("marks"): dates.marks=d
			if "liner" in f.fleet and not dates.has("liner"): dates.liner=d
			if f.grown>=25000 and not dates.has("crop"): dates.crop=d
			if d==26:
				dates.d26=[race.count(i),roundi(f.cash),stats.value]
				dates.groups=[race.count(i,0),race.count(i,1),race.count(i,2),race.count(i,3),race.count(i,4)]
		if g.won: break
	var winner=race.state.winner
	print("RESULT ",value," declaration ",declaration," victory ",finish," winner ",winner," links ",t.civic.get("us_links",{}).size())
	if winner<=0 or finish-declaration<3: failures+=1
	for i in range(1,4):
		var f=g.s.firms[i]
		var finance=race.finances(i)
		print("FIRM ",value," ",i," ",JSON.stringify(marks[i])," cash ",roundi(f.cash)," avg ",roundi(finance.average)," allies ",g.territories(i)-1," orders ",f.orders," wins ",f.wins," missed ",f.missed," waste ",f.waste," saturated ",f.saturated)
		if f.fleet.size()>6 or f.storage<0 or f.history.size()!=finish-1: failures+=1
