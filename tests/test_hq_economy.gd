extends SceneTree
const Economy=preload("res://scripts/hq/economy.gd")
var fails=0
class Fixture:
	extends Node3D
	var mission=""
	var page=""
	var build=preload("res://scripts/hq/build.gd").new()
	func show_page(_p):pass
	func ground(p):return Vector3(p.x,0,p.y)
	var s={"wood":120,"metal":0,"stone":60,"buildings":[],"cleared":{},"vehicles":[],"villages":[],"bonus":1.,"cash":8000,"sales":0,"orders":0,"revenue":0,"expenses":0,"varieties":["Gros Michel"],"level":1}
	var land
	var office=0
	var town
	var economy

	var time=6.
	var carry=0.
	var river=false
	var decision=[]
	func pause_event(_title,_body,actions):decision=actions
	func zone(p):return "water" if river and absf(p.x-38.)<3. else "plain"
	func pos(b):return Vector2(b.x,b.z)
	func sites(key):return s.buildings.filter(func(b):return b.kind==key)
	func workers(job):
		var list=[]
		if job=="salesperson" and office:return [{"level":mini(office,9)},{"level":office-9}]
		if job=="farmer":
			for i in 3:list.append({"id":i,"skills":{"farmer":2},"level":2})
		return list
	func power(role):return office if role=="salesperson" else workers(role).size()*2
	func pay(n):
		if s.cash<n:return false
		s.cash-=n
		s.expenses+=n
		return true
	func reward(_k,n):
		s.cash+=n
		s.revenue+=n
	func note(_m):pass
	func earn(_n):pass
	func now():return time
	func add(kind,x,z):s.buildings.append({"kind":kind,"x":x,"z":z,"progress":1.,"hp":100.})
	func init():
		land=self
		add_child(build)
		# Fixtures skip setup, so parent the preallocated controls for teardown.
		build.add_child(build.outline)
		build.g=self
		build.set_process(false)
		town=preload("res://scripts/hq/citizens.gd").new()
		add_child(town)
		town.g=self
		town.desk={"sales_staff":[],"staff_hours":0.}
		for i in 4:
			add("farm",-46,i*10.)
			s.buildings.back().first_bloom=time+1.
		add("packing",-20,0)
		add("warehouse",-20,28)
		add("dock",-20,72)
		add("stable",23,2)

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:fails+=1

