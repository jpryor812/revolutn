extends SceneTree
## Exercise the actual journal callbacks, including purchases while paused.
var errors=0
var g

func _initialize():run.call_deferred()

func check(ok,description):
	print("PASS " if ok else "FAIL ",description)
	if not ok:errors+=1

func button(prefix):
	for b in g.ui.body.find_children("*","Button",true,false):
		if b.text.begins_with(prefix):return b
	return null

func words():
	return g.ui.body.find_children("*","Label",true,false).map(func(l):return l.text)

func click(prefix):
	var b=button(prefix)
	check(b and not b.disabled,prefix+" is available")
	if b and not b.disabled:b.pressed.emit()
	for i in 4:await process_frame

func run():
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	for i in 4:await process_frame
	g.paused=true
	var sim=g.economy
	g.s.erase("trade_intro")
	g.show_page("Production")
	for i in 4:await process_frame
	check(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,"No horizontal overflow")
	var labels=words()
	var grid_top=g.ui.body.find_child("CrateLedger",true,false)
	check(grid_top and grid_top.is_visible_in_tree(),"Operations includes the signed crate forecast")
	check(not sim.view.expanded and not button("Buy Donkey cart") and not button("Buy Wooden schooner") and not "New order" in labels,"Improvement details start collapsed")
	for title in ["Plant trees","Add farmers","Add packing house","Increase storage","Vehicles","Fleet & chart","Contracts"]:
		var both=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with(title))
		check(both.size()==2 and both[0].size.x<g.ui.scroll.size.x*.6 and both[0].global_position.y<grid_top.global_position.y and both[1].global_position.y>=grid_top.get_global_rect().end.y,"Compact Improve above and expandable row below forecast • "+title)
	var index=-1
	for prefix in ["Capacity","Crop","Picking","Packing","To dock","Shipments","Opening inventory","Closing inventory"]:
		var next=labels.find_custom(func(t):return t.begins_with(prefix))
		check(next>index,"In order • "+prefix)
		index=next
	var warning=g.ui.body.find_children("*","Label",true,false).filter(func(l):return "no staffed cart" in l.text)
	check(warning and warning[0].get_theme_color("font_color")==sim.view.RED,"Active cart constraint is red")
	check(not button("Sign") and not g.s.vehicles,"No imaginary cart in the order forecast")
	await click("Contracts")
	check(sim.view.expanded=="Shipping" and "New order" in words() and not button("Sign"),"Without a cart the expanded offers cannot be signed")
	for n in 2:
		var headers=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Contracts"))
		if headers.size()==2:headers[1].pressed.emit()
		for i in 4:await process_frame
		check(("New order" in words())==(n==1),"Row toggles contract details")
	await click("Vehicles")
	check(not "New order" in words() and button("Buy Donkey cart"),"Vehicle details replace contract details")
	check(g.page=="Production" and g.ui.scroll.scroll_vertical>0,"Vehicles jumps to the purchase rows")
	await click("Buy Donkey cart")
	check(g.page=="Production" and g.ui.scroll.scroll_vertical==0,"Return to revised capacity without changing pages")
	check(not words().any(func(t):return "no staffed cart" in t),"Constraint clears immediately")
	check(str(floori(sim.insights.haul)) in words() and str(floori(sim.insights.haul*4)) in words(),"Capacity reflects purchased transport per week and four weeks")
	var path=sim.visuals.path_for(sim,g.s.vehicles.front())
	check(path.size()>3 and path.front().distance_to(sim.road.first_store)<11. and path.back()==sim.road.first_pier,"Cart uses road from warehouse apron to dock")
	check(sim.road.chain[1].front()==sim.road.first_store and not (g.pos(g.sites("packing")[0]) in path),"Packing house excluded from freight route")
	await click("Contracts")
	await click("Sign")
	check(sim.e.signed.size()==1,"Sign a feasible order from the same sheet")
	g.show_page("Shipping")
	for i in 3:await process_frame
	check(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,"Shipping calendar fits half-width journal")
	check("Banana shipments\n(crates)" in words() and "Net revenue" in words(),"Ship and receipt calendar on Shipping")
	var trips=sim.itinerary()
	check(trips and words().any(func(t):return t.begins_with("Ships "+sim.view.calendar_date(trips.front().departure))),"Actual scheduled departure time shown")
	var deadline=sim.e.signed.front().due
	sim.e.signed.front().due=g.now()+.25
	g.ui.refresh()
	check("0 (%d)"%sim.e.signed.front().n in words() and sim.project()[0].short==sim.e.signed.front().n,"Short crates in parentheses on due day")
	sim.e.signed.front().due=deadline
	g.ui.refresh()
	var grid=g.ui.body.find_child("CrateLedger",true,false)
	var days=sim.project(6)
	for row in grid.get_children():
		if row.text!="Closing inventory":continue
		for i in days.size():
			check(grid.get_child(row.get_index()+1+i).text==str(days[i].close),"Closing stock matches day %d of signed forecast"%(i+1))
	g.show_page("Production")
	for i in 3:await process_frame
	await click("Fleet & chart")
	check("Havana in "+sim.view.eta(16) in words(),"Delivery duration in fleet quote")
	# One ready crate can take the only ship while the signed order
	# is filling. Its own arrival would be on time but strand the old order.
	await click("Contracts")
	var signed=sim.e.signed.front()
	signed.due=g.now()+30.
	sim.put(sim.e,1,"Cavendish",g.now(),"added")
	sim.e.lots.back().ready=1
	var extra=sim.e.offers.front()
	extra.hours=22
	extra.fruit="Cavendish"
	extra.n=1
	var due=signed.due
	signed.due=g.now()+.25
	var independent=sim.quote(extra)
	check(independent.landed==1 and independent.other_short==0 and not independent.delay,"A fruit order already impossible on its own does not block another buyer")
	signed.due=due
	check(sim.itinerary().any(func(r):return r.order==signed.id),"The signed order can still sail without the new buyer")
	var quote=sim.quote(extra)
	check(quote.landed==1 and quote.hours<30. and quote.other_short==signed.n,"Quote catches the cost to an earlier order after the new delivery arrives")
	g.ui.refresh()
	var risky=g.ui.body.find_children("*","Label",true,false).filter(func(l):return l.text==extra.city+" • Cavendish")
	check(risky.size()==1 and risky[0].get_parent().find_children("*","Button",false,false).is_empty() and words().any(func(t):return "Signed orders would be" in t),"Existing shortages prevent a green offer")
	await click("Fleet & chart")
	await click("Buy Wooden schooner")
	check(sim.e.fleet.size()==2 and "Wooden schooner   × 2" in words(),"Added ship and fleet capacity refresh together")
	await click("Add packing house")
	check(button("Place Packing house")!=null and "+240 crates/week" in words(),"Packing exposes its building shortcut")
	await click("Add farmers")
	await click("Open Hiring")
	check(g.page=="Hiring","Picking links to Hiring")
	g.show_page("Production")
	await click("Increase storage")
	check(button("Place Small warehouse") and button("Place Medium warehouse") and button("Place Large warehouse") and g.ui.body.find_children("*","TextureRect",true,false).size()>=3,"Storage uses the three illustrated construction tiles")
	check(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,"Operations storage fits the journal")
	await click("Instant build")
	check(g.build.instant() and words().any(func(t):return "$1000" in t and "Instant" in t),"Instant price refreshes on the tile")
	await click("Builder queue")
	await click("Place Small warehouse")
	check(not g.page and g.build.selected=="small_warehouse","Storage starts placement directly")
	g.build.cancel()
	g.show_page("Production")
	await click("Plant trees")
	await click("Place Banana grove")
	check(not g.page and g.build.selected=="farm","Grove purchase opens placement")
	g.build.cancel()
	g.workers("salesperson").front().focus="stand"
	g.place("stand",Vector2(-45,-46))
	g.town.stats()
	sim.e.signed.clear()
	sim.add_crates(12)
	g.s.hour=23.75
	sim.recompute()
	var start=sim.stock(sim.e)
	var projected=sim.project(2)
	check(projected[1].opening==start and projected[1].used>0 and projected[1].get("shops",0)>0 and sim.stock(sim.e)==start,"Ledger models shop sales without touching stock")
	g.s.hour=24.
	g.town.daily()
	sim.tick(.25)
	check(sim.e.today.opening==start and sim.e.today.used==projected[1].used and sim.e.today.shops==projected[1].shops,"Live shop use and proceeds match the ledger at midnight")
	print("SUMMARY ",errors," errors")
	quit(errors)
