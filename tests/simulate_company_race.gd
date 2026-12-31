extends SceneTree
## Unattended business and politics. No combat outcomes or player orders.
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://charter_observer.json"
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	var t=m.campaign.town
	var g=m.company.competition
	m.company.s.invited=true
	t.civic.shipping=true
	var trial=int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args() else 1906
	seed(trial)
	t.civic.market_seed=trial
	g.launch()
	var clock=m.day.clock
	var race=g.race
	m.story.card.close()
	var declared=0
	for d in range(2,301):
		clock.day=d
		clock.minute=0
		t.minute=1440.
		t.trade.tick()
		t.next_day()
		t.payday()
		g.payday()
		g.morning(d)
		for hour in range(0,24,2):
			clock.minute=hour*60
			t.minute=clock.minute
			g.tick()
			if race.state.attempt and not declared:
				declared=d
				print("Declaration on day ",d," by ",g.firm(race.state.attempt.who))
		if d%25==0 or g.won:
			for i in range(1,4): print("Day ",d," ",g.firm(i)," $",g.s.firms[i].cash," earned ",race.count(i)," allies ",g.territories(i)-1)
		if g.won: break
	print("RESULT seed ",trial," declaration ",declared," winner ",race.state.winner," day ",t.day)
	quit(0 if g.won and race.state.winner>0 else 1)
