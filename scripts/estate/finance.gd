extends RefCounted
## The bank and negotiated company credit share a single debt ceiling and
## payment schedule. Keep the notes in civic so saves and forecasts copy them.
const TERMS=[5,10,15]
const RATES={5:20,10:30,15:40}
const LIMIT=900000000000000 # Keep even long defaults safe across integer and JSON arithmetic.

static func balance(a) -> int:
	return int(a.left)*int(a.amount)+int(a.get("extra",0))+int(a.arrears)

static func payer(a) -> int:
	return int(a.get("borrower",0 if a.get("ours",false) else a.get("firm",0)))

static func accounts(t) -> Array:
	return t.civic.get("bank_loans",[])+t.civic.get("agreements",[])

static func liability(t,i=0) -> int:
	var total=0
	for a in accounts(t):
		if payer(a)==i: total+=balance(a)
	return total

static func credit(t,i=0,cash_out=0) -> int:
	if overdue(t,i):return 0
	var debt=liability(t,i)
	var staff=t.present().size() if not i else t.firms[i].roster.size()+int(t.firms[i].get("specials",0))
	var cash=t.money-t.owed-int(t.civic.get("loan_due",0))-int(t.civic.get("fleet_due",0)) if not i else t.firms[i].cash
	# A fresh advance cannot be used to qualify for a larger advance.
	var ceiling=maxi(1500,100*staff+floori((cash-debt-cash_out)*.5))
	return maxi(0,ceiling-debt)

static func overdue(t,i=0) -> int:
	var total=0
	for a in accounts(t):
		if payer(a)==i:total+=int(a.arrears)
	return total

static func blocked(t,i,total,cash_out=0) -> String:
	if overdue(t,i):return "Settle overdue payments before borrowing again."
	if total>credit(t,i,cash_out):return "Too much credit outstanding. Reduce the advance."
	return ""

static func note(day,i,principal,term) -> Dictionary:
	var total=ceili(principal*(100+RATES[term])/100.)
	return {"borrower":i,"principal":principal,"term":term,"loan":true,
		"next":day+1,"amount":floori(float(total)/term),"extra":total%term,"left":term,"arrears":0}

static func reason(t,i,principal,term) -> String:
	if not t.civic.has("estate") or t.alarm:return "The bank is closed."
	if typeof(i)!=TYPE_INT or i<0 or (i and (i>=t.firms.size() or not t.firms[i].has("roster"))):return "Unknown borrower."
	if typeof(term)!=TYPE_INT or term not in TERMS:return "Choose 5, 10 or 15 days."
	if typeof(principal)!=TYPE_INT or principal<100 or principal>1000000 or principal%50:return "Choose a multiple of $50 from $100 to $1,000,000."
	for a in t.civic.get("bank_loans",[]):
		if payer(a)==i:return "Finish the current bank loan first."
	return blocked(t,i,balance(note(t.day,i,principal,term)))

static func borrow(t,i,principal,term) -> bool:
	if reason(t,i,principal,term):return false
	var a=note(t.day,i,principal,term)
	if not t.civic.has("bank_loans"):t.civic.bank_loans=[]
	t.civic.bank_loans.append(a)
	if i:t.firms[i].cash+=principal
	else:t.book(principal,"finance","Bank advance • %d days • %d%% interest"%[term,RATES[term]])
	return true

static func penalty(a) -> int:
	# New installments are never late until the next close. Legacy trades
	# keep their original terms. Money posts only in whole dollars.
	if not a.get("loan",false):return 0
	return mini(ceili(int(a.arrears)/10.),maxi(0,LIMIT-balance(a)))

static func due(a,day) -> int:
	var offset=int(day-a.next)
	if offset<0:return 0
	var payment=int(a.amount)+int(offset<a.get("extra",0)) if offset<a.left else 0
	if offset==0:payment+=int(a.arrears)+penalty(a)
	return payment

static func projected(t,day) -> int:
	var net=0
	for a in accounts(t):
		if not payer(a):net-=due(a,day)
		elif a.has("firm"):net+=due(a,day)
	return net

static func collect(a,funds) -> int:
	var amount=due(a,a.next)
	var paid=mini(amount,maxi(0,funds))
	a.arrears=amount-paid
	if a.left>0:
		a.left-=1
		if a.get("extra",0)>0:a.extra-=1
	a.next+=1
	return paid

static func daily(t):
	for a in t.civic.get("bank_loans",[]).duplicate():
		var i=payer(a)
		if i>=t.firms.size() and i:continue
		while a.next<=t.day:
			var payment=collect(a,t.firms[i].cash if i else t.money)
			var complete=balance(a)==0
			if complete:t.civic.bank_loans.erase(a)
			if payment:
				if i:t.firms[i].cash-=payment
				else:t.book(-payment,"finance","Bank installment • "+("paid off" if complete else "$%d left"%balance(a)))
			if complete:break
	# Rivals bridge a payroll shortfall only against cargo already at sea.
	# No forecast can originate a loan on behalf of a company.
	if not t.civic.has("estate") or t.trade.projecting or t.civic.get("bank_review",-1)==t.day:return
	t.civic.bank_review=t.day
	for i in range(1,t.firms.size()):
		var f=t.firms[i]
		if not f.get("voyages",[]) or liability(t,i):continue
		var gap=int(f.get("payroll",0))+int(f.get("special_pay",0))-int(f.cash)
		if gap<=0:continue
		var advance=maxi(100,50*ceili(gap/50.))
		var incoming=0
		for trip in f.voyages:
			if trip.arrive<=(t.day+5)*1440:incoming+=int(trip.payment)
		if incoming>=advance*1.5:borrow(t,i,advance,5)

