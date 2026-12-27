extends SceneTree
## Check 10 am payroll and an underwater employer through a real settlement save.
var failures:=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func _initialize(): run.call_deferred()
func run():
	var main=load("res://scenes/main.tscn").instantiate()
	main.save_path="user://echeck_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	main.story._accept()
	main.story.card.close()
	main.day.first_due=-2.
	main.day.raided=true
	var t=main.town_world.town
	var clock=main.day.clock
	var g=main.company.competition
	t.civic.shipping=true
	main.company.s.invited=true
	g.launch()
	var h=g.s.heroes[0]
	h.owner=0
	h.hired=0
	h.bids[0]=6
	g.refresh()
	clock.hold_at=INF
	clock.advance(599.75-clock.minute)
	main.town_world.advance_books()
	check(not g.s.firms[1].has("business_day"),"No early rival settlement")
	check(g.due()==6 and not main.day.paid,"Specialist invoice outstanding before 10")
	t.money=-9
	g.release(h)
	check(g.s.back==6 and t.money==-9,"Final salary adds $6 arrears regardless of overdraft")
	t.book(50,"sales","Recovery sale")
	g.settle_back()
	g.settle_back()
	check(g.s.back==0 and t.money==35,"Arrears paid once from proceeds")
	var partner=g.s.heroes[1]
	partner.owner=0
	partner.hired=0
	partner.bids[0]=7
	g.refresh()
	main.save_settlement()
	var balance=t.money
	main.load_settlement()
	check(clock.minute==599.75 and g.due()==7,"Fractional time and obligation restored")
	clock.advance(.25)
	check(t.minute==600 and main.day.paid and t.paid_day==t.day and g.s.paid==t.day,"10 am settles both sets of books")
	check(g.s.firms[1].business_day==clock.day,"Rivals book the same 10 am")
	check(t.money==balance-7 and g.due()==0,"Exactly one $7 settlement")
	main.save_settlement()
	main.load_settlement()
	g.payday()
	t.payday()
	t.trade.tick()
	check(t.money==balance-7 and g.due()==0,"No replay on boundary reload")
	# Give the declaration every other prerequisite. Debt must still gate it.
	g.race.state.marks[0]=range(25)
	for v in g.s.villages.slice(0,3):
		v.owner=0
		v.seen[0]=true
	g.refresh()
	t.money=6000000
	g.s.back=12
	g.race.launch(0)
	check(not g.race.state.attempt and t.money==6000000,"Specialist arrears block stake debit")
	g.settle_back()
	t.owed=6
	g.race.launch(0)
	check(not g.race.state.attempt and t.money==5999988,"Local arrears block stake debit")
	preload("res://scripts/town/payroll.gd").repay(t)
	g.race.launch(0)
	check(g.race.state.attempt.get("who",-1)==0 and t.money==5499982,"Recovery unlocks a single commitment")
	print("Oversight E failures ",failures)
	quit(failures)
