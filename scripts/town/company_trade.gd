extends RefCounted
## A draft is [what we receive, what we give]. The journal keeps edits outside
## saved state. Only a signed agreement may change an account or a roster.
const Finance=preload("res://scripts/estate/finance.gd")
const Ledger=preload("res://scripts/town/rival_ledger.gd")
const Founder=preload("res://scripts/town/founder.gd")
const NAMES=["","Imperial Fruit","El Dorado","Paradise Produce"]
const LEADERS=["","Catalina Reyes","Rafael Solís","Marisol Vega"]
const CITIES=["","Puerto Coral","San Aurelio","Bahía Palma"]
const FLAGS=["","bd543e","e4a438","268d89"]
const INTEL={"staff":[20,250,"Population"],"cash":[1,400,"Treasury"],"contracts":[35,600,"Active contracts"]}
const GOODS={"cash":1,"wood":1,"stone":4,"metal":3}
const TERMS=15

static func available(t,i):
	return i in [1,2,3] and i<t.firms.size() and t.firms[i].has("roster") and t.stock!=null

static func proposal(t,i):
	var o=t.civic.get("proposal",{})
	return o if o and o.day==t.day and o.firm==i else {}

static func premium(t,i,draft):
	var offer=proposal(t,i)
	if not offer or not offer.bonus:return 0
	for side in 2:
		for key in offer.draft[side]:
			var requested=offer.draft[side][key]
			if key=="person":
				if draft[side].get(key)!=requested:return 0
			elif key!="daily" and not (key=="cash" and side==0):
				if draft[side].get(key,0)<requested:return 0
	return int(offer.bonus)

static func investigate(t,i,key):
	if not available(t,i) or not INTEL.has(key):return false
	var f=t.firms[i]
	var spec=INTEL[key]
	if key in f.get("intel",[]) or not t.learned(spec[0]) or not t.can_pay(spec[1]):return false
	f.intel=f.get("intel",[])+[key]
	t.book(-spec[1],"civic","Informant • "+NAMES[i]+" • "+spec[2])
	return true

static func briefing(f):
	var fields=[]
	var intel=f.get("intel",[])
	if "cash" in intel:fields.append("Treasury $%d"%f.cash)
	if "staff" in intel:fields.append("%d residents"%(f.roster.size()+int(f.get("specials",0))))
	if "contracts" in intel:fields.append("%d active orders"%(f.get("cargo",[]).size()+f.get("voyages",[]).size()))
	return "   ·   ".join(fields)

static func _ordinary(p,day):
	return not p.get("special",false) and p.get("status","active")=="active" and not p.has("away") and p.get("arrives",0)<=day

static func _volunteer(p,day):
	if not _ordinary(p,day) or p.get("arrives",0)>=day or p.get("moved",-1)>=day:return false
	if p.get("pledged",false) or p.get("pending_job","") or p.get("only",""):return false
	if p.get("gun","") or p.get("station","") or p.get("turret","") or p.get("post",-1)!=-1:return false
	if p.get("job","")=="guard" and p.get("watch",""):return false
	return p.get("state","idle") not in ["bonked","driving","captured","inactive"] and p.get("bonked",0)<=0 and not p.get("carrying",[])

static func workers(t,i,ours):
	if not available(t,i):return []
	var f=t.firms[i]
	var eligible=[]
	if not ours:
		# One stable shortlist per day. No cycling through the full payroll.
		if f.get("shortlist_day",-1)!=t.day:
			f.shortlist_day=t.day
			var start=int(t.day*3+i)%maxi(1,f.roster.size())
			var pool=(f.roster.slice(start)+f.roster.slice(0,start)).filter(func(p):return _volunteer(p,t.day))
			f.shortlist=pool.slice(0,3).map(func(p):return p.id)
		for p in f.roster:
			if p.id in f.shortlist and _volunteer(p,t.day):
				eligible.append(p)
		return eligible
	for p in t.hired():
		if not _volunteer(p,t.day) or t.shift_left(p)>0 or t.traveling(p) or t.Freight.assigned(t,p):continue
		if p.job!="idle" and t.day*1440+t.minute-p.get("shift",-2000)<1440:continue
		if t.civic.get("moved_staff",{}).get(p.id,-1)>=t.day:continue
		if not t.civic.get("briefed",false) and p.id in ["chencho","tomas","nico","nena"]:continue
		var skills={}
		var training={}
		for job in t.JOBS:
			var craft=t.craft_of(job)
			if craft=="idle" or skills.has(craft):continue
			skills[craft]=t.own_level(p,job)
			var progress=t.civic.get("training",{}).get(p.id+craft,0.)
			if progress>0:training[craft]=progress
		eligible.append({"id":p.id,"name":p.name,"talent":p.talent,"art":p.art,"tint":p.tint,"skills":skills,"training":training,"job":p.job})
	return eligible

