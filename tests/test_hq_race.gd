extends SceneTree
var errors=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:errors+=1
func _initialize():run.call_deferred()
func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	var g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	var r=g.race
	var paper=g.s.race
	var c=paper.cards.front()
	check(c.role=="builder" and r.score(c).slice(1)==[0,0,0],"Builder opening and neutral rival bids")
	var money=g.s.cash
	r.pitch(c,"Letter",15,2)
	r.pitch(c,"Call",40,4)
	check(money-g.s.cash==15 and c.bid==2,"Only one recruiting spend per day")
	g.s.hour=24
	r.pitch(c,"Letter",15,2)
	check(g.s.cash==money-15,"Each pitch is unique")
	var base=r.score(c)[0]
	r.adjust(c,8)
	g.s.hour=48.
	check(r.score(c)[0]-base==12 and r.score(c)[1]>0,"Salary replaces instead of stacking while rivals gain points")
	r.adjust(c,32)
	var wages=g.wages()
	g.s.hour=c.close
	r.daily()
	check(c.winner=="Your company" and g.wages()==wages+40 and g.workers("builder").size()==3,"Winning bid adds one builder and one salary")
	r.adjust(c,-40)
	check(c.daily==40 and c.scores[0]==r.score(c)[0],"Locked salary and recorded result")
	g.ui.pop.hide()
	paper.marks=range(20)
	g.s.cash=500000
	check(not r.eligible(),"Twenty milestones in four categories are insufficient")
	paper.marks=[0,1,2,3,4,5,6,7,8,9,10,11,12,13,15,16,17,20,21,22]
	g.s.cash-=1
	check(not r.eligible(),"Palace stake required")
	g.s.cash+=1
	check(r.eligible(),"5/5/4/3/3 qualifies")
	r.launch()
	g.combat.resolve(false)
	check(g.s.cash==0 and paper.retry==g.now()+168. and not g.mission,"Failed assault spends the stake and returns home")
	g.s.cash=500000
	check(not r.eligible(),"Recovery period blocks immediate retries")
	g.s.week+=1
	check(r.eligible(),"Next week permits another attempt")
	print("SUMMARY ",errors," errors")
	quit(errors)
