extends SceneTree
var g
var market
var failures=0

func check(success,message):
	if not success: failures+=1
	print("PASS " if success else "FAIL ",message)

func at(day,minute):
	g.day=day
	g.minute=minute
	g.now=(day-1)*1440.+minute
	market.tick(1.)

func finish(day):
	at(day,1440.)
	for f in g.firms: market.midnight(f)
	at(day+1,0.)

func setup():
	g=load("res://scripts/island/game.gd").new()
	g.preview_names=Array(g.names)
	g.land=g.module("land")
	g.economy=g.module("economy")
	market=g.module("market")
	g.market=market
	for i in 5:
		var f=g.make_firm(i)
		g.firms.append(f)
		g.economy.prepare(f)
		market.prepare(f)

func teardown():
	g.panorama.free()
	g.free()

func test_opening():
	var f=g.firms[0]
	var o=f.offers[0]
	check(o.sail==1 and o.due==3 and o.crates==12,"Opening shipment timing and size")
	check(market.sign(f,o),"First order accepted")
	check(not market.sign(f,f.offers[0]),"Same ship cannot double-book")
	f.crates=30
	at(1,720.)
	check(o.state=="signed" and f.stats.shipped==0,"Warehouse stock cannot bypass pier")
	f.dock_crates=12
	at(1,780.)
	check(o.state=="sailing" and f.dock_crates==0 and f.stats.shipped==12 and f.ships[0].back==2880.,"Crates leave on Day 1, hull reserved")
	finish(1)
	check(g.day==2 and f.cash==2500,"No payment before Day 3")
	check(market.pass_offer(f,f.offers[1]) and f.bids.size()==2,"Pass to a competitive auction")
	var lot=f.bids.back()
	check(market.bid(f,lot,15) and market.bid(g.firms[1],g.firms[1].bids.back(),10),"Competing bidders submit")
	at(2,1200.)
	check(f.stats.auctions==1 and lot.state=="signed","Highest discount wins and reserves a hull")
	f.dock_crates=lot.crates
	finish(2)
	check(lot.state=="sailing" and lot.sail==3,"Dispatch on the day the vessel returns")
	finish(3)
	check(o.state=="paid" and f.cash==2500+roundi(o.high*12),"Solo seller clears at upper end on Day 3")
	var q=f.offers[1]
	q.sail=4
	q.due=6
	f.ships[0].back=4*1440.
	check(not market.sign(f,q) and "Day 5" in market.problem(f,q),"Blocked offer reports actual return date")
	check(market.buy_ship(f,"schooner") and market.sign(f,q),"Second ship releases order")

func test_calendar():
	var f=g.firms[0]
	var later=market._offer(f,4,0,12)
	var earlier=market._offer(f,2,0,12)
	f.offers.append_array([later,earlier])
	check(market.sign(f,later) and market.sign(f,earlier),"Back-to-back voyages can be signed in reverse order")
	var overlap=market._offer(f,2,0,12)
	overlap.sail=2
	overlap.due=4
	check("next free Day 7" in market.problem(f,overlap),"Suggested start clears both consecutive bookings")
	var future=market._offer(f,6,0,12)
	f.offers.append(future)
	check(market.pass_offer(f,future) and f.bids[0].sail==7,"A public listing preserves a later planned departure")

func test_fleet_receipts():
	var f=g.firms[0]
	var rival=g.firms[1]
	var first=f.offers[0]
	var second=f.offers[1]
	var quoted=first.high
	g.award(f,20.)
	check(g.level_up(f,"sales"),"Spend an earned founder point on Sales")
	var extra=market._offer(f,1,0,12)
	f.offers.append(extra)
	check(extra.high>quoted and first.high==quoted,"Only new offers benefit from the founder's raise")
	check(market.buy_ship(f,"schooner") and market.buy_ship(f,"schooner") and f.cash==1100,"Additional hulls cost full price")
	for o in [first,second,extra]: check(market.sign(f,o),"Reserve a distinct opening vessel")
	var other=rival.offers[0]
	check(market.sign(rival,other),"Another company serves Havana")
	f.dock_crates=48
	rival.dock_crates=12
	at(1,720.)
	check(first.ship!=second.ship and second.ship!=extra.ship and extra.ship!=first.ship and f.stats.shipped==48 and f.dock_crates==0,"Three ships expend three loads exactly once")
	finish(1)
	finish(2)
	check(f.cash==1100 and f.stats.earned==0 and f.orders.size()==3,"No credit for cargo before Day 3 close")
	finish(3)
	check(market.data.sellers=={"Havana":2,"New Orleans":1},"Count each company once per port")
	var total=0
	for o in [first,second,extra,other]:
		var rate=lerpf(o.high,o.low,.25) if o.city=="Havana" else o.high
		check(o.state=="paid" and o.paid==roundi(rate*o.crates),"Every seller receives the same competition adjustment")
		if o!=other: total+=o.paid
	check(first.high==quoted and f.cash==1100+total and f.stats.sales==total and f.stats.paid_orders==3,"Settled receipts match the original quotes and ledger")

func test_rival_pass():
	var f=g.firms[0]
	var rival=g.firms[1]
	for firm in g.firms: market._listings(firm,2)
	var offer=rival.offers[1]
	at(2,1080.)
	at(2,1090.)
	var passed=f.bids.filter(func(o):return o.id==offer.id)
	check(f.bids.size()==4 and passed.size()==1 and not rival.offers.has(offer),"Each rival passes one regular offer to the public book")
	if passed.is_empty(): return
	var lot=passed[0]
	check(market.bid(f,lot,15),"Player bids on rival freight")
	var quote=lot.high
	g.economy.assign(f,f.workers[0],"sales")
	check(market.bid(f,lot,15) and lot.high>quote,"Submitting a fresh bid applies current Sales skill")
	quote=lot.high
	g.economy.assign(f,f.workers[0],"farmer")
	at(2,1200.)
	check(lot.state=="signed" and lot.high==quote,"Auction honors the last bid after staffing changes")
	f.dock_crates=lot.crates
	finish(2)
	finish(3)
	finish(4)
	finish(5)
	check(lot.state=="paid" and lot.paid==roundi(quote*lot.crates),"Actual payout uses the winning quote")

