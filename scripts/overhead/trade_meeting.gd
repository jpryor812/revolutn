extends RefCounted
## The same meeting is reachable from the business journal or an audience
## on the map. Keep drafts local to this panel, never in a firm's accounts.
const Finance=preload("res://scripts/estate/finance.gd")
const Trade=preload("res://scripts/town/company_trade.gd")
const Visit=preload("res://scripts/overhead/company_visit.gd")
const Production=preload("res://scripts/overhead/production.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const LABELS={"cash":"Cash now","daily":"Cash per day","wood":"Wood","stone":"Stone","metal":"Metal"}
const HELLO=["","If my ships are in port, I’m losing time. Let’s make a deal before the tide turns.",
	"Need a little working capital? Show me how much and when you’ll pay it back.",
	"Looking for a good hand? I know a few people who’d welcome the change of scenery."]

static func select(panel,i):
	var t=panel.office.town
	var offer=Trade.proposal(t,i)
	panel.set_meta("trade_firm",int(i))
	panel.set_meta("trade_view","Terms")
	if offer:offer.seen=true
	_restore(panel,i)

static func _restore(panel,i):
	var t=panel.office.town
	var offer=Trade.proposal(t,i)
	panel.set_meta("trade_draft",{"items":offer.get("draft",[{},{}]).duplicate(true),"term":int(offer.get("term",Trade.TERMS)),
		"ticket":Trade.ticket(t),"company":i,"note":""})

static func _edit(panel,side,key,amount):
	var d=panel.get_meta("trade_draft")
	d.note=""
	var half=d.items[side]
	if key=="person":
		if amount:half.person=amount
		else:half.erase(key)
		return
	var next=clampi(int(half.get(key,0))+amount,0,9999999)
	if next==0 or amount==0:half.erase(key)
	else:half[key]=next

static func _example(panel,ours,principal):
	var d=panel.get_meta("trade_draft")
	var loan=panel.office.town.civic.has("estate")
	d.term=d.term if loan and d.term in Finance.TERMS else 15
	var daily=Finance.quote(principal,d.term,0,ours) if loan else int(principal/15)
	d.items=[{"cash":principal},{"daily":daily}]
	if ours:d.items.reverse()
	d.note=""

static func _sign(panel,i,stamp):
	var t=panel.office.town
	var d=panel.get_meta("trade_draft")
	if d.company!=i or stamp!=d.ticket or Trade.ticket(t)!=stamp:return
	var count=t.people.size()
	var moved=d.items.any(func(side):return side.has("person"))
	if not Trade.sign(t,i,d.items,d.term,stamp):
		d.note="The terms have changed. Check availability and review your offer."
		return
	if moved:
		var g=panel.office.main.campaign
		if t.people.size()>count:g.world.spawn_worker(t.people.back())
		g.community.allocate()
		g.world.sync()
	_restore(panel,i)
	panel.get_meta("trade_draft").note="Agreement signed with "+Trade.NAMES[i]+(". Find the new arrival in Hiring." if t.people.size()>count else ".")

static func _decline(panel,i,stamp):
	Trade.decline(panel.office.town,i,stamp)
	_restore(panel,i)
	panel.get_meta("trade_draft").note="Offer declined. No charge."

static func _set_term(panel,term):
	var d=panel.get_meta("trade_draft")
	if panel.office.town.civic.has("estate") and term in Finance.TERMS:
		for j in 2:
			if d.items[j].has("daily") and d.items[1-j].has("cash") and d.items[j].size()+d.items[1-j].size()==2:
				d.items[j].daily=Finance.quote(d.items[1-j].cash,term,0,j==0)
	d.term=clampi(term,1,30)
	d.note=""

static func _portrait(_act,panel,i,line):
	var box=PanelContainer.new()
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("13483e"),Color("bf9345"),2,6,6))
	var row=HBoxContainer.new()
	box.add_child(row)
	var face=Visit.new()
	face.portrait(i)
	row.add_child(face)
	var side=VBoxContainer.new()
	side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	side.alignment=BoxContainer.ALIGNMENT_CENTER
	row.add_child(side)
	panel.label(side,Trade.CITIES[i].to_upper()+"   /   "+Trade.NAMES[i],13,Color("f6ce6c"))
	panel.label(side,Trade.LEADERS[i],21,Color("fffae5"))
	panel.label(side,"“"+line+"”",15,Color("fff1cd"))
	return box

static func _harbor(_act,t,i):
	var view=Visit.new()
	view.harbor(t,i)
	return view

static func _quantity(panel,grid,act,side,key,d):
	var line=HBoxContainer.new()
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.alignment=BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation",2)
	grid.add_child(line)
	var current=int(d.items[side].get(key,0))
	var step=panel.get_meta("trade_step",1)
	var other=d.items[1-side].has(key)
	panel.button(line,"−",act.bind({"text":"Reduce","do":_edit.bind(panel,side,key,-step)}),false,current==0)
	var value=panel.label(line,("$" if key in ["cash","daily"] else "")+str(current) if current else "—",14,Paper.LABEL_GREEN,false)
	value.custom_minimum_size.x=60
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	panel.button(line,"+",act.bind({"text":"Add","do":_edit.bind(panel,side,key,step)}),false,other,"Remove the item from the other side first." if other else "Add %d"%step)
	panel.button(line,"×",act.bind({"text":"Remove","do":_edit.bind(panel,side,key,0)}),false,current==0,"Remove this item")

