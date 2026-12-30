extends "res://tests/test_hq_controls.gd"
## First sale through a real 160-crate schooner. Check that the campaign
## carries both the estimate and the eventual receipt across other screens.

func capture(tag):
	for i in 4:await process_frame
	verify(g.ui.footer.get_parent().size.x<=root.get_visible_rect().size.x+1,tag+" footer fits")
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://dispatch-"+tag+".png")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.save_path="user://dispatch-test.save"
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	var sim=g.economy
	g.s.defense.due=240.
	g.s.villages.front().partner=true
	var specialist=g.add_worker("Test specialist","builder",7,true)
	specialist.contract_share=true
	specialist.salary=18
	verify(sim.shares()==4,"Partner gets 3% and specialist gets 1%")
	specialist.status="captured"
	verify(sim.shares()==3,"Captured specialist stops collecting shares")
	specialist.status="active"
	var order=sim.e.offers[1]
	g.s.trade_intro="contracts"
	sim.sign(sim.e.offers[0].id)
	sim.e.signed.front().due=g.now()+.25
	g.step(.25)
	verify(g.s.trade_intro=="contracts" and g.s.retry_sale and not sim.e.signed and not sim.next_payment(),"Unpaid expiration returns to buyer selection without faking a payment")
	sim.sign(order.id)
	verify(g.s.trade_intro=="cart" and not g.s.has("retry_sale"),"Replacement orders restore cart guidance")
	g.show_page("Shipping")
	await capture("NoCart")
	verify("Needs a cart" in g.ui.payment_button.text and not sim.next_payment(),"No fictional cart in a signed order forecast")
	sim.buy_rig("small")
	var pay=sim.next_payment()
	verify(sim.e.today.hauled==0 and pay and pay.crates==100 and pay.remaining==0,"Estimate uses a single New Orleans sailing")
	if not pay:
		quit(1)
		return
	g.show_page("Logistics")
	var rows=g.ui.lesson_body.find_children("*","Label",true,false).map(func(l):return l.text)
	var expected_net=0
	for shipment in sim.itinerary():expected_net+=shipment.net
	verify("Expected net revenue" in rows and "$%d after shares"%expected_net in rows and "100 of 100" in rows,"First sale includes one voyage and deducts partner shares")
	g.s.trade_intro="services"
	g.show_page("Settlement")
	await capture("Pending")
	verify("New Orleans" in g.ui.payment_button.text and str(pay.net) in g.ui.payment_button.text,"Still tracking New Orleans from Settlement")
	var rival_before=g.race.standings()
	for i in 400:
		if sim.e.get("first_receipt",{}):break
		g.step(.25)
		if g.ui.pop.visible and not sim.e.get("first_receipt",{}):g.ui.choose(Callable())
	var receipt=sim.e.get("first_receipt",{})
	verify(receipt and receipt.at==pay.at and receipt.net==pay.net and receipt.gross-receipt.shares==receipt.net and receipt.shares==roundi(receipt.gross*.04),"First payout matches the forecast after both shares")
	verify(g.ui.pop.visible and g.page=="Settlement" and sim.e.signed.is_empty() and g.s.orders==1,"Deposit notice appears on Settlement on order completion")
	await capture("Receipt")
	await key(KEY_UP)
	var last_choice=button(g.ui.dialog,"Compare a second ship")
	if not last_choice:last_choice=button(g.ui.dialog,"See shipments")
	verify(last_choice.has_focus(),"Receipt keeps keyboard focus inside its choices")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	verify(not g.ui.pop.visible and g.page=="Settlement","Enter closes the receipt without changing the page")
	for i in 3:await process_frame
	verify(rival_before!=g.race.standings(),"Daily rival scores change")
	g.s.erase("trade_intro")
	await click(g.ui.race_button)
	verify(g.page=="Competition","Milestones open standings")
	g.race.open_contest(false)
	await capture("Competition")
	await click(g.ui.deadline_button)
	verify(g.page=="Recruiting","Open the recruiting deadline")
	g.race.specialists.back_list()
	g.s.race.threat=1
	g.s.race.until=g.now()+168.
	await capture("Threat")
	await click(g.ui.deadline_button)
	verify(g.page=="Republic" and "El Dorado" in g.ui.deadline_button.text,"Palace threat takes priority")
	g.s.race.threat=-1
	verify(g.save_game() and g.load_game(),"Reload after first payment")
	g.paused=true
	for i in 200:
		if g.s.orders:break
		g.step(.25)
		if g.ui.pop.visible:g.ui.choose(Callable())
	verify(g.s.orders==1 and sim.e.first_receipt==receipt and g.s.history.filter(func(line):return "First deposit" in line).size()==1,"Order stays settled after reload without a duplicate celebration")
	print("SUMMARY ",failures," errors")
	quit(failures)