# A company can undercut bank pricing by five percentage points.
static func quote(principal,term,goods=0,lending=false) -> int:
	# Only the advance earns interest, and goods sold alongside it still
	# need to be covered. Round toward the counterparty on a negotiated rate.
	var daily=(principal*(95+RATES[term])+100*goods)/(100.*term)
	return floori(daily) if lending else ceili(daily)

static func _choose(panel,principal,term):
	panel.set_meta("bank_quote",{"principal":principal,"term":term})

static func _accept(panel,day,principal,term):
	var t=panel.office.town
	var draft=panel.get_meta("bank_quote",{})
	if t.day!=day or draft.get("principal",0)!=principal or draft.get("term",0)!=term:return
	if borrow(t,0,principal,term):panel.remove_meta("bank_quote")

static func _cash(amount) -> String:
	return ("−" if amount<0 else "")+"$%d"%absi(amount)

static func _forecast(panel,t,P,rows,preview):
	var books=panel.ledger(t,null,16)
	var trial=int(preview.principal) if preview else 0
	var data=[]
	var risk=0
	for k in 16:
		var day=t.day+k
		if preview:trial-=due(preview,day)
		var row=["Today" if not k else "Day %d"%day,_cash(books.income[k]),_cash(books.spend[k]),_cash(books.finance[k]),_cash(books.cash[k])]
		if preview:row.append(_cash(books.cash[k]+trial))
		if not risk and books.cash[k]+trial<0:risk=day
		data.append(row)
	rows.append({"band":"Cash forecast   /   Today + 15 days"})
	if risk:rows.append({"band":"Cash shortfall on Day %d%s"%[risk," with this loan" if preview else ""],"alert":true})
	rows.append({"say":"Estimates use signed orders and scheduled payments. Future sales and new late fees are excluded. Negative cash shows the funding gap.","size":13})
	var headers=["Date","Sales & loot","Expenses","Financing","Cash left"]
	if preview:headers.append("With loan")
	rows.append(P.table(headers,data))

static func rows(panel) -> Array:
	var t=panel.office.town
	var P=load("res://scripts/overhead/production.gd")
	var rows=[{"band":"Banking   /   $%d on hand   •   $%d owed   •   $%d credit available"%[t.money,liability(t),credit(t)]}]
	var data=[]
	var active=false
	var late_fee=0
	for a in accounts(t):
		if not payer(a):late_fee+=penalty(a)
		if a.has("borrower"):
			if payer(a):continue
			active=true
			var maturity="Final payment Day %d"%(a.next+a.left-1) if a.left else "Past maturity"
			rows.append({"line":"$%d loan   •   %d days   •   %d%% interest"%[a.principal,a.term,RATES[int(a.term)]],"value":maturity})
		var name="Bank" if a.has("borrower") else t.CompanyTrade.NAMES[int(a.firm)]
		data.append([name,"Pay" if not payer(a) else "Receive","Day %d"%a.next,_cash(due(a,a.next)),_cash(balance(a)),_cash(a.arrears)])
	if data:rows.append(P.table(["Lender / firm","Flow","Next","Due","Balance","Overdue"],data))
	if overdue(t):
		rows.append({"band":"Overdue   /   $%d unpaid. New borrowing is blocked."%overdue(t),"alert":true})
		if late_fee:rows.append({"say":"Next payment includes $%d in late fees. The balance shows what you owe before those fees."%late_fee,"size":13})
	rows.append({"say":"New loans start repayment tomorrow. Unpaid installments grow 10% each late day, rounded up to whole dollars. Interest is included in the balance.","size":13})
	var preview={}
	if not active:
		var draft=panel.get_meta("bank_quote",{"principal":500,"term":5})
		var principal=draft.principal
		var term=draft.term
		var amounts=[]
		for n in [100,250,500,1000,2500,5000,10000]:
			amounts.append(P.action("$%d"%n,_choose.bind(panel,n,term),principal==n))
		rows.append({"row":"Borrow","buttons":amounts})
		var terms=[]
		for n in TERMS:
			terms.append(P.action("%d days   /   %d%%"%[n,RATES[n]],_choose.bind(panel,principal,n),n==term))
		rows.append({"row":"Total interest","buttons":terms})
		var a=note(t.day,0,principal,term)
		var issue=reason(t,0,principal,term)
		if not issue:preview=a
		var schedule="$%d × %d days"%[a.amount,term]
		if a.extra:schedule="$%d × %d days, then $%d × %d days"%[a.amount+1,a.extra,a.amount,term-a.extra]
		var sign=P.action("Borrow $%d"%principal,_accept.bind(panel,t.day,principal,term),false,issue!="",issue)
		# The visible quote is also the signature guard against stale clicks.
		_choose(panel,principal,term)
		rows.append(P.section("Repay $%d   •   $%d interest"%[balance(a),balance(a)-principal],schedule,sign))
		if issue:rows.append({"say":issue})
	rows.append({"row":"Negotiate directly with another company","buttons":[P.action("Trade",panel.open.bind("Trade"))]})
	_forecast(panel,t,P,rows,preview)
	return rows
