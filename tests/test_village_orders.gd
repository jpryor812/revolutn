extends SceneTree
var errors = 0
var main
var panel
var t

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func click_label(words):
	for button in panel.body.find_children("*","Button",true,false):
		if words in button.text and not button.disabled:
			button.pressed.emit()
			return true
	return false

func play():
	main = load("res://scenes/standalone.tscn").instantiate()
	main.save_path="user://village_orders.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main.estate.enable_recorder()
	main._enter_settlement(true)
	t=main.town_world.town
	panel=main.management.panel
	var game=main.estate
	check(t.firms.size()==4 and t.firms.slice(1).all(func(f):return f.business_day==1 and f.board_day==1 and f.cargo.size()>0),"All rivals can trade on the opening day")
	var task_key=InputEventKey.new()
	task_key.pressed=true
	task_key.physical_keycode=KEY_T
	main.management._input(task_key)
	var builder=main.management.field
	check(builder.visible and main.build_mode.enabled and main.survivor.player_camera.current and not paused,"Open the live warehouse builder")
	var supplies=builder.Catalog.supplies(t,builder.choices[builder.index])
	check(supplies.missing.get("wood")==7,"Quote starter warehouse materials")
	builder.buy_supplies(supplies.missing,supplies.cost)
	check(builder.Catalog.supplies(t,builder.choices[builder.index]).missing.is_empty(),"Buy starter warehouse materials")
	var mode=main.build_mode
	var def=mode.current_def()
	check(def.id=="warehouse","Warehouse selected")
	var key=Vector3i(-3,-15,0)
	mode.target={"slot":def.slot,"key":key,"transform":mode.piece_transform(def,def.slot,key,0),"reason":"","offset":[0.,0.]}
	mode.place()
	for i in 5: await process_frame
	mode.set_enabled(false)
	main.campaign.open_tab("Logistics")
	check(not panel.tabs.Build.text.contains("●") and panel.tabs.Logistics.text.contains("●"),"The flag moves from warehouse to cart")
	check(t.storage_limit()==80 and not t.Freight.has_home_driver(t),"Storage built and still no deliveries")
	check(click_label("Buy") and t.Freight.home_cart(t),"Cart purchase")
	check(not panel.tabs.Logistics.text.contains("●"),"Cart purchase clears the transport flag")
	panel.open("Shipping")
	check(click_label("Sign and load"),"First contract")
	if not t.trade.contracts:
		quit(1)
		return
	var order=t.trade.contracts[0]
	var farmer=t.with_job("farmer")[0]
	var quote=panel.Investment.compare(panel,["job",farmer.id,"scout"])
	check(quote.rows.any(func(row):return row[0]=="Scouts" and row[2]==1) and farmer.job=="farmer","Hover compares direct changes without assigning a job")
	check(not quote.rows.any(func(row):return row[0]=="Est. profit / day"),"Hover skips speculative voyage simulations")
	var plan=t.trade.project(7).plan[order.id]
	var schedule=panel.SupplyBook.calendar(t,order,plan)
	var sail=schedule.ship.find(20)+1
	var payment=schedule.pay.find(panel.SupplyBook.gross(t,order))+1
	var card=panel.contract_table(order,plan,true,t.trade.project(7))
	check("–" in card.summary[2][1] and "–" in card.summary[3][1],"Both gross and net show market ranges")
	check(order.has("low_cents") and sail==1 and payment==3 and schedule.estimate,"Opening Havana sailing on Day 1 and payment on Day 3")
	var field=main.management.field
	var brief=field.Brief.build(game)
	var side=field.Brief.shipments(panel,t)
	check(side.sails==card.ship.slice(0,5) and side.receipts==card.pay.slice(0,5),"Five-day shipment and payout totals match the full contract")
	check(side.cards[0].summary==card.summary,"Side contract shows the same coverage and value ranges")
	var daily=field.Brief.crops(brief.daily)
	var full_book=t.trade.project(7)
	var ledger=panel.ledger(t,full_book.plan)
	check(brief.ledger.cash.slice(0,5)==ledger.cash.slice(0,5) and brief.ledger.profit.slice(0,5)==ledger.profit.slice(0,5),"Cash and profit track the full ledger")
	for i in 5:
		check(daily[0][1][i]==full_book.daily[i].opening and daily[1][1][i]==full_book.daily[i].picked and daily[7][1][i]==full_book.daily[i].closing,"Five-day stock reconciles on Day %d"%(i+1))
	var bars=main.management.desk.journal_bars
	var raid=main.town_world.raid
	for day in range(1,5):
		check(game.planning() and game.clock.day==day,"Ready to plan day %d"%day)
		bars.end_button.pressed.emit()
		check(raid.active and not paused and not main.management.active,"Header starts a live defense")
		if not raid.active:
			quit(1)
			return
		for i in 360:
			if not raid.active: break
			for row in raid.soldiers.duplicate():
				if is_instance_valid(row.who) and row.who.is_alive(): row.who.take_damage(10000.)
			await physics_frame
		for i in 3: await process_frame
		check(game.clock.day==day and game.planning() and game.cleared(),"Wait for loot after defense")
		game.end_day()
		await process_frame
		check(main.story.card.is_open and paused,"Daily summary")
		game.Review.gazette(game)
		await process_frame
		main.story.card.close()
		check(main.updates.todo and not main.management.active and not main.survivor.first_person,"Third-person morning with tasks")
		game.open_ledger()
		print("Day ",day,"  crates grown ",t.crates_grown(),"  order ",order.state,"  departure ",order.get("departure",-1),"  payment ",order.get("paid",0))
		check(t.storage_used()<=80 and t.paid_day==day,"One warehouse, one payroll")
		check(panel.visible and panel.page=="Ledger" and paused,"Return to the morning ledger")
		check(not main.updates.visible or not main.updates.is_visible_in_tree(),"Report stays off the ledger")
		var version=t.trade._projection_version
		var plans=t.trade._projection_cache.size()
		panel.open("Shipping")
		check(t.trade._projection_version==version and plans==t.trade._projection_cache.size(),"Morning projections reused on opening Shipping")
		if day==2:
			var companies=0
			for dest in t.civic.exchange.days.get("3",{}).values():
				for firm in dest:
					if firm!="0": companies+=1
			check(companies==3,"All three competitors dispatched real cargo alongside the first order")
		if day==payment:
			var rate=t.trade.Exchange.price_at(order,int(order.get("sellers",0)))
			check(order.paid==roundi(rate*order.crates*.01) and order.get("settled_cents",0)==rate and day==payment,"Havana revenue settled at the actual seller count on the projected day")
	check(order.state=="done" and floori(float(order.get("departure",-1))/1440.)+1==sail,"Havana shipped on the projected day")
	await verify_playtest()
	print("VILLAGE ORDERS FAILURES ",errors)
	quit(errors)

