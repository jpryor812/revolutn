extends RefCounted
## Close after the boundary tick so payroll, storage losses and payments in
## that tick are included exactly once. Purchases during planning count too.
const Print=preload("res://scripts/hq/company_print.gd")

static func snapshot(g):
	var s=g.s
	var levels={}
	for p in s.people:levels[str(int(p.id))]=p.skills.duplicate()
	return {"people":g.population(),"levels":levels,"projects":s.projects,"orders":s.orders,
		"picked":s.econ.picked,"sent":s.econ.shipped,"lost":s.econ.lost,"fruit":s.varieties.size(),
		"cash":s.cash,"paid":s.expenses,"earned":s.revenue,"marks":s.race.marks.size()}

static func resolve(g,ticks):
	var s=g.s
	var week=s.week
	var before=s.get("opening_week",{})
	if not before:
		before=snapshot(g)
		before.cash-=s.revenue-s.expenses
		before.earned=0
		before.paid=0
	var income=-before.earned
	var costs=-before.paid
	s.erase("scout_find")
	for i in ticks:
		if s.hour+.25>=24.:
			income+=s.revenue
			costs+=s.expenses
		g.step(.25)
	income+=s.revenue
	costs+=s.expenses
	# A refund for an earlier purchase can exceed this turn’s spending.
	income-=mini(0,costs)
	costs=maxi(0,costs)
	return {"turn":week,"earned":income,"spent":costs,"net":s.cash-before.cash,
		"cash":s.cash,"packed":s.econ.picked-before.picked,"sent":s.econ.shipped-before.sent,
		"lost":s.econ.lost-before.lost,"orders":s.orders-before.orders,"built":s.projects-before.projects,
		"population":g.population(),"change":g.population()-before.people,"marks":s.race.marks.size()-before.marks,
		"fruit":", ".join(s.varieties.slice(before.fruit)),"levels":promotions(s,before)}

static func promotions(s,before):
	var total=0
	for p in s.people:
		var old=before.levels.get(str(int(p.id)),{})
		for job in old:total+=maxi(0,int(p.skills.get(job,0)-old[job]))
	return total

static func close(g,r):
	var s=g.s
	s.opening_week=snapshot(g)
	r.research=g.town.desk.target if g.sites("lab") and g.power("botanist") else ""
	r.scout=s.get("scout_find","")
	r.trade=s.get("trade_update","")
	var proposal=g.turns.Letters.Trade.proposal(s)
	if proposal:r.invitation="%s    •    %s offer from %s"%[s.rivals[proposal.firm].name,proposal.kind,g.turns.Letters.Firms.CITIES[proposal.firm]]
	r.news=[]
	if s.get("attack_pending",false):r.news.append("Troops approaching")
	for ev in g.pending:
		if not ev[0] in r.news:r.news.append(ev[0])
	if g.office.ready(g):r.news.append("Office upgrade ready")
	if not r.news and g.town.shortages:r.news.append("Need "+", ".join(g.town.shortages))
	r.offers=s.econ.offers.size()
	r.competitive=s.econ.get("auctions",[]).filter(func(o):return o.source!=0).size()
	if not s.get("quiet_reports",false):
		# Show informational results before any decisions that could launch a
		# mission or open another screen. The journal consumes each event once.
		var updates=g.pending.filter(func(ev):return ev[0]=="Recruiting result")
		var choices=g.pending.filter(func(ev):return ev[0]!="Recruiting result")
		if r.scout:updates.append(["Scout report",r.scout,[]])
		g.pending.clear()
		g.pending.append_array(updates)
		g.pending.append_array(choices)
		for i in updates.size():updates[i][2]=[[next_title(g,i+1),Callable()]]
	s.week_review=r
	s.report="%d packed   •   %d shipped   •   %d spoiled   •   $%+d"%[r.packed,r.sent,r.lost,r.net]

static func next_title(g,index=0):
	if index>=g.pending.size():
		return "View raid warning" if g.s.get("attack_pending",false) else "Back to planning"
	var event=g.pending[index][0]
	if event.begins_with("Scouts found "):return "View scout report"
	if event.begins_with("Petition"):return "View petition"
	return {"Recruiting result":"View specialist results","Scout report":"View scout report",
		"First export payment":"View first payment","Government freight":"View convoy",
		"Government supply cart":"View convoy","Specialist found":"View specialist",
		"A lucky find":"View specialist"}.get(event,"View "+event.to_lower())

static func show_last(g,live=false):
	if g.s.has("week_review"):Print.week(g,g.s.week_review,live)

static func toggle(g):
	g.s.quiet_reports=not g.s.get("quiet_reports",false)
	g.ui.refresh()
