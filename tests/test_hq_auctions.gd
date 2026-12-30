extends "res://tests/test_hq_controls.gd"
const Market=preload("res://scripts/hq/contract_market.gd")
const Book=preload("res://scripts/hq/bid_book.gd")

func dismiss():
	g.ui.pop.hide()
	g.pending.clear()

func shot(name):
	for i in 6:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://"+name+".png")

func words(parent):
	return parent.find_children("*","Label",true,false).map(func(l):return l.text)

func run():
	seed(143)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	var sim=g.economy
	var e=sim.e
	g.town.desk.next=1e6
	g.s.defense.due=1e6
	sim.buy_rig("small")
	verify(e.offers.size()==2 and not e.auctions,"Week 1 starts with only two exclusive offers")
	var own=e.offers.front().id
	var signed=e.offers.back().id
	sim.sign(signed)
	g.turns.advance(g)
	dismiss()
	verify(not g.s.get("bid_history",[]) and not e.auctions.any(func(o):return o.id==signed),"No premature results or signed orders in the pool")
	verify(e.auctions.any(func(o):return o.id==own and o.source==0) and not Market.bid(e,own,100),"Our declined buyer goes only to the other three companies")
	var choices=e.auctions.filter(func(o):return o.source!=0)
	verify(choices.size()>=3,"Each rival passes a real private offer")
	var sample=choices.front()
	verify(not Market.bid(e,sample.id,123) and not Market.bid(e,sample.id,Market.ceiling(sample)+5),"Reject fractional steps and bids above the cap")
	g.show_page("Shipping")
	await shot("board")
	var jump=button(g.ui.body,"Competitive (")
	g.ui.frame(2.)
	verify(is_instance_valid(jump) and jump.is_inside_tree(),"Idle planning preserves shipping buttons during a click")
	await click(button(g.ui.body,"Competitive ("))
	await shot("competitive")
	verify(button(g.ui.body,"Bid")!=null and not g.s.get("bid_history",[]),"Competitive section visible before results")
	await click(g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.text=="Bid").front())
	var field=g.ui.dialog.find_child("BidPrice",true,false)
	if not field:
		verify(false,"Bid editor did not open")
		quit(1)
		return
	field.text="3.02"
	field.text_changed.emit(field.text)
	verify(button(g.ui.dialog,"Submit bid").disabled,"Editor validates five-cent steps")
	field.text="3.25"
	field.text_changed.emit(field.text)
	await shot("editor")
	await click(button(g.ui.dialog,"Submit bid"))
	verify(Market.entries(e).size()==1 and Market.entries(e)[0].bid_cents==325,"Custom bid is sealed")
	await click(button(g.ui.body,"Edit bid"))
	await click(button(g.ui.dialog,"Withdraw bid"))
	verify(not Market.entries(e),"Withdraw before closing")
	for o in choices:
		o.n=160
		o.listed=160
		o.window=32
		o.hours=16
		o.tier=0
		Market.bid(e,o.id,100)
	var before=JSON.stringify(e)
	var outlook=sim.bid_outlook(choices)
	var plan=sim.project(6,"",true)
	verify(outlook.over>0 and outlook.short>0 and plan[0]==sim.project(6)[0] and JSON.stringify(e)==before,"All-win forecast includes overbooking without dispatching early or changing state")
	g.ui.refresh()
	await process_frame
	await click(button(g.ui.body,"If all"))
	verify(sim.view.all_wins and words(g.ui.body).any(func(t):return "crates short" in t),"Forecast warns before committing")
	g.close_page()
	g.save_path="user://auction-testing.save"
	verify(g.save_game() and g.load_game() and Market.entries(sim.e).size()==choices.size(),"Pending prices survive reload")
	e=sim.e
	g.turns.advance(g)
	var results=g.s.bid_history.front()
	verify(results.week==2 and results.results.size()==choices.size()+1,"Week 2 reveals every contract, including the one we passed")
	var wins=results.results.filter(func(r):return r.winner==0)
	verify(wins.size()==choices.size() and e.signed.size()>sim.slots() and e.signed.filter(func(o):return o.get("competitive",false) and o.price==1.).size()==choices.size() and e.signed.any(func(o):return o.id==signed and o.price==8.75),"All wins bind beyond normal slots with exact prices")
	verify(results.results.all(func(r):return r.winner!=r.source and not r.has("prices") and (r.mine==100 or r.source==0)),"Keep only the winning bid and player bid on file")
	await shot("report")
	verify(g.ui.dialog.find_children("*","Button",true,false).size()==1,"One button advances the report")
	await click(button(g.ui.dialog,"View bid results"))
	await shot("history")
	var visible=words(g.ui.dialog)
	verify(g.ui.dialog.size.y<=root.get_visible_rect().size.y and g.ui.dialog.size.x<=root.get_visible_rect().size.x,"History fits the screen")
	for r in results.results:
		if r.winning:verify(Book.dollars(r.winning) in visible,"History shows the winning price")
		if r.mine:verify(Book.dollars(r.mine) in visible,"History shows the player price")
	verify("Company" in visible and "Winner" in visible and "Result" in visible and "Your bid" in visible,"Winners are separate from company statistics")
	await click(g.ui.dialog.get_child(1))
	verify(not g.ui.pop.visible or "Weekly report" not in words(g.ui.dialog),"Continue to the next update without reopening the report")
	dismiss()
	var expected=JSON.stringify(results)
	verify(g.load_game(),"Reload same sealed round")
	g.turns.advance(g)
	verify(JSON.stringify(g.s.bid_history.front())==expected,"Replaying does not reroll rivals or ties")
	dismiss()
	var old=g.s.bid_history.front()
	g.turns.advance(g)
	dismiss()
	verify(g.s.bid_history[1]==old and not sim.e.auctions.any(func(o):return choices.any(func(original):return original.id==o.id)),"Old results remain available, current bids expire")
	g.show_page("Shipping")
	await process_frame
	await click(button(g.ui.body,"Bid history"))
	await click(button(g.ui.dialog,"‹"))
	verify(words(g.ui.dialog).any(func(t):return "Week 2" in t),"Browse earlier rounds from Shipping")
	dismiss()
	verify(g.save_game() and g.load_game() and g.s.bid_history[1]==old,"Completed history survives save and load")
	dismiss()
	g.close_page()
	var bank=g.s.cash
	g.turns.advance(g)
	dismiss()
	verify(not sim.e.signed and g.s.cash==bank-g.wages()-sim.bill()-48,"Missed auction deadlines impose the same 10% penalties as exclusive orders")
	# Use the actual terms of a fresh board. Check bid history from the
	# next week, including an intentionally high bid that can lose.
	var bidders=sim.e.auctions.filter(func(o):return o.source!=0)
	for j in bidders.size():
		var o=bidders[j]
		Market.bid(sim.e,o.id,Market.ceiling(o)-[0,55,125][j%3])
	g.show_page("Shipping")
	await process_frame
	await click(button(g.ui.body,"Edit bid"))
	verify(words(g.ui.dialog).any(func(t):return "Winning bids" in t),"Bid form shows prior results without exposing current offers")
	await shot("strategy")
	await click(button(g.ui.dialog,"Cancel"))
	g.close_page()
	g.turns.advance(g)
	dismiss()
	Book.history(g)
	await shot("results")
	var lost=g.s.bid_history.front().results.filter(func(row):return row.mine and row.winner!=0)
	verify(lost and words(g.ui.dialog).has(Book.dollars(lost.front().mine)),"Losing player price remains visible")
	var example=[{"results":[{"winner":1,"max_cents":500,"winning":450,"mine":475},{"winner":-1}]}]
	verify(Book.trends(example,0)==["No wins","10.0% off\n1 win","No wins","No wins"],"Only winning prices affect discount history")
	verify(words(g.ui.dialog).any(func(t):return "4 rounds" in t),"Multi-week discounts use all completed rounds")
	dismiss()
	var rng=RandomNumberGenerator.new()
	rng.seed=943
	verify(Market.winner([0,0,0,0],rng)==-1 and Market.winner([400,300,200,0],rng)==2,"No bids expire and lowest price wins")
	var ties=[]
	for n in 30:ties.append(Market.winner([100,100,105,0],rng))
	verify(ties.has(0) and ties.has(1) and not ties.has(2) and not ties.has(3),"Only tied low bids enter a random draw")
	# A real buyer that all of the other firms can serve can still go
	# without bids. Exercise the regular seeded decisions, not an impossible job.
	sim.e.auctions.clear()
	for i in 160:
		var job=Market.auction(sample,1)
		job.id=10000+i
		job.n=80
		job.tier=0
		sim.e.auctions.append(job)
	g.s.week+=1
	Market.close(sim)
	var empty=g.s.bid_history.front().results.filter(func(r):return r.winner==-1)
	verify(empty.size()>0 and empty.size()<160 and empty.all(func(r):return not r.mine and not r.winning),"Rivals sometimes pass even on affordable contracts")
	verify(sim.e.auctions.all(func(o):return o.id<10000),"Buyers who got no bids leave the pool after one week")
	for era in 4:
		g.s.era=era
		sim.offers()
		verify(sim.e.offers.size()==[2,3,4,4][era],"Exclusive count in era %d"%era)
	print("SUMMARY ",failures," errors")
	quit(int(failures>0))
