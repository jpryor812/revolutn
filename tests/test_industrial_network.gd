extends SceneTree
## Independent timetable and freight reconciliation over a straight 600m round trip.
const Town=preload("res://scripts/town/town.gd")
const Freight=preload("res://scripts/town/freight.gd")
var errors=0
func check(value,label):
	print("PASS " if value else "FAIL ",label)
	if not value: errors+=1

func fresh(n=4):
	var t=Town.new()
	t.minute=0.
	t.money=100000
	t.set_facilities({"warehouse":true,"rack":3})
	for worker in ["chencho","tomas"]:
		t.arrive_with(t.person(worker),"farmer",4)
		t.hire(worker,"farmer")
	var distance=0
	for key in ["a","b","c","d"]:
		distance+=150
		t.civic.estates[key]={"distance":distance,"name":key,"trees":0,"next":360.,"capacity":1000,"defense":12,
			"stock":[{"born":0.,"n":n,"origin":key,"strain":"Gros Michel","batch":"lot"+key}]}
	return t

func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func speeds():
	for spec in [["pack",400,4],["small",300,12],["large",300,24],["truck",120,60]]:
		var t=fresh(72)
		var id=Freight.buy(t,spec[0])
		var rig=Freight.routes(t)[id]
		check(Freight.set_stops(t,id,["d"]) and Freight.assign(t,id,"chencho"),"Staff "+spec[0])
		check(is_equal_approx(Freight.cycle(t,rig),float(spec[1])),spec[0]+" speed")
		t.minute=spec[1]-.01
		Freight.tick(t)
		check(t.crates.is_empty() and Freight.count(rig.cargo)==spec[2],"No early drop and correct load "+spec[0])
		t.minute+=.01
		Freight.tick(t)
		check(t.crates.size()==spec[2] and Freight.count(t.civic.estates.d.stock)==72-spec[2],"Capacity retains excess "+spec[0])

func trains():
	var t=fresh(150)
	check(Freight.buy(t,"train")=="","Cannot buy a train without track")
	var before=t.money
	for key in ["a","b","c","d"]:
		check(Freight.connect_site(t,key) and not Freight.connect_site(t,key),"Connect exactly once "+key)
	check(before-t.money==1800 and t.civic.track.d.parent=="c","No repeat charge on shared segments")
	var id=Freight.buy(t,"train")
	var rig=Freight.routes(t)[id]
	for i in 3: check(Freight.add_car(t,id),"Attach car")
	check(not Freight.add_car(t,id) and rig.paid==22500 and Freight.capacity(rig)==600 and Freight.upkeep(rig)==32,"Four cars paid and maintained")
	check(Freight.set_stops(t,id,["a","d","b","c"]) and not Freight.set_stops(t,id,["a","a"]),"Edit schedule and reject repeat stops")
	check(Freight.optimize(t,id) and rig.stops==["a","b","c","d"],"Shorten backtracking")
	check(Freight.assign(t,id,"chencho") and t.field_farmers().size()==1 and is_equal_approx(Freight.cycle(t,rig),30.),"One train driver, 600m in 30m")
	t.minute=8.
	Freight.tick(t)
	check(Freight.count(rig.cargo)==300 and not Freight.set_stops(t,id,["d"]),"In transit with two pickups")
	reload_town(t)
	rig=Freight.routes(t)[id]
	t.civic.track.c.broken=true
	t.minute=30.
	Freight.tick(t)
	check(rig.step==2 and Freight.count(rig.cargo)==300 and t.crates.is_empty(),"Severed line halts train with cargo")
	check(Freight.connect_site(t,"c"),"Repair severed line")
	t.minute=60.
	Freight.tick(t)
	check(t.crates.size()==600 and t.civic.get("rail_moved",false),"Four village pickups delivered once")
	for key in ["a","b","c","d"]:
		check(t.crates.filter(func(x):return x.origin==key and x.batch=="lot"+key).size()==150,"Preserves lot "+key)

func parallel():
	var t=fresh(19)
	var first=Freight.buy(t,"small")
	var other=Freight.buy(t,"small")
	check(Freight.assign(t,first,"chencho") and not Freight.assign(t,other,"chencho") and Freight.assign(t,other,"tomas"),"No double staffing")
	check(Freight.set_stops(t,first,["a","b"]),"Add secondary stop")
	var planned=Freight.forecast(t,150.)
	t.minute=150.
	Freight.tick(t)
	check(t.crates.size()==19 and Freight.count(planned)==19 and Freight.count(t.civic.estates.b.stock)==19,"Full vehicle skips next lot, parallel cart takes seven")
	check(Freight.routes(t)[other].step==0 and Freight.routes(t)[first].step==0,"Both loop back independently")

