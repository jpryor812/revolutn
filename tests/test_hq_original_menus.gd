extends "res://tests/test_hq_controls.gd"
## Exercise Commerce through the estate scene. Use unusual quantities so a
## canned example, or a screen still reading the old town, cannot pass.
var journal_script
var investment_script
var icon_script
func labels(node):
	return node.find_children("*","Label",true,false).filter(func(l):return l.is_visible_in_tree()).map(func(l):return l.text)

func settled():
	for i in 5:await process_frame

func layout(tag):
	var sc=g.ui.scroll
	verify(sc.get_h_scroll_bar().max_value<=sc.size.x+2,tag+" fits the journal without horizontal scrolling")
	if DisplayServer.get_name()=="headless":return
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("user://classic-"+tag+".png")

func cards():
	return g.ui.body.find_children("*","PanelContainer",true,false).filter(func(c):
		if not c.is_visible_in_tree():return false
		var words=labels(c)
		return "Listed crates" in words and "Net revenue" in words and "Sailing" in words)

func offer(n):
	for card in cards():
		if str(n) in labels(card):return card
	return null

func check_forecast():
	verify(labels(g.ui.body).any(func(t):return "Expected banana crates" in t),"The original crate forecast is on Shipping")
	var ledger=g.ui.body.find_child("CrateLedger",true,false)
	verify(ledger is GridContainer and ledger.columns==7,"Six daily columns beside the row heading")
	if not ledger or ledger.columns!=7:return
	verify(labels(g.ui.body).find("Port and production capacity")<labels(g.ui.body).find("Expected banana crates") and labels(g.ui.body).find("Expected banana crates")<labels(g.ui.body).find("Listed crates"),"Capacity, then forecast, then contracts")
	var days=g.economy.project(6)
	var tested=false
	for row in ledger.get_children():
		if not row is Label:continue
		if row.text!="Closing inventory":continue
		tested=true
		for d in days.size():
			verify(ledger.get_child(row.get_index()+d+1).text.to_int()==days[d].close,"Real projected ending stock on day %d"%(1+d))
	verify(tested,"Carryover row present")
	g.ui.scroll.ensure_control_visible(ledger)
	await settled()
	layout("Forecast")

func check_fleet():
	var sim=g.economy
	var icons=g.ui.body.find_children("*","Control",true,false).filter(func(i):return i.get_script()==load("res://scripts/ui/boat_icon.gd") and i.is_visible_in_tree())
	verify(icons.map(func(i):return i.kind)==sim.HULLS.keys(),"One original ship illustration per current hull")
	var buy=null
	for b in g.ui.body.find_children("*","Button",true,false):
		if is_instance_of(b,investment_script) and b.change==["boat","schooner"]:buy=b
	var cost=sim.equipment_cost(sim.HULLS.schooner[1])
	verify(buy and not buy.disabled and str(cost) in buy.text.replace(",",""),"Schooner price uses the current economy")
	if not buy:return
	var before=g.s.cash
	var slots=sim.slots()
	var records=sim.e.duplicate(true)
	g.ui.scroll.ensure_control_visible(buy)
	await settled()
	buy.grab_focus()
	await create_timer(.35,true,false,true).timeout
	var popup=buy.popup
	verify(is_instance_valid(popup) and popup.is_visible_in_tree(),"Focus opens the original purchase comparison")
	if is_instance_valid(popup):
		var words=labels(popup)
		for field in ["Now","After","Cash","Planning slots","Fleet capacity","Contract shortage","Est. profit / week"]:
			verify(field in words,"Purchase comparison shows "+field)
		verify("$%d"%(before-cost) in words,"Preview subtracts current purchase price")
		verify(Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(popup.get_global_rect()),"Hover preview stays inside the viewport")
		layout("Fleet")
	verify(g.s.cash==before and sim.e==records,"Preview does not alter existing orders, inventory or money")
	await click(buy)
	verify(g.s.cash==before-cost and sim.slots()==slots+2 and sim.e.fleet.size()==2,"One click buys exactly the previewed hull")
	verify(g.page=="Fleet","Buying preserves the Fleet view")

