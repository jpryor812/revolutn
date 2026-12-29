extends SceneTree
## Drive the new pages through their live buttons, then spend actual builder
## time and match the visible projection against delivered stock.
var g
var errors=0

func _initialize():run.call_deferred()

func check(ok,name):
	print("PASS " if ok else "FAIL ",name)
	if not ok:errors+=1

func find_button(prefix):
	for b in g.ui.body.find_children("*","Button",true,false)+g.ui.lesson_body.find_children("*","Button",true,false):
		if b.text.begins_with(prefix):return b
	return null

func click(prefix):
	var b=find_button(prefix)
	check(b!=null and not b.disabled,prefix+" is actionable")
	if b and not b.disabled:b.pressed.emit()
	for i in 3:await process_frame

func capture(page,offset=0):
	if DisplayServer.get_name()=="headless":return
	g.ui.scroll.scroll_vertical=offset
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://hq-"+page+".png")

func run():
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	g.paused=true
	var sim=g.economy
	var book=g.s.econ
	g.s.trade_intro="shipping"
	g.show_page("Logistics")
	check(find_button("Buy Donkey cart") and find_button("Buy Donkey cart").disabled,"Vehicle shortcut preserves first sale sequence")
	sim.buy_rig("small")
	check(g.s.vehicles.is_empty(),"No premature cart purchase")
	g.show_page("Shipping")
	await capture("FirstQuote")
	check(find_button("Sign") and find_button("Sign").disabled,"Shipping lesson precedes signature")
	await click("Build more trees")
	await click("Place Banana grove")
	check(g.build.commit([Vector2(-64,-9)]) and g.build.commit([Vector2(-46,-9)]),"Queue two blocks before signing")
	var back=g.ui.pop.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Return to Shipping"))
	check(back.size()==1,"Return to Shipping from new blocks")
	if back:back[0].pressed.emit()
	g.build.tick(24.)
	g.economy.recompute()
	var bloom=g.land.structures[g.sites("farm").back().id].node.get_node("Bloom")
	g.carry=0.
	sim.frame(.01)
	check("24h 00m" in bloom.text,"Freshly planted grove starts at 24 hours")
	g.carry=.1
	sim.frame(.01)
	check("23h 54m" in bloom.text,"Bloom time follows six in-game minutes between simulation ticks")
	g.carry=0.
	g.ui.refresh()
	await capture("Buyers")
	await capture("Compare",500)
	await capture("Fleet",10000)
	await click("Sign")
	check(g.s.trade_intro=="cart" and book.signed.size()==1,"Contract signed before cart")
	g.show_page("Logistics")
	var farmers=g.workers("farmer")
	for worker in farmers:g.town.assign(worker,"builder")
	g.ui.refresh()
	check(find_button("Buy Donkey cart").disabled and find_button("Assign a farmer"),"An unstaffed cart explains the missing driver")
	for worker in farmers:
		worker.shift-=24. # Age only the assignment, keep forecast day intact.
		g.town.assign(worker,"farmer")
	g.ui.refresh()
	await capture("Transport")
	var route=sim.new_route("small")
	var labels=g.ui.body.find_children("*","Label",true,false).map(func(node):return node.text)
	check("%d / day"%floori(route.capacity) in labels and "%d / week"%floori(route.capacity*7) in labels,"Donkey quote shows daily and weekly rates")
	var cash=g.s.cash
	await click("Buy Donkey cart")
	check(g.s.trade_intro=="cart_bought" and g.s.cash==cash-450 and sim.insights.haul>0,"First cart has a real driver, cost and rate")
	await capture("Cart")
	var home=g.center
	var before_zoom=g.zoom
	check(sim.view.route_state(sim,0)[0]=="Waiting for fruit","Vehicle explains a zero load")
	g.show_page("Production")
	await click("Vehicles")
	await click("Follow route")
	check(sim.visuals.tracking==0 and sim.visuals.trail.visible and g.zoom==23.,"Camera follows highlighted delivery path")
	await capture("Tracking",235)
	g.s.vehicles[0].travel=.38
	sim.visuals.animate(sim,.01)
	for i in 3:await process_frame
	check(g.center!=home and sim.visuals.carts[0].position.distance_to(g.land.ground(g.center))<.1,"Follow tracks cart while it moves")
	g.s.vehicles[0].travel=0.
	await click("Stop following")
	check(g.center==home and g.zoom==before_zoom and not sim.visuals.trail.visible,"Restore previous overhead camera")
	await capture("Roads",10000)
	await click("Grade dirt roads")
	var before=sim.insights.haul
	var delay=g.build.upgrade_eta("grading")
	check(delay>0. and delay<=16. and g.s.cash==cash-670,"Grading occupies the builder queue and costs cash")
	g.build.tick(delay*.5)
	check(not book.get("grading",false) and sim.insights.haul==before,"No instant transport bonus")
	g.build.tick(delay*.6)
	check(book.get("grading",false) and sim.insights.haul>before,"Grading makes home trips faster")
	var stone=g.s.stone
	var graded=sim.insights.haul
	sim.upgrade("stone")
	g.build.tick(32.)
	check(book.get("stone",false) and g.s.stone==stone-35 and sim.insights.haul>graded,"Paving spends stone and speeds the home route")
	g.s.metal=3
	var paved=sim.insights.haul
	sim.upgrade("axles")
	g.build.tick(12.)
	check(book.get("axles",false) and g.s.metal==0 and sim.insights.haul>paved,"Better wheels speed up carts")
	g.show_page("Production")
	await capture("Production")
	var bars=g.ui.body.find_children("*","ProgressBar",true,false)
	check(not bars,"Production omits capacity bars")
	var words=g.ui.body.find_children("*","Label",true,false).map(func(l):return l.text)
	check(words.any(func(t):return "weekly comparison" in t) and not "What changes it" in words,"Weekly capacity table replaces the daily chart")
	for title in ["Plant trees","Add farmers","Increase storage"]:
		var control=find_button(title)
		check(control and control.size.x<g.ui.scroll.size.x*.6,title+" is an inline action")
	# Also exercise ledger invalidation without the UI's own button callbacks.
	var initial=g.ui.ledger_stamp
	sim.add_crates(7)
	await process_frame
	await process_frame
	check(initial!=g.ui.ledger_stamp and g.ui.body.find_children("*","Label",true,false).any(func(l):return l.text=="7 stored"),"Paused ledger refreshes on stock changes")
	sim.consume_crates(7)
	var projection=sim.project()
	for i in 71:
		g.s.hour+=.25
		sim.tick(.25)
	check(book.today==projection[0] and book.today.hauled>=book.today.sent,"Cart ledger matches signed forecast and ship waits for hauling")
	for i in 8:
		g.s.hour+=24.
		sim.tick(.25)
	check(book.daily_flow.size()==7 and book.daily_flow.back().day==book.day,"Seven daily packing and shipping totals retained")
	g.ui.refresh()
	await capture("History",950)
	print("SUMMARY ",errors," errors")
	quit(errors)