static func person(t,i,ours,id):
	for p in workers(t,i,ours):
		if p.id==id:return p
	return {}

static func worth(p):
	var best=1
	for lv in p.skills.values():best=maxi(best,lv)
	return 150+100*best

static func value(side,term,p):
	var total=side.get("daily",0)*term
	for key in GOODS:total+=GOODS[key]*side.get(key,0)
	if p:total+=worth(p)
	return int(total)

static func material(key):
	return "scrap_metal" if key=="metal" else key

static func stock(t,key):
	return t.money if key=="cash" else t.stock.count(material(key))

static func reason(t,i,draft,term):
	if not available(t,i):return "Meet the companies after settling your fishing crew."
	if t.alarm:return "Let’s talk after the danger passes."
	if typeof(term) not in [TYPE_INT,TYPE_FLOAT] or term<1 or term>30 or int(term)!=term:return "Choose a term of 1–30 days."
	if not draft is Array or draft.size()!=2 or not draft[0] is Dictionary or not draft[1] is Dictionary:return "Review both sides of the exchange."
	var f=t.firms[i]
	var totals=[]
	for j in 2:
		var ours=j==1
		var half=draft[j]
		var funds=t.money if ours else f.cash
		for key in half:
			if key=="person":continue
			if key not in GOODS and key!="daily":return "Unknown trade item."
			if typeof(half[key]) not in [TYPE_INT,TYPE_FLOAT] or half[key]<=0 or half[key]!=int(half[key]) or half[key]>9999999:return "Enter a positive whole amount."
			if draft[1-j].has(key):return "Offer each item on one side only."
			if key=="cash" and not ours:continue
			if key in GOODS and (stock(t,key) if ours else f[key])<half[key]:return "You lack "+key+"." if ours else "That quantity is unavailable."
		var p={}
		if half.has("person"):
			p=person(t,i,ours,half.person)
			var roster=t.hired() if ours else f.roster
			if not p or roster.filter(func(worker):return _ordinary(worker,t.day)).size()<=1:return "That employee cannot transfer."
		if not ours and half.has("cash") and funds-half.cash<2*Ledger.payroll(f):
			return "I need to keep two days of payroll in reserve."
		if half.has("daily") and not t.civic.has("estate"):
			var existing=0
			for a in t.civic.get("agreements",[]):
				if a.ours!=ours or (not ours and a.firm!=i):continue
				if a.arrears>0:return "Settle overdue payments before borrowing again."
				existing+=a.amount*a.left
			var liabilities=t.owed+int(t.civic.get("loan_due",0)) if ours else 0
			var equity=funds-existing-liabilities-half.get("cash",0)
			var residents=t.present().size() if ours else f.roster.size()+int(f.get("specials",0))
			var limit=maxi(1500,floori(equity*.5)+100*residents)
			if existing+half.daily*term>limit:return "Too much credit outstanding."
		totals.append(value(half,term,p))
	if not totals[0] or not totals[1]:return "Put something on both sides of the table."
	if t.civic.has("estate"):
		for j in 2:
			if not draft[j].has("daily"):continue
			var installments=int(draft[j].daily)*int(term)
			var problem=Finance.blocked(t,0 if j==1 else i,installments,draft[j].get("cash",0))
			if problem:return problem
			# Goods and staff traded on installments still work. Only a net cash
			# advance, after today's transfers, is a loan.
			var principal=loan_principal(draft,totals,j,term)
			if not principal:continue
			if int(term) not in Finance.TERMS:return "Choose 5, 10 or 15 days for a cash loan."
			var goods=totals[1-j]-draft[1-j].cash
			var daily=Finance.quote(principal,int(term),goods,j==0)
			if j==1 and draft[j].daily<daily:return "I need at least $%d per day on that loan."%daily
			if j==0 and draft[j].daily>daily:return "I can offer at most $%d per day on that loan."%daily
			# The lender accepts the negotiated interest on top of fair trade.
			if j==0:return ""
	var gap=totals[0]-totals[1]-premium(t,i,draft)
	if gap>0:return ["","I can’t launch a ship on that. Add $%d in value.","My books are $%d short. Make up the difference.","Can you spare another $%d in goods or cash?"][i]%gap
	return ""

static func loan_principal(draft,totals,j,term):
	var cash=int(draft[1-j].get("cash",0))
	var down=int(totals[j]-draft[j].daily*term)
	return mini(cash,maxi(0,cash-down))

