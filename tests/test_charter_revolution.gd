extends SceneTree
## Exercise campaign bookkeeping and the existing gate event boundary.
## A scripted gate result is not a simulation of the battle itself.
var failures=0
var game
var league
var t
var race
const DAY=1440

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func at(stamp):
	game.day.clock.day=int(stamp/DAY)
	game.day.clock.minute=int(stamp)%DAY
	t.day=game.day.clock.day
	t.minute=game.day.clock.minute

func _initialize():
	run.call_deferred()

func run():
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path="user://charter_revolution.json"
	root.add_child(game)
	current_scene=game
	for i in 10: await physics_frame
	game._enter_settlement()
	game.story._accept()
	for i in 3: await physics_frame
	t=game.town_world.town
	league=game.company.competition
	game.company.s.invited=true
	t.civic.shipping=true
	league.launch()
	race=league.race
	game.story.card.close()
	game.save_settlement("Before rival trading")
	for n in [1906,236690,24680]:
		test_unopposed(n)
		game.load_settlement()
	test_marks()
	test_standings()
	test_challenge()
	DirAccess.remove_absolute(game.save_path)
	print("CHARTER REVOLUTION FAILURES ",failures)
	quit(failures)

func test_unopposed(seed_value):
	# Sample the active league every two hours. Midnight closes the auction,
	# then payday runs the firms, before any palace deadline can end the race.
	seed(seed_value)
	t.civic.market_seed=seed_value
	var first=int(t.day)+1
	var declared=0
	for d in range(first,first+270):
		at(d*DAY)
		t.trade.morning()
		league.payday()
		league.morning(d)
		if d in [40,80,120,150,200,250]:
			for i in range(1,4):
				var f=league.s.firms[i]
				print("Day %d rival %d cash %d, score %d, partners %d, specialists %d, daily expenses %d, income %d, orders %d, missed %d, boats %d, grove %d, assets %d"%[d,i,f.cash,f.score,f.partners,f.specials,f.expenses,f.income,f.orders,f.missed,f.boats,f.grove,f.assets])
		for hour in range(0,24,2):
			at(d*DAY+hour*60)
			league.tick()
			if not declared and race.state.attempt: declared=d
			if league.won: break
		if league.won: break
	print("Unopposed seed %d, declaration %d, outcome day %d, winner %d"%[seed_value,declared,t.day,race.state.winner])
	check(declared>0 and league.won and race.state.winner>0 and t.day>=declared+7,"Unopposed rival funds and completes an assault")
	for i in range(1,4):
		var f=league.s.firms[i]
		var contiguous=f.history.size()==t.day-first and not f.history.has(str(t.day))
		for d in range(first,t.day):
			if not f.history.has(str(d)): contiguous=false
		check(contiguous and f.business_day==t.day,"Company %d closes every finished day without prepaying victory day"%i)

func test_marks():
	var targets=[18,30,60,3,30,100,5,300,9,14,30,250000,4,750000,6,1,2,3,4,5,80,160,20000,3,6]
	check(race.GOALS.map(func(row):return row[1])==targets,"Five groups of five weekly milestones")
	league.s.kos=300
	league.s.defended=14
	league.s.orders=30
	league.s.sales=750000
	t.civic.fleet=["schooner","schooner","coaster","coaster","liner","freighter"]
	var stats=race.metrics(0)
	check(stats.slice(5,15)==[300,14,300,14,14,30,750000,6,750000,6],"Defense and commerce measurements")
	var base=stats[20]
	t.civic.estates.a={"trees":30}
	t.civic.estates.b={"trees":12,"inactive":true}
	check(race.metrics(0)[20]==base+30,"Only active village trees count")
	t.civic.partner_grown=20000
	check(race.metrics(0)[22]==t.crates_grown(),"Partner fruit cannot earn the home harvest mark")
	t.civic.partner_grown=0
	t.civic.estates.erase("a")
	t.civic.estates.erase("b")
	race.record(0)
	var xp=t.civic.xp_total
	race.record(0)
	check(race.count(0,1)==5 and race.count(0,2)==5 and t.civic.xp_total==xp,"Permanent marks and XP paid once")
	race.state.marks[0]=range(20)
	check(not race.eligible(0),"No skipping agriculture")
	race.state.marks[0]=range(3)+range(5,22)
	check(not race.eligible(0),"Every group needs at least three")
	race.state.marks[0]=range(3)+range(5,18)+[20,22,23]
	check(not race.eligible(0),"Balanced groups still require 20")
	race.state.marks[0].append(18)
	check(race.eligible(0) and race.count(0)==20,"Exactly 20 with three in each group")
	t.money=100000+race.finances(0).reserved
	check(not race.ready_to_fund(0),"Cash alone cannot replace business value")
	t.Freight.routes(t)["capital_test"]={"paid":1000000-race.finances(0).value}
	t.money-=1
	t.civic.routes.capital_test.paid+=1
	check(not race.ready_to_fund(0),"Value alone cannot replace free cash")
	t.money+=1
	t.civic.routes.capital_test.paid-=1
	check(race.ready_to_fund(0) and race.barrier()=="","Both gates met exactly")
	t.civic.routes.erase("capital_test")
	t.money=1100000
	check(race.campaign().filter(func(r):return r.get("band","").contains("of 5") ).size()==5,"Journal lists five categories")

