extends RefCounted
## Read the live estate book. Shared rates are labelled separately from
## the selected site's contribution. Loaded crates reserve storage until departure.
const C=preload("res://scripts/hq/catalog.gd")
const PRODUCTS={"lumber":"wood","mill":"wood","quarry":"stone","mine":"metal","foundry":"metal"}

static func destination(kind):
	match kind:
		"office":return "Ledger"
		"dock","shipyard":return "Shipping"
		"stable","garage","station":return "Logistics"
		"lab":return "Research"
		"stand","rum","restaurant":return "Settlement"
	if kind in PRODUCTS:return "Settlement"
	if kind in C.GROUPS.Production:return "Production"
	return ""

# Walking up to a site is a shortcut to its management controls. I and
# overhead clicks still inspect the individual lot, including its stock.
static func menu(b):
	if b.hp<=0:return {"title":"Repairs","page":"Works"}
	if b.progress<1.:return {"title":"Work queue","page":"Works"}
	match b.kind:
		"farm","nursery":return {"title":"Plant trees","page":"Production","section":"farm"}
		"packing":return {"title":"Packing house","page":"Production","section":"packing"}
		"small_warehouse","warehouse","depot","cold":return {"title":"Warehouse","page":"Production","section":"small_warehouse"}
		"shipyard":return {"title":"Fleet & chart","page":"Fleet"}
		"scout","embassy":return {"title":"Villages","page":"Villages"}
		"generator","radio":return {"title":"Recruiting","page":"Recruiting"}
		"school":return {"title":"Hiring","page":"Hiring"}
	var page=destination(b.kind)
	if b.kind in C.GROUPS.Village:page="Settlement"
	if b.kind in C.GROUPS.Defense:page="Defense"
	var titles={"Ledger":"Company ledger","Production":"Operations","Settlement":"Village needs","Logistics":"Vehicles","Research":"Research lab"}
	return {"title":titles.get(page,page),"page":page}

static func draw(g,ui,b):
	var page=destination(b.kind)
	var plan=C.ITEMS[b.kind]
	var condition=b.repair.hp if b.has("repair") else b.hp
	ui.coach.explain(g,ui,page)
	ui.heading("%s   •   #%d"%[plan.title,b.id])
	ui.row("Condition   %d%%"%condition,plan.benefit)
	var next=""
	if b.hp<=0:
		ui.text("Out of service. Choose Repairs to restore it.")
		next="Works"
	elif b.progress<1.:
		ui.row("Repair" if b.has("repair") else "Construction",g.build.site_time_left(b))
		if not g.workers("builder"):
			ui.text("Assign a builder to resume work.")
			next="Hiring"
		else:
			ui.text("Out of service until the builders finish.")
			next="Works"
	else:
		g.economy.recompute()
		if b.kind=="office":g.office.display(g,ui)
		else:next=details(g,ui,b,page)
	if b.kind in g.economy.STORE_CAPACITY and b.hp>0 and b.progress>=1. and g.economy.stockroom()==0:
		g.economy.view.storage_actions(g.economy,ui)
		ui.action("Open "+{"Production":"Operations","Logistics":"Vehicles"}.get(page,page),g.show_page.bind(page))
		next=""
	else:ui.primary("Open "+{"Production":"Operations","Logistics":"Vehicles"}.get(page,page),g.show_page.bind(page))
	var options=[]
	if next and next not in [page,"Works"]:options.append(["Materials" if next=="Market" else {"Production":"Operations","Logistics":"Vehicles"}.get(next,next),g.show_page.bind(next)])
	if b.kind=="dock" and next!="Market":options.append(["Materials",g.show_page.bind("Market")])
	options.append(["Repairs",g.show_page.bind("Works"),false,"Repairs and property",next=="Works"])
	if options.size()<3:options.append(["Close",g.close_page])
	ui.buttons(options)

