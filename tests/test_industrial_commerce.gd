extends SceneTree
## Fleet, contracts and shared market adversarial cases. Run in isolated Godot.
const Town=preload("res://scripts/town/town.gd")
var errors:=0
var passed:=0

func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1
	else: passed+=1

func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func make_order(t,port:String,n:int,day:=2):
	var tr=t.trade
	var o=tr._offer_from(tr.port(port),"Export buyer",n,29,2.)
	tr.set_ship_by(o,day)
	tr.offers.append(o)
	return o

func commercial():
	var t=Town.new()
	t.money=500000
	t.civic.shipping=true
	t.civic.sell_extra=false
	t.arrive_with(t.person("chencho"),"shipper",6)
	t.hire("chencho","shipper")
	t.minute+=30.
	return t

func fleet():
	var t=commercial()
	var tr=t.trade
	var before=t.money
	var prices=[350,1500,25000,100000]
	var loads=[50,250,1000,3000]
	var costs=[3,20,200,1000]
	check(tr.resale(0)==0 and tr.fleet_value()==0,"Free starter has zero paid value")
	for i in 4:
		var kind=tr.CLASSES[i]
		check(tr.boat_price(kind)==prices[i] and tr.hold_size(kind)==loads[i],"Price and hold for "+kind)
		tr.buy_boat(kind)
		check(tr.hull_cost(i+1,tr.now())==costs[i],"Upkeep for "+kind)
	check(t.money==before-126850 and tr.fleet_value()==126850,"Paid hulls at original cost")
	tr.buy_boat("liner")
	var balance=t.money
	tr.buy_boat("schooner")
	check(tr.boats()==6 and t.money==balance,"Seventh purchase blocked without debit")
	reload_town(t)
	tr=t.trade
	check(tr.fleet_value()==226850 and tr.resale(0)==0,"Fleet paid basis survives reload")
	tr.sell_boat(0)
	check(tr.boats()==5 and t.money==balance and tr.resale(0)==175,"Retiring free starter doesn't erase paid hull basis")

func legacy():
	var t=Town.new()
	t.load_state({"version":3,"day":6,"minute":400,"money":19,"civic":{"fleet":["schooner","coaster"],"free_starter":true}})
	reload_town(t)
	var tr=t.trade
	check(tr.fleet()==["schooner","coaster"] and tr.resale(0)==0 and tr.resale(1)<=75,"Legacy boat cannot be sold for more than half its historical cost")
	check(tr.fleet_value()<=150,"Migration cannot inflate vintage coaster value")

func atlantic():
	var t=Town.new()
	t.money=150000
	var tr=t.trade
	tr.buy_boat("liner")
	tr.sell_boat(0)
	check(tr.supports("liverpool") and tr.supports("new_york") and tr.supports("havana"),"Liner covers shorter routes")
	var o=make_order(t,"liverpool",12)
	check(not tr.accept(o.id),"Liner owner still needs a qualified salesperson")
	t.arrive_with(t.person("chencho"),"shipper",5)
	t.hire("chencho","shipper")
	t.minute+=15.
	var due=o.due
	reload_town(t)
	tr=t.trade
	check(tr.contract(o.id).get("due",-1)==due,"Liverpool offer and deadline survive JSON load")
	check(tr.accept(o.id),"Qualified salesperson opens Liverpool")
	if tr.open_contracts().is_empty(): return
	for i in 12: t._new_crate("ship",Vector2.ZERO)
	var plan=tr.capacity_plan()[o.id]
	t.next_day()
	check(t.count("sea")==12 and tr.voyages.size()==1,"Fresh cargo leaves in refrigerated liner")
	if tr.voyages.is_empty():return
	var v=tr.voyages[0]
	check(v.arrive-v.sail==5759. and v.arrive==plan.eta,"Four-day Liverpool ETA matches forecast")
	reload_town(t)
	tr=t.trade
	t.day=5
	t.minute=1438.
	tr.tick()
	check(tr.afloat(0,tr.now()) and tr.contract(o.id).paid==0,"Vessel occupied until customer receipt")
	t.minute+=1.
	tr.tick()
	check(not tr.afloat(0,tr.now()) and tr.contract(o.id).paid>0,"Liner returns and customer pays at receipt")

