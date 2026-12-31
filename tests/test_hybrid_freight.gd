extends SceneTree
## Timetables, perishable lots and charter partner districts. No live save.
const Town=preload("res://scripts/town/town.gd")
const F=preload("res://scripts/town/freight.gd")
const Paths=preload("res://scripts/town/freight_paths.gd")
const Stock=preload("res://scripts/core/inventory.gd")
var errors=0
var stores=[]

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func fresh():
	var t=Town.new()
	t.money=100000
	t.civic.shipping=true
	t.civic.routing="export"
	t.civic.sell_extra=false
	t.reserve=0
	t.stock=Stock.new()
	stores.append(t.stock)
	t.stock.set_counts({"wood":100,"stone":100,"scrap_metal":100})
	t.set_facilities({"warehouse":true})
	for worker in ["chencho","tomas"]:
		t.arrive_with(t.person(worker),"farmer",2)
		t.hire(worker,"farmer")
	return t

func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))

func advance(t,absolute):
	t.day=floori(absolute/1440.)+1
	t.minute=fposmod(absolute,1440.)
	F.tick(t)

func lot(key,n,at=360.):
	return {"origin":key,"batch":"harvest","born":at,"strain":"Gros Michel","n":n}

func prices():
	var t=fresh()
	check(F.buy(t,"truck")=="" and F.buy(t,"train")=="","Garage and station gate freight")
	check(F.project(t,"garage") and F.project(t,"station") and not F.project(t,"garage"),"Pay for facilities once")
	for row in [["small",300,16,2],["large",1000,36,6],["truck",6000,100,16],["train",30000,600,46]]:
		var before=t.money
		var id=F.buy(t,row[0])
		var r=F.routes(t)[id]
		check(before-t.money==row[1] and F.capacity(r)==row[2] and F.upkeep(r)==row[3],"Price, slots and upkeep • "+row[0])
		check(F.domestic(r) and F.assign(t,id,"chencho"),"Staff dock route "+row[0])
		var at=t.trade.now()
		var first=F.cycle(t,r)
		if row[0]=="small":
			check(not F.project(t,"paving") and F.project(t,"grading") and F.project(t,"paving"),"Road prerequisites")
			var paved=F.cycle(t,r)
			check(paved<first and F.project(t,"axles") and F.cycle(t,r)<paved,"Road and wheel improvements")
			var second=F.buy(t,"small")
			check(not F.assign(t,second,"chencho"),"Driver can work just one route")
			F.retire(t,second)
		advance(t,at+5.)
		check(r.next<0 and not r.cargo,"No buyer means no empty domestic trips")
		F.assign(t,id,"")
		F.retire(t,id)

func exports():
	var t=fresh()
	var id=F.buy(t,"large")
	var offer=t.trade.offers.front()
	var n=int(offer.crates)
	check(n==20 and t.trade.accept(offer.id),"Sign opening Havana buyer")
	for i in n: t._new_crate("store",t.VL.STOREHOUSE)
	F.tick(t)
	check(t.count("store")==n,"No driver cannot haul")
	check(F.assign(t,id,"chencho"),"Assign domestic driver")
	var free=t.storage_free()
	F.tick(t)
	check(t.count("rig")==n and t.storage_free()==free and t.trade.voyages.is_empty(),"Loading reserves real warehouse stock")
	check(not F.assign(t,id,"") and not F.retire(t,id),"Loaded vehicle locks route and driver")
	reload_town(t)
	var r=F.routes(t)[id]
	var hit=r.next
	t.civic.dock_blocked=true
	advance(t,hit)
	check(t.count("rig")==n and t.trade.voyages.is_empty(),"Blocked wharf retains loaded order")
	t.civic.dock_blocked=false
	advance(t,hit+30.)
	check(t.count("rig")==0 and t.count("sea")==n and t.trade.voyages.size()==1,"Reopened wharf launches one complete convoy")
	check(r.step==1 and not F.assign(t,id,""),"Driver busy during empty return")
	advance(t,r.next+.01)
	check(r.step==0 and F.assign(t,id,""),"Driver free after empty return")

