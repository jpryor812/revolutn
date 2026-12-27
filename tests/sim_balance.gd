extends SceneTree
## Run headless with -s res://tests/sim_balance.gd. One clock tick per hour.
## Compare an idle player with one who blocks the first revolution after a day.
## This exercises league decisions, not 3D combat or a human player's economy.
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
	seed(5100)
	var t=ex.t
	var g=m.company.competition
	m.company.s.invited=true
	t.money=2000
	t.civic.shipping=true
	var clock=m.day.clock
	m.story.card.close()
	var initial=g.s.duplicate(true)
	var trade_state=t.trade.save_state().duplicate(true)
	for trial in 60:
		for mode in ["normal","counter"]:
			seed(5100+trial)
			clock.day=1
			t.day=1
			clock.minute=360
			t.minute=360
			g.last_tick=-1
			m.company.s.league=initial.duplicate(true)
			t.civic.erase("decree")
			t.trade.load_state(trade_state.duplicate(true))
			m.story.wire.waiting.clear()
			g.race=preload("res://scripts/town/revolution.gd").new()
			var r=g.race
			g.launch()
			var results={"trial":trial,"mode":mode,"decl":[],"first":{},"ready":[0,0,0,0],"first_village":0,"first_bids":[]}
			for d in range(2,46):
				clock.day=d
				t.day=d
				clock.minute=0
				t.minute=0
				t.trade.morning()
				g.morning(d)
				for hour in 24:
					clock.minute=hour*60
					t.minute=clock.minute
					g.tick()
					if d==3 and hour==17:
						results.first_bids=r.state.deals[0].bids.duplicate()
						assert(results.first_bids.filter(func(p):return p>0).size()>=2)
					if results.first_village==0 and g.s.villages.any(func(v):return v.owner>0): results.first_village=d
					for i in range(1,4):
						if results.ready[i]==0 and r.eligible(i): results.ready[i]=d
					var a=r.state.attempt
					if not a.is_empty() and (results.decl.is_empty() or results.decl.back()[2]!=a.end):
						results.decl.append([d,a.who,a.end])
						if results.first.is_empty():
							for i in range(1,4):
								var f=g.s.firms[i]
								results.first[i]=[f.cash+5000*int(a.who==i),r.count(i),g.territories(i)-1,f.tree.known.size(),f.wins,g.upkeep(i),f.boats]
					if mode=="counter" and results.decl.size()==1 and not a.is_empty() and g.now()>=a.end-2880:
						r.action("exports")
						r.action("convoy")
					if g.won: break
				if g.won: break
			assert(g.won)
			results.winner=r.state.winner
			results.end=t.day
			print("DATA ",JSON.stringify(results))
	quit()
