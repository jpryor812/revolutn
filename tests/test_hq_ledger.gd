extends "res://tests/test_hq_controls.gd"
## Verify immediately inside the transaction, without a frame, clock tick,
## journal switch or explicit refresh from this test.
const Market=preload("res://scripts/hq/contract_market.gd")
const Book=preload("res://scripts/hq/bid_book.gd")

func row(name):
	var grid=g.ui.body.find_child("CrateLedger",true,false)
	var values=[]
	for label in grid.get_children():
		if label.text!=name:continue
		for i in range(1,grid.columns):
			values.append(grid.get_child(label.get_index()+i).text)
	return values

func words(parent):
	return parent.find_children("*","Label",true,false).map(func(l):return l.text)

# Allow layout before a click, then return on mouse-up so a deferred
# refresh cannot hide stale values from the next assertion.
func press_now(parent,title):
	for i in 3:await process_frame
	var matches=parent.find_children("*","Button",true,false).filter(func(b):return b.text==title)
	verify(matches and not matches[0].disabled,"Available • "+title)
	if not matches:return
	var widget=matches[0]
	if g.ui.body.is_ancestor_of(widget):
		g.ui.scroll.ensure_control_visible(widget)
		for i in 2:await process_frame
	var move=InputEventMouseMotion.new()
	move.position=widget.get_global_rect().get_center()
	root.push_input(move,true)
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=move.position
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)

func shot(name):
	if DisplayServer.get_name()=="headless":return
	for i in 6:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://"+name+".png")