func repeat_trip():
	var t=fresh()
	var id=F.buy(t,"small")
	var order=t.trade._offer_from(t.trade.port("havana"),"Two loads",32,6,2.)
	t.trade.offers.append(order)
	check(t.trade.accept(order.id) and F.assign(t,id,"chencho"),"Staff two-load order")
	for i in 32: t._new_crate("store",t.VL.STOREHOUSE)
	var r=F.routes(t)[id]
	var start=t.trade.now()
	var cycle=F.cycle(t,r)
	F.tick(t)
	var eta=r.next+cycle
	advance(t,start+cycle+.01)
	check(t.count("ship")==16 and t.count("rig")==16 and is_equal_approx(r.next,eta),"Empty return reloads at its scheduled time")
	t.person("chencho").state="bonked"
	advance(t,eta-20.)
	advance(t,eta+10.)
	check(t.storage_used()==32 and t.count("sea")==0,"Unavailable driver holds cargo and reservations")
	t.person("chencho").state="idle"
	advance(t,eta+20.)
	check(is_equal_approx(r.next,eta+40.),"Driver resumes with the remaining journey")
	advance(t,r.next)
	check(t.count("sea")==32 and r.delivered==32 and t.storage_used()==0,"Two loads ship once")

func held_stock():
	var t=fresh()
	var site={"name":"Piedra","capacity":16,"trees":4,"next":9000.,"defense":12,"distance":220,"stock":[lot("v1",12)]}
	t.civic.estates.v1=site
	F.District.initialize(t,site,"v1",{"gift":"metal"})
	var id=F.buy(t,"small")
	F.assign(t,id,"chencho")
	var r=F.routes(t)[id]
	for i in t.storage_limit(): t._new_crate("store",t.VL.STOREHOUSE)
	advance(t,r.next)
	advance(t,r.next)
	check(F.count(r.cargo)==12 and t.storage_free()==0,"Full warehouse holds partner load")
	site.inactive=true
	reload_town(t)
	for c in t.crates_at("store").slice(0,12): t._move(c,"eaten")
	advance(t,4680.)
	check(t.storage_free()==12 and not F.routes(t)[id].cargo and t.stock.count("scrap_metal")==100,"Expired held cargo earns no crates or district reward")

func mining():
	var t=fresh()
	var site={"name":"Piedra","capacity":16,"trees":4,"next":1800.,"defense":12,"distance":220,"stock":[lot("v1",16)]}
	t.civic.estates.v1=site
	F.District.initialize(t,site,"v1",{"gift":"metal"})
	check(F.District.daily(t,site)==32 and site.capacity==40,"Mining district output and warehouse")
	var id=F.buy(t,"small")
	check(F.assign(t,id,"chencho"),"Hire collector")
	var r=F.routes(t)[id]
	var at=t.trade.now()+F.cycle(t,r)
	var snap=JSON.stringify(t.civic)
	var incoming=F.forecast(t,at+.01)
	check(F.count(incoming)==16 and JSON.stringify(t.civic)==snap and t.stock.count("scrap_metal")==100,"Forecast is pure")
	advance(t,r.next+.01)
	check(F.count(r.cargo)==16 and t.stock.count("scrap_metal")==100,"No reward before unloading")
	site.inactive=true
	site.stock=[lot("v1",12)]
	advance(t,r.next+.01)
	check(t.count("store")==16 and t.stock.count("scrap_metal")==104,"Loaded goods return after political loss")
	reload_town(t)
	advance(t,at+700.)
	check(t.count("store")==16 and F.count(t.civic.estates.v1.stock)==12 and t.stock.count("scrap_metal")==104,"No second reward or collection")
	check(F.routes(t)[id].next<0 and F.set_stops(t,id,[F.DOCK]),"Inactive route parks, then may switch to the dock")

