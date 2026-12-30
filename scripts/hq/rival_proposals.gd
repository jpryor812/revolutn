extends RefCounted
## A single letter is valid for one planning week. Only the signed terms
## move inventory. Never save live roster references, callbacks or UI edits.
const Trade=preload("res://scripts/hq/company_trade.gd")
const Firms=Trade.Firms
const Surprises=preload("res://scripts/hq/surprises.gd")

static func letter(g,i,kind,give,ask,line,bonus=0,weeks=Trade.TERMS):
	return {"week":g.s.week,"firm":i,"kind":kind,"draft":[give,ask],"line":line,
		"term":weeks,"bonus":bonus,"seen":false}

static func purchase(g,i,key):
	var f=g.s.rivals[i]
	var qty=mini(int(g.s[key]),[10,6,8][i]+2*g.s.era)
	if qty<3:return {}
	var price=Trade.GOODS[key]*qty
	var extra=roundi(price*[.18,.06,.12][i])
	if f.cash<price+extra+2*Firms.Payroll.total(f.roster):return {}
	var line=["My shipwrights need %d %s. I’ll put an extra $%d on the table for the full lot.",
		"My masons need %d %s. Deliver the lot and I’ll add $%d.",
		"We’re building cottages. Bring %d %s and I’ll pay an extra $%d."][i]
	return letter(g,i,"Purchase",{"cash":price+extra},{key:qty},line%[qty,key,extra],extra)

static func supplies(g,i):
	var f=g.s.rivals[i]
	var key="metal" if f.metal>8 and g.s.metal<10 else "wood" if f.wood>35 else "stone"
	var qty=mini(int(f[key])-5,5+g.s.era*2)
	if qty<=0:return {}
	var value=Trade.GOODS[key]*qty
	var saving=roundi(value*.1)
	if value-saving>g.s.cash:return {}
	var line=["I need the space on my quay. Take %d %s at $%d below market.",
		"I’ve already covered my costs on this lot. %d %s, $%d below market.",
		"We have %d %s to spare after the harvest. I’ll knock $%d off the lot."][i]
	return letter(g,i,"Supplies",{key:qty},{"cash":value-saving},line%[qty,key,saving],saving)

static func finance(g,i):
	var f=g.s.rivals[i]
	if g.s.agreements.any(func(a):return a.firm==i):return {}
	var principal=1500*(1+g.s.era)
	if f.cash<6000 and g.s.cash>principal*2:
		var bonus=int(principal/10)
		return letter(g,i,"Advance",{"weekly":int((principal+bonus)/15)},{"cash":principal},
			"Help finance my next sailing. I’ll return the advance plus $%d over 15 weeks."%bonus,bonus)
	if f.cash<principal+2*Firms.Payroll.total(f.roster):return {}
	return letter(g,i,"Credit",{"cash":principal},{"weekly":int(principal/15)},
		"Put my money to work in Platanera. Pay me back in 15 equal installments, starting next week.")

static func transfer(g,i,hiring):
	var candidates=Trade.workers(g,i,hiring)
	if not candidates:return {}
	if hiring and g.workers_available()<=5:return {}
	candidates.sort_custom(func(a,b):return Trade.worth(a)>Trade.worth(b))
	var person=candidates.front()
	var price=Trade.worth(person)
	var bonus=roundi(price*.2)
	if hiring:
		if g.s.rivals[i].cash<price+bonus+2*Firms.Payroll.total(g.s.rivals[i].roster):return {}
		return letter(g,i,"Recruitment",{"cash":price+bonus},{"person":person.id},
			"%s would be welcome on our estate. I’ll pay a $%d premium for the transfer."%[person.name,bonus],bonus)
	if price-bonus>g.s.cash or g.s.beds<=g.population():return {}
	return letter(g,i,"Transfer",{"person":person.id},{"cash":price-bonus},
		"%s wants a fresh start in Platanera. I’ll cover $%d of the transfer."%[person.name,bonus],bonus)

static func compose(g,i):
	var f=g.s.rivals[i]
	var n=int(f.get("letters",0))
	var o={}
	match i:
		0:
			if f.cash<6000:o=finance(g,i)
			if not o and n%3==2:o=supplies(g,i)
			if not o and (f.metal<6 or n%3==1):o=purchase(g,i,"metal")
			if not o:o=purchase(g,i,"wood")
		1:
			if n%2==0 or g.s.cash<1500:o=finance(g,i)
			if not o:o=purchase(g,i,"stone")
		2:
			if n%3!=2:o=transfer(g,i,n%3==0)
			if not o:o=supplies(g,i)
			if not o:o=purchase(g,i,"wood")
	return o if o else supplies(g,i)

static func weekly(g):
	var s=g.s
	if s.get("letter_week",0)==s.week:return
	s.letter_week=s.week
	s.erase("proposal")
	if s.week<s.get("next_letter",3) or s.get("trade_intro","") or g.landing.opening:return
	# Deliver as correspondence, never interrupt a story or an attack.
	if not Surprises.available(g,"trade"):return
	for offset in 3:
		var i=(s.get("next_sender",0)+offset)%3
		var proposal=compose(g,i)
		if not proposal:continue
		s.proposal=proposal
		if Trade.reason(g,i,proposal.draft,proposal.term):
			s.erase("proposal")
			continue
		var firm=s.rivals[i]
		firm.letters=firm.get("letters",0)+1
		s.next_sender=(i+1)%3
		s.next_letter=s.week+3+absi(hash([s.seed,s.week,i,"post"]))%3
		g.note("%s sent a trade offer   •   Select %s this week"%[Firms.CITIES[i],firm.name])
		return
