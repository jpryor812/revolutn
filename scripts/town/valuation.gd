extends RefCounted
## Same valuation formula for all four companies. Only closed days enter the multiplier.
const Finance=preload("res://scripts/estate/finance.gd")
const GATE=1000000
const STAKE=100000
const OPERATING=["sales","fleet_cost","wages","dividends","suckers","materials","mishap","tolls"]
static func report(r,i):
	var g=r.g
	var t=g.t
	var f=g.s.firms[i]
	var history={}
	var assets=0
	var cash=0
	var reserved=0
	if i==0:
		reserved=t.bill()+int(t.civic.get("fleet_due",0))+int(t.civic.get("loan_due",0))
		cash=t.money-reserved
		assets=t.trade.fleet_value()
		var equipment={}
		for upgrade in t.trade.upgrades():
			if t.trade.owned.has(upgrade.id): equipment[upgrade.name]=true
		for line in t.ledger:
			if line.kind=="plot": assets-=line.amount
			# Legacy purchases used the materials category. Only count an
			# upgrade with a paid receipt and the corresponding active perk.
			if line.kind in ["materials","plan"] and equipment.has(line.label):
				assets-=line.amount
				equipment.erase(line.label)
				continue
			if line.label=="Founder loan repayment": continue
			if line.kind not in OPERATING: continue
			var key=str(int(line.day))
			history[key]=int(history.get(key,0))+int(line.amount)
		for node in g.co.main.build_grid.all_pieces():
			if node.player_built and node.health>0: assets+=int(node.get_meta("receipt",{}).get("cash",0))
		for rig in t.civic.get("routes",{}).values(): assets+=int(rig.paid)
		for site in t.civic.get("estates",{}).values():
			if not site.get("inactive",false): assets+=int(site.get("capital",0))+int(site.get("road_cost",0))
		for net in ["track","us_links"]:
			for link in t.civic.get(net,{}).values():
				if link.owner==0: assets+=int(link.cost)
	else:
		# As with Town.bill(), keep the current day's unpaid wages out of
		# free cash. Once close posts the debit, do not reserve it again.
		if f.get("business_day",-1)>f.get("closed_day",-1):
			reserved=int(f.get("payroll",0))+int(f.get("special_pay",0))
		elif not t.civic.get("charter",false): reserved=g.upkeep(i)
		cash=f.cash-reserved
		assets=f.get("assets",0)
		history=f.get("history",{})
	# Both victory thresholds use money free of unpaid installments.
	var debt=Finance.liability(t,i)
	cash-=debt
	reserved+=debt
	var total=0
	var best=0
	var trailing=0
	var periods=mini(5,maxi(0,r.day-1))
	for key in history:
		var n=int(history[key])
		total+=n
		if int(key)>=r.day: continue
		best=maxi(best,n)
		if int(key)>=r.day-periods: trailing+=n
	var avg=float(trailing)/maxi(periods,1)
	return {"cash":cash,"assets":assets,"average":avg,"profit":total,"best":best,"value":cash+assets+roundi(75*avg),"reserved":reserved,"debt":debt}