func test_auction_stock():
	var rival=g.firms[1]
	rival.offers.clear()
	check(market.buy_ship(rival,"schooner"),"Rival pays for a second auction vessel")
	rival.dock_crates=12
	for i in 2: market._auction(market._offer(rival,1,0,12))
	at(1,700.)
	at(1,710.)
	check(rival.bids[0].discount>=0 and rival.bids[1].discount<0,"Rival cannot plan two bids against one load")
	g.minute=1200.
	check(market.problem(rival,rival.bids[0])=="Bidding closed" and not market.bid(rival,rival.bids[0],30),"Availability and submission agree at the closing minute")
	at(1,1200.)
	check(rival.orders.size()==1 and rival.cash==1800 and rival.dock_crates==12,"Winning a lot moves neither stock nor cash")

func test_requirements():
	var f=g.firms[0]
	var large=market._offer(f,2,0,320)
	check(large.kind=="coaster" and "Coastal steamer" in market.problem(f,large),"Minimum ship accounts for cargo as well as port")
	check(market.buy_ship(f,"schooner") and market.sign(f,f.offers[0]),"Prepare two departures")
	var rush=market._offer(f,1,0,10,true)
	f.offers.append(rush)
	f.dock_crates=12
	check("22 crates" in market.problem(f,rush) and not market.sign(f,rush),"Rush cannot reserve stock promised to an earlier shipment")
	f.dock_crates=22
	check(market.sign(f,rush),"Surplus cargo can cover the rush")

func test_late_auction():
	var f=g.firms[0]
	var rival=g.firms[1]
	at(1,1200.)
	var offer=f.offers[1]
	market.pass_offer(f,offer)
	var lot=f.bids[0]
	check(lot.sail==3 and lot.due==5 and market.bid(f,lot,1),"Pass after close rolls to tomorrow's auction with full transit time")
	finish(1)
	check(f.bids.has(lot) and lot.discount==1 and lot.state=="bid","Late lot and bid survive midnight")
	rival.offers.clear()
	rival.dock_crates=lot.crates
	at(2,10.)
	check(rival.bids[0].discount>lot.discount,"Rival bids independently on the same public lot")
	at(2,1200.)
	at(2,1210.)
	check(rival.stats.auctions==1 and rival.orders.size()==1 and rival.orders[0].id==lot.id and f.orders.is_empty(),"Rival wins once at the next close")
	check(g.firms.all(func(firm):return firm.bids.is_empty()) and not market.bid(f,lot,30),"Closed lots leave every book and reject stale bids")

func test_rival_choice():
	var rival=g.firms[1]
	rival.dock_crates=40
	rival.offers=[market._offer(rival,2,0,12),market._offer(rival,2,0,20)]
	market._auction(market._offer(rival,2,1,40))
	at(2,1080.)
	at(2,1090.)
	var lot=g.firms[0].bids[0]
	check(market.rivals_on(lot)==[rival.name] and rival.orders.is_empty(),"Rival saves its only ship for a better public lot")
	check(market.bid(g.firms[0],lot,30),"Player contests the lot")
	at(2,1190.)
	check(rival.orders.is_empty(),"Bidding hull stays free until the auction")
	at(2,1200.)
	at(2,1210.)
	check(lot.state=="signed" and rival.orders.size()==1 and rival.orders[0].crates==20,"Losing rival books the remaining private cargo")

func test_weather():
	var f=g.firms[0]
	at(2,0.)
	market.data.events["2"]={"city":"Havana","event":"Tropical storm","hit":true}
	market._listings(f,2)
	var rush=f.offers[0]
	var regular=f.offers[1]
	check(rush.low==rush.high and rush.note=="" and not rush.delay,"Emergency price and timing ignore storm risk")
	check(not market.sign(f,rush),"Emergency order requires stock at the pier")
	f.dock_crates=10
	check(market.sign(f,rush) and not market.sign(f,regular),"Rush reserves the ship for its entire sailing day")
	finish(2)
	check(rush.state=="sailing" and rush.due==3 and f.ships[0].back==4320.,"Rush sails and delivers on the same day")
	market.data.events["3"]=market.data.events["2"]
	regular=market._offer(f,3,0,12)
	f.offers.append(regular)
	f.dock_crates=12
	check(market.sign(f,regular) and regular.rate>market.RATE[0],"Storm premium on a standard voyage")
	finish(3)
	check(rush.state=="paid" and rush.paid==roundi(10*rush.low),"Rush settles at its quoted price that night")
	at(4,1.)
	check(regular.due==7 and f.ships[0].back==8640.,"Storm extends payment and return by exactly one day")
	finish(4)
	finish(5)
	check("Day 7" in market.problem(f,market._offer(f,5,0,12)),"Delayed vessel is unavailable on its original return date")
	finish(6)
	check(regular.state=="sailing" and market.problem(f,market._offer(f,6,0,12))=="","Vessel returns before settlement on the revised date")
	finish(7)
	check(regular.state=="paid" and f.stats.paid_orders==2,"Delayed freight pays once")

func _initialize():
	for scenario in [test_opening,test_calendar,test_fleet_receipts,test_rival_pass,test_auction_stock,test_requirements,test_late_auction,test_rival_choice,test_weather]:
		setup()
		scenario.call()
		teardown()
	quit(failures)
