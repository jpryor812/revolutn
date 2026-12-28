extends SceneTree
const Game=preload("res://scripts/hq/game.gd")
var errors=0
func check(ok,what):
	print("PASS " if ok else "FAIL ",what)
	if not ok:errors+=1

func _initialize():run.call_deferred()

func run():
	var g=Game.new()
	g.intro=false
	root.add_child(g)
	var t=g.town
	var s=g.s
	var d=t.desk
	check(s.people.size()==12 and s.beds==12 and s.food==14 and s.water==14 and s.happy==50 and s.short_since<0,"Opening needs covered")
	g.show_page("Hiring")
	check(g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.has_meta("person")).size()==g.s.people.size()*(g.ROLES.size()-1),"Roster renders every job for each citizen")
	var p=s.people[0]
	t.select(p.id)
	g.ui.refresh()
	t.assign(p,"builder")
	check(p.role=="builder" and p.level==p.skills.builder,"Job-specific level")
	s.hour+=.25
	t.assign(p,"guard")
	check(p.role=="guard","Quarter hour grace")
	s.hour+=.25
	t.assign(p,"miner")
	check(p.role=="guard","A correction cannot extend the quarter-hour grace")
	s.hour+=23.5
	t.assign(p,"miner")
	check(p.role=="miner","New shift available at exactly 24 h")
	s.hour+=24
	t.assign(p,"idle")
	s.hour+=1
	t.assign(p,"farmer")
	check(p.role=="farmer" and p.level==3,"Idle never locks, former skill restored")
	t.tick(.25)
	check(d.petition.kind=="church","First request")
	var church=g.place("church",Vector2(52,20),.75)
	t.tick(.25)
	check(s.happy==50 and d.petition,"Scaffolding does not count")
	church.progress=1.
	t.tick(.25)
	check(s.happy==62 and d.petition.is_empty(),"Church gives 8 plus 4 when requested")
	church.hp=0.
	t.stats()
	check(s.happy==50,"Ruin suspends service")
	church.hp=100.
	t.stats()
	check(s.happy==62,"Repair recovers service")
	d.next=g.now()
	t.tick(.25)
	s.hour+=72.
	t.tick(.25)
	check(s.happy==58 and d.petition.is_empty(),"Missed petition −4")
	g.place("quarry",Vector2(-62,-24))
	g.place("mine",Vector2(-45,-35))
	t.stats()
	var wood=s.wood
	var stone=s.stone
	var metal=s.metal
	t.tick(24.)
	check(s.wood-wood==16 and s.stone-stone==6 and s.metal-metal==4,"Wood and split mining")
	g.place("stand",Vector2(-45,-46))
	g.economy.add_crates(5)
	var bill=g.wages()
	var wallet=s.cash
	t.daily()
	check(s.cash==wallet-bill+20 and d.last_sales==20 and g.economy.summary().stock==1,"Payroll and automatic sales")
	s.cash=0
	s.econ.reserve=1
	t.daily()
	check(g.economy.summary().stock==1 and d.last_sales==0,"Local sales protect reserve")
	check(d.arrears==bill and s.short_since>=0,"Unpaid wages stay due")
	s.cash=10000
	t.pay_debt()
	check(s.cash==10000-bill and not d.arrears and s.short_since<0,"Wages settled once")
	g.add_worker("Tester","botanist",5)
	t.stats()
	check("beds" in t.condition_line(),"Shortage clock")
	g.place("cottage",Vector2(-45,-58))
	t.stats()
	check(s.short_since<0,"Building clears shortage")
	t.research(24.)
	check(d.points.is_empty(),"No research without lab")
	g.place("lab",Vector2(-45,-70))
	t.stats()
	var scientist=s.people.back()
	scientist.status="down"
	t.research(24.)
	check(d.points.is_empty(),"Injured botanists cannot earn research")
	scientist.status="active"
	t.research(24.)
	t.choose("Plantain")
	t.research(12.)
	t.choose("Cavendish")
	check(d.points.Cavendish==5 and d.points.Plantain==2.5,"Switching research keeps separate progress")
	g.mission="village"
	g.battle=true
	t.research(120.)
	check("Cavendish" in s.varieties and not d.target and d.get("discovery")=="Cavendish","Botany unlocks without interrupting battle")
	g.mission=""
	g.battle=false
	t.research(.25)
	check(not d.has("discovery"),"Discovery prompt resumes on homecoming")
	t.plant("Cavendish")
	check(g.build.category=="Production" and g.build.variety=="Cavendish","Research leads to the new grove")
	t.choose("Blue Java")
	check(not d.target,"Parent required")
	t.choose("Plantain")
	g.show_page("Research")
	check(d.target=="Plantain" and g.ui.body.get_child_count()>8,"Research UI renders")
	g.add_worker("Extra","farmer",2)
	g.add_worker("Leaver","farmer",2)
	t.stats()
	s.hour+=71.75
	t.tick(.25)
	check(g.population()==15 and "1 h until departure" in t.condition_line(),"Full 72 hours to remedy a shortage")
	s.hour+=.25
	t.tick(.25)
	check(g.population()==14 and s.people.back().name=="Extra" and s.short_since<0,"One departure at deadline restores coverage")
	g.s.econ.picked=1000
	t.celebrate()
	check("1,000 crates harvested" in d.celebrated,"Celebration")
	var old=s.bonus
	t.festival("speech")
	check(is_equal_approx(s.bonus,old+.1),"Speech boosts productivity")
	t.train(120.*p.level)
	check(p.level==4 and p.skills.farmer==4,"Work experience")
	g.place("school",Vector2(70,-20))
	t.stats()
	var student=g.add_worker("Student","salesperson",1)
	t.train(80.)
	check(student.level==2,"School raises training speed by half")
	t.train(5000.)
	check(student.level==t.MAX_SKILL and student.skills.salesperson==t.MAX_SKILL,"Training respects skill cap")
	t.assign(student,"guard")
	check(student.level==student.skills.guard and student.level<8,"Experience stays with the profession")
	var first=g.workers("salesperson")[0]
	first.level=6
	first.skills.salesperson=6
	var clerk=g.add_worker("Clerk","salesperson",8,true)
	clerk.salary=30
	g.place("restaurant",Vector2(85,40))
	g.economy.add_crates(17)
	t.stats()
	var plan=t.shop_plan()
	check(plan.size()==2 and plan[0].kind=="restaurant" and plan[0].crates==11 and plan[1].crates==6,"Highest skill staffs restaurant and remaining stock respects reserve")
	t.toggle_shops()
	t.daily()
	check(d.last_sales==0 and g.economy.summary().stock==18,"Closed shops use no stock")
	t.toggle_shops()
	t.daily()
	check(d.last_sales==118 and g.economy.summary().stock==1,"Midnight shop revenue matches preview")
	t.assign(clerk,"guard")
	check(clerk.salary==30 and t.shop_plan().size()==1,"Specialist salary survives reassignment and shop loses staff")
	s.hour+=672.
	t.stats()
	check(is_equal_approx(s.bonus,1.+minf(.15,maxf(0.,s.happy-g.need())*.003)),"Speech expires after four weeks")
	t.festival("picnic")
	check(s.happy==70,"Picnic grants eight happiness")
	t.restore()
	check(d==t.desk and s.happy>=50,"Restore")
	church.hp=0.
	d.last=""
	d.next=g.now()
	t.stats()
	t.petition()
	church.hp=100.
	t.petition()
	check(d.petition.get("kind")=="church","Repairing a ruin cannot claim a new build reward")
	g.place("church",Vector2(95,40))
	t.petition()
	check(d.petition.is_empty() and d.honors.size()==2,"A new building fulfills the request")
	g.queue_free()
	await process_frame
	print("SUMMARY ",errors," errors")
	quit(errors)