static func _grid(act,panel,i,d):
	var grid=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",5)
	var t=panel.office.town
	var f=t.firms[i]
	for title in ["Their holdings","I receive","I give","My holdings"]:
		var l=panel.label(grid,title,14,Paper.LABEL_GREEN)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for key in LABELS:
		var theirs=LABELS[key]
		var ours=LABELS[key]
		if key=="daily":
			theirs="Per day"
			ours="Per day"
		else:
			if key!="cash" or "cash" in f.intel:theirs+="   "+str(f[key])
			ours+="   "+str(Trade.stock(t,key))
		panel.label(grid,theirs,13,Paper.INK,false)
		_quantity(panel,grid,act,0,key,d)
		_quantity(panel,grid,act,1,key,d)
		panel.label(grid,ours,13,Paper.INK,false)
	return grid

static func _terms(panel,i,d,rows):
	var t=panel.office.town
	var offer=Trade.proposal(t,i)
	var halves=d.items
	var totals=[]
	for j in 2:
		var p=Trade.person(t,i,j==1,halves[j].get("person",""))
		totals.append(Trade.value(halves[j],d.term,p))
	var premium=Trade.premium(t,i,halves)
	var problem=Trade.reason(t,i,halves,d.term)
	var answer="We have a deal. Shall we sign?" if not problem else problem
	if not halves[0] and not halves[1]:answer=HELLO[i]
	if offer and not problem and offer.draft==halves and offer.term==d.term:answer=offer.line
	if d.note:answer=d.note
	rows.append({"custom":_portrait.bind(panel,i,answer)})
	if offer:
		rows.append({"row":"%s letter   •   Valid through Day %d"%[offer.kind,t.day],
			"buttons":[Production.action("Restore original terms",_restore.bind(panel,i)),Production.action("Decline letter",_decline.bind(panel,i,d.ticket))]})
	var moves=[]
	var step=panel.get_meta("trade_step",1)
	for size in [1,5,10,50,100,500,1000]:
		moves.append(Production.action("±%d"%size,panel.set_meta.bind("trade_step",size),size==step))
	moves.append(Production.action("Clear all",panel.set_meta.bind("trade_draft",{"items":[{},{}],"term":15,"ticket":d.ticket,"company":i,"note":""})))
	rows.append({"buttons":moves})
	rows.append({"custom":_grid.bind(panel,i,d)})
	var term=[]
	var bank=t.civic.has("estate")
	var credit=bank and (halves[0].has("cash") or halves[1].has("cash") or (not halves[0] and not halves[1]))
	if credit:
		for n in Finance.TERMS:
			term.append(Production.action("%d days"%n,_set_term.bind(panel,n),n==d.term))
	else:
		for delta in [-5,-1,1,5]:
			term.append(Production.action("%+d"%delta,_set_term.bind(panel,d.term+delta),false,(d.term<=1 and delta<0) or (d.term>=30 and delta>0)))
	var firm=t.firms[i]
	var available=maxi(0,firm.cash-2*Trade.Ledger.payroll(firm))
	for lend in [false,true]:
		var funds=maxi(0,t.money) if lend else available
		var principal=mini(1500,150*floori(funds/150.))
		if bank:
			var budget=Finance.credit(t,i if lend else 0)
			var duration=d.term if d.term in Finance.TERMS else 15
			principal=mini(1400,200*floori(funds/200.))
			while principal>0 and Finance.quote(principal,duration)*duration>budget:principal-=200
		var label="Lend" if lend else "Borrow"
		if principal>0: label+=" $%d"%principal
		term.append(Production.action(label,_example.bind(panel,lend,principal),false,principal==0))
	var timing="%d days   •   First payment Day %d"%[d.term,t.day+1] if bank else "Term   •   %d days   /   First installment due Day %d"%[d.term,t.day+1]
	rows.append({"row":timing,"buttons":term})
	if bank:
		var detail="Borrow or lend, then adjust the offer. Late loan payments compound 10% per day."
		for j in 2:
			if not halves[j].has("daily"):continue
			var principal=Trade.loan_principal(halves,totals,j,d.term)
			if principal:
				var total=halves[j].daily*d.term
				var goods=totals[1-j]-halves[1-j].cash
				var charge=total-principal-goods
				var interest="$%d interest"%charge if charge>=0 else "$%d below cost"%-charge
				detail="Loan $%d%s   •   %d × $%d = $%d   •   %s   •   10%% per late day"%[principal," + $%d in goods"%goods if goods else "",d.term,halves[j].daily,total,interest]
		rows.append({"say":detail,"size":13})
	var terms="Receive $%d   /   Give $%d in value"%[totals[0],totals[1]]
	if premium:terms+="   /   $%d premium"%premium
	rows.append(Production.section(terms,"",Production.action("Sign agreement",_sign.bind(panel,i,d.ticket),not problem,problem!="",problem)))
	rows.append({"say":"Wood $1  •  Stone $4  •  Metal $3  •  Employees $150 plus $100 per best job level. A new hire arrives idle. Both parties must contribute.","size":12})
	for side in 2:
		var workers=Trade.workers(t,i,side==1)
		var choices=[]
		for p in workers:
			var active=p.id==halves[side].get("person","")
			var caption=("%s   •   $%d"%[p.name,Trade.worth(p)])
			choices.append(Production.action(caption,_edit.bind(panel,side,"person","" if active else p.id),active,false,t.JOB_NAMES.get(p.talent,p.talent)+"   •   Level %d"%p.skills.get(p.talent,1)))
		if halves[side].has("person"):
			choices.append(Production.action("Remove employee",_edit.bind(panel,side,"person","")))
		if choices:rows.append({"row":"Join my company" if side==0 else "Transfer to "+Trade.NAMES[i],"buttons":choices})