func fishing():
	var t=fresh()
	t.civic.bay="home"
	var site=F.active(t).bay
	check(F.food_bonus(t)==4 and site.next==t.trade.now()+360.,"Fishing benefit and daily crop clock")
	advance(t,site.next)
	check(F.count(site.stock)==9,"Bahía produces one quarter of daily output in six hours")
	site.stock=[lot("bay",12,t.trade.now())]
	var id=F.buy(t,"small")
	F.assign(t,id,"chencho")
	var r=F.routes(t)[id]
	for i in t.storage_limit()-12: t._new_crate("store",t.VL.STOREHOUSE)
	advance(t,r.next+.01)
	advance(t,r.next+.01)
	check(t.storage_free()==0 and site.collected==12 and F.count(site.bonus_stock)==3,"Full store defers fishing bonus")
	reload_town(t)
	for x in t.crates_at("store").slice(0,3): t._move(x,"eaten")
	F.tick(t)
	F.tick(t)
	check(t.storage_free()==0 and t.civic.estates.bay.collected==12 and t.civic.estates.bay.received==15,"Fishing bonus released once")

class FlatTerrain:
	extends RefCounted
	func ground_height(_x,_y): return 1.

func routes():
	var t=fresh()
	var graph=F.map()
	var home=graph.network.get_closest_point(F.Map.YARD)
	var connected=true
	for position in [Vector2(-325,-312),Vector2(335,-490),Vector2(-790,-1548),Vector2(250,-180),Vector2(-615,-326),Vector2(-939,105),Vector2(968,-536),Vector2(-988,-347),Vector2(496,-836),Vector2(-394,-1711),Vector2(668,-1625),Vector2(-482,-934),Vector2(-36,-1593),Vector2(803,24),Vector2(61,-752),Vector2(-71,-1290)]:
		var to=graph.network.get_closest_point(position)
		if graph.network.get_id_path(home,to).is_empty():
			print("Unreachable ",position)
			connected=false
	check(connected,"Every outlying council joins the main road network")
	var paths=Paths.new()
	var root_node=Node3D.new()
	paths.setup(FlatTerrain.new(),root_node)
	var dock=paths.route(t,["",F.DOCK],false)
	check(absf(dock.get_baked_length()-graph.meters(t,"",F.DOCK))<6.,"Rendered dock lane follows the same dispatch path")
	check(dock.get_point_position(dock.point_count-1).distance_to(Vector3(1,1,102))<1.,"Rig reaches dock apron")
	t.civic.estates.ridge={"name":"Ridge","xy":[-96,-476]}
	t.civic.north_bridge=false
	var detour=graph.meters(t,"","ridge")
	var long_lane=paths.route(t,["","ridge"],false)
	F.connect_site(t,"ridge")
	var train=F.routes(t)
	var rail_id=F.buy(t,"train")
	var rail_time=F.cycle(t,train[rail_id])
	F.repair_crossing(t)
	check(is_equal_approx(rail_time,F.cycle(t,train[rail_id])) and not graph.rail_bridge(t,"","ridge"),"Existing rail stays on its original alignment")
	var direct=graph.meters(t,"","ridge")
	var short_lane=paths.route(t,["","ridge"],false)
	check(detour>direct+100. and long_lane.get_baked_length()>short_lane.get_baked_length()+100.,"Bridge repair shortens both timetable and rendered path")
	check(is_equal_approx(paths.route(t,["","ridge"],false,false).get_baked_length(),long_lane.get_baked_length()),"A rig already on the detour finishes its own leg")
	F.project(t,"station")
	paths.update_tracks(t)
	check(not paths.pending.is_empty(),"Station lays a connected rail spur")
	root_node.free()

func _initialize():
	routes()
	prices()
	exports()
	repeat_trip()
	held_stock()
	mining()
	fishing()
	for stock in stores: stock.free()
	print("SUMMARY ",errors," errors")
	quit(errors)
