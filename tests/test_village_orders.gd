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
	main._enter_settlement()
	t=main.town_world.town
	panel=main.management.panel
	var game=main.estate
	check(t.firms.size()==4 and t.firms.slice(1).all(func(f):return f.business_day==1 and f.board_day==1 and f.cargo.size()>0),"All rivals can trade on the opening day")
	var task_key=InputEventKey.new()
	task_key.pressed=true
	task_key.physical_keycode=KEY_T
	main.management._input(task_key)
	check(panel.page=="Build" and panel.sections.Settlement.text.contains("●") and panel.tabs.Build.text.contains("●"),"T opens the flagged warehouse action")
	main.management.set_speed(0)
	check(click_label("Buy 7 wood"),"Buy starter warehouse materials")
	check(click_label("Build Small warehouse") and main.management.building,"Build shortcut")
	var mode=main.build_mode
	var def=mode.current_def()
	check(def.id=="warehouse","Warehouse selected")
	var key=Vector3i(-3,-15,0)
	mode.target={"slot":def.slot,"key":key,"transform":mode.piece_transform(def,def.slot,key,0),"reason":"","offset":[0.,0.]}
	mode.place()
	for i in 5: await process_frame
	main.management.set_build(false)
	panel.open("Production")
	check(not panel.tabs.Build.text.contains("●") and panel.tabs.Production.text.contains("●"),"The flag moves from warehouse to cart")
	check(t.storage_limit()==80 and not t.Freight.has_home_driver(t),"Storage built and still no deliveries")
	check(click_label("Buy donkey cart") and t.Freight.home_cart(t),"Cart purchase")
	check(not panel.tabs.Production.text.contains("●"),"Cart purchase clears the transport flag")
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
	print("Havana forecast ",schedule)
	check(order.has("low_cents") and sail==2 and payment==4 and schedule.estimate,"One next-day Havana shipment and an estimated Day 4 payment")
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
			for dest in t.civic.exchange.days.get("4",{}).values():
				for firm in dest:
					if firm!="0": companies+=1
			check(companies==3,"All three competitors dispatched real cargo alongside the first order")
		if order.state=="done":
			var rate=t.trade.Exchange.price_at(order,int(order.get("sellers",0)))
			check(order.paid==roundi(rate*order.crates*.01) and order.get("settled_cents",0)==rate and day==payment,"Havana revenue settled at the actual seller count on the projected day")
			break
	check(order.state=="done" and floori(float(order.get("departure",-1))/1440.)+1==sail,"Havana shipped on the projected day")
	print("VILLAGE ORDERS FAILURES ",errors)
	quit(errors)
