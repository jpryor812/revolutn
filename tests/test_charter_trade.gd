extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Stock=preload("res://scripts/core/inventory.gd")
const Trade=preload("res://scripts/town/company_trade.gd")
const Meeting=preload("res://scripts/overhead/trade_meeting.gd")
var failures=0
var t=Town.new()
func check(ok,title):
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",title)

func _initialize():
	t.stock=Stock.new()
	t.stock.reset()
	t.firms=[{},{},{},{}]
	for i in range(1,4): Trade.Ledger.restore(t.firms[i],i)
	var f=t.firms[1]
	t.firms[2].cash=3000
	f.cash=8000 # A lender with enough cash for the $1,500 advance.
	var draft=[{"cash":1500},{"daily":100}]
	var stamp=Trade.ticket(t)
	var before=t.money
	var reserve=f.cash
	check(Trade.sign(t,1,draft,15,stamp),"Receive advance")
	check(not Trade.sign(t,1,draft,15,stamp),"Signing twice blocked")
	Trade.collect(t)
	check(t.money==before+1500 and f.cash==reserve-1500 and t.civic.agreements[0].left==15,"First payment waits")
	check(Trade.projected(t,t.day)==0 and Trade.projected(t,t.day+15)==-100 and Trade.projected(t,t.day+16)==0,"Projection covers term only")
	check(Trade.reason(t,1,[{"cash":5000},{"daily":500}],15)!="","No rolling over too much credit")
	for x in 14:
		t.day+=1
		Trade.collect(t)
		Trade.collect(t)
	check(t.money==before+100 and t.civic.agreements[0].left==1,"One collection per date")
	var saved=JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(saved)
	t.day+=1
	t.money=35
	Trade.collect(t)
	check(t.money==0 and t.civic.agreements[0].arrears==65 and t.civic.agreements[0].left==0,"Last partial installment persists")
	check(Trade.reason(t,2,draft,15).begins_with("Settle"),"Overdue blocks other lenders")
	t.money=5000
	t.day+=1
	Trade.collect(t)
	check(t.civic.agreements.is_empty() and t.money==4935 and f.cash==reserve,"Arrears settled after term")
	var mirrored=[{"daily":100},{"cash":1500}]
	check(Trade.sign(t,1,mirrored,15,Trade.ticket(t)),"Reciprocal loan")
	t.day+=14
	Trade.collect(t)
	f.cash=24
	t.day+=1
	Trade.collect(t)
	check(f.cash==0 and t.money==4859 and t.civic.agreements[0].arrears==76 and t.civic.agreements[0].left==0,"Rival partial payment survives final due date")
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	check(Trade.reason(t,1,mirrored,15).begins_with("Settle") and Trade.reason(t,2,mirrored,15)=="","Overdue rival cannot borrow, independent rival can")
	f.cash=reserve+76
	t.day+=1
	Trade.collect(t)
	check(t.civic.agreements.is_empty() and t.money==4935 and f.cash==reserve,"Both ledgers recovered")
	var ceiling=int(t.money/2)+100*t.present().size()
	check(Trade.reason(t,1,[{"wood":1},{"daily":ceiling,"cash":100}],1).begins_with("Too much"),"Immediate cash sent reduces borrowing capacity")
	t.stock.add("wood",10)
	var cash_floor=2*Trade.Ledger.payroll(f)
	f.cash=cash_floor+9
	check(Trade.reason(t,1,[{"cash":10},{"wood":10}],1)!="" and Trade.reason(t,1,[{"cash":9},{"wood":9}],1)=="","Rival protects two days of pay exactly")
	f.cash=reserve
	t.civic.briefed=true
	t.civic.resident_request={"due":t.day}
	Trade.morning(t)
	check(not t.civic.has("proposal"),"Active resident request postpones correspondence")
	t.day+=1
	Trade.morning(t)
	var o=Trade.proposal(t,1)
	check(not o.is_empty() and not o.seen,"Letter delivered")
	if o:
		check(Trade.reason(t,1,o.draft,o.term)=="","Premium accepted")
		var changed=o.draft.duplicate(true)
		changed[1].wood-=1
		check(Trade.premium(t,1,changed)==0 and Trade.reason(t,1,changed,o.term)!="","Partial lot loses premium")
		var editor=load("res://scripts/overhead/business_panel.gd").new()
		editor.office={"town":t}
		Meeting.select(editor,1)
		Meeting._edit(editor,1,"wood",-1)
		check(editor.get_meta("trade_draft").items==changed and o.draft[1].wood==changed[1].wood+1,"Counteroffer preserves the original lot")
		t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
		Meeting._restore(editor,1)
		var restored=editor.get_meta("trade_draft")
		var same_lot=restored.items[0].cash==o.draft[0].cash and restored.items[1].wood==o.draft[1].wood
		check(Trade.proposal(t,1).seen and same_lot and restored.term==o.term and Trade.premium(t,1,restored.items)==o.bonus and Trade.reason(t,1,restored.items,restored.term)=="","Seen status and original terms restore after reload")
		editor.body.free()
		editor.navigation.free()
		editor.scroll.free()
		editor.free()
		var token=Trade.ticket(t)
		t.day+=1
		check(not Trade.sign(t,1,o.draft,o.term,token),"Stale acceptance rejected")
	check(Trade.reason(t,1,[{"wood":1.5},{"cash":40}],1)!="","No fractional units")
	check(Trade.reason(t,1,[{"wood":1},{"wood":1}],1)!="","No circular offers")
	var metal=t.stock.count("scrap_metal")
	f.metal+=4 # A miner's first load. No company starts with metal.
	var price=f.metal
	var observed=[]
	var cash_before=t.money
	t.stock.changed.connect(func():observed.append(t.money==cash_before-3 and f.metal==price-1),CONNECT_ONE_SHOT)
	t.money_changed.connect(func(_sum,_delta,_why):observed.append(t.stock.count("scrap_metal")==metal+1),CONNECT_ONE_SHOT)
	check(Trade.sign(t,1,[{"metal":1},{"cash":3}],15,Trade.ticket(t)) and t.stock.count("scrap_metal")==metal+1 and f.metal==price-1,"Metal swaps use stockpile key")
	check(observed==[true,true],"Both inventory and cash observers see the complete trade")
	var p=Trade.workers(t,1,false)[0]
	var volunteers=f.shortlist.duplicate()
	var marisol=Trade.workers(t,3,false)
	var offer=Trade.letter(t,3,"Transfer",{"person":marisol[0].id},{"cash":280},"",70)
	t.civic.proposal=offer
	var substitute=offer.draft.duplicate(true)
	substitute[0].person=marisol[1].id
	check(Trade.premium(t,3,offer.draft)==70 and Trade.premium(t,3,substitute)==0,"Substituting a volunteer removes the named transfer incentive")
	Trade.decline(t,3,Trade.ticket(t))
	p.training={"farmer":325.5}
	var count=f.roster.size()
	var price_p=Trade.worth(p)
	var transfer=[{"person":p.id},{"cash":price_p}]
	check(Trade.sign(t,1,transfer,15,Trade.ticket(t)),"Take named worker")
	var incoming=t.people.back()
	check(incoming.name==p.name and incoming.hired and incoming.job=="idle" and f.roster.size()==count-1,"Named transfer arrives idle")
	check(t.civic.training.get(incoming.id+"farmer")==325.5 and incoming.art==p.art and incoming.tint==p.tint,"Incoming training and appearance preserved")
	check(Trade.workers(t,1,false).size()==2 and f.shortlist==volunteers and not Trade.person(t,1,true,incoming.id),"No volunteer refill or immediate resale")
	check(not Trade.sign(t,1,transfer,15,Trade.ticket(t)),"Same employee never duplicated")
	t.hire("lupe","guard")
	t.day+=1
	var back=[{"cash":price_p},{"person":incoming.id}]
	var before_return=t.money
	var wages=t.wages_due()
	check(Trade.reason(t,1,back,15)=="","Review available worker")
	t.civic.drivers={incoming.id:"test"}
	check(not Trade.sign(t,1,back,15,Trade.ticket(t)) and t.money==before_return and incoming.hired and f.roster.size()==count-1,"Changed route assignment blocks payment and transfer together")
	t.civic.drivers.clear()
	check(Trade.sign(t,1,back,15,Trade.ticket(t)),"Send worker back")
	check(t.wages_due()==wages and t.owed==0 and f.roster.back().training.farmer==325.5,"Earned wages remain due and unfinished training travels")
	check(f.roster.size()==count and f.roster.back().id==p.id and not incoming in t.present(),"Identity and roster totals preserved")
	check(Trade.briefing(f)=="" and not Trade.investigate(t,1,"cash"),"Private accounts")
	t.civic.founder={"1":true}
	check(Trade.investigate(t,1,"cash") and not Trade.investigate(t,1,"cash"),"Buy report once")
	check(Trade.briefing(f)=="Treasury $%d"%f.cash and Trade.briefing(t.firms[2])=="","Intel per company and field")
	journal()
	t.stock.free()
	print("TRADE FAILURES ",failures)
	quit(failures)

