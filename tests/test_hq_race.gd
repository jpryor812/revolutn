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
	check(paper.cards.is_empty(),"No specialists before discovery")
	g.s.seed=812
	r.open_contest(false)
	var c=paper.cards.front()
	check(c.role=="builder" and r.score(c)==[10.,0.,0.,0.],"Finder starts with ten points, all others zero")
	check(c.close==696 and c.likes.size()==12,"Four weeks and twelve topics, midnight close")
	check(r.Rules.grade(10,30)<10 and r.Rules.grade(10,220)==10,"Population grade scaled to campaign")
	for k in 12:
		var thresholds=r.Rules.targets(k)
		for j in 12:
			if r.Rules.grade(k,thresholds[j])!=j:check(false,"Distinct grades for topic %d grade %d"%[k,j])
	check(r.Rules.grade(5,9)==11 and r.Rules.grade(9,28)==11,"All varieties and five liners with freighter reach A+")
	g.town.desk.points.Cavendish=15
	check(r.Rules.amounts(g)[5]==1.5,"Half-completed research counts for early grade")
	var money=g.s.cash
	r.pitch(c,3)
	var cash_points=c.pitches[0].points
	g.s.cash=500000
	r.score(c)
	check(c.pitches[0].points>cash_points,"Pitch grades can improve this week")
	g.s.cash=money
	r.score(c)
	check(c.pitches[0].points==cash_points,"Cash cannot lock a temporary windfall")
	r.pitch(c,3)
	r.pitch(c,1)
	r.pitch(c,2)
	r.pitch(c,4)
	check(c.pitches.size()==3 and r.pitches_left(c)==0,"Three unique weekly pitches")
	r.promise(c,"share")
	r.promise(c,"band")
	r.promise(c,"boat")
	check(c.promises.size()==2 and r.promises_left(c)==0 and g.s.cash==money-100,"Two promises per week and half paid upfront")
	r.adjust(c,40)
	g.s.week+=1
	r.advance_rivals(c)
	check(r.pitches_left(c)==3 and r.promises_left(c)==2 and r.score(c)[1]>0,"Weekly allowances reset and rival points accrue")
	for k in [4,5,6]:r.pitch(c,k)
	r.promise(c,"job")
	r.promise(c,"boat")
	g.save_path=OS.get_temp_dir().path_join("race-%d.save"%OS.get_process_id())
	check(g.save_game() and g.load_game(),"Reload an active contest")
	g.paused=true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.save_path))
	paper=g.s.race
	c=paper.cards.front()
	check(r.score(c)[0]>=80 and c.promises.size()==4 and r.promises_left(c)==0,"Salary and promises survive restore")
	g.show_page("Recruiting")
	g.ui.refresh()
	r.specialists.card.close()
	var wages=g.wages()
	g.s.week=3
	for k in [7,8,9]:r.pitch(c,k)
	r.promise(c,"house")
	r.promise(c,"statue")
	g.s.week=4
	for k in [10,11,0]:r.pitch(c,k)
	check(c.pitches.size()==12 and c.promises.size()==6,"All 12 pitches and six distinct promises within four weeks")
	check(r.promises_left(c)==0,"Fourth week has no promises once all six are made")
	g.s.week=5
	g.s.hour=24.
	r.daily()
	check(c.winner=="Your company" and g.wages()==wages+40 and g.workers("builder").size()==4,"Winning bid adds one builder and one salary")
	check(r.share_rate()==.02 and g.s.people.back().pledged_role=="builder","Contract and role promises honored")
	r.adjust(c,-40)
	check(c.daily==40 and c.scores[0]==r.score(c)[0],"Locked salary and recorded result")
	g.ui.pop.hide()
	var archive=c.duplicate(true)
	archive.name="Previous hire"
	archive.id=1000
	archive.winner="Imperial Fruit"
	for field in ["scores","reason","finder","uid","daily"]:archive.erase(field)
	paper.cards.append(archive)
	check(g.save_game() and g.load_game(),"Reload signed and historical profiles")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.save_path))
	g.paused=true
	paper=g.s.race
	c=paper.cards.filter(func(h):return h.winner=="Your company").front()
	var book=r.specialists
	g.show_page("Recruiting")
	book.all_files()
	check(book.card.choose("Open "+c.name) and book.current.winner=="Your company" and book.levels_for(c).builder==5,"Signed contract opens from All with actual job levels")
	book.all_files()
	check(book.card.choose("Open Previous hire") and book.card.find_children("*","Label",true,false).any(func(l):return "Final points unavailable" in l.text),"Profiles from earlier saves open without invented results")
	book.card.close()
	r.open_contest(false,2)
	check(r.score(paper.cards.front())[2]==10,"Rival gets finder bonus")
	var first=g.add_worker("A","recruiter",1)
	var second=g.add_worker("B","recruiter",10)
	g.place("radio",Vector2(-90,-95))
	check(not r.staff(),"An unpowered tower cannot recruit")
	g.place("generator",Vector2(-80,-95))
	r.tick(72.)
	check(r.staff().size()==1 and not second.has("radio_progress") and is_equal_approx(r.next_arrival(first),96.),"One recruiter per tower")
	g.place("radio",Vector2(-120,-95))
	r.tick(96.)
	check(r.r.interviews==2 and r.recruit_bonus()==11,"Recruiters progress independently and each brings a resident")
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
