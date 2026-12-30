extends RefCounted
## A draft is [their offer, our offer]. Both are checked again at signature.
const Firms=preload("res://scripts/hq/rival_firms.gd")
const Founder=preload("res://scripts/town/founder.gd")
const Portrait=preload("res://scripts/town/recruit_portrait.gd")
const INTEL={"staff":[20,250,"Population"],"cash":[1,400,"Treasury"],"contracts":[35,600,"Active contracts"]}
const GOODS={"cash":1,"wood":24,"stone":48,"metal":72}
const TERMS=15

static func proposal(s,i=-1):
	var offer=s.get("proposal",{})
	if not offer or offer.week!=s.week or (i>=0 and offer.firm!=i):return {}
	return offer

# A city's premium travels with its request, never with a replacement item.
# It applies once per invitation, even if the player negotiates the other side.
static func premium(s,i,draft):
	var offer=proposal(s,i)
	if not offer or not offer.bonus:return 0
	for side in 2:
		for key in offer.draft[side]:
			var requested=offer.draft[side][key]
			if key=="person" and draft[side].get(key)!=requested:return 0
			if key=="weekly":continue
			if key=="cash" and side==0:continue
			if draft[side].get(key,0)<requested:return 0
	return offer.bonus

static func investigate(g,i,key):
	if i<0 or i>=g.s.rivals.size():return false
	var firm=g.s.rivals[i]
	if key not in INTEL or key in firm.intel:return false
	var spec=INTEL[key]
	if not Founder.owned(g.s,spec[0]) or not g.pay(spec[1]):return false
	firm.intel.append(key)
	g.note("%s   •   %s now visible"%[firm.name,spec[2]])
	return true

static func briefing(f):
	var fields=[]
	if "cash" in f.intel:fields.append("$%d"%f.cash)
	if "staff" in f.intel:fields.append("%d residents"%(f.staff+f.specials))
	if "contracts" in f.intel:fields.append("%d orders"%Firms.active(f))
	return "   ·   ".join(fields)

static func workers(g,i,ours):
	var firm=g.s.rivals[i]
	if not ours:
		# The same volunteers are available across meetings and reloads.
		# Transferring one must not expose the next name in their payroll.
		if firm.get("shortlist_week",-1)!=g.s.week:
			firm.shortlist_week=g.s.week
			var start=int(g.s.week*3+i)%maxi(1,firm.roster.size())
			var candidates=firm.roster.slice(start)+firm.roster.slice(0,start)
			firm.shortlist=candidates.slice(0,3).map(func(p):return p.id)
		return firm.roster.filter(func(p):return p.id in firm.shortlist and p.get("moved",-1)<g.s.week and not p.special)
	return g.s.people.filter(func(p):return p.status=="active" and not p.special and not p.get("pledged_role","") and not p.get("gun","") and not p.has("post") and not g.town.locked(p) and p.get("moved",-1)<g.s.week and p.id not in g.s.get("arrivals",[]) and not g.ui.sidebar.plan.edits.has(p.id))

static func person(g,i,ours,id):
	for p in workers(g,i,ours):
		if p.id==id:return p
	return {}

static func worth(p):
	var best=1
	for lv in p.skills.values():best=maxi(best,lv)
	return 150+100*best

static func value(side,term,p):
	var total=side.get("weekly",0)*term
	for key in GOODS:total+=GOODS[key]*side.get(key,0)
	if p:total+=worth(p)
	return total

static func outstanding(s,ours,i):
	var total=0
	for a in s.agreements:
		if a.ours==ours and (ours or a.firm==i):total+=a.amount*a.left+a.arrears
	return total