func run():
	var g=Fixture.new()
	g.init()
	root.add_child(g)
	var sim=Economy.new()
	sim.setup(g)
	check(g.s.vehicles.is_empty() and sim.insights.haul==0,"No free cart")
	var trial=sim.quote(sim.e.offers[0])
	check(trial.landed==0 and not trial.cart,"Harvest alone cannot ship")
	check(sim.project()[0].picked>0,"Farmers pack the warehouse while awaiting a cart")
	check(sim.insights.base==285 and sim.insights.farm<sim.insights.base and sim.insights.rate==160,"Picking, walking and packing use separate capacity figures")
	g.s.trade_intro="shipping"
	sim.sign(sim.e.offers[0].id)
	check(g.s.trade_intro=="cart","First signature leads to transport")
	sim.e.signed.clear()
	sim.offers()
	sim.buy_rig("small")
	check(g.s.trade_intro=="cart_bought","Buying the cart advances guidance")
	var panel=load("res://scripts/hq/journal.gd").new()
	panel.sidebar=load("res://scripts/hq/estate_journal.gd").new()
	panel.add_child(panel.sidebar)
	g.economy=sim
	panel.sidebar.game=g
	panel.body=panel.sidebar.body
	for control in [panel.sidebar.navigation,panel.sidebar.scroll,panel.body,panel.landing_date,panel.raid_timer,panel.header,panel.footer,panel.clock,panel.stats,panel.conditions,panel.banner,panel.alert,panel.pop,panel.dialog]:panel.add_child(control)
	for page in ["Production","Shipping","Fleet"]:
		g.page=page
		sim.panel(panel,page)
	check(panel.body.get_child_count()>30,"Journal builds all three economy pages")
	panel.free()
	sim.frame(.03)
	check(sim.visuals.carts.size()==1 and sim.visuals.ships.size()==1,"Freight models appear at home")
	var old_rate=sim.insights.haul
	for i in 19:g.add("paved",-20,i*4)
	sim.recompute()
	check(sim.insights.haul>old_rate,"Paved road increases physical throughput")
	check(sim.insights.trees==40 and sim.insights.possible==160,"Four starting blocks")
	var before_schedule=JSON.stringify(g.s)
	sim.inspect(sim.e.offers[0])
	check(sim.preview.landed==50 and before_schedule==JSON.stringify(g.s),"Contract preview leaves inventory, orders and fleet untouched")
	sim.sign(sim.e.offers[0].id)
	var before=JSON.stringify(g.s)
	var forecast=sim.project()
	check(JSON.stringify(g.s)==before,"Forecast leaves the live economy untouched")
	for i in 71:
		g.time+=.25
		sim.tick(.25)
	check(sim.e.today==forecast[0],"Actual harvest and sailing equal tonight’s forecast")
	var cart=g.s.vehicles[0]
	var parked=cart.travel
	var last_batch=sim.e.id
	check(cart.moved_today==sim.e.today.hauled and cart.spaces_today>=cart.moved_today,"Cart loads reconcile to the dock ledger and exclude unused space on today's trips")
	check(sim.e.shipped==50 and g.s.sales==0,"Continuous sailing before sale")
	g.time+=.25
	sim.tick(.25)
	check(cart.moved_today==0 and cart.spaces_today<=16 and sim.e.today.hauled==0,"Midnight restarts the vehicle and freight totals together")
	check(sim.e.id>last_batch and cart.travel==parked,"Offers refresh at the weekly boundary and the empty cart stays parked")
	g.s=JSON.parse_string(JSON.stringify(g.s))
	sim.restore()
	for i in 100:
		g.time+=.25
		sim.tick(.25)
		if g.time==29.75:check(sim.e.id>last_batch,"New offers remain available")
		if g.time==30.:check(sim.e.id>last_batch and sim.e.offers_day==1,"New weekly offers")
	check(g.s.sales==313 and g.s.orders==1,"Paid once on arrival across a reload")
	check(sim.consume_crates(10000)<=500 and sim.stock(sim.e)==0,"Theft cannot exceed storage")
	g.s.villages.append({"partner":true,"name":"Test","distance":200,"stock":100})
	sim.buy_rig("small")
	sim.route(1,0)
	for i in ceili(sim.route_data[1].hours*4.):
		g.time+=.25
		sim.tick(.25)
	check(g.s.villages[0].stock==84 and sim.e.today.received==16,"Staffed partner collection and stock conservation")
	g.s.villages[0].partner=false
	g.s.vehicles[1].travel=.99
	g.time+=.25
	sim.tick(.25)
	check(g.s.villages[0].stock==84 and g.s.vehicles[1].travel==0,"Losing a partnership cancels collection even between route refreshes")
	sim.free()
	g.free()
	g=Fixture.new()
	g.init()
	g.s.villages.append({"partner":true,"name":"Test","distance":200,"stock":100})
	sim=Economy.new()
	sim.setup(g)
	var miami=sim.e.offers[1]
	var quote=sim.quote(miami,true)
	check(quote.cart and quote.landed==100 and quote.first.crates==100 and quote.first.hours==quote.hours,"New Orleans forecast includes one full sailing with a planned cart")
	check(quote.first.gross==875 and quote.first.shares==26 and quote.first.net==849 and quote.net==849,"One full payment less partner share")
	sim.sign(miami.id)
	var warning=sim.loading_plan().front()
	check(not warning.good and is_inf(warning.leaves) and is_finite(warning.cutoff),"No cart gives a red warning and a finite last safe sailing")
	check(not sim.next_payment() and not sim.e.has("first_receipt"),"Signing alone creates no payment or receipt")
	sim.buy_rig("small")
	var at_start=JSON.stringify(g.s)
	var payment=sim.next_payment()
	var loading=sim.loading_plan().front()
	check(loading.good and loading.loaded==0 and loading.need==100 and loading.full<=loading.leaves and loading.leaves==payment.departure-g.time and loading.leaves<loading.cutoff,"Projected loading and departure agree with actual dispatch")
	check(payment==quote.first and sim.next_payment()==payment and JSON.stringify(g.s)==at_start,"Staffing the cart produces the quoted first payment without changing the estate")
	while g.time<payment.at-.25:
		g.time+=.25
		sim.tick(.25)
	check(g.s.sales==0 and not sim.e.has("first_receipt"),"At sea and forecast receipts do not count as sales")
	g.time+=.25
	sim.tick(.25)
	var receipt=sim.e.first_receipt
	check(receipt.port=="New Orleans" and receipt.remaining==0 and receipt.net==849 and receipt.at==payment.at and sim.e.today.paid==849,"First live payment records port, money, time and remaining order")
	g.s=JSON.parse_string(JSON.stringify(g.s))
	sim.restore()
	check(sim.e.first_receipt==JSON.parse_string(JSON.stringify(receipt)),"Completed contract preserves the first receipt across JSON reload")
	check(not sim.next_payment() and g.s.sales==875,"Single delivery closes the order at the original price")
	sim.free()
	g.free()
	g=Fixture.new()
	g.init()
	sim=Economy.new()
	sim.setup(g)
	sim.buy_rig("small")
	var big=sim.e.offers.back()
	big.n=320
	sim.propose(big)
	check(sim.e.signed.is_empty() and not g.decision and sim.preview.landed==0,"Single schooner cannot sign beyond fleet capacity")
	big.n=200
	g.s.level=3
	g.s.era=1
	sim.buy_ship("coaster")
	sim.buy_rig("small")
	sim.propose(big)
	check(sim.e.signed.size()==1 and sim.insights.efficiency==100,"A second cart and steamer can cover the full starting crop")
	big.n=400
	sim.put(sim.e,400,big.fruit,g.now(),"added")
	var convoy_plan=sim.loading_plan()
	check(convoy_plan.size()==2 and convoy_plan[0].full<convoy_plan[1].full and convoy_plan[0].leaves==convoy_plan[1].leaves,"Two ships fill at different times and sail together")
	sim.load_cart(sim.e,399)
	check(sim.stored(sim.e)==1 and sim.stockroom()==100 and sim.consume_crates(5)==1,"Loading reserves storage and protects loaded crates from consumption")
	g.time+=.25
	sim.tick(.25)
	check(not big.sent and sim.staged(sim.e)==399,"No partial departure")
	# No continuous trickle of new fruit between the daily harvests.
	sim.add_crates(1)
	sim.load_cart(sim.e,1)
	g.time+=.25
	sim.tick(.25)
	check(big.sent==400 and sim.e.fleet[0].start==sim.e.fleet[1].start and sim.e.fleet[0].at==sim.e.fleet[1].at,"Two eligible ships sail together and return together")
	check(sim.next_payment().crates==400 and sim.next_payment().remaining==0,"One payment forecast covers both ships in the convoy")
	big.sent=0
	big.n=200
	for boat in sim.e.fleet:
		boat.load=0
		boat.at=0.
	var haul=sim.insights.haul
	g.s.buildings[6].z=112
	sim.recompute()
	check(sim.insights.haul<haul,"Distant dock lowers throughput")
	g.river=true
	g.add("farm",60,0)
	sim.recompute()
	check(sim.insights.trees==50 and sim.insights.reachable==40 and sim.insights.efficiency<=80,"Isolated blocks cannot feed the packing house")
	for x in range(30,47,4):g.add("bridge",x,0)
	sim.recompute()
	check(sim.insights.reachable==50,"Bridge restores cross-river harvest")
	sim.e.reserve=500
	sim.recompute()
	check(sim.insights.efficiency==0 and "reserve" in sim.insights.hint,"A full reserve identifies the blocking stage")
	sim.consume_crates(10000)
	g.s.buildings[5].hp=0
	var money=g.s.cash
	sim.supply("crates",10)
	check(g.s.cash==money and sim.stock(sim.e)==0,"No payment for supplies that cannot fit after warehouse damage")
	sim.free()
	g.free()
	# Sign two buyers in advance. A single ship must return before the next load.
	g=Fixture.new()
	g.init()
	sim=Economy.new()
	sim.setup(g)
	sim.buy_rig("small")
	g.s.trade_intro="contracts"
	var orders=sim.e.offers.slice(0,2)
	for o in orders:sim.sign(o.id)
	var plans=sim.itinerary()
	check(plans.size()==2 and plans[0].departure<plans[0].at and plans[1].departure>=plans[0].at,"Advance orders share one ship without overlapping sailings")
	var week=sim.project(6)
	for i in range(1,week.size()):check(week[i].opening==week[i-1].close,"Closing stock carries into Day %d"%(i+1))
	g.s=JSON.parse_string(JSON.stringify(g.s))
	sim.restore()
	for i in range(1,6*96):
		g.time+=.25
		sim.tick(.25)
		for plan in plans:
			if g.time==plan.departure:check(sim.e.fleet[0].load==plan.crates and sim.e.fleet[0].order==plan.order,"Ship left on calendar date for "+plan.port)
			if g.time==plan.at:check(sim.e.today.paid>=plan.net,"Payment on calendar date for "+plan.port)
		if g.time>=plans.back().at:break
	check(g.s.first_sale_orders.size()==2 and g.s.first_sale_orders.all(func(o):return o.n==o.delivered),"Tutorial retains both completed receipts across reload")
	g.town.desk.sales_staff=[[168.,15.]]
	sim.offers()
	var boosted=sim.e.offers[1]
	var terms=sim.view.order_data(sim,boosted,false,[]).summary
	sim.sign(boosted.id)
	check(boosted.listed==100 and boosted.n==115 and boosted.price==roundi(boosted.base*115.)/100.,"Sales bonus increases both price and amount signed")
	check(terms[0][1]==100 and terms[1][1]==115 and terms[2][1]=="$%.2f"%boosted.base and terms[3][1]=="$%.2f"%boosted.price,"Listed and final terms match the order actually signed")
	g.town.desk.sales_staff=[[168.,300.]]
	sim.offers()
	check(sim.e.offers.front().n==160 and sim.e.offers[1].n==400,"A starter offer still fits one schooner without capping the team's other contracts")
	g.s.era=3
	g.s.varieties=preload("res://scripts/town/lab_tree.gd").VARIETIES.keys()
	g.town.desk.sales_staff=[]
	var varieties=[]
	for offer_week in range(1,2*g.s.varieties.size()):
		sim.e.day=offer_week
		sim.offers()
		var order=sim.e.offers.back()
		if order.fruit not in varieties:varieties.append(order.fruit)
		var original=5+(offer_week+3)%3+order.tier*3+g.s.varieties.find(order.fruit)*3+sim.Office.PREMIUM[3]
		if order.listed>=sim.Market.SIZES[3][2]:original+=2
		check(order.base==1.25*original and sim.Market.ceiling(order)==125*original,"Listed price and auction maximum rise by 25% for "+order.fruit)
	check(varieties.size()==g.s.varieties.size(),"Rotating orders reach all researched varieties")
	sim.free()
	g.free()
	for strength in [9,15]:
		g=Fixture.new()
		g.init()
		sim=Economy.new()
		sim.setup(g)
		sim.buy_rig("small")
		for day in 150:
			if day==10:
				g.s.era=1
				g.s.level=3
				sim.buy_ship("coaster")
				sim.buy_rig("large")
			if day==25:
				g.office=strength
				sim.buy_ship("coaster")
			if day==50:
				g.s.level=5
				g.s.era=2
				g.add("shipyard",40,70)
				sim.recompute()
				sim.buy_ship("freighter")
			if day==20:
				for i in 5:g.add("farm",-56,i*6)
				g.add("packing",-20,11)
			for o in sim.e.offers.duplicate():
				if o.n<=360:sim.sign(o.id)
			g.town.record_sales_staff(24.)
			for j in 96:
				g.time+=.25
				sim.tick(.25)
			g.pay(48+g.office*2)
			if day in [6,20,51,100,149]:print("SIM turn ",day+1," cash ",g.s.cash," orders ",g.s.orders," shipped ",sim.e.shipped," sales ",g.s.sales)
		check(g.s.cash>(500000 if strength==15 else 400000) and g.s.orders>150,"150 week simulation • %d sales levels"%strength)
		g.free()
		sim.free()
	print("SUMMARY ",fails," errors")
	quit(fails)
func _initialize():run.call_deferred()
