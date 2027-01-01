extends SceneTree
var errors = 0
var main
var panel
var t

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	play.call_deferred()

func click_label(words):
	for button in panel.body.find_children("*","Button",true,false):
		if words in button.text and not button.disabled:
			button.pressed.emit()
			return true
	return false

func play():
	main = load("res://scenes/standalone.tscn").instantiate()
	main.save_path="user://village_supply.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main._enter_settlement(true)
	t=main.town_world.town
	panel=main.management.panel
	var day=main.day
	var game=main.estate
	var start=day.clock.minute
	check(t.assign(t.with_job("shipper")[0].id,"scout"),"Assign resident as a scout")
	game.open_desk("Scouts")
	check(click_label("Find specialist"),"Dispatch from the desk")
	check(day.clock.minute==start and not main.company.competition.open(main.company.competition.s.heroes[0]),"Assignment alone does not advance scouting")
	# Exercise the first production period separately from the combat test.
	game.Turn.progress(game,600)
	check(t.plants().size()==14,"No automatic planting (actual %d)"%t.plants().size())
	check(t.storage_used()==0 and t.crates_grown()==0,"No crates picked without storage (%d grown, %d held)"%[t.crates_grown(),t.storage_used()])
	panel.open("Build")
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
	check(t.storage_limit()==80 and not t.Freight.has_home_driver(t),"Storage built and still no deliveries")
	check(click_label("Buy") and t.Freight.home_cart(t),"Cart purchase")
	var growth=t.grow_minutes()
	check(t.Freight.has_home_driver(t) and t.field_farmers().size()==4 and growth==1440.,"Cart automatically uses the crew without a permanent driver")
	var idle=t.Freight.home_cart(t)
	var roster=t.Freight.routes(t)
	for k in 4: roster["extra"+str(k)]=idle.duplicate(true)
	var staffed=t.Freight.staffed_routes(t)
	check(staffed.size()==4 and staffed[0].driver!=staffed[1].driver and not idle.driver and t.field_farmers().size()==4,"Five parked carts quote only four drivers and reserve none")
	for k in 4: roster.erase("extra"+str(k))
	for lv in [1,2,3]:
		check(t.job_output(t.with_job("farmer")[0],"farmer",lv)=="+%d%% yield"%lv,"Hiring shows yield for farmer level %d"%lv)
	panel.open("Shipping")
	check(click_label("Sign and load"),"First contract")
	if not t.trade.contracts:
		quit(1)
		return
	main.management.leave(true)
	var order=t.trade.contracts[0]
	var driving=false
	t.daily_harvest()
	for i in 4500:
		if t.minute>=1440.:
			t.payday()
			t.next_day()
		if not t.trade.voyages.is_empty(): break
		t.tick(2./3.,1.)
		if not driving and t.Freight.home_cart(t).cargo:
			driving=true
			check(t.Freight.home_cart(t).driver!="" and t.grow_minutes()==growth and t.farmer_levels()==8,"In transit the driver's levels still count")
	check(driving and t.trade.voyages.size()==1 and t.trade.voyages[0].good==20,"Twenty crates from grove to schooner")
	check(t.day==1 and order.sail_day==1 and order.paid==0,"One opening-day departure, payment outstanding")
	for i in 4600:
		if t.minute>=1440.:
			t.payday()
			t.next_day()
		if order.state=="done": break
		t.tick(2./3.,1.)
	check(t.Freight.home_cart(t).driver=="" and t.field_farmers().size()==4,"After delivery the driver rejoins the field crew")
	check(order.state=="done" and t.day==3 and order.paid==roundi(20*order.settled_cents*.01) and order.low_cents<=order.settled_cents and order.settled_cents<=order.high_cents and t.minute==1439,"Havana clears inside its signed range two days after departure")
	print("VILLAGE SUPPLY FAILURES ",errors)
	quit(errors)