func pooling():
	var t=commercial()
	var tr=t.trade
	for i in 50: t._new_crate("ship",Vector2.ZERO)
	var a=make_order(t,"havana",30)
	var b=make_order(t,"havana",20)
	check(tr.accept(a.id) and tr.accept(b.id),"Two compatible orders share one departure")
	if tr.open_contracts().size()!=2: return
	var plan=tr.capacity_plan()
	check(plan[a.id].left==0 and plan[b.id].left==0,"Both orders fit the forecast")
	t.next_day()
	var ids={}
	var qty=0
	for v in tr.voyages:
		qty+=v.good
		for id in v.ids: ids[id]=true
	check(qty==50 and ids.size()==50 and t.count("sea")==50,"Fifty distinct units, no double booking")
	reload_town(t)
	tr=t.trade
	t.minute=1439.
	tr.tick()
	check(tr.contract(a.id).landed==30 and tr.contract(b.id).landed==20,"Pooled installments settle independently after reload")
	var receipt=t.money
	reload_town(t)
	t.trade.tick()
	check(t.money==receipt,"No replay of pooled receipts")
	t=commercial()
	tr=t.trade
	a=make_order(t,"havana",30)
	b=make_order(t,"miami",20)
	check(tr.accept(a.id) and not tr.accept(b.id),"One ship cannot depart simultaneously for two ports")
	t=commercial()
	tr=t.trade
	a=make_order(t,"havana",30)
	b=make_order(t,"havana",21)
	check(tr.accept(a.id) and not tr.accept(b.id),"Pooled orders cannot exceed hold by one")

func _initialize():
	fleet()
	legacy()
	atlantic()
	pooling()
	markets()
	council()
	private_site()
	actual_booking()
	awards()
	prices()
	missed_bid()
	print("SUMMARY ",passed," passed, ",errors," failed")
	quit(errors if passed>0 else 1)

const Markets=preload("res://scripts/town/markets.gd")
func markets():
	var t=Town.new()
	for fruit in ["Blue Java","Purple Majesty","Golden Emperor"]:
		var specialty={"market":true,"id":11,"strain":fruit,"crates":500,"port":"liverpool","ship_by":10,"daily":50,"delivery_day":14}
		check(Markets.problem(t,specialty)=="","Ten installments totaling 500 are allowed for "+fruit)
		specialty.crates=501
		check(Markets.problem(t,specialty)!="","501 total is blocked even when split for "+fruit)
	var bulk={"market":true,"id":12,"strain":"Gros Michel","port":"new_york","ship_by":3,"crates":2000,"due":5*1440+600}
	check(Markets.problem(t,bulk)=="" and Markets.reserve(t,bulk),"Two thousand staples across two delivery dates")
	var supply=Markets.left(t,"havana","Cavendish",8)
	var request={"market":true,"id":10,"strain":"Cavendish","port":"havana","delivery_day":8,"crates":supply}
	var first=request.duplicate()
	check(Markets.reserve(t,first,0),"First firm reserves entire dated pool")
	for i in range(1,4):
		check(not Markets.reserve(t,request.duplicate(),i),"Firm %d cannot double book"%i)
	check(Markets.left(t,"havana","Cavendish",9)==supply and Markets.left(t,"havana","Plantain",8)>0,"Independent city, date and variety pools")
	reload_town(t)
	Markets.deliver(t,first,8)
	Markets.release(t,first)
	Markets.release(t,first)
	check(Markets.left(t,"havana","Cavendish",8)==supply-8,"Release restores undelivered remainder exactly once after JSON")
	request.crates=supply-8
	check(Markets.reserve(t,request,2) and Markets.left(t,"havana","Cavendish",8)==0,"Rival can reserve only the released quantity")
	var distributor={"bulk":true,"competitive":true,"id":55,"strain":"Gros Michel","port":"havana","daily":900,"delivery_day":19,"crates":4500}
	check(Markets.reserve(t,distributor,1),"Distributor reserves five daily installments")
	for day in range(15,20):
		check(Markets.left(t,"distributor","Gros Michel",day)==0,"Distributor day %d reserved"%day)
	var rival=distributor.duplicate()
	rival.erase("booking")
	rival.strain="Cavendish"
	check(not Markets.reserve(t,rival,3),"One distributor award shared across both staples")
	Markets.deliver(t,distributor,900)
	Markets.release(t,distributor)
	check(Markets.left(t,"distributor","Gros Michel",15)==0 and Markets.left(t,"distributor","Gros Michel",16)==900,"One delivered installment, remaining four released")

