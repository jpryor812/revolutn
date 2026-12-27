extends SceneTree
## Mixed-ownership corridors, date-gated financing and US receipts.
const Town=preload("res://scripts/town/town.gd")
const US=preload("res://scripts/town/us_network.gd")
const Rivals=preload("res://scripts/town/rivals.gd")
var errors=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func network():
	var t=Town.new()
	t.money=400000
	t.day=30
	var f={"orders":0,"cash":200000,"assets":0,"deliveries":[],"cargo":[]}
	check(US.refresh(t).is_empty() and US.refresh(t).is_empty(),"Time alone opens no US links")
	check(not US.buy(t,"chicago") and not US.buy(t,"pittsburgh"),"No leapfrogging gateways")
	check(US.buy(t,"memphis") and US.buy(t,"philadelphia",1,f),"Either company funds a first segment")
	check(t.money==387500 and f.cash==181250,"HubGrowth first segments cost 25 percent")
	check(not US.buy(t,"memphis",1,f) and not US.buy(t,"st_louis",1,f),"No duplicate or premature upstream purchases")
	reload_town(t)
	check(US.refresh(t).is_empty(),"Financing survives reload without early access")
	t.day+=1
	check(US.refresh(t).size()==2 and US.buy(t,"st_louis",1,f) and US.buy(t,"pittsburgh",1,f),"Another firm extends a shared corridor")
	t.day+=1
	check(US.buy(t,"chicago"),"Player completes rival-funded line")
	check(US.toll(t,"chicago")==0 and not US.refresh(t).has("chicago"),"No charge or service before opening")
	t.day+=1
	reload_town(t)
	check(US.refresh(t).size()==5 and t.money==325000 and f.cash==131250 and f.assets==68750,"All five links accounted once")
	check(US.gateway("chicago")=="new_orleans" and US.gateway("pittsburgh")=="new_york","Each inland endpoint maps to the correct port")
	check(US.toll(t,"pittsburgh",1,20,true)==0 and t.civic.us_links.philadelphia.earned==0,"No self toll for owning both links")
	check(US.toll(t,"chicago",0,10)==80 and t.money==325000,"Quote for only one foreign segment, no debit")
	check(US.toll(t,"chicago",2,10)==240 and US.toll(t,"chicago",1,10)==160,"Each foreign owner earns $8 per crate")
	f.deliveries=[{"day":34,"order":{"price":36,"inland":"chicago"},"n":10,"spot":true}]
	Rivals.check_receipts(t,f,1,33)
	check(t.money==325000 and f.income==0 and f.tolls==0,"No toll before consignee receipt")
	t.day=34
	Rivals.check_receipts(t,f,1,34)
	check(f.tolls==160 and f.income==360 and t.money==325160,"Competitor pays only for two player-owned links")
	reload_town(t)
	Rivals.check_receipts(t,f,1,34)
	check(t.money==325160 and t.civic.us_links.memphis.earned==80 and t.civic.us_links.chicago.earned==80,"Repeated settlement cannot duplicate fees")
	return t

const Markets=preload("res://scripts/town/markets.gd")
func bookings(t):
	var o={"market":true,"id":93,"delivery_day":38,"crates":600,"strain":"Gros Michel","inland":"chicago","port":"new_orleans"}
	var other=o.duplicate()
	check(not Markets.reserve(Town.new(),other),"No free inland demand before financing")
	other.port="new_york"
	check(Markets.problem(t,other)!="","Wrong ocean gateway cannot use Chicago quota")
	other.port="new_orleans"
	check(Markets.reserve(t,o,1) and not Markets.reserve(t,other),"Rival booking consumes entire Chicago staple quota")
	check(Markets.left(t,"new_orleans","Gros Michel",38)==Markets.limit("new_orleans","Gros Michel"),"Gateway demand untouched")
	Markets.deliver(t,o,10)
	Markets.release(t,o)
	other.crates=590
	check(Markets.reserve(t,other),"Cancellation releases unfilled inland balance only")

func handoff(t):
	t.minute=480
	t.civic.shipping=true
	t.civic.sell_extra=false
	t.arrive_with(t.person("chencho"),"shipper",6)
	t.hire("chencho","shipper")
	t.minute+=30.
	var tr=t.trade
	tr.buy_boat("liner")
	tr.sell_boat(0)
	var o=tr._offer_from(tr.port("new_orleans"),"Central buyer",20,30,2.)
	o.inland="chicago"
	o.market=true
	o.city="Chicago"
	o.strain="Gros Michel"
	tr.set_ship_by(o,t.day+1)
	tr.offers.append(o)
	for i in 20: t._new_crate("ship",Vector2.ZERO)
	check(tr.accept(o.id),"Open Chicago order via New Orleans")
	if not tr.open_contracts(): return
	var plan=tr.capacity_plan()[o.id]
	t.next_day()
	check(tr.voyages.size()==1 and t.count("sea")==20,"US export sails")
	if not tr.voyages:return
	var v=tr.voyages.front()
	check(v.arrive+1440==v.receipt and plan.eta==v.receipt,"Forecast includes inland day")
	t.minute=1439
	tr.tick()
	check(not tr.afloat(0,tr.now()) and t.count("transit")==20 and not tr.voyages,"Vessel freed at gateway")
	check(tr.contract(o.id).paid==0 and t.civic.us_links.st_louis.earned==0,"No gateway payment or toll")
	reload_town(t)
	tr=t.trade
	t.day+=1
	t.minute=1438
	tr.tick()
	check(tr.contract(o.id).paid==0 and t.count("transit")==20,"Saved rail lot held to final minute")
	t.minute=1439
	tr.tick()
	var c=tr.contract(o.id)
	check(c.paid==tr.total(c) and c.landed==20 and not tr.receipts,"Customer receives and pays once")
	check(t.civic.us_links.st_louis.earned==160 and c.get("tolls",0)==160 and t.civic.get("toll_credits",{}).get("1",0)==160,"Foreign owner credited on receipt")
	var cash=t.money
	reload_town(t)
	t.trade.tick()
	check(t.money==cash and t.civic.us_links.st_louis.earned==160,"Replay cannot duplicate delivery or toll")

func _initialize():
	var t=network()
	bookings(t)
	handoff(t)
	print("SUMMARY ",errors," errors")
	quit(errors)
