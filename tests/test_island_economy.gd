extends SceneTree

var errors=0

func check(ok,label):
	if not ok:
		errors+=1
		print("FAIL ",label)

func _initialize():
	var g=preload("res://scripts/island/game.gd").new()
	g.land=preload("res://scripts/island/land.gd").new()
	g.land.setup(g)
	g.preview_names=Array(g.names)
	var f=g.make_firm(0)
	g.firms=[f]
	var eco=preload("res://scripts/island/economy.gd").new()
	g.economy=eco
	eco.setup(g)
	eco.prepare(f)
	check(eco.capacity(f)==0 and not eco.hire(f,"guard"),"no instant storage or hiring")
	for i in 10:
		var b=g.land.build(f,"dirt",Vector2i(i,2))
		check(g.land.plant(f,b),"plant tree")
	eco.tick(359.)
	check(f.crates==0 and f.buildings.front().ripe==0,"no early harvest")
	eco.tick(1.)
	check(f.crates==0 and f.buildings.front().ripe==1,"ripe fruit waits for storage")
	g.land.build(f,"warehouse",Vector2i(6,7))
	eco.tick(1.)
	check(f.crates==10,"trees picked once")
	for z in range(10,16): g.land.build(f,"road",Vector2i(7,z))
	eco.tick(45.)
	check(f.dock_crates==0,"cart required")
	eco.assign(f,f.workers[0],"guard")
	check(eco.assign(f,f.workers[1],"guard") and eco.buy_cart(f),"assign and buy")
	eco.tick(45.)
	check(f.dock_crates==0,"assigned farmer required")
	eco.assign(f,f.workers[1],"farmer")
	eco.tick(5.)
	var cut=g.land.get_at(f,Vector2i(7,13))
	cut.hp=0.
	eco.tick(45.)
	check(not eco.route(f) and f.dock_crates==0 and f.crates==10,"broken road stops active load")
	g.land.repair(f,cut)
	eco.tick(6.)
	eco.assign(f,f.workers[1],"guard")
	check(not f.cart_load and not f.cart_progress and f.crates==10,"reassignment releases the load")
	eco.assign(f,f.workers[1],"farmer")
	f.workers[1].down=g.now+1.
	eco.tick(45.)
	check(not f.cart_load and not f.dock_crates,"injured farmer cannot haul")
	f.workers[1].down=0.
	eco.tick(45.)
	check(f.crates==0 and f.dock_crates==10,"repair restarts deliveries")
	eco.assign(f,f.workers[0],"farmer")
	f.levels.farmer=6
	f.yield_carry=0
	eco.tick(360.)
	check(f.stats.grown==21,"ten combined levels add one crate in ten")
	g.land.build(f,"generator",Vector2i(0,5))
	g.land.build(f,"radio_post",Vector2i(2,5))
	check(not eco.hire(f,"guard"),"homes, water and food required")
	var home=g.land.build(f,"cottage",Vector2i(0,11))
	for bit in g.land.HOUSE_PARTS: g.land.add_piece(f,home,bit)
	g.land.build(f,"well",Vector2i(2,11))
	g.land.build(f,"coop",Vector2i(3,11))
	check(eco.hire(f,"guard") and f.workers.size()==3 and not eco.hire(f,"guard"),"home includes founder")
	var costs=eco.wages(f)
	var cash=f.cash
	eco.midnight(f)
	check(f.cash==cash-costs and f.yesterday_grown==21,"wages and harvest totals")
	check(f.wood==1 and f.stone==1 and f.metal==1,"founder contributes at every trade")
	var farmer=f.workers.front()
	eco.assign(f,farmer,"logger")
	check(farmer.xp==0,"new job has its own experience")
	g.land.build(f,"stand",Vector2i(4,5))
	f.orders=[{"state":"signed","crates":18},{"state":"sailing","crates":12}]
	cash=f.cash
	costs=eco.wages(f)
	eco.midnight(f)
	check(f.dock_crates==20 and not f.crates and f.cash==cash+6-costs and f.stats.sales==6 and f.loose==17,"stand sells pier surplus only")
	check(f.wood==1+g.skill(f,"logger"),"assigned logger adds to the founder's production")
	f.orders[0].crates=20
	for lot in f.fruit: lot.age=0.
	eco.assign(f,farmer,"farmer")
	check(farmer.xp==1,"old job retains experience")
	eco.midnight(f)
	eco.midnight(f)
	check(farmer.levels.farmer==3 and not farmer.xp and eco.wage(farmer)==10,"promotion raises next wage")
	check(f.dock_crates==20 and f.stats.sales==15 and f.spoiled==0,"promised cargo cannot be sold twice")
	f.dock_crates=18
	var extra=g.land.build(f,"warehouse",Vector2i(8,12))
	var first=g.land.get_at(f,Vector2i(6,7))
	first.hp=first.max_hp*.5
	check(eco.capacity(f)==120 and eco.route(f).size()==2,"damage scales combined capacity and carts pick shortest road")
	f.crates=102
	f.buildings.front().ripe=1
	eco.tick(8.)
	check(f.buildings.front().ripe==1 and f.cart_load==16,"dock cargo counts against capacity")
	extra.hp=0.
	eco.tick(12.)
	check(eco.capacity(f)==40 and f.crates==102 and f.dock_crates==18,"reroute restarts trip and capacity loss preserves stock")
	eco.tick(9.)
	check(f.crates==86 and f.dock_crates==34,"alternate route delivers once")
	f.cash=3
	f.loose=0
	f.orders=[{"state":"signed","crates":120}]
	costs=eco.wages(f)
	eco.midnight(f)
	check(not f.cash and f.back_pay==costs-3 and f.workers.size()==3,"partial payroll rolls forward")
	f.cash=eco.wages(f)+f.back_pay
	eco.midnight(f)
	check(not f.cash and not f.back_pay and not f.unmet and f.workers.size()==3,"arrears settled before resignation")
	test_founders(g)
	test_cart_reservations(g)
	test_midnight_freight(g)
	g.panorama.free()
	g.free()
	print("ECONOMY FAILURES ",errors)
	quit(errors)

