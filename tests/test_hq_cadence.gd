extends SceneTree
## Sample the live scheduling functions. One opportunity per week from two
## scouts, no pending combat. This measures pressure, not combat win rates.
func _initialize():run.call_deferred()
func run():
	var g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.turns.resolving=true
	var totals=[0,0,0,0]
	var low=[999,999,999,999]
	var high=[0,0,0,0]
	var fails=0
	for scenario in range(1,101):
		var s=g.s
		s.seed=scenario*773
		var r=s.defense
		r.raids=0
		r.major=false
		r.due=24.*(3+int(s.seed)%3)
		var c=s.council
		c.report=0
		c.next_cart=120.
		c.convoy=-1.
		var counts=[0,0,0,0]
		for week in range(1,126):
			s.week=week+1
			if g.now()>=r.due:
				counts[int(r.major)]+=1
				g.combat.schedule()
				if r.due-g.now()<120 or r.due-g.now()>240:fails+=1
			if week>=3:
				c.convoy=-1.
				g.council.report("specialist" if week%2==0 else "village")
				if c.convoy>0:
					counts[2]+=1
					if c.cart_size<=8:counts[3]+=1
				g.pending.clear()
		for j in counts.size():
			totals[j]+=counts[j]
			low[j]=mini(low[j],counts[j])
			high[j]=maxi(high[j],counts[j])
	print("100 calendars, 125 turns • minor, major, convoys, small convoys • mean ",totals.map(func(n):return n/100.)," low ",low," high ",high)
	if totals[0]<800 or totals[0]>1200 or totals[1]<600 or totals[1]>800 or totals[2]<1000 or totals[2]>1500 or totals[3]<400:fails+=1
	print("SUMMARY ",fails," errors")
	quit(fails)
