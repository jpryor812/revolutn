extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
class Tower extends Node3D:
	var key:String
const Train=preload("res://scripts/town/job_training.gd")
var failures:=0

func check(value:bool, label:String):
	print(("PASS " if value else "FAIL ")+label)
	if not value: failures+=1

func _initialize():
	run.call_deferred()

func run():
	var Community=load("res://scripts/town/community.gd")
	var t=Town.new()
	t.set_facilities({"warehouse":1})
	check(t.hire("chencho","farmer"),"Farmer hired")
	var p=t.person("chencho")
	var initial=t.own_level(p,"farmer")
	var total=Train.remaining(t,p,"farmer")
	Train.advance(t,total*.5)
	t.assign(p.id,"idle",-1,true)
	Train.advance(t,total)
	check(Train.remaining(t,p,"farmer")==total*.5,"Half-trained, idle pauses")
	t.assign(p.id,"farmer",-1,true)
	t.civic.school=true
	Train.advance(t,total/3.)
	check(t.own_level(p,"farmer")==initial+1,"School completes remaining half in one third")
	check(t.own_level(p,"botanist")==1,"Other craft unchanged")
	t.assign(p.id,"botanist",-1,true)
	var s={}
	check(Lab.research_days(t,"Cavendish")==0,"Bench required")
	t.civic.facilities={"research_bench":1}
	p.arrives=t.day+1
	check(Lab.research_days(t,"Cavendish")==0 and not Train.active(t),"Future staff cannot research or train")
	p.arrives=t.day
	var duration=Lab.research_days(t,"Cavendish")
	check(duration==30,"Entry lab schedule")
	t.civic.profession_perks={"botanist":true,"recruiter":true}
	duration=Lab.research_days(t,"Cavendish")
	check(duration>0 and duration<30,"Botany specialist")
	for day in range(1,duration):
		Lab.charter_day(t,s,day)
		Lab.charter_day(t,s,day)
	check(Lab.remaining(t,s,"Cavendish")==1,"One research advance per morning")
	check(Lab.charter_day(t,s,duration)=="Cavendish","Research completes on schedule")
	var comm=Community.new()
	comm.t=t
	t.civic.radios=2
	check(t.assign(p.id,"recruiter",-1,true),"Recruiter assigned")
	var duration_one=Community.radio_period(t,p)
	check(is_equal_approx(duration_one,(168.-t.radio_hours(p))*60.*.85),"Radio specialist")
	var a=Tower.new()
	var b=Tower.new()
	a.key="a"
	b.key="b"
	comm.structures={"radio_post":[a,b]}
	comm.live[a]=true
	comm.broadcast_for(duration_one*.5)
	comm.live.erase(a)
	t.civic.radios=0
	comm.broadcast_for(duration_one)
	check(not Train.active(t) and t.civic.radio_progress.a==.5,"Power outage pauses recruiter training and broadcasts")
	var restored=Town.new()
	restored.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	t=restored
	comm.t=t
	t.civic.radios=1
	comm.live[b]=true
	comm.broadcast_for(duration_one*.25)
	check(t.civic.radio_progress.a==.5 and t.civic.radio_progress.b==.25,"Independent tower progress")
	comm.live.erase(b)
	comm.live[a]=true
	comm.broadcast_for(duration_one*.5)
	check(comm.arrival()!="","First tower resumes and brings settler")
	for obj in [a,b,comm.badge,comm.flash,comm.clocks.sim,comm.clocks,comm]:obj.free()
	t=Town.new()
	t.set_facilities({"warehouse":1})
	t.civic.shops={"stand":[0,0]}
	t.reserve=0
	check(t.hire("chencho","stand"),"Clerk hired")
	t._new_crate("store",t.VL.STOREHOUSE)
	var customers=t.Shops.visitors(t,"stand")
	var out=t.trade.project(2)
	var starting=t.money
	t.minute=1190.
	t.Shops.run(t)
	check(customers>0 and t.Shops.remaining_units(t)==30-customers,"Only sold units consumed")
	check(t.money-starting==out.daily[0].shops.get("stand",-1),"Forecast matches closing till")
	t.Shops.run(t)
	check(t.Shops.remaining_units(t)==30-customers,"Cannot replay visits")
	t.day+=5
	t.Shops.run(t)
	check(t.Shops.remaining_units(t)==0 and t.civic.get("retail_spoiled",0)==30-customers,"Opened fruit expires")
	t=Town.new()
	t.set_facilities({"warehouse":1})
	t.civic.shops={"stand":[0,0]}
	t.civic.known_customers=600
	t.hire("chencho","stand")
	p=t.person("chencho")
	var cap=(4+t.level(p,"stand"))*30
	check(t.Shops.visitors(t,"stand")==cap,"Large market capped by clerk grade")
	Train.advance(t,Train.remaining(t,p,"stand")-60.)
	for i in 10: t._new_crate("store",t.VL.STOREHOUSE)
	t.reserve=0
	var before=hash(t.save_state())
	out=t.trade.project(1)
	check(hash(t.save_state())==before,"Projected promotions do not train real workers")
	check(out.daily[0].shops.get("stand",-1)==(cap+30)/2,"Forecast advances clerk training")
	t.reserve=9
	t.minute=1190.
	t.Shops.run(t)
	check(t.count("store")==9 and t.civic.shop_sales.stand.sales==30,"High demand cannot consume reserved crates")
	test_shared_stock()
	print("WORKFORCE FAILURES ",failures)
	quit(failures)

