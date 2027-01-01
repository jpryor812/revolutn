extends SceneTree
## Standalone council freight. Exercise actual journal actions and invoices.
const F=preload("res://scripts/town/freight.gd")
var panel
var errors=0

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func press(prefix):
	for b in panel.body.find_children("*","Button",true,false):
		if b.text.begins_with(prefix) and not b.disabled:
			b.pressed.emit()
			return true
	return false

func at(t,stamp):
	t.day=1+floori(stamp/1440.)
	t.minute=fposmod(stamp,1440.)
	F.tick(t)

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://village_roads.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	var t=m.estate.t
	var league=m.estate.league
	panel=m.management.panel
	t.set_facilities({"warehouse":1})
	t.book(3000,"finds","Freight test")
	var v=league.s.villages[0]
	v.owner=0
	v.seen[0]=true
	v.hired=t.day
	v.trouble=""
	v.rate=4
	league.refresh()
	var key=v.site
	var farm=t.civic.estates[key]
	var dock=F.buy_cart(t)
	check(F.needs_road(t) and not F.set_stops(t,dock,[key]) and not F.road(t,key) and not F.connect_site(t,key),"No route, upgrade or railway bypass before road construction")
	var sale={"id":990,"paid":0,"buyer":"Test export"}
	var before=t.money
	t.trade._pay(sale,250,"First receipt")
	check(t.money==before+240 and farm.funded==10 and not farm.has("paid_out"),"Export share reserved exactly once, not paid across an unbuilt road")
	farm.next=t.trade.now()+2500.
	check(not F.forecast(t,t.trade.now()+2400.,true),"No forecast delivery without a road")
	panel.open("Logistics")
	var host=Node3D.new()
	m.add_child(host)
	var land=m.world.terrain
	var ground=land.ground_material.get_shader_parameter("council_rect")
	F.draw_road(t,key,host,land)
	check(not host.has_node("FreightRoad"),"No hauling lane before building")
	var price=F.road_quote(t,key).cost
	before=t.money
	check(press("Build road") and F.road_open(t,key) and before-t.money==price and not F.build_road(t,key),"Build one priced road through Logistics")
	F.draw_road(t,key,host,land)
	check(host.has_node("FreightRoad") and land.ground_material.get_shader_parameter("council_rect").z>0,"Village visit paints the new road")
	host.free()
	check(ground==land.ground_material.get_shader_parameter("council_rect"),"Return clears the painted approach")
	check(F.needs_road(t) and F.service(t,key).is_empty(),"Road alone does not create a vehicle")
	check(press("Buy & route cart") and not F.needs_road(t) and F.domestic(F.routes(t)[dock]),"Add a dedicated cart without diverting the dock cart")
	if not F.service(t,key):
		quit(1)
		return
	for i in 3: await process_frame
	check(panel.scroll.get_h_scroll_bar().max_value<=panel.scroll.size.x+1,"Road and payment controls fit in the panel")
	var rig=F.routes(t)[F.service(t,key)[0]]
	var duplicate=F.buy(t,"small",key)
	F.tick(t)
	check(rig.driver!="" and rig.next>t.trade.now() and not farm.has("paid_out"),"Auto-crewed trip starts with no crops ready")
	t.trade._pay(sale,100,"Second receipt")
	var arrival=rig.next
	at(t,arrival+.01)
	check(farm.paid_out==10 and rig.cargo.is_empty(),"Only money authorized before departure arrives at the village")
	at(t,F.routes(t)[duplicate].next+.01 if F.routes(t)[duplicate].step==0 else t.trade.now())
	check(farm.paid_out==10,"Two simultaneous carts never double-pay the same share")
	var saved=t.save_state()
	t.load_state(JSON.parse_string(JSON.stringify(saved)))
	farm=t.civic.estates[key]
	rig=F.routes(t)[F.service(t,key)[0]]
	check(F.road_open(t,key) and farm.funded==14 and farm.paid_out==10,"Road and unpaid balance survive reload")
	farm.stock=[{"n":6,"origin":key,"born":t.trade.now(),"batch":"first","strain":"Gros Michel"}]
	farm.next=t.trade.now()+4000.
	var preview=F.forecast(t,t.trade.now()+3.*F.cycle(t,rig),true)
	check(preview and preview[0].n==6 and farm.stock[0].n==6 and farm.paid_out==10,"Forecast leaves partner money and fruit untouched")
	before=t.money
	for i in 3: at(t,rig.next+.01)
	check(farm.paid_out==14 and t.money==before,"Second payment arrives on next trip without a second deduction")
	check(t.crates_at("store").filter(func(c):return c.origin==key).size()==6 and farm.received==6,"Vehicle returns with all six real village crates")
	farm.inactive=true
	check(not F.operational(t,rig) and not F.build_road(t,key),"Suspended partners cannot serve a route")
	# A partner can be suspended while a loaded cart is already returning.
	var driver=t.person(rig.driver)
	driver.state="bonked"
	driver.bonked=30.
	rig.cargo=[{"n":1,"origin":key,"born":t.trade.now(),"batch":"last","strain":"Gros Michel"}]
	rig.step=rig.stops.size()
	rig.next=t.trade.now()+15.
	var last=rig.next
	F.tick(t)
	check(rig.driver!="" and rig.driver!=driver.id,"A replacement driver recovers a returning cart after suspension")
	at(t,last+.01)
	check(farm.received==7 and not rig.cargo and rig.driver=="" and rig.next<0,"The final load arrives without launching a new trip")
	print("VILLAGE ROADS FAILURES ",errors)
	quit(errors)