func records(segment):
	var rows = []
	for line in FileAccess.get_file_as_string("user://playtests/"+segment+".jsonl").split("\n",false):
		rows.append(JSON.parse_string(line))
	return rows

func verify_playtest():
	var recorder = main.estate.recorder
	recorder.flush()
	var segment = recorder.segment
	var rows = records(segment)
	var days = rows.filter(func(r):return r.event=="closed")
	check(days.size()==4 and rows.filter(func(r):return r.event=="defense").size()==4,"Record four independent turn and raid results")
	if days.size()!=4: return
	check(days[0].data.farm.capacity==80 and days[0].data.companies.size()==4,"Measure storage and all four businesses")
	check(days[0].data.stats.get("rebuilds/Shipping",0)>0 and days[0].data.stats.get("harvested",0)>0,"Record menu cost and harvest events")
	check(days[2].data.stats.get("storage_full",0)>0,"Catch storage pressure during the shift")
	check(days[0].data.stats.get("shipped",0)==20 and days[1].data.stats.get("shipped",0)==0 and days[2].data.books.sales>0,"Separate dispatch and actual revenue")
	check(rows.any(func(r):return r.event=="trade/paid" and r.data.paid>0),"Actual contract settlement recorded")
	check(rows.any(func(r):return r.event=="raid" and r.data.troops.size()==10),"Include reserves in first night strength")
	var checkpoint = "user://playtests/"+segment+"-day-0005.json"
	check(FileAccess.file_exists(checkpoint) and not FileAccess.file_exists("user://playtests/"+segment+"-day-0004.json"),"Separate fifth morning checkpoint")
	var before = t.money
	recorder.add("shots",3)
	main.save_settlement()
	recorder.add("shots",7)
	t.book(123,"finds","Uncommitted")
	main.load_settlement()
	await process_frame
	check(t.money==before and recorder.stats.get("shots",0)==3,"Restore saved balances and counters without discarded future")
	var branch = recorder.segment
	recorder.flush()
	var first = records(branch)[0]
	check(segment!=branch and first.data.parent.segment==segment,"Fork the same campaign at the saved record")
	main.load_morning()
	await process_frame
	check(recorder.segment!=branch and not recorder.stats.has("shots"),"F8 starts a new attempt without duplicating manual-save shots")
	if FileAccess.file_exists(checkpoint):
		var snap = main.SaveGame.read(checkpoint)
		check(int(snap.day.day)==5 and snap.playtest.segment==segment,"Archive is a complete day 5 save")
	print("Recording in ", ProjectSettings.globalize_path("user://playtests"))