func run():
	seed(2026)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	g.paused=true
	var sim=g.economy
	var e=sim.e
	g.s.erase("trade_intro")
	g.show_page("Shipping")
	var stamp=g.ui.ledger_stamp
	await press_now(g.ui.body,"Sign at risk")
	verify(g.ui.pop.visible and not e.signed,"Risk confirmation leaves the ledger unchanged")
	await press_now(g.ui.dialog,"Sign anyway")
	verify(g.ui.ledger_stamp!=stamp and "0 (50)" in row("To be shipped"),"No-cart signature displays the new commitment immediately")
	verify("$313" in words(g.ui.body) and not words(g.ui.body).any(func(t):return t.begins_with("$-")),"Potential payment always positive and separate from fee")
	for label in ["Unpicked • store full","Moved to dock","On docked ships","Loaded onto ships"]:
		verify(not row(label),"Removed "+label)
	var original=e.signed[0].due
	e.signed[0].due=73.
	sim.refresh_orders()
	var card_data=sim.view.order_data(sim,e.signed[0],true,[])
	verify(row("To be shipped").find("0 (50)")==2 and card_data.short.has(2),"Missing cargo appears in the sailing week, before payment is due")
	e.signed[0].due=original
	g.close_page()
	sim.buy_rig("small")
	sim.buy_ship("schooner")
	g.show_page("Shipping")
	verify("-50" in row("To be shipped"),"Real cart schedules first order")
	await press_now(g.ui.body,"Sign")
	verify(sim.planned(e).size()==2 and row("To be shipped").reduce(func(a,v):return a+v.to_int(),0)==-150,"Second signature changes the calendar inside sign()")
	var buyer=e.signed[0].duplicate()
	buyer.id=910
	buyer.n=40
	buyer.listed=40
	buyer.base=8.75
	e.auctions=[Market.auction(buyer,1)]
	g.ui.refresh()
	await press_now(g.ui.body,"Bid")
	var field=g.ui.dialog.find_child("BidPrice",true,false)
	field.text="4.00"
	field.text_changed.emit(field.text)
	var baseline=row("Closing inventory")
	await press_now(g.ui.dialog,"Submit bid")
	verify("-40" in row("Exports if bids win") and baseline==row("Closing inventory"),"Bid adds one conditional sailing and leaves confirmed inventory unchanged")
	await shot("ledger")
	button(g.ui.body,"If this bid wins").pressed.emit()
	for i in 3:await process_frame
	verify(baseline!=row("Closing inventory") and "-40" in row("Exports if bids win"),"Combined schedule includes the win exactly once")
	var total=0
	for section in ["To be shipped","Exports if bids win"]:
		for value in row(section):total+=value.to_int()
	verify(total==-190,"Two actual orders and one conditional order reconcile")
	await press_now(g.ui.body,"Edit bid")
	await press_now(g.ui.dialog,"Withdraw bid")
	verify(not "-40" in row("Exports if bids win") and baseline==row("Closing inventory"),"Withdrawn bid clears the preview synchronously")
	g.close_page()
	# Signed capacity follows departures, with fixed deadlines for any
	# additional auction wins that must wait behind the active plan.
	var test=e.duplicate(true)
	for i in 3:
		var job=buyer.duplicate()
		job.id=911+i
		test.signed.append(job)
	verify(sim.planned(test).size()==4 and sim.outstanding(test).size()==5,"Only four of five waiting orders occupy planning slots")
	var expanded=test.duplicate(true)
	expanded.fleet.append(test.fleet[0].duplicate())
	verify(sim.slots(test,1)==4 and sim.planned(expanded).size()==4,"Larger fleets keep the four-shipment planning limit")
	test.signed[0].sent=test.signed[0].n
	test.signed[1].sent=test.signed[1].n
	verify(sim.planned(test).size()==3 and sim.planned(test).back().id==913,"Two departures release two slots before payment")
	var now=g.now()
	for boat in e.fleet:boat.at=now+24.
	verify("Waiting for eligible ship" in sim.view.route_state(sim,0)[0],"Cart does not report staged crates with ships away")
	for boat in e.fleet:boat.at=now
	sim.put(test,100,buyer.fruit,now,"added")
	for boat in test.fleet:boat.at=now+24.
	verify(sim.load_cart(test,100,now)==0 and not sim.needs_cart(test,now),"No loading with the fleet at sea")
	for boat in test.fleet:boat.at=now
	for job in test.signed:job.tier=1
	verify(sim.load_cart(test,100,now)==0,"Ships in the wrong class cannot stage a load")
	for job in test.signed:job.tier=0
	verify(sim.load_cart(test,100,now)==100 and sim.stock(test)==100,"Loading reserves storage")
	var mixed=e.duplicate(true)
	mixed.fleet[1].kind="coaster"
	mixed.blooms.clear()
	mixed.signed[0].n=200
	mixed.signed[1].n=200
	mixed.signed[1].fruit="Cavendish"
	for job in mixed.signed:
		job.tier=1
		sim.put(mixed,200,job.fruit,now,"added")
	verify(sim.load_cart(mixed,400,now)==320 and not sim.needs_cart(mixed,now),"Two varieties cannot double-book one eligible steamer")
	sim.step(mixed,[],[],now+.25,.25,false)
	verify(mixed.fleet[1].load==200 and sim.staged(mixed)==0 and sim.stored(mixed)==200 and not sim.needs_cart(mixed,now+.25),"Spare crates return to storage when the last eligible ship leaves")
	# Isolate a fresh Week 4 opening lot from already older batches.
	var book=e.duplicate(true)
	book.signed.clear()
	book.blooms.clear()
	book.lots=[]
	book.day=3
	book.today=sim.opening(40)
	book.lots=[{"n":40,"fruit":buyer.fruit,"born":72.}]
	var idle=book.duplicate(true)
	for tick in range(1,289):
		var at=72.+.25*tick
		if at==96.:
			sim.put(book,25,buyer.fruit,at,"added")
			var sale=buyer.duplicate()
			sale.n=15
			sale.due=135.
			book.signed.append(sale)
			sim.load_cart(book,15,at)
		sim.step(book,[],[],at,.25,false)
		sim.step(idle,[],[],at,.25,false)
		if at==143.75:verify(not book.lost and not idle.lost,"Week 4 fruit remains fresh through Week 6")
	verify(idle.day==6 and idle.today.rotted==40 and not sim.stock(idle),"All untouched Week 4 fruit spoils in Week 7")
	verify(book.today.rotted==25 and sim.stock(book)==25 and book.lots[0].born==96.,"FIFO protects the Week 5 lot and reduces Week 7 spoilage by the shipment")
	# A deterministic unsold auction has no eligible bid from any rival.
	e.auctions[0].n=9000
	g.s.week=2
	Market.close(sim)
	var result=g.s.bid_history[0].results[0]
	verify(result.winner==-1 and result.winning==0 and Book.outcome(result)=="Expired" and not e.auctions.any(func(o):return o.id==910),"No bids expire immediately, no second auction")
	# Probe the actual delivery schedule with one cart, then with two.
	e.signed=[]
	sim.add_crates(240)
	var large=buyer.duplicate()
	large.n=240
	large.window=40.
	large.hours=16.
	sim.view.cache_quotes(sim,false)
	var card=sim.view.order_data(sim,large,false,[])
	verify(not card.good and "Carts move" in card.status and "Short" in card.status,"A 240-crate order names its transport bottleneck and deficit")
	sim.buy_rig("small")
	sim.view.cache_quotes(sim,false)
	card=sim.view.order_data(sim,large,false,[])
	verify(card.good and card.ship[0]==240,"A second staffed cart unlocks the same sailing")
	g.pending=[["Recruiting result","Example result",[]]]
	g.s.scout_find="Our scout returned"
	var review={"turn":1,"packed":1,"sent":0,"lost":0,"earned":0,"spent":0,"net":0,"cash":g.s.cash,"orders":0,"population":12,"change":0,"built":0,"levels":0,"marks":0,"fruit":""}
	g.turns.Review.close(g,review)
	g.turns.Review.show_last(g,true)
	for title in ["View bid results","View specialist results","View scout report","Back to planning"]:
		var buttons=g.ui.dialog.find_children("*","Button",true,false)
		verify(buttons.size()==1 and buttons[0].text==title,"Single report action • "+title)
		if buttons:buttons[0].pressed.emit()
	verify(not g.ui.pop.visible and not g.pending,"Last action returns to planning")
	print("SUMMARY ",failures," errors")
	quit(int(failures>0))
