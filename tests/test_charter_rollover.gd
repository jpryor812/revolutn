extends SceneTree
## Exercise the real clock signals, desk and save slot, including duplicate clicks.
const Office=preload("res://scripts/town/charter_office.gd")
var errors=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize(): play.call_deferred()

func play():
	var main=load("res://scenes/main.tscn").instantiate()
	main.save_path="user://rollover-test.json"
	root.add_child(main)
	current_scene=main
	for j in 10: await physics_frame
	main._enter_settlement()
	var g=main.campaign
	var t=g.town
	var tr=t.trade
	var clock=main.day.clock
	main.story._accept()
	main.story.card.close()
	main.story.beats.merge({"raid_1":true,"welcomed":true},true)
	main.day.first_due=-2.
	main.day.raided=true
	t.civic.first_defense=true
	t.civic.shipping=true
	t.civic.briefed=true
	main.company.s.invited=true
	var league=main.company.competition
	league.launch()
	t.hire("chencho","farmer")
	t.set_facilities({"warehouse":1})
	t.Freight.assign(t,t.Freight.buy_cart(t),"chencho")
	t.civic.dock_blocked=true
	var panel=main.management.panel
	var o=tr.offers[1]
	panel.toggle_order(o.id)
	var row=panel.contract_table(o,tr.capacity_plan(o)[o.id],false)
	check(row.button.text=="Sign at risk" and "$250" in row.sub,"Potential receipt stays on a risky quote")
	row.button["do"].call()
	check(tr.contracts.is_empty() and panel.risk_confirm==o.id,"First click only acknowledges risk")
	panel.toggle_order(o.id)
	check(panel.risk_confirm==-1,"Closing Details withdraws confirmation")
	t.civic.dock_blocked=false
	var cash=t.money
	Office.promote(g,1)
	check(t.money==cash and t.civic.office_era==0,"A wealthy new founder still needs customers and buildings")
	# Supply the completed milestones to exercise the current Office button.
	t.civic.freight_works={"garage":true,"station":true,"paving":true,"grading":true}
	league.s.orders=6
	t.book(10000,"finds","Test capital")
	cash=t.money
	var offers=hash(tr.offers)
	var pay=Office.rows(panel).back().buttons.front()
	pay["do"].call()
	check(t.money==cash and panel.office_confirm==1,"Review an upgrade before paying")
	var confirm=Office.rows(panel).back().buttons.front()
	confirm["do"].call()
	confirm["do"].call()
	check(t.money==cash-7500 and t.civic.office_era==1 and hash(tr.offers)==offers,"One upgrade charge and no offer reroll")
	var day=t.day
	clock.hold_at=INF
	clock.advance(1439.-clock.minute)
	check(t.paid_day==day and t.day==day and hash(tr.offers)==offers,"23:59 closes the old day before a new board")
	var closed=t.money
	t.payday()
	check(t.money==closed,"Repeated close is idempotent")
	clock.advance(1.)
	check(clock.day==day+1 and t.day==clock.day and t.paid_day==day,"The active world settles and pays at midnight")
	check(tr.offers.size()==3,"The next board uses the upgraded office")
	var after=t.money
	var board=hash(tr.offers)
	tr.morning()
	check(t.money==after and hash(tr.offers)==board,"Opening the ledger cannot repeat accounts")
	main.save_settlement("Office promotion")
	main.load_settlement()
	check(t.civic.office_era==1 and t.money==after and t.paid_day==day and tr.offers.size()==3,"Midnight reload preserves cash and promotion")
	print("CHARTER ROLLOVER FAILURES ",errors)
	quit(errors)
