extends SceneTree
## Drive the island journal in the paused scene, using the harness's isolated save.
var failures=0
var g
var desk
var f

func _initialize():
	run.call_deferred()

func expect(ok,label):
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)

func find_button(caption):
	for b in desk.find_children("*","Button",true,false):
		if not (b is OptionButton) and b.text.begins_with(caption): return b
	return null

func has_text(part):
	for label in desk.find_children("*","Label",true,false):
		if label.visible and part in label.text: return true
	return false

func click(caption):
	for i in 3: await process_frame
	var b=find_button(caption)
	if not b or b.disabled:
		expect(false,"Enabled button "+caption)
		return
	if desk.content.size.x>desk.scroll.size.x or not Rect2(0,0,1440,900).encloses(desk.tabs.get_global_rect()):
		expect(false,desk.page+" fits the journal width")
	if desk.scroll.is_ancestor_of(b): desk.scroll.ensure_control_visible(b)
	await process_frame
	var at=b.get_global_rect().get_center()
	for pressed in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=at
		event.global_position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		root.push_input(event,true)

func choose(pick,index):
	pick.select(index)
	pick.item_selected.emit(index)

func reassign(index,job):
	for cell in desk.content.find_children("*","Button",true,false):
		if cell.has_meta("job") and cell.get_meta("worker")==f.workers[index].id and cell.get_meta("job")==job:
			cell.pressed.emit()
			return
	expect(false,"Missing "+job+" cell")

func run():
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.start()
	f=g.firms[0]
	desk=g.desk
	f.points=1
	f.cart=1
	f.dock_crates=1
	g.open_page("Ledger")
	expect(paused and has_text("1 cart    •    1 farmer") and has_text("1 crate on pier"),"Singular freight labels")
	await click("Staff")
	expect(desk.page=="Staff" and has_text("1 point to spend"),"Staff tab and skill point")
	if desk.page!="Staff":
		quit(1)
		return
	expect("+1 wood per day" in find_button("Logger").text and "+1 stone and metal per day" in find_button("Miner").text,"Founder gathers materials with no assigned workers")
	reassign(0,"miner")
	expect(f.workers[0].job=="miner" and "2 stone and metal" in find_button("Miner").text,"Assignment updates daily materials")
	await click("Miner")
	expect(f.points==0 and "3 stone and metal" in find_button("Miner").text and find_button("Miner").disabled,"Skill point changes output once")
	reassign(0,"scout")
	await click(f.workers[0].name)
	expect(f.workers[0].focus=="specialist","Scout focus")
	g.land.build(f,"warehouse",Vector2i(6,7))
	for z in range(10,16): g.land.build(f,"road",Vector2i(7,z))
	g.economy.assign(f,f.workers[1],"guard")
	await click("Ledger")
	await click("Assign farmer")
	expect(desk.page=="Staff" and not find_button("Driver"),"Ledger sends an unstaffed route to Staff")
	if desk.page=="Staff":
		reassign(1,"farmer")
		expect(g.economy.haul_problem(f)=="","Reassigning the farmer restores hauling")
	await click("Contracts")
	var offer=f.offers[0]
	expect(has_text(desk.quote_text(offer)) and has_text("Ship 1   /   Schooner (160 max)"),"Contract shows price, vessel and capacity")
	await click("Sign")
	expect(offer.state=="signed" and has_text("Deliver 11 more crates") and find_button("Sign").disabled,"Signed freight reserves vessel and shows shortfall")
	expect("!" in find_button("Contracts").text and not has_text("Next payout"),"Short shipment flags Contracts without promising a payout")
	await click("Check supply")
	expect(desk.page=="Ledger" and has_text("Havana   •   Short 11 by Day 1"),"Manifest links to a dated shortage in the ledger")
	f.ships[0].back=1440.
	await click("Contracts")
	await click("Check fleet")
	expect(desk.page=="Fleet","Delayed ship sends the player to Fleet")
	f.ships[0].back=0.
	await click("Contracts")
	await click("Pass")
	expect(f.bids.size()==1 and find_button("Bid").disabled,"Competitive lot honors bookings")
	await click("Fleet")
	var cash=f.cash
	expect(has_text("Havana, New Orleans") and find_button("Buy    $3000").disabled,"Port coverage and unaffordable ship")
	await click("Buy    $700")
	expect(f.cash==cash-700 and f.ships.size()==2,"Buy second ship")
	g.economy.assign(f,f.workers[0],"sales")
	await click("Review contracts")
	if not f.bids or desk.page!="Contracts":
		expect(false,"Return to bids")
		quit(1)
		return
	var lot=f.bids[0]
	var rival=g.firms[1]
	expect(g.market.bid(rival,rival.bids[0],5),"Rival submits a bid")
	desk.open("Contracts")
	expect(has_text("Also bidding   •   "+rival.name),"Bid card names the rival")
	var preview=lot.duplicate()
	preview.discount=0
	g.market._price(f,preview)
	expect(has_text("Preview at 0% off    •    "+desk.quote_text(preview)),"New sales skills update the initial bid preview")
	choose(desk.content.find_children("*","OptionButton",true,false)[0],15)
	preview.discount=15
	g.market._price(f,preview)
	expect(lot.discount==-1 and has_text("Preview at 15% off    •    "+desk.quote_text(preview)),"Bid preview does not commit")
	await click("Bid")
	expect(lot.discount==15 and lot.low==preview.low and lot.high==preview.high,"Submitted prices match preview")
	g.hud.refresh()
	expect(g.hud.outlook.any(func(item):return "1 rival" in item[1]),"Competition visible before the auction closes")
	f.dock_crates=offer.crates
	g.market._dispatch(f)
	await click("Ledger")
	var payout="Next payout   •   Day 3   •   "+desk.money_range(roundi(offer.low*offer.crates),roundi(offer.high*offer.crates))
	expect(has_text(payout) and "!" not in find_button("Contracts").text,"Departure clears warning and shows the payout range")
	await click("Contracts")
	expect(has_text(payout) and has_text("Est. receipts"),"Contracts separates the next shipment payout from calendar estimates")
	await click("Companies")
	expect(has_text("Notifications") and has_text("Schooner sailed"),"Company notifications retain shipment updates")
	var road=g.land.get_at(f,Vector2i(7,14))
	road.hp=0.
	await click("Ledger")
	expect(has_text("1 disabled") and has_text("Dock disconnected"),"Cut route and repair total visible in the ledger")
	await click("Repair")
	expect(g.builder.active and g.builder.chosen=="repair" and not paused,"Repair takes you directly to placement")
	g.builder.close()
	g.open_page("Ledger")
	await click("Help")
	await click("Save game")
	expect(g.has_save() and desk.message.text=="Game saved","Save while paused")
	for command in ["Reload save","Quit game"]:
		await click(command)
		expect(has_text("lose unsaved progress?"),command+" asks first")
		await click("Cancel")
		expect(desk.confirmation=="" and paused,"Cancel leaves game open")
	await click("Return to village")
	expect(not paused and not desk.visible,"Return resumes game")
	quit(failures)
