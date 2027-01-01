extends RefCounted
## Read-only planning snapshot. Captured once when opening or changing the
## business, never as part of drawing the world or moving between cards.
const Paper=preload("res://scripts/ui/paper.gd")
const Catalog=preload("res://scripts/estate/field_catalog.gd")

static func target(g,balances):
	var plan=g.state.get("plan",{})
	if not plan or not (plan.group in Catalog.GROUPS.Settlement or plan.group in Catalog.GROUPS.Shipping): return {}
	for opt in Catalog.choices(g,plan.group):
		if opt.key!=plan.key: continue
		var cost=opt.cash+Catalog.supplies(g.t,opt).cost
		var when="Need "+Paper.dollars(maxi(0,cost-g.t.money))
		# The day's receipts are settled after play. They can first be
		# spent on the next morning, even when a ship is already back.
		for i in balances.size():
			if balances[i]>=cost:
				when="Tomorrow" if i==0 else "Est. D%d"%(g.t.day+i+1)
				break
		if opt.problem=="Keep wages in reserve" and g.t.money>=cost: when="Payroll at risk"
		elif g.t.money>=cost: when="In budget" if balances[0]>=cost else "Payroll at risk"
		if opt.problem and not opt.problem.begins_with("Insufficient cash") and not opt.problem.begins_with("Needs $") and opt.problem not in ["Missing materials","Keep wages in reserve"]: when=opt.problem
		return {"title":opt.title,"when":when,"cost":cost}
	return {}

static func build(g):
	var t=g.t
	var tr=t.trade
	var book=tr.project(7)
	var today=book.daily[0]
	var tomorrow=book.daily[1]
	var capacity=g.m.management.panel.estate_journal.metrics(t)
	var ledger=g.m.management.panel.ledger(t,book.plan,7)
	var balances=ledger.cash
	var leads=[]
	var returns={}
	capacity.at_sea=0
	for voyage in tr.voyages:
		capacity.at_sea+=int(voyage.good)
		var day=1+floori(voyage.arrive/1440.)
		var ship=Catalog.HULLS.get(voyage.boat,str(voyage.boat))
		returns[voyage.contract]=maxi(day,returns.get(voyage.contract,0))
		if day==t.day+1: leads.append("%s back from %s"%[ship,voyage.city])
	if tomorrow.paid: leads.append("est. "+Paper.dollars(tomorrow.paid)+" in receipts")
	var bids=t.civic.get("auctions",[])
	var entered=bids.filter(func(o):return o.get("bid_cents",0)>0)
	for p in t.with_job("scout"):
		var job=g.search(p)
		if job and g.available(p) and g.options(job.kind) and g.duration(p,job.kind)-job.worked<=2:
			var news=job.kind.to_lower()+" report"
			if news not in leads: leads.append(news)
	if entered: leads.append("%s bid result"%entered[0].get("city","Export"))
	var race=g.league.race
	var nearest=1
	for i in range(2,g.league.s.firms.size()):
		if abs(race.count(i)-race.count(0))<abs(race.count(nearest)-race.count(0)): nearest=i
	var rivalry="You %d   /   %s %d"%[race.count(0),g.league.firm(nearest),race.count(nearest)]
	if entered and 11 not in race.state.marks[0]:
		var gap=race.count(nearest)-race.count(0)
		if gap in [0,1]: rivalry+="   ·   Win to "+("lead" if not gap else "tie")
	if g.major(t.day+1): leads.append("major offensive")
	if balances[0]<0: leads.push_front("Opening shortfall "+Paper.dollars(-balances[0]))
	if tomorrow.shipped: leads.append("%d crates sail"%tomorrow.shipped)
	if not leads:
		if not capacity.storage: leads.append("No harvest without a warehouse")
		elif not capacity.haul: leads.append("No cart deliveries to the dock")
		else: leads.append("Day %d opens with %d crates"%[t.day+1,today.closing])
	var planned=target(g,balances)
	if planned and planned.when=="Tomorrow": leads.push_front(planned.title+" in budget")
	var plan_text=planned.title+"   ·   "+planned.when if planned else ""
	if planned and planned.when.begins_with("Builder") and planned.cost:
		plan_text=planned.title+"   ·   "+Paper.dollars(planned.cost)+"   ·   "+planned.when
	return {"plan":plan_text,"ledger":ledger,"daily":book.daily,"capacity":capacity,"returns":returns,"bid_count":bids.size(),"lead":"   ·   ".join(leads),"race":rivalry,"bids":entered.size(),"balances":balances}

const Table=preload("res://scripts/estate/field_table.gd")
const SHORT_NAMES={
	"Banana sales":"Exports", "Fleet • crew, upkeep, fuel":"Fleet & fuel",
	"Settlement purchases":"Purchases", "US freight tolls":"Rail tolls",
	"Unpaid specialist salaries":"Arrears","San Plátano payroll":"North payroll",
	"Villages and specialists":"Shares","Worker dividends":"Dividends"}

# Detail lines in the full ledger (individual contracts, specialist pay)
# are already included in the parent amounts.
static func breakdown(entries,compact):
	var lines=[]
	var other=[0,0,0,0,0]
	for item in entries:
		if item.size()>2 and compact: continue
		var title=item[0].get_slice(" (",0).trim_suffix(" • est.").strip_edges()
		if item.size()>2: title="› "+title.get_slice(" contract,",0).trim_prefix("Includes ")
		var values=item[1].slice(0,Table.DAYS)
		if title not in ["Banana sales","Loot","Settlement purchases"] and values.all(func(v):return v==0): continue
		if compact and title not in ["Payroll","Fleet • crew, upkeep, fuel","Banana sales"]:
			for i in Table.DAYS: other[i]+=values[i]
			continue
		lines.append([SHORT_NAMES.get(title,title),values,"detail","money"])
	if other.any(func(v):return v!=0): lines.append(["Other",other,"detail","money"])
	return lines

static func finances(ledger,compact):
	var rows=[["Revenue",ledger.income,"total","money"]]
	rows.append_array(breakdown(ledger.revenue,compact))
	rows.append(["Expenses",ledger.spend,"warning","money"])
	rows.append_array(breakdown(ledger.expenses,compact))
	if ledger.finance.slice(0,Table.DAYS).any(func(n):return n!=0):
		rows.append(["Financing",ledger.finance,"total","money"])
	return rows

static func crops(days):
	var rows=[]
	for spec in [["Opening","opening","","stock"],["Harvested","picked","positive","gain"],
			["Inbound","partners","positive","gain"],["Local use","used","","loss"],
			["Spoiled","spoiled","","loss"],["Still to ship","shipped","","number"],
			["Shortfall","short","short","number"],["Closing","closing","cash","stock"],
			["After shares","paid","positive","money"]]:
		var values=[]
		for i in Table.DAYS: values.append(days[i][spec[1]])
		rows.append([spec[0],values,spec[2],spec[3]])
	return rows

static func shipments(panel,t):
	var cards=[]
	var sails=[0,0,0,0,0]
	var receipts=[0,0,0,0,0]
	# Use the very same loading, signability, calendar and net estimates as
	# the full contract cards. Each unsigned offer is a separate scenario.
	for row in panel.dashboard(panel.office.main.campaign,t):
		if not row.has("contract") or not row.get("days",false): continue
		cards.append(row)
		if row.active:
			for i in Table.DAYS:
				sails[i]+=row.ship[i]
				receipts[i]+=row.pay[i]
	return {"cards":cards,"sails":sails,"receipts":receipts}