const Councils=preload("res://scripts/town/councils.gd")
const Freight=preload("res://scripts/town/freight.gd")
class League:
	var t=Town.new()
	var active=true
	var co={"clock":{"day":2}}
	var s={"villages":[{"name":"Costa Verde","entry":"service","hired":1,"seen":[true,true,false,false],"owner":0}]}
	var messages=[]
	func now(): return t.trade.now()
	func place(_i): return t.VL.RL.CENTER+Vector2.RIGHT*300
	func print_news(message,_notice): messages.append(message)
	func firm(i):return str(i)
	func refresh():Councils.sync(self)
	func partner(_v): pass

func council():
	var g=League.new()
	var t=g.t
	var v=g.s.villages[0]
	Councils.sync(g)
	check(t.civic.dividend_pct==3 and v.support[0]==75,"Service entry starts at 75 loyalty and 3% gross")
	check(not Councils.offer(g,v,1,8),"Five days of protection after joining")
	t.day=6
	g.co.clock.day=6
	check(not Councils.offer(g,v,2,8) and not v.has("vote"),"Unseen challenger cannot start a vote")
	check(Councils.offer(g,v,1,8) and v.vote.until==g.now()+4320,"Discovered rival opens a three-day vote")
	if not v.has("vote"):return
	check(Councils.score(v,1)==90 and Councils.score(v,0)==90,"Eight versus three ties at 50 versus 75 support")
	g.s=JSON.parse_string(JSON.stringify(g.s))
	v=g.s.villages[0]
	reload_town(t)
	t.day+=3
	g.co.clock.day=t.day
	check(Councils.settle(g,v) and v.owner==0 and not Councils.settle(g,v),"Incumbent wins tie after reload and cannot settle twice")
	var estate=t.civic.estates[v.site]
	estate.loyalty=65
	Councils.sync(g)
	check(Councils.offer(g,v,1,8) and not Councils.offer(g,v,0,11),"Accept 8% challenger, reject 11% rate")
	t.day+=3
	g.co.clock.day=t.day
	t.hire("chencho","farmer")
	var id=Freight.buy(t,"pack")
	check(id!="" and Freight.assign(t,id,"chencho"),"Serve a nonfishing partner")
	if id=="":return
	estate.next=t.trade.now()+360.
	var rig=Freight.routes(t)[id]
	rig.cargo=[{"origin":v.site,"n":4,"born":t.trade.now(),"batch":"existing","strain":"Gros Michel"}]
	rig.step=1
	rig.next=t.trade.now()+20
	check(Councils.settle(g,v) and v.owner==1 and estate.inactive and t.civic.dividend_pct==0,"Losing a vote ends pickup access and dividends")
	estate.stock=[{"origin":v.site,"n":4,"born":t.trade.now(),"batch":"rival","strain":"Gros Michel"}]
	t.minute+=30.
	Freight.tick(t)
	check(t.count("store")==4 and t.crates.all(func(x):return x.batch=="existing"),"Only loaded goods return after takeover")
	t.minute+=330.
	Freight.tick(t)
	check(t.count("store")==4 and Freight.count(estate.stock)==4,"Do not collect the new owner's stock")
	estate.inactive=false
	v.owner=0
	v.rate=8
	Councils.sync(g)
	var offer=make_order(t,"havana",10,t.day+1)
	offer.merge({"price":10,"paid":0,"landed":10,"state":"open","late":0,"bonus":0},true)
	t.trade.contracts=[offer]
	t.trade._complete(offer)
	check(offer.get("dividend",0)==8 and t.summary().dividends==8,"Negotiated partner share replaces default on gross payment")

func private_site():
	var g=League.new()
	var v=g.s.villages[0]
	v.seen=[false,true,true,false]
	v.owner=1
	g.co.clock.day=7
	Councils.sync(g)
	check(Freight.active(g.t).is_empty() and Freight.buy(g.t,"pack")=="","Hidden rival site excluded from all player routes")
	check(Councils.offer(g,v,2,8) and g.messages.is_empty(),"Undiscovered council creates no identifying alert")