static func details(g,ui,b,page):
	var sim=g.economy
	var e=sim.e
	var r=sim.insights
	var stored=sim.stored(e)
	if b.kind in PRODUCTS:
		var item=PRODUCTS[b.kind]
		var rate=g.town.trade_totals[item]
		ui.row(item.capitalize()+" on hand","%d   •   estate +%.1f/week"%[g.s[item],rate])
		if not g.power("builder"):
			ui.text("Assign a builder to produce materials.")
			return "Hiring"
		if not rate:
			ui.text("Build a lumber camp to supply the mill." if item=="wood" else "Build an iron mine to feed the foundry.")
			return "Build"
		ui.text("Material yields depend on the facilities, regardless of builder level.")
		return "Hiring"
	if page=="Research":
		ui.row(g.town.desk.target if g.town.desk.target else "No project",g.town.research_eta())
		if not g.power("botanist"):
			ui.text("Assign a botanist to research fruit.")
			return "Hiring"
		ui.text("All botanists share one project. Choose a variety in Research.")
		return ""
	if page=="Settlement":
		var sales=g.town.shop_plan().filter(func(sale):return sale.kind==b.kind)
		ui.row("Stored","%d crates"%stored)
		if not g.town.desk.shops:ui.text("Local sales are off. Enable them in Settlement.")
		elif not sales:
			ui.text("In Hiring, click a salesperson’s name to choose this shop.")
			return "Hiring"
		else:
			var total=0
			for sale in sales:total+=sale.income
			ui.row("At current stock","$%.2f across %d staffed at week’s end"%[total,sales[0].staff])
			if not total:ui.text("No crates left for these shops.")
		return ""
	if b.kind=="farm":
		var fruit=b.get("strain","Gros Michel")
		var connected=g.sites("packing").any(func(pack):return is_finite(sim.road.segment(g.pos(b),g.pos(pack))[0]))
		var rate=r.rate*10./maxi(1,r.reachable) if connected else 0.
		ui.row(fruit,"%.1f crates/week before storage"%rate)
		ui.row("Variety in shared stock","%d crates"%sim.stock(e,fruit))
		if not connected:
			ui.text("No route to packing. Add a packing house on this bank or build a bridge.")
			return "Build"
	elif b.kind in sim.STORE_CAPACITY:
		# Use the same allocation order as the visible warehouse stacks.
		var left=stored
		for store in g.s.buildings:
			if store.id==b.id:break
			if store.hp>0. and store.progress>=1.:left=maxi(0,left-sim.STORE_CAPACITY.get(store.kind,0))
		var capacity=sim.STORE_CAPACITY[b.kind]
		sim.view.gauge(ui,"Stored here",mini(left,capacity),capacity,"%d / %d crates"%[mini(left,capacity),capacity],left>=capacity)
		ui.row("Estate storage","%d / %d"%[sim.stock(e),sim.road.storage])
		if sim.staged(e):ui.row("Reserved for loading","%d crates"%sim.staged(e))
		ui.action("Open 1 crate   •   +%d bananas"%g.crates.rounds(g),g.combat.equip.bind("ammo"),stored<=0,"Bananas are shared between healing and weapons.")
	elif page=="Production":
		if b.kind=="packing":ui.row("Packing capacity","%d crates/week across estate"%floori(r.pack))
		ui.row("Estate harvest","%d picked this week   •   %d stored"%[e.today.picked,stored])
	elif page=="Logistics":
		var staffed=0
		var home=0
		for i in g.s.vehicles.size():
			if g.s.vehicles[i].partner>=0:continue
			home+=1
			if sim.route_data[i].driver>=0:staffed+=1
		ui.row("Home route","%d / %d vehicles staffed"%[staffed,home])
		ui.row("Dock deliveries","%d this week   •   %d crates/week capacity"%[e.today.get("hauled",0),floori(r.haul)])
	elif page=="Shipping":
		ui.row("At dock","%d crates   •   %d shipped this week"%[sim.staged(e),e.today.sent])
		ui.row("Planned shipments","%d / %d   •   %d crates to load"%[sim.planned(e).size(),sim.slots(),r.demand])
	return flow_status(g,ui,page)

static func flow_status(g,ui,page):
	var sim=g.economy
	var e=sim.e
	if e.get("arrears",0):
		ui.text("Shipments paused for $%d overdue fleet costs."%e.arrears)
		return "Shipping"
	if page=="Production":
		if not sim.road.pack:
			ui.text("Build or repair a packing house to prepare fruit.")
			return "Build"
		if not g.power("farmer"):
			ui.text("Assign a farmer to pick fruit.")
			return "Hiring"
		if not sim.road.storage:
			ui.text("Build or repair a warehouse to store fruit.")
			return "Build"
		if sim.stockroom()==0:
			ui.text("Storage full. Ship crates or sell surplus to Hale.")
			return "Market"
	if not e.signed and (page!="Logistics" or sim.insights.haul or g.s.get("trade_intro","") in ["shipping","contracts"]):
		ui.text("No signed orders. Choose a buyer in Shipping.")
		return "Shipping"
	if not sim.insights.haul:
		if not g.s.vehicles:
			ui.text("No dock vehicle. Buy a cart in Operations → Vehicles.")
			return "Logistics"
		if not g.power("farmer"):
			ui.text("Assign a farmer to drive a dock vehicle.")
			return "Hiring"
		ui.text("No staffed home route. Check drivers, destinations and road connections.")
		return "Logistics"
	ui.text(sim.insights.hint)
	return ""
