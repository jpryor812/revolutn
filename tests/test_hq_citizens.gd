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
	s.defense.due=INF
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
	check(p.role=="builder","Confirmed role locks immediately")
	s.hour+=.25
	t.assign(p,"scout")
	check(p.role=="builder","Lock survives further edits")
	s.hour+=23.5
	t.assign(p,"scout")
	check(p.role=="scout","New shift available at exactly 24 h")
	s.hour+=24
	t.assign(p,"idle")
	s.hour+=24
	t.assign(p,"farmer")
	check(p.role=="farmer" and p.level==2,"Completed idle shift, former skill restored")
	t.tick(.25)
	check(d.petition.kind=="church","First request")
	var church=g.place("church",Vector2(52,20),.75)
	t.tick(.25)
	check(s.happy==50 and d.petition,"Scaffolding does not count")
	check(t.queued_services().happy==12,"Planned happiness includes the requested church and the pending reward")
	var deadline=d.petition.by
	d.petition.by=g.now()+.25
	check(t.queued_services().happy==8,"Do not promise a petition reward after its deadline")
	d.petition.by=deadline
	church.progress=1.
	t.tick(.25)
	check(s.happy==62 and d.petition.is_empty(),"Church gives 8 plus 4 when requested")
	church.hp=0.
	t.stats()
	check(s.happy==50,"Ruin suspends service")
	church.hp=100.
	t.stats()
	check(s.happy==62,"Repair recovers service")
	s.hour+=24.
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
	check(s.wood-wood==8 and s.stone-stone==6 and s.metal-metal==4,"Material site rates independent of builder skill")
	g.place("stand",Vector2(-45,-46))
	g.workers("salesperson")[0].focus="stand"
	g.economy.add_crates(5)
	var bill=g.wages()
	var wallet=s.cash
	t.daily()
	check(s.cash==wallet-bill+6 and d.last_sales==6 and g.economy.summary().stock==4,"Payroll and automatic sales")
	s.cash=0
	s.econ.reserve=4
	s.hour+=1
	t.daily()
	check(g.economy.summary().stock==4 and d.last_sales==6 and not t.shop_plan()[0].crates,"Local sales protect reserve")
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
	t.research(168.)
	check(d.points.is_empty(),"No research without lab")
	g.place("lab",Vector2(-45,-70))
	t.stats()
	var scientist=s.people.back()
	var trainee=g.workers("botanist").front()
	trainee.status="down"
	scientist.status="down"
	t.research(168.)
	check(d.points.is_empty(),"Injured botanists cannot earn research")
	scientist.status="active"
	t.research(168.)
	t.choose("Plantain")
	t.research(84.)
	t.choose("Cavendish")
	for i in 10:
		check(t.research_days("Cavendish",i+1)==[30,27,24,21,18,15,12,9,6,3][i],"Research level %d"%(i+1))
	check(t.research_days("Cavendish",6,2)==18,"Two L3 botanists save twelve days")
	for fruit in t.Lab.VARIETIES:
		var tier=t.Lab.VARIETIES[fruit].row
		if tier:check(t.research_days(fruit,1)==20+tier*10 and t.research_days(fruit,50)==1,fruit+" tier duration and one day minimum")
	check(is_equal_approx(t.remaining_days("Cavendish"),11.) and is_equal_approx(t.remaining_days("Plantain"),14.5),"Switching research keeps separate progress")
	g.mission="village"
	g.battle=true
	trainee.status="active"
	t.research(840.)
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
	check(d.target=="Plantain" and g.ui.body.get_child(-1).get_script()==preload("res://scripts/hq/estate_lab.gd"),"Research tree renders")
	g.add_worker("Extra","farmer",2)
	g.add_worker("Leaver","farmer",2)
	t.stats()
	s.hour+=72.
	t.tick(.25)
	check(g.population()==15 and "2 wk until departure" in t.condition_line(),"First worker stays past the ordinary three-week deadline")
	s.hour+=47.75
	t.tick(.25)
	check(g.population()==15 and "1 wk until departure" in t.condition_line(),"Full five weeks to remedy a shortage")
	s.hour+=.25
	t.tick(.25)
	check(t.departure_grace()==72.,"Later shortages allow three weeks")
	check(g.population()==14 and s.people.back().name=="Extra" and s.short_since<0,"One departure at deadline restores coverage")
	g.s.econ.picked=1000
	t.celebrate()
	check("1,000 crates harvested" in d.celebrated,"Celebration")
	var old=s.bonus
	t.festival("speech")
	check(is_equal_approx(s.bonus,old+.1),"Speech boosts productivity")
	t.train(120.*p.level)
	check(p.level==3 and p.skills.farmer==3,"Work experience")
	g.place("school",Vector2(70,-20))
	t.stats()
	var student=g.add_worker("Student","salesperson",1)
	t.train(80.)
	check(student.level==2,"School raises training speed by half")
	t.train(5000.)
	check(student.level==10 and student.level==t.MAX_SKILL and student.skills.salesperson==t.MAX_SKILL,"Training respects skill cap")
	t.assign(student,"guard")
	check(student.level==student.skills.guard and student.level<8,"Experience stays with the profession")
	var first=g.workers("salesperson")[0]
	first.level=6
	first.skills.salesperson=6
	var clerk=g.add_worker("Clerk","salesperson",8,true)
	clerk.salary=30
	clerk.focus="restaurant"
	g.place("restaurant",Vector2(85,40))
	g.economy.add_crates(17)
	t.stats()
	var plan=t.shop_plan()
	check(plan.size()==2 and plan[0].kind=="restaurant" and plan[0].sold==16 and plan[1].sold==16,"Assigned clerks share the local population across product types")
	t.toggle_shops()
	t.daily()
	check(d.last_sales==0 and g.economy.summary().stock==21,"Closed shops use no stock")
	t.toggle_shops()
	t.daily()
	check(d.last_sales==24 and g.economy.summary().stock==19,"Midnight shop revenue matches preview")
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
	var site=g.place("church",Vector2(93,40),.5)
	d.last=""
	d.next=g.now()
	t.petition()
	check(d.petition.get("kind","")!="church","A church already under construction blocks duplicate church petitions")
	s.buildings.erase(site)
	d.petition={}
	s.hour+=24.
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
	var legacy=g.make_worker("Legacy","miner",5)
	legacy.skills.lumberjack=7
	legacy.training={"lumberjack":28.}
	s.people.append(legacy)
	var guest=g.make_worker("Guest","lumberjack",6)
	s.passengers=[guest]
	var old_card={"role":"miner"}
	s.race.cards.append(old_card)
	t.restore()
	check(legacy.role=="builder" and legacy.level==7 and legacy.training.builder==28. and not legacy.skills.has("lumberjack"),"Prior highest trade skill and training migrate to builder")
	check(guest.role=="builder" and guest.level==6 and old_card.role=="builder","Pending residents and specialists migrate")
	g.queue_free()
	await process_frame
	print("SUMMARY ",errors," errors")
	quit(errors)
