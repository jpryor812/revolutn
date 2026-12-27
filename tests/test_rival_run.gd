extends SceneTree
const Stats=preload("res://scripts/core/settlement_stats.gd")
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/test_rival_run_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	for i in 3: await physics_frame
	var ex=m.expedition
	assert(ex.camps.size()==28 and ex.camps.filter(func(b):return b.kind=="Bandits").size()==20)
	var trail=ex.trail
	var t=ex.t
	var g=m.company.competition
	m.company.s.invited=true
	t.money=2000
	t.civic.shipping=true
	g.launch()
	var clock=m.day.clock
	var r=g.race
	m.story.card.close()
	var declared=false
	for d in range(2,61):
		clock.day=d
		t.day=d
		clock.minute=0
		g.morning(d)
		for hour in range(0,24,2):
			clock.minute=hour*60
			t.minute=clock.minute
			if hour==10: r.morning(d)
			g.tick()
			if not r.state.attempt.is_empty() and not declared:
				print("PASS Declaration on day ",d," by ",g.firm(r.state.attempt.who))
				declared=true
		if d%5==0:
			for i in range(1,4): print("Day ",d," ",g.firm(i)," $",g.s.firms[i].cash," earned ",r.count(i)," allies ",g.territories(i)-1)
		if g.won: break
	assert(declared and g.won and r.state.winner>0)
	print("PASS Autonomous rival campaign")
	quit()
