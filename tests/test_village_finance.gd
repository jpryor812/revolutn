extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Stock=preload("res://scripts/core/inventory.gd")
const Trade=preload("res://scripts/town/company_trade.gd")
const Finance=preload("res://scripts/estate/finance.gd")
const Value=preload("res://scripts/town/valuation.gd")
const Meeting=preload("res://scripts/overhead/trade_meeting.gd")
var failures=0

func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok:failures+=1

func _initialize():
	if DisplayServer.get_name()=="headless":load("res://scripts/fx/sfx.gd").muted=true
	var t=Town.new()
	t.stock=Stock.new()
	t.stock.reset()
	t.firms=[{},{},{},{}]
	for i in range(1,4):Trade.Ledger.restore(t.firms[i],i)
	t.civic.estate={}
	t.civic.charter=true
	t.money=1000
	check(not Finance.borrow(t,0,500,7) and not Finance.borrow(t,0,-100,5) and not Finance.borrow(t,0,50000,5) and t.money==1000,"Bank rejects invalid dates, amounts and excessive debt")
	for term in Finance.TERMS:
		t.money=1000
		var principal=1000
		var total=1000+10*Finance.RATES[term]
		var start=t.day
		var available=Finance.credit(t)
		check(Finance.borrow(t,0,principal,term) and not Finance.borrow(t,0,100,5),"One advance only • %d days"%term)
		check(t.money==2000 and Finance.liability(t)==total and Finance.credit(t)<=available-total,"Proceeds do not increase net worth or available credit")
		Trade.collect(t)
		check(Trade.projected(t,start)==0 and t.money==2000,"No same-day installment")
		var due=0
		for k in term:due-=Trade.projected(t,start+k+1)
		check(due==total and Trade.projected(t,start+term+1)==0,"Exact interest and payoff date including indivisible principal")
		t.day+=1
		var debit=Trade.projected(t,t.day)
		Trade.collect(t)
		Trade.collect(t)
		check(t.money==2000+debit and Trade.projected(t,t.day)==0,"Collect once at close")
		t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
		t.day=start+term
		Trade.collect(t)
		check(t.money==2000-total and not Finance.liability(t),"Save, reload and catch up through maturity")
	t.money=1000
	Finance.borrow(t,0,500,5)
	t.money=20
	t.day+=1
	Trade.collect(t)
	check(t.money==0 and Finance.overdue(t)==100 and Finance.credit(t)==0 and Finance.liability(t)==580 and Trade.projected(t,t.day+1)==-230,"Partial payment carries principal and next penalty")
	t.day+=1
	Trade.collect(t)
	t.day+=1
	Trade.collect(t)
	check(Finance.overdue(t)==373 and Finance.liability(t)==613,"10% compounds only on arrears before each new installment")
	var f=t.firms[1]
	f.cash=8000
	var contract=[{"cash":400},{"daily":50}]
	check(Trade.reason(t,1,contract,10).begins_with("Settle"),"Bank arrears also block borrowing from a company")
	t.money=3000
	t.day+=2
	Trade.collect(t)
	check(not Finance.liability(t) and t.money==2349,"Late fees stop once arrears clear")
	check(Trade.reason(t,1,contract,7)!="" and Trade.reason(t,1,[{"cash":400},{"daily":40}],10)!="","No custom term or zero-interest bypass")
	f.wood=20
	check(Trade.reason(t,1,[{"cash":400,"wood":20},{"daily":50}],10)!="" and Trade.reason(t,1,[{"cash":400,"wood":20},{"daily":52}],10)=="","Combining a loan with goods still pays separately for both")
	var rival_before=f.cash
	check(Trade.sign(t,1,contract,10,Trade.ticket(t)) and f.cash==rival_before-400 and Finance.liability(t)==500,"Negotiated company credit moves real cash")
	t.day+=10
	Trade.collect(t)
	check(f.cash==rival_before+100 and not Finance.liability(t),"Lender receives all negotiated installments")
	var lend=[{"daily":50},{"cash":400}]
	check(Trade.sign(t,1,lend,10,Trade.ticket(t)) and Finance.liability(t,1)==500,"Same terms for rival borrower")
	f.cash=0
	t.day+=2
	Trade.collect(t)
	check(Finance.overdue(t,1)==105 and not Finance.borrow(t,1,100,5),"Rival pays the same penalty and cannot refinance arrears")
	t.civic.agreements=[{"firm":1,"ours":true,"amount":5,"left":0,"next":t.day+1,"arrears":100}]
	t.day+=1
	var old=t.money
	Trade.collect(t)
	check(t.money==old-100,"Existing agreements retain their terms")
	t.stock.free()
	journal.call_deferred()