func test_standings():
	var f=league.s.firms[1]
	f.cash=753913
	f.orders=3451
	f.score=19
	var rows=str(race.standings())
	check("19 / 25" in rows and "753913" not in rows and "3451" not in rows and "residents" not in rows,"Standings hide private accounts")
	f.intel=["cash"]
	rows=str(race.standings())
	check("753913" in rows and "residents" not in rows and "active orders" not in rows,"Only purchased treasury report revealed")
	f.intel=["contracts","staff"]
	rows=str(race.standings())
	check("753913" not in rows and "residents" in rows and "active orders" in rows,"Separate contracts and population reports")
	var before=hash(t.trade.offers)
	race.tenders()
	race.open_market(3)
	check(race.bid_rows().is_empty() and hash(t.trade.offers)==before and not race.state.deals,"Only the daily sealed auction operates")

func test_challenge():
	t.civic.fleet=["schooner"]
	var start=league.now()
	var f=league.s.firms[1]
	f.business_day=t.day
	check(race.finances(1).reserved==96,"Rival payroll is reserved before the win check")
	f.closed_day=t.day
	check(race.finances(1).reserved==0,"Paid wages are not reserved twice")
	f.assets=1000000
	f.cash=100000
	f.score=19
	race.launch(1)
	check(not race.state.attempt and f.cash==100000,"19 points cannot launch")
	f.score=20
	race.launch(1)
	race.launch(1)
	check(race.state.attempt.get("end",0)==start+7*DAY and f.cash==0,"One rival stake with seven days of warning")
	if not race.state.attempt: return
	game.save_settlement("Rival palace warning")
	game.load_settlement()
	f=league.s.firms[1]
	check(race.state.attempt.end==start+7*DAY and f.cash==0 and race.eligible(0),"Reload restores both race and funding")
	at(start+7*DAY-1)
	race.tick()
	check(race.state.attempt and not league.won,"Warning lasts until exact deadline")
	f.score=21
	at(start+7*DAY)
	race.tick()
	check(not race.state.attempt and not league.won,"A 21-point assault fails")
	at(start+8*DAY)
	race.launch(1)
	check(not race.state.attempt,"Failed campaign requires a new stake")
	f.assets=1000000
	f.cash=100000
	f.score=22
	race.state.checked=-1
	race.tick()
	check(race.state.attempt.get("who",-1)==1 and f.cash==0,"Rival funds a second challenge")
	if not race.state.attempt: return
	game.save_settlement("Second warning")
	at(start+15*DAY)
	race.tick()
	check(league.won and race.state.winner==1,"A 22-point assault wins")
	race.launch(0)
	check(not race.state.attempt,"Free play cannot double-charge")
	game.load_settlement()
	at(start+8*DAY)
	race.launch(0)
	check(race.state.attempt.get("who",-1)==0 and race.state.has("rival_challenge") and t.money==1000000,"Player may counter with a personal campaign")
	if race.state.attempt.get("who",-1)!=0:return
	game.save_settlement("Race to palace")
	game.load_settlement()
	check(race.state.has("rival_challenge") and race.state.attempt.end==start+11*DAY,"Both deadlines survive a save")
	race.action("exports")
	at(start+10*DAY)
	race.tick()
	check(race.state.attempt.wave,"Physical gate opens only on the last day")
	race.action("gate")
	at(start+11*DAY)
	race.tick()
	check(league.won and race.state.winner==0 and not race.state.has("rival_challenge"),"Player finishes before rival")
	game.load_settlement()
	race.state.rival_challenge.end=race.state.attempt.end
	at(race.state.attempt.end)
	race.tick()
	check(league.won and race.state.winner==1 and not race.state.attempt,"Failed player expedition resolves tied rival deadline immediately")
