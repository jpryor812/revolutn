extends SceneTree
## Independent calculations and deadlines through a real campaign save.
var errors=0
var clock
var t
var g
var race

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func at(when):
	clock.day=int(when/1440)
	clock.minute=when%1440
	t.day=clock.day
	t.minute=clock.minute

func finances():
	t.ledger.clear()
	at(1440)
	t.book(100000,"sales","Old sale")
	at(2880)
	t.book(70000,"sales","Delivery")
	t.book(-10000,"wages","Wages")
	at(4*1440)
	t.book(1000000,"finds","Treasure")
	t.book(-5000,"fleet_cost","Voyage")
	at(6*1440)
	t.book(45000,"sales","Rail")
	at(7*1440+571)
	t.book(700000,"sales","Today")
	var report=race.finances(0)
	check(report.best==100000 and report.average==20000,"Five closed days include idle days and loss, exclude today's sale and treasure")
	check(report.profit==900000,"Cumulative operating profit includes current day")
	check(report.cash==t.money-t.bill() and report.value==report.cash+report.assets+1500000,"Valuation reconciles")
	t.money=6000000
	report=race.finances(0)
	t.trade.buy_boat("liner")
	var after=race.finances(0)
	check(after.value==report.value and after.assets==report.assets+100000 and after.profit==report.profit,"Paid hull replaces cash once")
	check(race.metrics(0)[13]==1 and race.metrics(0)[26]>=1000,"Liner and refrigerated capacity")
	t.trade.rep=10
	check(t.trade.buy_upgrade("wire"),"Office upgrade available")
	var upgraded=race.finances(0)
	check(upgraded.assets==after.assets+70 and upgraded.value==after.value and upgraded.profit==after.profit,"Telegraph is capital, not an operating loss")
	t.civic.loan_due=65
	check(race.finances(0).cash==upgraded.cash-65,"Reserve unpaid founder debt")
	t.civic.erase("loan_due")
	t.civic.fleet_due=50
	t.money=500049+t.bill()
	check(race.finances(0).cash==499999 and not race.ready_to_fund(0),"Unpaid fleet bill lowers spendable cash")
	t.civic.fleet_due=0
	t.money=500000+t.bill()
	check(not race.ready_to_fund(0),"Cash gate alone is insufficient")
	t.money=5000000+t.bill()
	check(race.ready_to_fund(0),"Both financial gates met")

func marks():
	var target={10:30,11:10,12:750000,13:1,14:75000,22:25000,25:3,26:1000,27:1,28:4,29:2}
	for key in target: check(race.GOALS[key][1]==target[key],"Target "+race.GOALS[key][0])
	var kept=[0,1,2,3,5,6,7,8,10,11,12,13,15,16,17,20,21,22]
	race.state.marks[0]=kept.slice(0,17)+range(25,30)
	check(not race.eligible(0) and race.count(0)==19,"Five optional marks cannot replace three required marks")
	race.state.marks[0]=kept+range(25,30)
	check(race.eligible(0) and race.count(0)==20,"18 original and 2 optional")
	race.state.marks[0]=range(20)+range(25,30)
	check(not race.eligible(0),"No skipping agriculture")
	race.state.marks[0]=kept+range(25,30)

func campaign(m):
	for v in g.s.villages.slice(0,3):
		v.owner=0
		g.partner(v)
		v.erase("picks")
	g.refresh()
	t.money=6000000
	var first=g.now()
	race.launch(0)
	race.launch(0)
	check(t.money==5500000 and race.state.attempt.get("end",0)==first+4320,"One stake for 72 hours")
	if not race.state.attempt:return
	m.save_settlement("Commit")
	m.load_settlement()
	check(race.eligible(0) and t.money==5500000 and race.state.attempt.end==first+4320,"Marks, stake and clock survive reload")
	at(first+4319)
	race.tick()
	check(not race.state.attempt.is_empty() and not g.won,"No resolution a minute early")
	at(first+4320)
	race.tick()
	check(not race.state.attempt and race.state.retry[0]==first+8640 and t.money==5500000,"Failure forfeits stake and starts cooldown")
	m.save_settlement("Cooldown")
	at(first+8639)
	race.launch(0)
	check(not race.state.attempt,"Retry blocked until exact minute")
	at(first+8640)
	race.launch(0)
	check(t.money==5000000 and race.state.attempt.get("end",0)==first+12960,"Recovery at exact minute")
	if not race.state.attempt: return
	race.action("gate")
	race.action("exports")
	at(first+12960)
	race.tick()
	check(g.won and race.state.winner==0,"Second attempt succeeds")
	m.load_settlement()
	for v in g.s.villages.slice(3,6): v.owner=2
	for v in g.s.villages.slice(6,9): v.owner=3
	for i in range(1,4):
		race.state.marks[i]=range(25)
		g.s.firms[i].cash=6000000
	race.state.checked=-1
	race.tick()
	check(race.state.attempt.get("who",0)==2 and g.s.firms[2].cash==5500000,"Eligible firms tied during player cooldown, lower eligible seat commits")
	if not race.state.attempt:return
	at(first+8640)
	race.tick()
	check(g.won and race.state.winner==2,"Rival victory at cooldown boundary")
	race.launch(0)
	check(not race.state.attempt,"Free play cannot repeat the campaign")

func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/test_industrial_victory_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	for i in 3: await physics_frame
	t=m.expedition.t
	g=m.company.competition
	clock=m.day.clock
	m.company.s.invited=true
	t.money=2000
	t.civic.shipping=true
	g.launch()
	race=g.race
	m.story.card.close()
	finances()
	marks()
	campaign(m)
	DirAccess.remove_absolute(m.save_path)
	print("SUMMARY ",errors," errors")
	quit(errors)