static func ticket(t):
	return "%d/%d"%[t.day,t.civic.get("trade_serial",0)]

static func _transfer(t,f,p,ours):
	if not t.civic.has("moved_staff"):t.civic.moved_staff={}
	if not t.civic.has("staff_identity"):t.civic.staff_identity={}
	if ours:
		var local=t.person(p.id)
		t.dismiss(p.id,true)
		local.arrives=999999
		# The inactive record is also today's pay stub. Payday reads worked
		# and job even after dismissal, then clears worked as usual.
		if local.worked:local.job=p.job
		var id=t.civic.staff_identity.get(p.id,"home/"+p.id)
		p.merge({"id":id,"job":"idle","special":false,"status":"active","level":1,"moved":t.day},true)
		f.roster.append(p)
		return
	f.roster.erase(p)
	var employee=t.add_resident(p.name,t.VL.PLAZA)
	employee.arrives=t.day
	t.civic.staff_identity[employee.id]=p.id
	t.civic.moved_staff[employee.id]=t.day
	employee.art=p.get("art",employee.art)
	employee.tint=p.get("tint",employee.tint)
	employee.talent=p.get("talent","farmer")
	employee.hired=true
	employee.worked=true
	employee.about="Transferred from "+NAMES[t.firms.find(f)]
	for job in p.skills:
		t.civic.xp[employee.id+job]=16*(int(p.skills[job])-(2 if job==employee.talent else 1))
	if p.get("training",{}):
		if not t.civic.has("training"):t.civic.training={}
		for job in p.training:t.civic.training[employee.id+job]=p.training[job]

static func sign(t,i,draft,term,stamp):
	if stamp!=ticket(t) or reason(t,i,draft,term):return false
	var f=t.firms[i]
	var outgoing=person(t,i,true,draft[1].get("person",""))
	var incoming=person(t,i,false,draft[0].get("person",""))
	# Invalidate the button before emitting any inventory or accounting signals.
	t.civic.trade_serial=int(t.civic.get("trade_serial",0))+1
	if proposal(t,i):t.civic.erase("proposal")
	if not t.civic.has("agreements"):t.civic.agreements=[]
	# Dismiss, add and book normally notify synchronously. An observer
	# saving in those callbacks must see both sides of the completed deal.
	var muted=t.is_blocking_signals()
	var stock_muted=t.stock.is_blocking_signals()
	t.set_block_signals(true)
	t.stock.set_block_signals(true)
	var cash=0
	var materials_changed=false
	var label="Trade • "+NAMES[i]
	for j in 2:
		var side=draft[j]
		for key in GOODS:
			if not side.has(key):continue
			var quantity=int(side[key])*(1 if j==0 else -1)
			f[key]-=quantity
			if key=="cash":
				cash=quantity
				t.book(quantity,"finance",label)
			else:
				materials_changed=true
				t.stock.add(material(key),quantity)
		if side.has("daily"):
			var a={"firm":i,"ours":j==1,"amount":int(side.daily),"left":int(term),"arrears":0,"next":t.day+1}
			if t.civic.has("estate"):
				var totals=[value(draft[0],term,incoming),value(draft[1],term,outgoing)]
				a.principal=loan_principal(draft,totals,j,term)
				a.loan=a.principal>0
			t.civic.agreements.append(a)
	if outgoing:_transfer(t,f,outgoing,true)
	if incoming:_transfer(t,f,incoming,false)
	if incoming or outgoing:Ledger.sync(f)
	f.deals=f.get("deals",0)+1
	var new_id=t.people.back().id if incoming else ""
	t.stock.set_block_signals(stock_muted)
	t.set_block_signals(muted)
	if cash:
		t.money_changed.emit(t.money,cash,label)
		t.ledger_changed.emit()
	if materials_changed:t.stock.changed.emit()
	if outgoing:t.person_changed.emit(draft[1].person)
	if incoming:t.person_changed.emit(new_id)
	t.trade.changed.emit()
	return true

static func collect(t):
	for a in t.civic.get("agreements",[]).duplicate():
		if not available(t,int(a.firm)):continue
		var f=t.firms[int(a.firm)]
		while a.next<=t.day:
			var payment=Finance.collect(a,t.money if a.ours else f.cash)
			if payment:
				var delta=-payment if a.ours else payment
				f.cash-=delta
				t.book(delta,"finance","Installment • "+NAMES[int(a.firm)])
			if not a.left and not a.arrears:
				t.civic.agreements.erase(a)
				break
	Finance.daily(t)

static func decline(t,i,stamp):
	if proposal(t,i) and stamp==ticket(t):
		t.civic.erase("proposal")
		t.civic.trade_serial=int(t.civic.get("trade_serial",0))+1