func journal():
	var panel=load("res://scripts/overhead/business_panel.gd").new()
	panel.office={"town":t}
	var chooser=Meeting.rows(panel)
	chooser[0].buttons[1]["do"].call()
	check(panel.get_meta("trade_firm")==2,"Journal selects El Dorado")
	for page in ["Terms","Harbor","Informants","Agreements"]:
		panel.set_meta("trade_view",page)
		var rows=Meeting.rows(panel)
		var node=panel.embed(Callable(),rows)
		check(node.get_child_count()>=3,"Journal renders "+page)
		node.free()
	panel.set_meta("trade_view","Terms")
	var rows=Meeting.rows(panel)
	var borrow=rows.filter(func(row):return row.get("row","").begins_with("Term "))
	borrow.front().buttons[4]["do"].call()
	var agreement=Meeting.rows(panel).filter(func(row):return row.get("control",{}).get("text","")=="Sign agreement").front().control
	check(not agreement.off,"Sign enabled")
	var initial=t.money
	agreement["do"].call()
	agreement["do"].call()
	check(t.money==initial+1500 and t.civic.agreements.size()==1,"Journal submits one actual loan")
	var f=t.firms[2]
	check(Meeting.Visit.berths(t,2)==["schooner"],"One schooner at berth")
	f.back[0]=t.trade.now()+1
	check(Meeting.Visit.berths(t,2)==[""],"No duplicate hull while away")
	t.minute+=1
	check(Meeting.Visit.berths(t,2)==["schooner"],"Schooner returns at recorded time")
	panel.body.free()
	panel.navigation.free()
	panel.scroll.free()
	panel.free()