static func reason(g,i,draft,term):
	if i<0 or i>=g.s.rivals.size() or term<1 or term>30 or int(term)!=term or draft.size()!=2:return "Choose a term of 1–30 weeks."
	var f=g.s.rivals[i]
	var totals=[]
	for j in 2:
		var ours=j==1
		var from=g.s if ours else f
		var half=draft[j]
		for key in half:
			if key not in GOODS and key not in ["weekly","person"]:return "Unknown trade item."
			if half[key]<=0 or half[key]!=int(half[key]) or half[key]>9999999:return "Enter a positive whole amount."
			if key!="person" and draft[1-j].has(key):return "Offer each item on one side only."
			if key in GOODS and from[key]<half[key]:return "You lack "+key+"." if ours else "That quantity is unavailable."
		var p={}
		if half.has("person"):
			p=person(g,i,ours,half.person)
			if not p or (g.workers_available() if ours else f.staff)<=1:return "That employee cannot transfer."
		if not ours and half.has("cash") and from.cash-half.cash<2*Firms.Payroll.total(f.roster):
			return "I need to keep two weeks of payroll in reserve."
		if half.has("weekly"):
			var existing=outstanding(g.s,ours,i)
			# Borrowed cash cannot be used as collateral for another loan.
			var equity=from.cash-existing-half.get("cash",0)
			var limit=maxi(1500,equity/2+100*(g.population() if ours else f.staff))
			if existing+half.weekly*term>limit:return "Too much credit outstanding."
			if g.s.agreements.any(func(a):return a.ours==ours and (ours or a.firm==i) and a.arrears>0):return "Settle overdue payments before borrowing again."
		totals.append(value(half,term,p))
	if not totals[0] or not totals[1]:return "Put something on both sides of the table."
	totals[1]+=premium(g.s,i,draft)
	if totals[1]<totals[0]:
		var gap=totals[0]-totals[1]
		return ["I can’t launch a ship on that. Add $%d in value.","My books are $%d short. Make up the difference.","We’re close. Can you spare another $%d in goods or cash?"][i]%gap
	return ""

static func sign(g,i,draft,term):
	if reason(g,i,draft,term):return false
	var f=g.s.rivals[i]
	var outgoing=person(g,i,true,draft[1].get("person",-1))
	var incoming=person(g,i,false,draft[0].get("person",-1))
	for j in 2:
		var side=draft[j]
		for key in GOODS:
			if not side.has(key):continue
			var quantity=side[key]*(1 if j==0 else -1)
			f[key]-=quantity
			if key=="cash" and quantity<0:g.pay(-quantity)
			else:g.reward(key,quantity)
		if side.has("weekly"):
			g.s.agreements.append({"firm":i,"ours":j==1,"amount":int(side.weekly),"left":int(term),"arrears":0,"next":int(g.s.week)+1})
	if outgoing:
		g.s.people.erase(outgoing)
		outgoing=outgoing.duplicate(true)
		if g.town.selected==outgoing.id:g.town.selected=-1
		outgoing.look=Portrait.look(outgoing)
		outgoing.moved=g.s.week
		Firms.employ(f,outgoing)
	if incoming:
		f.roster.erase(incoming)
		f.staff=f.roster.size()
		var p=g.add_worker(incoming.name,"idle",1)
		p.skills.merge(incoming.skills,true)
		p.training=incoming.get("training",{})
		p.look=Portrait.look(incoming)
		p.moved=g.s.week
	if incoming or outgoing:
		g.council.normalize_scouts()
		g.town.stats()
		g.land.refresh()
	if proposal(g.s,i):g.s.erase("proposal")
	f.deals=f.get("deals",0)+1
	g.economy.recompute()
	g.note("Agreement signed with "+f.name+("   •   Assign the new arrival in Hiring" if incoming else ""))
	return true

static func collect(g):
	var s=g.s
	var paid=0
	var received=0
	var overdue=0
	for a in s.agreements.duplicate():
		if s.week<a.next:continue
		var f=s.rivals[int(a.firm)]
		var due=a.arrears
		if a.left>0:
			due+=a.amount
			a.left-=1
		var payment=mini(due,maxi(0,s.cash if a.ours else f.cash))
		if a.ours:
			g.pay(payment)
			f.cash+=payment
			paid+=payment
		else:
			f.cash-=payment
			g.reward("cash",payment)
			received+=payment
		a.next=s.week+1
		a.arrears=due-payment
		overdue+=a.arrears
		if not a.left and not a.arrears:s.agreements.erase(a)
	s.trade_update="Trade   •   $%d paid   /   $%d received   /   $%d overdue"%[paid,received,overdue] if paid or received or overdue else ""
