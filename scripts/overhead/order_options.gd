extends RefCounted
## Expanded orders only. All trial changes are isolated from the town, including
## the contract queue, the warehouse and market reservations.
const Supply=preload("res://scripts/overhead/supply_book.gd")
const Preview=preload("res://scripts/overhead/investment_preview.gd")
const Paper=preload("res://scripts/ui/paper.gd")

static func fits(sim,o,active,lots=[]):
	var tr=sim.trade
	var plan=tr.capacity_plan({} if active else o,tr.fleet(),[],0,[],lots)
	for line in plan.values():
		if line.left or line.reason!="": return false
	return true

static func cost_note(t,amount):
	return " • $%d beyond cash on hand"%(amount-t.money) if amount>t.money else (" • leaves less than payroll" if t.money-amount<t.wages_due() else "")

static func test(t,o,active,fit):
	var tr=t.trade
	var last=tr.last_sailing(o)
	var lines=[]
	if last<tr.next_sailing(): return ["The final departure has passed. Changes now cannot recover this order."]
	if o.id==-1 and "guards" in fit.reason: return ["The first export requires one farmer and two guards. Review their jobs in Hiring."]
	var level=int(tr.port(o.port).get("level",1))
	if not tr.charter() and tr.sales_level()<level: return ["This port requires a level %d salesperson. Current level %d."%[level,tr.sales_level()]]
	if not active and o.id!=-1 and not o.get("competitive",false):
		var lock=tr.sign_problem(o.id)
		if lock!="" and lock!=tr.berth_problem(o): return [lock]
	if tr.charter():
		var spaces=int(o.get("daily",o.crates))-t.storage_limit()
		if spaces>0: return ["Add %d storage spaces in Production. Loaded crates use the same space until the entire convoy departs."%spaces]
		if not t.Freight.dock_open(t): return ["Restore the dock before assigning another vessel."]
	var sim=Preview.snapshot(t)
	if o.get("competitive",false) and not active and sim.trade.contract(o.id).is_empty():
		sim.trade.offers.push_front(o.duplicate(true))
		var issue=sim.trade.sign_problem(o.id)
		if issue!="" and issue!=sim.trade.berth_problem(o): return [issue]
		if fit.reason=="": return ["The shipping forecast fits. The separate bidding rule above still applies."]
	if o.id==-1: sim.route_harvest(false)
	var fleet=sim.trade.fleet()
	var space=tr.MAX_BOATS-fleet.size()
	# Try one additional ship per class. Report a solution only if all deadlines fit.
	for kind in tr.CLASSES:
		var price=tr.boat_price(kind)
		if space<=0 or not price or (tr.charter() and tr.boat_problem(kind)!=""): continue
		fleet.append(kind)
		if fits(sim,o,active):
			var daily=sim.trade.daily_cost(tr.next_sailing())-tr.daily_cost(tr.next_sailing())
			lines.append("Add a %s now • $%d upfront + $%d/day%s. The fleet covers all signed loads and this order."%[kind,price,daily,cost_note(t,price)])
			fleet.pop_back()
			break
		fleet.pop_back()
	if not active and tr.berth_problem(o)!="":
		if not lines: lines.append("One more ship alone cannot clear all requirements. Check available slots, vessel class and booked departures in Manifest.")
		return lines
	if active and tr.loading!=o.id:
		sim.trade.set_loading(o.id)
		if fits(sim,o,true): lines.append("Load this order first. The other signed orders still fit.")
		sim.trade.loading=tr.loading
	if not t.auto_cart or t.replanting() or t.civic.get("routing","")!="export":
		Preview.Production.route(sim,"export")
		if fits(sim,o,active): lines.append("Exports first covers the orders. Shops get lower priority.")
		sim=Preview.snapshot(t)
	if t.civic.has("estate"):
		if fit.get("blocked",""): lines.append(fit.blocked)
		elif fit.get("short",0)>0: lines.append("Short %d crates. Buy crates in Operations → Production or check your storage."%fit.short)
		elif not lines and fit.reason: lines.append(fit.reason)
		return lines
	if t.field_farmers().is_empty():
		lines.append("No field farmer to haul new fruit. Check staffing before counting future harvests.")
		return lines
	var strain=o.get("strain","")
	if strain=="Gros Michel": strain=""
	if strain!="" and strain not in t.civic.get("varieties",[]): return lines+["Hale sells this variety after research."]
	var name="Gros Michel" if strain=="" else strain
	var gap=int(fit.get("short",fit.left))
	var deadline=last
	# Shared shortages only combine if the same fruit satisfies both buyers.
	var combined=sim.trade.capacity_plan({} if active else o)
	for signed in tr.open_contracts():
		if signed.id==o.id or combined[signed.id].left<=0: continue
		if not tr.matches({"strain":strain},signed):
			return lines+["The signed %s order also needs a different variety. Check its Details before combining loads."%signed.city]
		gap+=combined[signed.id].get("short",combined[signed.id].left)
		deadline=minf(deadline,tr.last_sailing(signed))
	if gap<=0: return lines+["Review the other signed orders and vessel assignments in Manifest."]
	if o.has("daily"):
		deadline=minf(deadline,(o.first_day+floori(float(o.crates-fit.left)/o.daily)-1)*1440.)
	var latest=deadline-tr.TO_PIER
	if latest<tr.now(): return lines+["There is less than one farm trip left before departure."]
	# Work backwards from loading in hourly steps. Test the whole shortfall
	# together, including reserves, freshness and boat capacity.
	var bought=false
	if gap<=t.storage_free():
		for lag in range(0,601,60):
			var at=maxf(tr.now(),latest-lag)
			if fits(sim,o,active,[{"at":at,"born":at,"n":gap,"strain":strain}]):
				var price=gap*t.crate_cost(strain)
				lines.append("Buy %d %s %s from Hale • $%d%s. Store fresh fruit by %s. Earlier purchases can age out."%[gap,name,"crate" if gap==1 else "crates",price,cost_note(t,price),Paper.when(at)])
				if gap==int(fit.left):
					lines.append("Est. payment less those crates • %s before labor, transport and shares."%Paper.dollars(Supply.gross(t,o)-price))
				bought=true
				break
			if at<=tr.now(): break
	if not bought and gap>t.storage_free(): lines.append("A single purchase of %d crates needs %d more free storage slots."%[gap,gap-t.storage_free()])
	var trees=[]
	var lead=1080. if t.learned(25) else 1440.
	if latest<tr.now()+lead:
		lines.append("A new tree would first be ready %s, too late for this load."%Paper.when(tr.now()+lead))
	elif sim.plot_owned:
		while sim.seed_room(strain):
			var index=sim.next_free_plot()
			if index<0: break
			var seed=sim._new_crate("hands",Vector2.ZERO,"you")
			seed.strain=strain
			if not sim.plant_carried(index,seed.id): break
			trees.append(sim.plots[index])
			if not fits(sim,o,active): continue
			# Conservative, checked in six-hour increments. No implied guarantee
			# that planting later will also work or that these are the only options.
			var delay=0.
			while delay+360.<=minf(4320.,latest-lead-tr.now()):
				for q in trees: q.due+=360.
				if not fits(sim,o,active): break
				delay+=360.
			var price=trees.size()*t.crate_cost(strain)
			var count=trees.size()
			lines.append("Plant %d %s %s by %s • %d extra seed %s ($%d at Hale)%s. Assumes current export stock stays intact."%[count,name,"tree" if count==1 else "trees",Paper.when(tr.now()+delay),count,"crate" if count==1 else "crates",price,cost_note(t,price)])
			break
	if not lines: lines.append("No single change tested covers every order. Check variety, reserves and vessel assignments.")
	return lines