static func _reports(t,i,rows):
	var f=t.firms[i]
	rows.append({"band":"Informants   /   "+Trade.NAMES[i]})
	var known=Trade.briefing(f)
	if known:rows.append({"say":known})
	for key in Trade.INTEL:
		var spec=Trade.INTEL[key]
		if key in f.intel:continue
		var learned=t.learned(spec[0])
		var detail="Permanent report" if learned else "Requires "+Trade.Founder.NAMES[spec[0]]
		rows.append(Production.section(spec[2],detail,Production.action("Fund   $%d"%spec[1],Trade.investigate.bind(t,i,key),false,not learned or t.money<spec[1])))
	rows.append({"say":"Reports follow this company only. Sealed bids stay private."})

static func _agreements(t,rows):
	var data=[]
	for a in t.civic.get("agreements",[]):
		data.append([Trade.NAMES[int(a.firm)],"Pay" if a.ours else "Receive","$%d"%a.amount,"Day %d"%a.next,a.left,"$%d"%(a.left*a.amount+a.arrears),"$%d"%a.arrears])
	rows.append({"band":"All agreements   /   Open installments"})
	if data:
		rows.append(Production.table(["Company","Direction","Daily","Next","Left","Balance","Overdue"],data))
		rows.append({"say":"New loan arrears compound 10% per day. Clear overdue payments before borrowing again." if t.civic.has("estate") else "An unpaid balance carries forward. Clear arrears before taking out another loan."})
	else:rows.append({"say":"No installment payments outstanding."})
	var history=[]
	for row in t.ledger:
		if row.kind=="finance":history.push_front(["Day %d"%row.day,row.label,"$%d"%row.amount])
	if history:rows.append(Production.table(["Date","Transaction","Cash"],history.slice(0,10)))

static func rows(panel):
	var t=panel.office.town
	if not Trade.available(t,1):return [{"band":"Company meetings"},{"say":"Help Bahía Bonita and build a home for the fishing crew to meet your competitors."}]
	var i=int(panel.get_meta("trade_firm",0))
	var senders=[]
	var rows=[]
	for firm in range(1,4):
		var offer=Trade.proposal(t,firm)
		var title=Trade.NAMES[firm]+("   •   Letter" if offer else "")
		senders.append(Production.action(title,panel.meet_firm.bind(firm) if t.civic.has("estate") else select.bind(panel,firm),i==firm))
	rows.append({"buttons":senders})
	if t.civic.has("estate") or not Trade.available(t,i):
		rows.append({"band":"Choose a company for a meeting"})
		for firm in range(1,4):
			rows.append({"line":Trade.LEADERS[firm],"value":Trade.CITIES[firm]})
		_agreements(t,rows)
		return rows
	var d=panel.get_meta("trade_draft",{})
	if d.get("ticket","")!=Trade.ticket(t) or d.get("company",0)!=i:
		_restore(panel,i)
		d=panel.get_meta("trade_draft")
	var view=panel.get_meta("trade_view","Terms")
	var buttons=[]
	for page in ["Terms","Harbor","Informants","Agreements"]:
		buttons.append(Production.action(page,panel.set_meta.bind("trade_view",page),view==page))
	rows.append({"buttons":buttons})
	match view:
		"Terms":
			if Trade.proposal(t,i):Trade.proposal(t,i).seen=true
			_terms(panel,i,d,rows)
		"Harbor":
			rows.append({"band":Trade.CITIES[i]+"   /   "+Trade.LEADERS[i]})
			rows.append({"custom":_harbor.bind(t,i),"berths":Visit.berths(t,i),"grove":t.firms[i].grove})
			rows.append({"say":"Drag to survey the estate. Scroll over the harbor to zoom. Empty berths belong to ships out at sea."})
		"Informants":_reports(t,i,rows)
		"Agreements":_agreements(t,rows)
	return rows