func test_shared_stock():
	var t=Town.new()
	t.set_facilities({"warehouse":1})
	t.reserve=0
	t.civic.shops={"stand":[0,0],"rum":[1,0]}
	t.civic.known_customers=76
	t.civic.founder={"31":true}
	check(t.hire("chencho","stand") and t.hire("tomas","rum"),"Both storefronts staffed")
	var fruit=t._new_crate("store",t.VL.STOREHOUSE)
	fruit.strain="Plantain"
	fruit.origin="farm"
	fruit.born-=180.
	var hold=t._new_crate("store",t.VL.STOREHOUSE)
	hold.reserved="ship"
	t.minute=532.
	t.Shops.run(t)
	var part=t.civic.retail_lot.duplicate(true)
	var till=t.civic.shop_sales.duplicate(true)
	var cash=t.money
	var fraction=t.civic.retail_fraction
	var saved=JSON.parse_string(JSON.stringify(t.save_state()))
	var live=Town.new()
	live.load_state(saved)
	check(live.civic.retail_lot==JSON.parse_string(JSON.stringify(part)) and part.born==fruit.born and part.origin=="farm" and live.civic.retail_fraction==fraction,"Opened lot and fractional cash survive reload")
	var before=hash(live.save_state())
	var forecast=live.trade.project(1).daily[0].shops
	check(before==hash(live.save_state()),"Forecast leaves opened stock and till untouched")
	for minute in range(533,1200):
		live.minute=minute
		live.Shops.run(live)
	t.minute=1190.
	t.Shops.run(t)
	check(JSON.parse_string(JSON.stringify(t.civic.shop_sales))==JSON.parse_string(JSON.stringify(live.civic.shop_sales)) and t.civic.retail_fraction==live.civic.retail_fraction,"Single settlement and minute visits share scarce fruit equally")
	check(live.civic.shop_sales.stand.sales==15 and live.civic.shop_sales.rum.sales==15 and live.count("store")==1,"Each pool shares the crate and protects the shipment")
	for id in till:
		check(forecast[id]==live.civic.shop_sales[id].income-till[id].income,"Projected and live receipts match for "+id)
	check((live.money-cash)*1000+live.civic.retail_fraction-fraction==part.units/2*150*13,"Each remaining pair sells at variety prices with the founder bonus")