func check_long_orders():
	var sim=g.economy
	sim.e.reserve=14
	sim.restore()
	verify(sim.e.reserve==0,"Older saves release stock after removal of reserves")
	var order=sim.e.signed[0]
	order.window=200
	order.due=g.now()+order.window
	order.n=5000
	var delivered=0
	for trip in sim.itinerary():delivered+=trip.crates
	verify(delivered==0,"Oversized order cannot depart in installments")
	verify(sim.view.fleet_metrics(sim)[1]==order.n-delivered,"Fleet shortage includes every remaining sailing")
	g.ui.sidebar.expanded_orders[order.id]=true
	g.show_page("Shipping")
	await settled()
	var grids=cards().front().find_children("*","GridContainer",true,false)
	verify(grids.size()==2 and grids.all(func(grid):return grid.get_child_count()==grid.columns*3),"Revenue remains under the right days on a partial second week")
	sim.e.fleet.append({"kind":"coaster","at":0.,"load":0})
	g.s.era=1
	var routes=load("res://scripts/hq/estate_sea_lanes.gd").new(sim)
	verify(routes.lane_label(routes.destinations.miami)=="steamer • 0.74 wk","Sea chart matches the fastest eligible ship and arrival tick")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	journal_script=load("res://scripts/overhead/business_panel.gd")
	investment_script=load("res://scripts/overhead/investment_preview.gd")
	icon_script=load("res://scripts/ui/settlement_bar.gd").Icon
	g.paused=true
	g.s.erase("trade_intro")
	var sim=g.economy
	sim.buy_rig("small")
	sim.e.offers.resize(2)
	var ready=sim.e.offers[0]
	var risk=sim.e.offers[1]
	ready.n=37
	risk.n=301
	risk.window=35
	var valid=sim.quote(ready)
	var late=sim.quote(risk)
	verify(valid.landed==ready.n and late.landed<risk.n,"Test buyers include one feasible and one short order")
	g.show_page("Ledger")
	await settled()
	var sidebar=g.ui.sidebar
	verify(is_instance_of(sidebar,journal_script) and sidebar.sections.size()==6,"Research lab joins the main groups")
	for group in ["Company","Operations","Research lab","Commerce","Settlement","Republic"]:
		verify(sidebar.sections[group].is_visible_in_tree(),group+" group is visible")
	if not sidebar.sections.Commerce.is_visible_in_tree():
		quit(failures)
		return
	await click(sidebar.sections.Commerce)
	verify(g.page=="Shipping","Commerce opens Shipping")
	var tabs=sidebar.navigation.get_children().filter(func(tab):return tab.is_visible_in_tree())
	verify(tabs.size()==2,"Commerce keeps only Shipping and Fleet")
	for i in mini(tabs.size(),2):
		var title=["Shipping","Fleet & chart"][i]
		verify(title in tabs[i].text and tabs[i].get_children().any(func(child):return is_instance_of(child,icon_script) and child.is_visible_in_tree()),title+" uses the original tab icon")
	await check_forecast()
	verify(labels(g.ui.body).any(func(t):return "Casa Montalvo" in t),"Offer reuses the port’s original buyer list")
	verify(cards().size()==2 and offer(37) and offer(301),"Two live offers rendered as independent contract cards")
	if offer(37) and offer(301):
		var safe=offer(37).get_theme_stylebox("panel").bg_color
		var danger=offer(301).get_theme_stylebox("panel").bg_color
		verify(safe.g>safe.r and danger.r>danger.g,"Covered order is green and risky order is red")
		verify(button(offer(301),"Details")!=null and "Sailing / needed" in labels(offer(301)) and "Net payment" in labels(offer(37)),"Calendar visible before expanding even on blocked orders")
		await click(button(offer(301),"Details"))
		var detail=labels(offer(301))
		verify("What could change this forecast?" in detail and "Net revenue" in detail,"Risk details explain alternatives and the sailing calendar")
		verify(button(offer(301),"Sign").disabled and button(offer(301),"Less")!=null,"Cannot sign beyond eligible fleet capacity")
		verify(detail.any(func(w):return "141 more spaces" in w),"Precise capacity shortfall shown")
		layout("Risk")
		verify("Net revenue" in labels(offer(37)) and not "Gross" in labels(offer(37)) and not sim.e.signed,"Net revenue visible on compact offers")
		await click(button(offer(37),"Sign"))
		verify(sim.e.signed.size()==1 and sim.e.signed[0].id==ready.id,"The selected card signs its own order")
		await check_forecast()
	verify(g.page=="Shipping" and offer(37) and offer(301) and labels(g.ui.body).any(func(t):return t.begins_with("Next payment")),"Shipping combines signed orders, offers and arrival payments")
	await click(sidebar.tabs.Fleet)
	verify(g.page=="Fleet" and not button(g.ui.body,"Sign"),"Fleet is a dedicated page")
	await check_fleet()
	await click(sidebar.sections.Settlement)
	verify(not sidebar.navigation.get_children().any(func(tab):return tab.is_visible_in_tree() and "Works" in tab.text),"Settlement has no Works tab")
	await click(sidebar.tabs.Build)
	await click(button(g.ui.body,"Materials"))
	verify(g.page=="Build" and g.build.materials,"Build opens the materials counter")
	verify(not labels(g.ui.body).any(func(t):return "Reserve at home" in t),"Materials has no reserve control")
	layout("Materials")
	var balance=g.s.cash
	var masonry=g.s.stone
	await click(button(g.ui.body,"Buy 1 stone"))
	verify(g.s.cash==balance-60 and g.s.stone==masonry+1,"One stone costs the revised $60 and is delivered immediately")
	await check_long_orders()
	print("SUMMARY ",failures," errors")
	quit(failures)
