extends "res://tests/test_hq_economy.gd"

func daily_harvest():
	var g=Fixture.new()
	g.init()
	root.add_child(g)
	for field in g.sites("farm"):field.erase("first_bloom")
	var sim=Economy.new()
	g.economy=sim
	sim.setup(g)
	var plan=sim.project(4)
	check(plan[0].picked==0 and plan[1].picked==160 and plan[2].picked==160,"Daily forecast respects planting time")
	for i in 95:
		g.time+=.25
		sim.tick(.25)
	check(sim.e.picked==0,"No crates between planting and the first full day")
	g.s=JSON.parse_string(JSON.stringify(g.s))
	sim.restore()
	g.time+=.25
	sim.tick(.25)
	check(sim.e.picked==160 and sim.e.lots.front().born==g.time,"Four blocks ripen together after 24 hours across reload")
	for i in 95:
		g.time+=.25
		sim.tick(.25)
	check(sim.e.picked==160,"No partial harvest before the next 24 hours")
	g.time+=.25
	sim.tick(.25)
	check(sim.e.picked==320 and sim.e.today.picked==plan[2].picked,"Second full harvest matches forecast")
	for i in 191:
		g.time+=.25
		sim.tick(.25)
	check(sim.e.lost==0,"Packed stock survives for 71 hours 45 minutes")
	g.time+=.25
	sim.tick(.25)
	check(sim.e.lost==160 and sim.stock(sim.e)==480,"Oldest harvest spoils at 72 hours before fresh fruit enters storage")
	sim.free()
	g.free()

# Day 4. Two schooners return by Day 5. Miami needs one more crate
# than the listed 100 after a +0.9% sales adjustment.
func two_schooners(oldest):
	var g=Fixture.new()
	g.init()
	root.add_child(g)
	g.s.buildings[5].kind="small_warehouse"
	for i in 2:g.add("farm",-58,i*10)
	g.time=82.5
	var sim=Economy.new()
	sim.setup(g)
	g.economy=sim
	sim.buy_rig("small")
	check(sim.e.offers[0].n==140 and sim.e.offers[1].n==150 and sim.e.offers[2].n==240 and sim.second_ship_tip(),"Day 4 offers include large schooner orders and a two-ship order")
	sim.buy_ship("schooner")
	check(not sim.second_ship_tip(),"Second ship clears the prompt")
	var e=sim.e
	var at_sea=e.offers[0]
	at_sea.n=50
	var queued=at_sea.duplicate()
	queued.id=21
	e.offers.append(queued)
	sim.sign(at_sea.id)
	sim.sign(queued.id)
	at_sea.sent=50
	e.fleet[0].merge({"start":79.5,"order":at_sea.id,"city":at_sea.city,"at":95.5,"load":50},true)
	var miami=e.offers[0]
	miami.n=101
	miami.listed=100
	miami.sales_bonus=.9
	for i in 250:sim.put(e,1,miami.fruit,g.time-oldest+.14*i,"added")
	sim.load_cart(e,16)
	var q=sim.quote(miami)
	check(q.landed==101 and q.other_short==0,"Miami can sail alongside Havana orders, oldest stock %.2fh"%oldest)
	var display=sim.view.order_data(sim,miami,false,[])
	check(display.good and display.gap==0 and display.cutoff==166.5 and display.ship.reduce(func(a,b):return a+b)==101,"Green calendar shows 101 actually departing by Day 7 22:30")
	sim.sign(miami.id)
	var plan=sim.project(6)
	for i in 400:
		g.time+=.25
		sim.tick(.25)
		if g.time==q.first.get("departure",0):check(miami.sent==101,"Live Miami departure matches offer")
		if miami.delivered==101:break
	check(g.s.orders==3 and g.time==q.first.get("at",0) and miami.get("paid_net",0)==q.net,"All three buyers pay on schedule")
	check(sim.stock(e)==e.today.close and plan[0].sent==e.daily_flow.front().sent,"Pier, store and daily dispatch reconcile")
	sim.free()
	g.free()

func run():
	daily_harvest()
	two_schooners(47.75)
	two_schooners(71.75)
	print("SUMMARY ",fails," errors")
	quit(fails)
