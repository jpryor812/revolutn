extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Freight=preload("res://scripts/town/freight.gd")
var t=Town.new()
var failures=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func reload_fixture():
	var data=JSON.parse_string(JSON.stringify(t.save_state()))
	t=Town.new()
	t.load_state(data)
func until(at):
	while t.trade.now()<at:
		t.tick(1.,0.5)
		if t.minute>=1440:
			t.next_day()
			t.payday()
func _initialize():
	for q in t.plants(): t.chop(q.i)
	t.civic.sell_extra=false
	t.civic.bay="home"
	t.civic.partners=1
	t.civic.projects.grove=6
	t.civic.routing="export"
	t.reserve=0
	t.hire("chencho","farmer")
	t.person("nico").arrives=1
	t.hire("nico","farmer")
	var rig=Freight.buy(t,"pack")
	check(Freight.assign(t,rig,"nico") and t.field_farmers().size()==1,"One farmer drives")
	var tr=t.trade
	var o=tr._offer_from(tr.port("havana"),"Island Produce",4,25,1.)
	o.due=4000
	tr.offers=[o]
	check(tr.accept(o.id),"Order signed")
	var plan=tr.capacity_plan()
	print(plan)
	var lot=Freight.forecast(t,960)[0]
	until(ceil(lot.at)-1)
	check(Freight.count(Freight.routes(t)[rig].cargo)==4,"Loaded before save")
	reload_fixture()
	until(960)
	check(t.count("store")==4 and t.crates[0].origin=="bay" and t.crates[0].born==lot.born,"Forecast arrival and original age")
	until(1440)
	check(t.count("sea")==4 and plan[o.id].left==0,"Expected cargo sails")
	reload_fixture()
	until(2878)
	check(not t.ledger.any(func(x):return x.kind=="sales"),"No early payment")
	until(2879)
	check(t.ledger.any(func(x):return x.kind=="sales" and x.minute==1439),"Paid at 11:59 pm")
	until(2880)
	print(t.ledger)
	check(t.ledger.any(func(x):return x.kind=="sales" and x.amount>=100),"Paid shipment")
	check(t.ledger.any(func(x):return x.kind=="dividends" and x.amount==-3),"Partner share")
	check(t.ledger.filter(func(x):return x.kind=="wages").size()==4,"Two hires and two paydays")
	var balance=t.money
	reload_fixture()
	t.payday()
	t.trade.tick()
	Freight.tick(t)
	check(t.money==balance and t.ledger.reduce(func(n,x):return n+x.amount,100)==balance,"Balanced cash after replay")
	quit(failures)