static func letter(t,i,kind,give,ask,line,bonus=0):
	return {"day":t.day,"firm":i,"kind":kind,"draft":[give,ask],"line":line,
		"term":TERMS,"bonus":bonus,"seen":false}

static func compose(t,i):
	var f=t.firms[i]
	var n=int(f.get("letters",0))
	var tier=int(t.civic.get("office_era",0))
	var candidates=[]
	if i==2 and n%2==0 and not t.civic.get("agreements",[]).any(func(a):return a.firm==i):
		var principal=1500*(1+tier)
		if t.civic.has("estate"):
			var lend=f.cash<6000 and t.money>600
			var funds=t.money if lend else f.cash-2*Ledger.payroll(f)
			principal=mini(principal,mini(floori(funds/300.)*300,floori(Finance.credit(t,i if lend else 0)/405.)*300))
			if principal>0:
				var daily=Finance.quote(principal,TERMS)
				var terms=[{"cash":principal},{"daily":daily}]
				if lend:terms.reverse()
				candidates.append(letter(t,i,"Advance" if lend else "Credit",terms[0],terms[1],
					"A $%d advance, then $%d a day for 15 days starting tomorrow. That's $%d in interest."%[principal,daily,daily*TERMS-principal]))
		elif f.cash<6000 and t.money>principal*2:
			var bonus=int(principal/10)
			candidates.append(letter(t,i,"Advance",{"daily":int((principal+bonus)/15)},{"cash":principal},
				"Fund my next sailing. I’ll return the advance plus $%d over 15 days."%bonus,bonus))
		else:
			candidates.append(letter(t,i,"Credit",{"cash":principal},{"daily":int(principal/15)},
				"Put my money to work. Pay me back in 15 equal installments, starting tomorrow."))
	if i==3 and n%3!=2:
		var hiring=n%3==0 and t.hired().size()>5
		var staff=workers(t,i,hiring)
		staff.sort_custom(func(a,b):return worth(a)>worth(b))
		if staff:
			var p=staff[0]
			var price=worth(p)
			var bonus=roundi(price*.2)
			if hiring:
				candidates.append(letter(t,i,"Recruitment",{"cash":price+bonus},{"person":p.id},
					"I’ll pay a $%d premium if %s joins our estate."%[bonus,p.name],bonus))
			else:
				candidates.append(letter(t,i,"Transfer",{"person":p.id},{"cash":price-bonus},
					"%s wants a fresh start. I’ll cover $%d of the transfer."%[p.name,bonus],bonus))
	var key="stone" if i==2 else ("metal" if i==1 and n%3==1 else "wood")
	var qty=mini(int(stock(t,key)),[0,10,6,8][i]+2*tier)
	if qty>=3 and n%3!=2:
		var price=GOODS[key]*qty
		var bonus=roundi(price*[0.,.18,.06,.12][i])
		candidates.append(letter(t,i,"Purchase",{"cash":price+bonus},{key:qty},
			"I need %d %s. Deliver the full lot and I’ll add $%d."%[qty,key,bonus],bonus))
	key="metal" if f.metal>8 and stock(t,"metal")<10 else "wood" if f.wood>35 else "stone"
	qty=mini(int(f[key])-5,5+tier*2)
	if qty>0:
		var price=GOODS[key]*qty
		var discount=roundi(price*.1)
		candidates.append(letter(t,i,"Supplies",{key:qty},{"cash":price-discount},
			"Take %d %s from my stores for $%d below market."%[qty,key,discount],discount))
	return candidates

static func morning(t):
	var c=t.civic
	if c.get("letter_day",-1)==t.day:return
	c.letter_day=t.day
	c.erase("proposal")
	if t.day<c.get("next_letter",3) or not c.get("briefed",false) or t.alarm or c.get("needs_card",false) or c.get("union","")=="pending":return
	if c.get("resident_request",{}).get("due",-1)>=t.day or c.get("caller",{}) or t.cart.asked:return
	for offset in 3:
		var i=1+(int(c.get("next_sender",0))+offset)%3
		if not available(t,i):continue
		for o in compose(t,i):
			c.proposal=o
			if reason(t,i,o.draft,o.term):
				c.erase("proposal")
				continue
			t.firms[i].letters=int(t.firms[i].get("letters",0))+1
			c.next_sender=i%3
			c.next_letter=t.day+3+absi(hash([t.day,i,"post"]))%3
			t.trade.news.emit("proposal",{"kind":o.kind,"firm":i})
			return

static func projected(t,day:int) -> int:
	return Finance.projected(t,day)