func test_founders(g):
	var eco=g.economy
	g.firms=[]
	for i in 5:
		var f=g.make_firm(i)
		g.firms.append(f)
		eco.prepare(f)
		f.workers.clear()
		g.land.build(f,"warehouse",Vector2i(6,12))
		g.land.build(f,"road",Vector2i(7,15))
		eco.buy_cart(f)
		g.land.plant(f,g.land.build(f,"dirt",Vector2i(0,0)))
		f.yield_bonus=40
	eco.tick(720.)
	for f in g.firms:
		eco.midnight(f)
		check(f.wood==f.levels.logger and f.metal==f.levels.miner and f.stone==f.metal and not eco.wages(f),f.name+" gathers without employees")
		check(f.yield_carry==2*(40+f.levels.farmer),f.name+" banks the first two harvest bonuses")
		f.levels.farmer+=1
	eco.tick(360.)
	for f in g.firms:
		check(f.crates==4 and f.yield_carry==18+3*f.levels.farmer,f.name+" carries fractional yield across days and skill changes")
		check(not f.dock_crates and not f.cart_load and eco.haul_problem(f)=="Assign a farmer in Staff",f.name+" founder cannot drive alone")

func test_cart_reservations(g):
	var eco=g.economy
	var f=g.make_firm(0)
	g.firms=[f]
	eco.prepare(f)
	g.land.build(f,"warehouse",Vector2i(6,12))
	g.land.build(f,"road",Vector2i(7,15))
	g.land.build(f,"stand",Vector2i(0,0))
	eco.buy_cart(f)
	eco.buy_cart(f)
	eco.assign(f,f.workers.front(),"farmer")
	f.crates=33
	f.dock_crates=13
	f.orders=[{"state":"signed","crates":12}]
	eco.tick(1.)
	eco.midnight(f)
	check(f.cart_load==32 and f.crates==32 and f.dock_crates==13 and f.stats.sales==6,"stand leaves both cart loads and promised pier stock intact")
	eco.assign(f,f.workers.front(),"guard")
	eco.tick(1.)
	check(f.cart_load==16 and f.crates==32,"one remaining farmer carries one load")
	eco.midnight(f)
	check(not g.worker(f,"farmer") and not f.cart_load and not f.cart_progress and f.crates==32 and f.dock_crates==13,"farmer leaving after continued shortages releases the remaining load")

func test_midnight_freight(g):
	var eco=g.economy
	var f=g.make_firm(0)
	g.firms=[f]
	eco.prepare(f)
	g.market=g.module("market")
	g.market.prepare(f)
	g.land.build(f,"warehouse",Vector2i(6,9))
	for z in range(12,16): g.land.build(f,"road",Vector2i(7,z))
	g.land.build(f,"stand",Vector2i(0,0))
	eco.buy_cart(f)
	eco.assign(f,f.workers[1],"guard")
	f.levels.farmer=2
	f.crates=16
	var order=f.offers.front()
	check(g.market.sign(f,order),"book an opening shipment")
	# Four road tiles and four farmer levels give exactly 15 minutes each way.
	f.cash=0
	g.minute=1439.
	g.now=g.minute
	eco.tick(14.)
	check(f.cart_load==16 and not f.dock_crates,"no early delivery before the deadline")
	g.minute=1440.
	g.now=g.minute
	eco.tick(1.)
	g.market.tick(1.)
	g.market.midnight(f)
	eco.midnight(f)
	check(order.state=="sailing" and f.stats.shipped==12 and f.yesterday_haul==16,"last-minute delivery beats the sailing deadline")
	check(f.stats.sales==6 and f.back_pay==eco.wages(f)-6 and not f.cash and f.dock_crates==3,"local sales pay part of payroll and conserve unused fruit")