func consolidation():
	var t=fresh()
	var a=Freight.buy(t,"pack")
	var b=Freight.buy(t,"small")
	Freight.set_stops(t,b,["b"])
	Freight.assign(t,a,"chencho")
	Freight.assign(t,b,"tomas")
	check(t.field_farmers().is_empty(),"Two separate pickups tie up two workers")
	for k in ["a","b"]: Freight.connect_site(t,k)
	var id=Freight.buy(t,"train")
	Freight.set_stops(t,id,["a","b"])
	var before=t.money
	check(Freight.retire(t,a) and Freight.retire(t,b) and t.money==before,"Retiring both rigs creates no resale income")
	check(Freight.assign(t,id,"chencho") and t.field_farmers().size()==1 and not Freight.assigned(t,t.person("tomas")),"Shared train frees redundant driver")
	reload_town(t)
	t.minute=15.
	Freight.tick(t)
	check(t.crates.size()==8 and Freight.routes(t).size()==1 and t.civic.drivers.size()==1,"After reload only consolidated route runs")

func broken_start():
	var t=fresh()
	Freight.connect_site(t,"a")
	var id=Freight.buy(t,"train")
	t.civic.track.a.broken=true
	var assigned=Freight.assign(t,id,"chencho")
	check(not assigned or is_finite(Freight.routes(t)[id].next),"No infinite trip timestamp before dispatch")
	Freight.connect_site(t,"a")
	if not assigned: Freight.assign(t,id,"chencho")
	t.minute=9.
	Freight.tick(t)
	check(t.crates.size()==4,"Dispatch resumes after repair at origin")

const Stock=preload("res://scripts/core/inventory.gd")
const Supply=preload("res://scripts/town/supply.gd")
func gifts():
	var t=fresh()
	var stock=Stock.new()
	stock.reset()
	t.stock=stock
	var site=t.civic.estates.a
	site.stock.clear()
	site.capacity=8
	var start=stock.count("wood")
	var watches=t.civic.get("watch",0)
	check(not Supply.queue(t,"a","invalid",1) and not Supply.queue(t,"a","wood",0),"Reject unknown goods and zero lots")
	check(Supply.queue(t,"a","wood",5) and Supply.queue(t,"a","fruit",2) and Supply.queue(t,"a","watch",1),"Queue mixed partner shipment")
	check(not Supply.queue(t,"a","leather",1),"All goods consume shared estate capacity")
	var id=Freight.buy(t,"pack")
	Freight.assign(t,id,"chencho")
	var loads=Freight.forecast(t,200)
	check(Freight.count(loads)==2 and loads[0].at==200 and loads[0].strain=="Gros Michel","Goods take vehicle slots and delay fruit without inflating forecasts")
	check(stock.count("wood")==start and Freight.count(site.stock)==8,"Forecast leaves inventory unchanged")
	t.minute=50.
	Freight.tick(t)
	check(Freight.count(Freight.routes(t)[id].cargo)==4 and Freight.count(site.stock)==4,"Split nonfruit lot at donkey capacity")
	reload_town(t)
	t.minute=100.
	Freight.tick(t)
	check(stock.count("wood")==start+4 and t.crates.is_empty(),"Material-only unload creates no fruit")
	t.minute=200.
	Freight.tick(t)
	reload_town(t)
	Freight.tick(t)
	check(stock.count("wood")==start+5 and t.civic.get("watch",0)==watches+1 and t.crates.size()==2,"Mixed unload credits each inventory exactly once")
	check(t.crates.all(func(x):return x.origin=="a" and x.packed==0.),"Gift fruit does not refresh on delivery")
	stock.free()

func lost_stops():
	var t=fresh()
	var id=Freight.buy(t,"large")
	Freight.set_stops(t,id,["a","b","c"])
	Freight.assign(t,id,"chencho")
	t.civic.estates.a.inactive=true
	t.civic.estates.b.inactive=true
	check(not Supply.queue(t,"a","fruit",2),"Former partners send no new gifts")
	check(Freight.toggle_stop(t,id,"d") and Freight.routes(t)[id].stops==["c","d"],"Editing removes two inactive stops")
	t.minute=120.
	Freight.tick(t)
	t.civic.estates.d.inactive=true
	reload_town(t)
	t.minute=300.
	Freight.tick(t)
	check(t.crates.size()==4 and t.crates.all(func(x):return x.origin=="c"),"Skip a partner lost mid-route without dropping prior cargo")
	check(Freight.count(t.civic.estates.d.stock)==4,"Lost partner retains undelivered stock")

func _initialize():
	gifts()
	lost_stops()
	broken_start()
	consolidation()
	speeds()
	trains()
	parallel()
	print("SUMMARY ",errors," errors")
	quit(errors)
