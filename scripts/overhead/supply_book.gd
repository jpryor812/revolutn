extends RefCounted
## Shared operations and shipping view. All projections are disposable.
const Production=preload("res://scripts/overhead/production.gd")
const Freight=preload("res://scripts/town/freight.gd")
const Auction=preload("res://scripts/town/auction_house.gd")
const ROWS=[
	["Opening inventory","opening"],["Picked and packed","picked"],
	["Partners and purchases","partners"],["Local sales and use","used"],
	["Spoiled","spoiled"],["To be shipped","shipped"],
	["Exports if bids win","bids"],["Closing inventory","closing"],
	["Paid after shares","paid"]]

static func throughput(t):
	var tr=t.trade
	var base=t.field_farmers().size()*65+15*t.farmer_levels(true)
	var crews=0
	var cart_space=0
	for r in Freight.staffed_routes(t):
		if not Freight.domestic(r): continue
		var duration=Freight.cycle(t,r)
		if duration<=0. or is_inf(duration): continue
		crews+=1
		cart_space+=Freight.capacity(r)*floori(1440./duration)
	var holds=0
	for i in tr.boats():
		if tr.in_service(i,tr.now()) and not tr.afloat(i,tr.now()): holds+=tr.hold_size(tr.fleet()[i])
	if not Freight.dock_open(t): holds=0
	return {"base":base,"haul":cart_space,"crews":crews,"vessels":holds}

static func capacity(panel):
	var t=panel.office.town
	var tr=t.trade
	var distance=t.farm_distance()
	var r=throughput(t)
	var base=r.base
	var crews=r.crews
	var cart_space=r.haul
	var holds=r.vessels
	var haul="%d / day"%cart_space if crews else "No driver"
	if not Freight.dock_open(t): haul="Dock closed"
	return [
		{"band":"Farm to harbor   /   Day %d   •   %d trees"%[t.day,t.plants().size()]},
		Production.table(["Stage","Capacity","In use or available"],[
			["Base crop","%d / day"%(4*t.plants().size()*t.yield_size()),"6h per cycle • before farmer bonuses"],
			["With farmers","%.1f / day"%t.daily_potential(),"%s cycle • %d levels"%[t.span(t.grow_minutes()),t.farmer_levels()]],
			["Next 24 hours","%d potential"%t.forecast(),"%d picked today"%int(t.civic.get("harvest_today",0))],
			["Field crew","%d / day"%base,"%d after %.0f m travel"%[t.farmer_capacity(),distance]],
			["Packing floor","%d / day"%t.packing_capacity(),"%d left today"%maxi(0,t.packing_capacity()-int(t.civic.get("harvest_today",0)))],
			["Warehouse","%d spaces"%t.storage_limit(),"%d in use   •   %d free"%[t.storage_used(),t.storage_free()]],
			["Stock now","%d in store"%t.count("store"),"%d on vehicles • %d at dock"%[t.count("rig")+t.count("cart"),t.count("ship")]],
			["Dock route",haul,"%d drivers   •   %d at pier"%[crews,t.count("ship")]],
			["Docked holds","%d spaces"%holds,"%d of %d planned   •   %d queued"%[tr.planned().size(),tr.slots(),tr.waiting().size()]]
		],{"Capacity":"Daily rates assume uninterrupted work. A staged crate still occupies its warehouse space."}),
		{"buttons":[Production.action("Farm crew",panel.office.main.campaign.open_tab.bind("Hiring")),Production.action("Storage & trees",panel.office.main.campaign.open_tab.bind("Production")),Production.action("Vehicles & drivers",panel.office.main.campaign.open_tab.bind("Logistics")),Production.action("Fleet",panel.office.main.campaign.open_tab.bind("Fleet"))]}]

static func forecast(panel):
	var t=panel.office.town
	var pending=Auction.pending(t)
	var offset=panel.outlook_start
	var include_bids=panel.include_bids and not pending.is_empty()
	var projection=t.trade.project(offset+6,pending if include_bids else [])
	var controls=[]
	if pending:
		controls.append(Production.action("Signed only",panel.change_projection.bind(false,offset),not include_bids))
		controls.append(Production.action("If all my bids win",panel.change_projection.bind(true,offset),include_bids))
	if offset: controls.append(Production.action("‹ Earlier",panel.change_projection.bind(include_bids,offset-6)))
	if offset<24: controls.append(Production.action("Later ›",panel.change_projection.bind(include_bids,offset+6)))
	var header=["Crates"]
	var lines=[]
	for spec in ROWS: lines.append([spec[0]])
	for i in range(offset,offset+6):
		var day=projection.daily[i]
		header.append("Day %d"%(t.day+i))
		for j in ROWS.size():
			var key=ROWS[j][1]
			var value=int(day[key])
			var amount="$%d"%value if key=="paid" else str(value)
			if key=="shipped" and day.short>0: amount+=" (%d)"%day.short
			if key in ["used","spoiled"] and value>0: amount="−"+amount
			lines[j].append(amount)
	return [{"band":"Inventory forecast   /   "+("All pending wins" if include_bids else "Signed orders")},
		{"buttons":controls},Production.table(header,lines),
		{"say":"Today begins at the current stock count. Parentheses show unmet crates at the last safe sailing. Estimates assume current staffing and uninterrupted routes.","size":12}]

static func manifest(t):
	var tr=t.trade
	var rows=[{"band":"Departures   /   %d of %d planned   •   %d waiting"%[tr.planned().size(),tr.slots(),tr.waiting().size()]}]
	var plan=tr.project().plan
	for o in tr.planned()+tr.waiting():
		var fit=plan[o.id]
		var queued=o in tr.waiting()
		var action=Production.action("Load first",tr.set_loading.bind(o.id),tr.loading==o.id,queued)
		var status="Waiting for a slot" if queued else "%d crates"%o.crates
		rows.append(Production.section("#%d   %s"%[o.id,o.city],status,action))
		rows.append({"say":fit.reason if fit.reason else tr.terms(o,fit),"size":13})
	rows.append({"band":"Fleet   /   $%d daily upkeep"%tr.daily_cost(tr.now())})
	var boats=[]
	for i in tr.boats():
		var kind=tr.fleet()[i]
		var voyages=tr.voyages.filter(func(v):return v.hull==i)
		var v=voyages[0] if voyages else {}
		var stage=v.city if v else "Docked" if tr.in_service(i,tr.now()) else "Laid up"
		boats.append(["#%d   %s"%[i+1,kind.capitalize()],stage,"%d / %d"%[v.get("good",0),tr.hold_size(kind)],Production.exact(v.arrive) if v else "—"])
	rows.append(Production.table(["Ship","Position","Load","Return"],boats))
	for v in tr.receipts: rows.append({"line":"%s   /   %d by rail"%[v.city,v.good],"value":Production.exact(v.arrive)})
	if not tr.open_contracts(): rows.append({"say":"No cargo committed. Open Shipping for private offers or Competitive bids for public buyers."})
	return rows
