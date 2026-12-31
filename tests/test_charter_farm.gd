extends SceneTree
## Unit-level accounting and storage checks, using real Town IDs via JSON.
const Town=preload("res://scripts/town/town.gd")
const Stock=preload("res://scripts/core/inventory.gd")
const Office=preload("res://scripts/town/charter_office.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
var errors=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func balance(racks):
	var t=Town.new()
	t.set_facilities({"warehouse":true,"rack":racks})
	t.minute=0.
	var added=[]
	for i in 3:
		var n=mini(50,t.storage_free())
		for j in n:t._append_crate("store",t.VL.STOREHOUSE)
		added.append(n)
		if i<2: t.next_day()
	check(added==([50,50,20] if racks else [50,30,0]),"Daily stock reconciliation "+str(added))
	check(t.storage_used()==t.storage_limit() and t.storage_free()==0,"All spaces occupied")
	t._move(t.crates[0],"ship",t.VL.DOCK)
	check(t.storage_free()==0 and t.count("ship")==1,"A staged crate still holds its space")
	var clone=Town.new()
	clone.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	check(clone.storage_free()==0 and clone.count("ship")==1 and clone.crates[0].born==0.,"Staged fruit survives JSON")
	t.next_day()
	check(t.count("spoiled")==50 and t.storage_free()==50,"Only the oldest lot expires")

func age():
	var t=Town.new()
	t.set_facilities({"warehouse":true,"icehouse":true})
	var first=t._new_crate("store",t.VL.STOREHOUSE)
	t.minute+=120.
	t._move(first,"ship",t.VL.DOCK)
	t.minute+=60.
	t.set_facilities({"warehouse":true})
	check(is_equal_approx(t.trade.age(first),135.),"Cold storage preserved the first three hours at 75% age")
	t.minute+=60.
	t._move(first,"store")
	check(is_equal_approx(t.trade.age(first),195.),"No age reset at the pier")
	t.set_facilities({"warehouse":true,"icehouse":true,"industrial":true})
	check(is_equal_approx(t.storage_rate(),.5),"Industrial cooling extends 72 hours to 144")
	t.civic.founder={"29":true}
	check(t.trade.shelf_minutes()==5760.,"Preservation grants 24 storage hours before cooling")

func split_and_reload():
	var t=Town.new()
	t.buy_plot()
	t.civic.shipping=true
	t.set_facilities({"warehouse":1})
	t.money=100000
	for target in [2,3,5,10]:
		var before=t.money
		var price=t.yield_price()
		check(t.upgrade_yield() and before-t.money==price and t.yield_size()==target,"Harvest tier %d paid once"%target)
	t.harvest(t.plants()[0].i)
	check(t.crates.size()==10,"Ten individual crates from one commercial harvest")
	if t.crates.size()!=10: return
	var batch=t.crates[0].batch
	var ids={}
	for i in 10:
		var x=t.crates[i]
		t._move(x,"ship" if i<4 else "store")
		ids[x.id]=x.at
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	check(t.count("store")==6 and t.count("ship")==4 and t.storage_used()==10,"Six stored and four staged use ten spaces after reload")
	var preserved=ids.size()==10 and t.crates.size()==10
	for x in t.crates:
		if ids.get(x.id)!=x.at or x.batch!=batch: preserved=false
		ids.erase(x.id)
	check(preserved and ids.is_empty(),"Split batch retains every unique crate ID and location")

func daily_output():
	var t=Town.new()
	t.buy_plot()
	check(t.grow_minutes()==360. and t.shots_per_crate()==30 and t.Shops.UNITS==30,"Six hours per tree and 30 bananas per crate")
	for i in 2:
		t.suckers+=1
		t.plant_at(t.next_free_plot())
	check(t.storage_limit()==0 and not t.harvest(t.plants()[0].i),"No warehouse means no commercial harvest")
	t.set_facilities({"warehouse":1})
	t._grow(360.)
	check(t.forecast()==64,"16 mature trees forecast 64 base crates")
	for cycle in 4:
		for tree in t.plants():
			var id=t.harvest(tree.i)
			if id: t._move(t.crate(id),"landed")
		check(t.forecast()==64,"Freshly picked trees include the fourth harvest at 24 hours")
		t._grow(359.)
		check(t.plants().all(func(q):return q.stage<3),"No premature bloom")
		t._grow(1.)
	check(t.crates_grown()==64 and t.plants().all(func(q):return q.stage==3),"64 physical crates in four cycles")
	check(t.storage_limit()==80 and t.daily_potential()==64.,"Small warehouse and steady field output")
	t.set_facilities({"warehouse":2,"extension":1,"depot":1})
	check(t.storage_limit()==640,"Repeated warehouses stack with independent medium and large stores")
	var before=t.money
	check(t.dividend() and t.money==before-2*t.present().size() and not t.dividend(),"One optional $2 dividend per citizen")
	var cash=t.money
	t.expand()
	check(t.capacity()==20 and t.money==cash-50 and t.next_free_plot()>=0,"First expansion adds four usable plots")
	t.expand()
	t.expand()
	check(t.capacity()==24 and t.money==cash-150 and t.expansion_price()==0,"Second expansion caps general plots")

func crop_timing():
	var t=Town.new()
	t.start_company()
	t.buy_plot()
	for i in 2:
		t.suckers+=1
		t.plant_at(t.next_free_plot())
	t.set_facilities({"warehouse":1})
	check(t.plants().size()==16 and t.grow_minutes()==280. and is_equal_approx(t.daily_potential(),16.*1440./280.),"Four level-two farmers save eighty minutes")
	var plant=t.plants().back()
	for step in 19: t._grow(15.)
	check(plant.stage==3 and t.harvest(plant.i)>0 and is_equal_approx(t.minutes_left(plant),275.),"Quarter-hour forecasts preserve the five minutes after bloom")
	for step in 275: t._grow(1.)
	check(plant.stage==3,"The next crop matures on the exact minute")

func _initialize():
	crop_timing()
	daily_output()
	split_and_reload()
	var t=Town.new()
	t.stock=Stock.new()
	t.stock.reset()
	check(t.money==1000 and t.stock.count("wood")==5 and t.stock.count("stone")==5 and t.stock.count("scrap_metal")==5,"One opening charter")
	check(t.material_bill("scrap_metal",1)==4 and t.material_bill("stone",1)==6 and t.material_bill("wood",1)==2 and t.crate_cost("")==30,"Hale list prices")
	check(Town.wage_at(2)==8 and Town.wage_at(7)==18,"Daily wage scale")
	check(t.buy_plot() and t.hire("chencho","farmer") and t.money==892 and not t.wages_due(),"First day paid on hiring")
	t.stock.add("scrap_metal",12)
	var warehouse=Catalog.get_def("warehouse")
	check(warehouse.price==50 and warehouse.cost=={"wood":12,"stone":4},"Warehouse bill")
	t.civic.shipping=true
	t.set_facilities({"warehouse":true})
	check(t.plants().size()==14 and t.capacity()==16,"14 trees and two open planting sites")
	for i in 2:
		t.suckers+=1
		check(t.plant_at(t.next_free_plot()),"Plant in the original grove")
	check(t.plants().size()==16 and t.yield_size()==1 and t.grow_minutes()==340.,"One crate per tree, level two saves 20 minutes")
	t.day=2
	t._grow(1440.)
	for q in t.plants(): t.harvest(q.i)
	check(t.civic.harvest_today==16 and t.crates_grown()==16,"Pick and pack 16 unique crates")
	check(t.farmer_capacity()<95 and t.packing_capacity()==240,"Travel reduces field capacity")
	t.civic.founder={"14":true,"1":true}
	check(t.material_bill("wood",10)==17 and t.crate_cost("")==26 and t.packing_capacity()==360,"Single founder discount and packing improvement")
	t.book(1500,"finance","Advance")
	check(t.summary().net==1500 and not t.summary().sales,"Credit is cash and never exports")
	check(Office.eligible([7500,4,6,0],1) and not Office.eligible([34999,10,24,1],2) and Office.eligible([95000,18,60,2],3),"Office gates")
	t.stock.free()
	balance(0)
	balance(1)
	age()
	print("CHARTER FARM FAILURES ",errors)
	quit(errors)
