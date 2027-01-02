extends RefCounted
## Replay today's plan on a detached copy. Auctions, hypothetical purchases,
## future attacks and secret weather rolls never enter the signed forecast.
const PanelBook=preload("res://scripts/overhead/business_panel.gd")
var missing={}
var finances={}
var inventory=[]
var sim

func project(game,company):
	sim=game.get_script().new()
	var f=company.duplicate(true)
	sim.firms=[f]
	sim.day=game.day
	sim.minute=game.minute if game.turns.phase=="Planning" else 1440.
	sim.now=(sim.day-1)*1440.+sim.minute
	sim.land=sim.module("land")
	sim.economy=sim.module("economy")
	sim.market=sim.module("market")
	sim.outreach=sim.module("outreach")
	sim.market.data.sellers={}
	for o in f.orders:
		o.delay=false
		sim.market.data.sellers[o.city]=3
	var days=[]
	for i in PanelBook.DAYS_SHOWN:
		days.append(_day(f))
	var series=func(key):return days.map(func(report):return report[key])
	finances={"today":game.day,"income":series.call("income"),"spend":series.call("spend"),"profit":series.call("profit"),"cash":series.call("cash"),
		"revenue":[["Signed exports",series.call("sales")],["Local sales",series.call("shops")],["Already received",series.call("other")]],
		"expenses":[["Wages",series.call("pay")],["Purchases and fees",series.call("cost")]],"goods":assets(game,company)}
	var green=Color("105247")
	var red=Color("a23222")
	inventory=[["Opening inventory",series.call("open"),Color("302419")],["Harvest",series.call("grown"),green],
		["Partner deliveries",series.call("partners"),green],["Local sales and use",series.call("used"),red],["Spoiled",series.call("spoiled"),red],
		["Shipped",series.call("sailed"),Color("302419")],["Orders short",series.call("short"),red],
		["Closing inventory",series.call("close"),green],["At dock at close",series.call("pier"),green],["Est. receipts",series.call("receipts"),green]]
	sim.panorama.free()
	sim.free()

func assets(game,f):
	var sea=0
	for order in f.orders:
		if order.state=="sailing": sea+=order.crates
	var crates=f.crates+f.dock_crates+sea
	var ships=0
	for ship in f.ships: ships+=game.market.ships[ship.kind].price
	var goods=[["Fruit incl. cargo",crates,5*crates],["Carts",f.cart,100*f.cart],["Fleet",f.ships.size(),ships]]
	goods.append(["Land and buildings",f.buildings.size(),game.value(f)-f.cash-5*crates-100*f.cart-ships+f.back_pay])
	if f.back_pay: goods.append(["Wages due","",-f.back_pay])
	return goods

func _day(f):
	var eco=sim.economy
	var d={"open":f.crates+f.dock_crates,"short":0,"sales":0,"pay":0,"shops":0}
	var prior=f.stats.shipped
	var harvested=f.today_grown
	var remaining=1440-floori(sim.minute)
	var staffed=not eco.haul_problem(f)
	var trees=f.buildings.filter(func(b):return b.key=="dirt" and b.planted and b.hp>0)
	while remaining>0:
		# Jump across idle minutes only. At harvest, cart loading and ship
		# departures keep the simulation's ordinary order of operations.
		var dt=remaining
		var free=eco.capacity(f)-f.crates-f.dock_crates
		for b in trees:
			if not b.ripe: dt=mini(dt,maxi(1,ceili((eco.PERIOD-b.grow)*b.max_hp/b.hp)))
			elif free>0: dt=1
		if staffed and (f.crates or f.cart_progress): dt=1
		if f.dock_crates and f.orders.any(func(o):return o.state=="signed" and o.sail==sim.day and f.dock_crates>=o.crates and sim.market._berth(f,o)[0]>=0): dt=1
		remaining-=dt
		sim.minute+=dt
		sim.now+=dt
		eco.harvest(f,dt)
		if staffed: eco.haul(f,1.)
		sim.market._dispatch(f)
	d.grown=f.today_grown-harvested
	d.sailed=f.stats.shipped-prior
	for o in f.orders.duplicate():
		if o.state=="signed" and o.sail<=sim.day:
			var short=maxi(0,o.crates-f.dock_crates)
			missing[o.id]=short
			d.short+=o.crates if not short else short
			sim.market._finish(f,o)
		elif o.state=="sailing" and o.due<=sim.day:
			sim.market._finish(f,o)
			d.sales+=o.paid
	var before=f.crates+f.dock_crates
	eco.midnight(f)
	d.used=f.crates+f.dock_crates+f.spoiled-before
	d.spoiled=-f.spoiled
	before=f.crates+f.dock_crates
	sim.outreach.midnight(f)
	d.close=f.crates+f.dock_crates
	d.pier=f.dock_crates
	d.partners=d.close-before
	d.receipts="$%d"%d.sales if d.sales else "—"
	d.short="(%d)"%d.short if d.short else "—"
	var posted=f.get("accounts",{}).get(sim.day,[0,0])
	d.income=posted[0]
	d.spend=-posted[1]
	for amount in f.shop_income.values(): d.shops+=amount
	for event in sim.events:
		if event.day==sim.day and event.reason=="Payroll": d.pay-=event.amount
	d.other=d.income-d.sales-d.shops
	d.cost=d.spend-d.pay
	d.cash=f.cash
	d.profit=d.income-d.spend
	sim.day+=1
	sim.minute=0.
	return d

func render(parent,game,f,crates):
	# Use the same journal grids, type and color rules as the estate campaign.
	var original=PanelBook.new()
	original.office={"town":{"money":f.cash}}
	original.estate_journal=true
	original.body.add_theme_constant_override("separation",8)
	if crates:
		original.expected_crates(game.day,"Now    •    %d warehouse    •    %d in transit    •    %d docked    •    %d storage limit"%[f.crates-f.cart_load,f.cart_load,f.dock_crates,game.economy.capacity(f)],
			"From now through close. Dock and cart stock share warehouse space. Parentheses show missing crates.",
			"Signed orders only    •    Midpoint prices    •    No new delays or raid losses",inventory)
	else:
		original.ledger_table(finances)
	parent.add_child(original.body)
	original.navigation.free()
	original.scroll.free()
	original.free()