func journal():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://village_finance.json"
	root.add_child(m)
	current_scene=m
	for k in 8:await physics_frame
	m._enter_settlement(true)
	var panel=m.management.panel
	var t=panel.office.town
	var race=m.company.competition.race
	var before=Value.report(race,0)
	var original=t.money
	var rows=Finance.rows(panel)
	var forecast=rows.back()
	check(forecast.data.size()==16 and forecast.data.back()[0]=="Day %d"%(t.day+15) and original==t.money,"Preview displays the full term without changing real cash")
	var sign=rows.filter(func(row):return row.get("control",{}).get("text","").begins_with("Borrow $")).front().control
	sign["do"].call()
	sign["do"].call()
	var after=Value.report(race,0)
	check(t.money==original+500 and after.cash==before.cash-100 and after.value==before.value-100 and after.debt==600,"One bank click, both victory thresholds net of liability")
	var rival_before=Value.report(race,1)
	check(Finance.borrow(t,1,500,5) and Value.report(race,1).value==rival_before.value-100,"Rival borrowing cannot buy victory")
	var books=panel.ledger(t)
	check(books.finance[0]==500 and books.finance[1]==-120 and books.finance[6]==0 and books.finance.size()==7,"Existing weekly ledger includes new bank transactions")
	var fresh=Finance.rows(panel)
	check(fresh.back().data[1][3]=="−$120" and t.money==original+500 and Finance.liability(t)==600,"Opening the forecast cannot collect debt")
	Meeting.select(panel,1)
	Meeting._set_term(panel,10)
	Meeting._example(panel,false,400)
	var draft=panel.get_meta("trade_draft")
	check(draft.term==10 and draft.items[1].daily==50,"Meeting suggests correct credit terms")
	Meeting._set_term(panel,5)
	check(draft.items[1].daily==92,"Changing duration refreshes the quote")
	Meeting._example(panel,true,355)
	Meeting._set_term(panel,10)
	check(draft.items[0].daily==44 and Trade.reason(t,1,draft.items,10)=="","Custom lending quote rounds to the maximum accepted whole installment")
	var cart=t.Freight.buy_cart(t)
	var rig=t.civic.routes[cart]
	rig.escort=true
	t.day+=1
	var today=panel.ledger(t)
	t.book(-6,"fleet_cost","Convoy escort","escort:%s:%d"%[cart,t.day])
	t.book(-t.Freight.upkeep(rig),"fleet_cost","Cart upkeep","rig:%s:%d"%[cart,t.day])
	var posted=panel.ledger(t)
	check(today.cash[0]==posted.cash[0] and today.spend[0]==posted.spend[0],"Today's cart upkeep and escort post once at forecast cost")
	rig.escort=false
	check(panel.ledger(t).cash[1]==posted.cash[1]+6,"Escort forecast costs six dollars per day")
	check(today.finance[0]==-120,"Current-day ledger includes tonight's due installment")
	Trade.collect(t)
	check(panel.ledger(t).finance[0]==-120,"Posted payments never double count")
	t.day+=1
	t.money=0
	Trade.collect(t)
	check(Finance.rows(panel).any(func(r):return "includes $12 in late fees" in r.get("say","")),"Overdue screen explains the next penalty before collection")
	quit(1 if failures else 0)