func actual_booking():
	var t=Town.new()
	var tr=t.trade
	t.civic.shipping=true
	var supply=Markets.left(t,"havana","Gros Michel",2)
	var a=make_order(t,"havana",5)
	a.market=true
	a.strain="Gros Michel"
	check(tr.accept(a.id) and Markets.left(t,"havana","",2)==supply-5,"Trade acceptance consumes the shared pool")
	tr.cancel(a.id)
	check(Markets.left(t,"havana","",2)==supply,"Cancellation releases booking")
	var b=make_order(t,"havana",5)
	b.market=true
	b.strain="Gros Michel"
	for i in 5:t._new_crate("ship",Vector2.ZERO)
	var premium=t._new_crate("ship",Vector2.ZERO)
	premium.strain="Blue Java"
	check(tr.accept(b.id),"Released demand can be used again")
	t.next_day()
	check(premium.at=="store" and t.count("sea")==5,"Staple demand cannot consume premium fruit")
	reload_town(t)
	t.minute=1439.
	t.trade.tick()
	var paid_order=t.trade.contract(b.id)
	check(paid_order.state=="done" and t.civic.orders_booked[paid_order.booking].landed==5 and Markets.left(t,"havana","",2)==supply-5,"Paid delivery consumes quota across reload")
	var inland=make_order(t,"new_orleans",1,3)
	inland.market=true
	inland.inland="memphis"
	check(Markets.problem(t,inland)!="","No unsigned inland route demand")

class Board extends "res://scripts/town/revolution.gd":
	func news(_title,_body):pass

class Exchange extends League:
	func now():return co.clock.day*1440+co.clock.minute

func awards():
	var g=Exchange.new()
	var race=Board.new()
	race.g=g
	g.s.race={"deals":[],"discoveries":{},"first_bid":true}
	g.s.firms=[]
	for i in 4:
		g.s.firms.append({"daily_supply":900,"capacity":1000,"orders":i,"cargo":[],"grove":225,"people":20})
	g.co.clock={"day":14,"minute":720}
	g.t.day=14
	g.t.minute=720.
	race.open_market(14)
	race.open_market(14)
	var board=g.s.race.deals
	check(board.size()==1,"Single distributor auction on day 14, no duplicate call")
	if board.is_empty():return
	var b=board[0]
	check(b.order.daily==900 and b.order.crates==4500 and b.limit==50,"Five daily 900-crate loads with $50 ceiling")
	check("765" in race.delivery_problem(b.order),"85% production check blocks unsupported player bid")
	g.s.firms[1].daily_supply=765
	g.s.firms[1].storage=675
	check(race.can_bid(1,b.order),"Exactly 85% output plus real stock qualifies")
	g.s.firms[1].daily_supply=764
	g.s.firms[1].storage=900
	check(not race.can_bid(1,b.order),"Below 85% cannot qualify on inventory alone")
	g.s.firms[1].daily_supply=900
	g.s.firms[2].daily_supply=2000
	b.bids=[0,46,49,44]
	check(race.preference(b.order,2)==4 and race.better(b,2,1),"Supply preference up to four dollars")
	g.s.firms[3].daily_supply=10
	g.co.clock.minute=1080.
	g.t.minute=1080.
	race.tenders()
	race.tenders()
	var won=g.s.firms.filter(func(f):return not f.cargo.is_empty())
	check(won.size()==1 and g.s.race.deals.is_empty(),"One award across all companies on repeated closing")
	check(g.s.firms[2].cargo.size()==1 and g.s.firms[3].cargo.is_empty(),"Bidder losing reliable output before close is ineligible")

func prices():
	var t=Town.new()
	t.day=12
	t.trade.offers.clear()
	t.trade._roll_offers(30)
	var scheduled=t.trade.offers.filter(func(o):return o.get("market",false))
	check(not scheduled.is_empty() and scheduled.all(func(o):return o.price>=11 and o.price<=20),"Gros Michel prices use the 35% premium once")

func missed_bid():
	var t=Town.new()
	var o=make_order(t,"havana",10)
	o.competitive=true
	o.price=25
	t.trade.rep=5
	var start=t.money
	var slots=Markets.left(t,"havana","",2)
	check(t.trade.accept(o.id),"Competitive agreement accepted")
	t.trade.cancel(o.id)
	reload_town(t)
	t.trade.cancel(o.id)
	check(t.money==start-25 and t.trade.rep==3,"Single 10% missed-order fee and reputation loss")
	check(Markets.left(t,"havana","",2)==slots,"Missed agreement releases undelivered allocation")
