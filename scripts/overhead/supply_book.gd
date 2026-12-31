extends RefCounted
const DAYS=7
const Exchange=preload("res://scripts/estate/exchange.gd")
## Shared operations and shipping view. All projections are disposable.
const Production=preload("res://scripts/overhead/production.gd")
const Freight=preload("res://scripts/town/freight.gd")
const Auction=preload("res://scripts/town/auction_house.gd")
const ROWS=[
	["Opening inventory","opening"],["Picked and packed","picked"],
	["Partners and purchases","partners"],["Local sales and use","used"],
	["Spoiled","spoiled"],["To be shipped","shipped"],
	["Exports if bids win","bids"],["Closing inventory","closing"],
	["Est. after shares","paid"]]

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
	var projection=t.trade.project(offset+DAYS,pending if include_bids else [])
	var controls=[]
	if pending:
		controls.append(Production.action("Signed only",panel.change_projection.bind(false,offset),not include_bids))
		controls.append(Production.action("If all my bids win",panel.change_projection.bind(true,offset),include_bids))
	if offset: controls.append(Production.action("‹ Earlier",panel.change_projection.bind(include_bids,offset-DAYS)))
	if offset<4*DAYS: controls.append(Production.action("Later ›",panel.change_projection.bind(include_bids,offset+DAYS)))
	var header=["Crates"]
	var lines=[]
	for spec in ROWS: lines.append([spec[0]])
	for i in range(offset,offset+DAYS):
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

# A forecast is always disposable. The quoted band stays on the order
# until the exchange records the actual price on the day of settlement.
static func gross(t,o) -> int:
	if not Exchange.ranged(o): return t.trade.total(o)
	return roundi(int(o.crates)*int(o.get("settled_cents",Exchange.expected(t,o)))/100.)

static func quoted(o) -> bool:
	return Exchange.ranged(o) or o.get("emergency",false)

static func terms(o) -> String:
	return "%s Day %d   •   Payment Day %d"%["Sailed" if o.has("departure") else "Sail",Exchange.departure(o),Exchange.payday(o)]

static func calendar(t,o,plan,title="") -> Dictionary:
	var ship=[]
	var pay=[]
	ship.resize(DAYS)
	pay.resize(DAYS)
	ship.fill(0)
	pay.fill(0)
	for sail in plan.get("ships",{}):
		var k=floori(float(sail)/1440.)+1-t.day
		if k>=0 and k<DAYS: ship[k]+=int(plan.ships[sail])
	if o.has("departure") and floori(float(o.departure)/1440.)+1==t.day and ship[0]==0:
		ship[0]=int(o.get("shipped",o.crates))
	var good=plan.reason==""
	var market=quoted(o)
	if good and plan.eta>0:
		var k=Exchange.payday(o)-t.day if market else floori(float(plan.eta)/1440.)+1-t.day
		if k>=0 and k<DAYS: pay[k]+=gross(t,o)-int(o.get("paid",0))
		if market:
			ship.fill(0)
			var departure=Exchange.departure(o)-t.day
			if departure>=0 and departure<DAYS: ship[departure]=int(o.get("shipped",o.crates))
	return {"days":true,"title":title,"sub":plan.reason,"ship":ship,"pay":pay,"good":good,
		"estimate":Exchange.ranged(o),"news":Exchange.tip(t,o) if market else ""}

static func closed_day(o) -> int:
	return Exchange.departure(o) if o.get("why","")=="missed sailing" else Exchange.payday(o)

static func recent(t) -> Array:
	var orders=t.trade.contracts.filter(func(o):return o.get("state","") in ["done","failed"] and quoted(o))
	if orders.is_empty(): return []
	orders.sort_custom(func(a,b):return closed_day(a)>closed_day(b))
	var rows=[{"band":"Recent settlements   /   Gross receipts"}]
	for o in orders.slice(0,5):
		var amount="Failed   •   $%d received   •   $%d penalty"%[o.get("paid",0),o.get("penalty",0)]
		if o.state=="done":
			amount="$%.2f / crate   •   $%d paid"%[.01*int(o.get("settled_cents",o.price_cents)),o.paid]
		var news=Exchange.tip(t,o) if o.state=="done" else "Order failed   •   "+o.get("why","No delivery").capitalize()
		if o.state!="done":
			var story=Exchange.Events.news(t,o.port)
			if story: news+="\n"+story
		rows.append({"line":"#%d   %s   •   Day %d"%[o.id,o.city,closed_day(o)],"value":amount,
			"news":news,"color":Color("175446") if o.state=="done" else Color("9c3022")})
		rows.append({"say":"%d crates   •   %s   •   %s"%[o.crates,("FIXED " if o.get("emergency",false) else "")+Exchange.caption(o),o.buyer],"size":12})
	return rows

static func manifest(t):
	var tr=t.trade
	var rows=[{"band":"Departures   /   %d of %d planned   •   %d waiting"%[tr.planned().size(),tr.slots(),tr.waiting().size()]}]
	var plan=tr.project(DAYS).plan
	for o in tr.open_contracts():
		var fit=plan[o.id]
		var queued=o in tr.waiting()
		var status_label="At sea" if o.has("departure") else "Load first"
		if quoted(o) and Production.pending(tr,o.id): status_label="Awaiting payment"
		var action=Production.action(status_label,tr.set_loading.bind(o.id),tr.loading==o.id,queued or o.has("departure"))
		var status="Waiting for a slot" if queued else "%d crates"%o.crates
		rows.append(Production.section("#%d   %s"%[o.id,o.city],status,action))
		var title=tr.terms(o,fit)
		if quoted(o): title=("FIXED " if o.get("emergency",false) else "")+Exchange.caption(o)+" / crate   •   "+terms(o)
		rows.append(calendar(t,o,fit,title))
	rows.append({"band":"Fleet   /   $%d daily upkeep"%tr.daily_cost(tr.now())})
	var boats=[]
	for i in tr.boats():
		var kind=tr.fleet()[i]
		var voyages=tr.voyages.filter(func(v):return v.hull==i)
		var v=voyages[0] if voyages else {}
		var stage=v.city if v else "Docked" if tr.in_service(i,tr.now()) else "Laid up"
		boats.append(["#%d   %s"%[i+1,kind.capitalize()],stage,"%d / %d"%[v.get("good",0),tr.hold_size(kind)],tr.sailing_date(v.arrive) if v else "—"])
	rows.append(Production.table(["Ship","Position","Load","Return"],boats))
	for v in tr.receipts:
		var o=tr.contract(v.contract)
		var label="by rail" if o.has("inland") else "awaiting payment"
		rows.append({"line":"%s   /   %d %s"%[v.city,v.good,label],"value":tr.sailing_date(v.arrive)})
	if not tr.open_contracts(): rows.append({"say":"No cargo committed. Open Shipping for private offers or Competitive bids for public buyers."})
	return rows
