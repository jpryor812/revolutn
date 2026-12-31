extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var errors:=0
func check(ok:bool,title:String) -> void:
	print("PASS " if ok else "FAIL ",title)
	if not ok: errors+=1

func _initialize() -> void:
	play.call_deferred()

func play() -> void:
	var main:Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="user://charter_opening_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var p:Node3D=main.survivor
	var world:Node=main.town_world
	var t:RefCounted=world.town
	var clock:Node=main.day.clock
	var g:Node=main.campaign
	var hints:Node
	for child in g.get_children():
		if child.has_method("label"): hints=child
	check(t.money==1000 and t.plants().size()==14,"Opening cash and trees")
	main.story._accept()
	check(t.money==900,"Village costs exactly $100")
	check(is_equal_approx(main.day.first_due+main.day.FIRST_WALK,clock.minute+60.),"Soldiers arrive one hour after accepting")
	await create_timer(.4).timeout
	check(not t.civic.shipping and world.captain.visible and not g.quests.room.visible and not main.world.village.get_node("Chapel").visible and not main.world.village.get_node("Chapel/Solid").collision_layer and not t.facility("warehouse") and g.quests.has_water(),"Captain Hale is on the pier; well works without a church or warehouse")
	main.story.open_dock()
	check(main.story.card.is_open and main.story.card.choose("Aye aye"),"...and she only says come back later")
	var ids:Array=t.present().map(func(x):return x.id)
	ids.sort()
	check(ids.size()==12 and t.hired().size()==12 and t.with_job("logger").size()==2 and t.with_job("miner").size()==2,"12 employees including lumberjacks and miners")
	check(g.community.shortages().is_empty(),"Starting settlement meets the crew’s needs")
	p.global_position=VL.at(VL.ELDER)
	main.story.talk_elder()
	check(main.story.card.choose("Buy Canela") and main.company.s.horse and t.money==800 and not main.company.s.invited,"Buy donkey without starting Chapter 2")
	p.global_position=world._on_ground(VL.BOULDER+Vector2(0,1.6))
	p.orbit.rotation=Vector3.ZERO
	await physics_frame
	p._enter_cover()
	check(p.cover!=null,"Boulder cover")
	p._leave_cover()
	var cash_before:int=t.money
	for id in ["lupe","beto"]: t.hire(id,"guard")
	check(cash_before==t.money and t.wage(t.person("lupe"))==8 and t.wages_due()==96,"No double hiring and $96 due at close")
	clock.advance(60.)
	await create_timer(.4).timeout
	var raid:Node=world.raid
	check(raid.opening and raid.soldiers[0].who.priority_guard==world.bodies.lupe and raid.soldiers[1].who.priority_guard==world.bodies.beto,"One collector per guard")
	p.health.health=49
	await process_frame
	await process_frame
	check(paused and main.story.card.is_open and main.story.has("healing"),"Healing pauses first raid")
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_H
	event.pressed=true
	await create_timer(.23,true).timeout
	Input.parse_input_event(event)
	await process_frame
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame
	check(not paused,"H resumes play")
	if paused: main.story.card.close()
	check(p.health.health==59,"Ten health")
	for i in 5: raid.soldiers[i].who.take_damage(1000.)
	await create_timer(.5).timeout
	check(raid.active and not raid.retreating and raid.standing()==1,"Last one stays")
	raid.soldiers[5].who.take_damage(1000.)
	await create_timer(.5).timeout
	check(not raid.active and raid.report.knocked_out==6,"Six knockdowns")
	var q:Node=g.quests
	main.story.craft("38_revolver")
	await create_timer(.4).timeout
	check(q.current()=="chencho","After the raid, restore the grove first")
	check(t.civic.drops.all(func(b):return b.loot in ["watch","necklace",""] and b.wood<=1 and b.stone<=1 and b.scrap_metal<=1),"Only valuables and single resource units")
	var cash_loot:int=t.money
	for bag in t.civic.drops.duplicate(): g.collect(bag)
	if main.story.card.is_open:main.story.card.close() # captured orders pause play
	await create_timer(.4).timeout
	check(t.civic.drops.is_empty() and t.money>cash_loot and t.civic.looted,"Looted every soldier (+$%d)"%(t.money-cash_loot))
	check(q.current()=="chencho" and not q.heard("chencho"),"First request: the grove")
	check(main.objectives.text().begins_with("Don Chencho needs your help with the banana grove"),"Go and talk to him (%s)"%main.objectives.text())
	main.story.talk_person("chencho")
	check(main.story.card.is_open and main.story.card.choose("Get planting!") and q.heard("chencho") and q.FARMERS.all(q.farming),"Chencho asks for two trees and two farmers")
	main.story.card.close()
	var mature:Array=t.plants()
	for i in 2:
		var harvested:int=t.harvest(mature[i].i)
		check(harvested>0,"Cut ripe tutorial bunch %d"%(i+1))
		main.story.pick_up(harvested)
		await process_frame
		if i==0:
			await create_timer(.3).timeout
			check(main.objectives.text().begins_with("Plant now, sell later"),"Plant now, sell later (%s)"%main.objectives.text())
		main.interactions.plant_carried(t.next_free_plot())
	check(q.planted()==2,"Two new trees")
	for id in ["chencho","tomas"]: t.hire(id,"farmer")
	await create_timer(.5).timeout
	check(q.done("chencho") and g.bay.phase=="fish" and not t.civic.shipping,"Grove opens fishing village")
	# Combat and checkpoint flow have their own integration test in test_bahia.gd.
	g.bay.phase="choose"
	g.bay.pick(0)
	g.bay.pick(1)
	g.bay.welcome()
	check(q.current()=="alcazar" and t.capacity()==16 and t.plants().size()==16,"Sixteen plots and the family request")
	q.talk("alcazar")
	check(main.story.card.choose("I'll do it"),"Agree to house the crew")
	main.story.card.close()
	var before_kit:int=t.money
	t.stock.spend({"stone":t.stock.count("stone")})
	var fee:int=q.bill()
	check(fee>0,"Dock has missing cottage supplies")
	main.story.open_dock()
	check(main.story.card.choose("Buy cottage supplies") and t.money==before_kit-fee,"Buy only missing supplies")
	main.story.open_dock()
	main.story.card.refresh()
	var sale:int=g.valuables()
	if sale>0: check(main.story.card.choose("Sell all watches") and t.money==before_kit-fee+sale,"Sell each find once")
	check(not main.story.card.choose("Sell all watches"),"No duplicate sale")
	p.global_position=VL.at(VL.LOT)
	main.story.card.close()
	main.build_mode.set_enabled(true)
	var mode=main.build_mode
	check(mode.current_def().id=="cottage","B suggests Village Cottage")
	mode._compute_target({"position":VL.at(VL.LOT),"normal":Vector3.UP},null,Vector3.FORWARD)
	check(mode.target.reason=="","Plot ready "+mode.target.reason)
	mode.place()
	await create_timer(.4).timeout
	check(g.capital_beds().size()==2,"Cottage provides two sheltered beds")
	check(main.company.competition.active and main.company.competition.markers.size()==30 and t.trade.contracts.is_empty(),"Cottage opens 20 villages and ten outposts before signing or welcoming")
	var opened=main.company.competition.s.start
	q.talk("alcazar")
	check(main.story.card.choose("Your house is ready") and q.done("alcazar"),"Family settles")
	check(t.person("nico").hired and t.person("nena").hired,"Family employed")
	await process_frame
	await process_frame
	check(main.story.card.is_open and main.story.card.spec.title=="A home for your crew","Needs lesson")
	main.story.card.close()
	await create_timer(.3).timeout
	for id in ["lupe","beto"]:
		if not t.person(id).hired: t.hire(id,"guard")
		else: t.assign(id,"guard")

	check(t.storage_limit()==0 and t.trade.sign_problem(t.trade.offers[0].id)!="","Tutorial requires a warehouse before first signing")
	for material in ["wood","stone"]:
		var needed=maxi(0,(12 if material=="wood" else 4)-t.stock.count(material))
		if needed: check(t.buy_material(material,needed),"Buy missing warehouse "+material)
	main.build_mode.set_enabled(true)
	mode.select(mode.pieces.find_custom(func(d):return d.id=="warehouse"))
	var def=mode.current_def()
	var key=Vector3i(-3,-15,0)
	mode.target={"slot":def.slot,"key":key,"transform":mode.piece_transform(def,def.slot,key,0),"reason":"","offset":[0.,0.]}
	var money=t.money
	mode.place()
	await create_timer(.4).timeout
	mode.set_enabled(false)
	check(t.storage_limit()==80 and t.money==money-50,"Built small warehouse")
	check(t.storage_sites.size()==1 and t._shelf_task(t.field_farmers()[0],"stowing",1.).to.distance_to(t.storage_sites[0])<1.,"Farmer unloads at the constructed entrance")
	check(t.trade.sign_problem(t.trade.offers[0].id)!="","No hand hauling")
	g.journal_map()
	var panel=main.management.panel
	panel.open("Logistics")
	var bought=false
	for button in panel.body.find_children("*","Button",true,false):
		if "Buy donkey cart" in button.text and not button.disabled:
			button.pressed.emit()
			bought=true
			break
	check(bought and t.money==money-350 and t.Freight.home_cart(t),"Buy the dock cart from the Logistics ledger")
	await process_frame
	var was=t.field_farmers().size()
	var levels=t.farmer_levels()
	panel.open("Production")
	var assigned=false
	for button in panel.body.find_children("*","Button",true,false):
		if "Drive •" in button.text and not button.disabled:
			button.pressed.emit()
			assigned=t.Freight.has_home_driver(t)
			break
	if assigned: levels-=t.level(t.person(t.Freight.home_cart(t).driver),"farmer")
	check(assigned and t.field_farmers().size()==was-1 and t.farmer_levels()==levels and t.grow_minutes()==maxf(120.,360.-levels*10.),"Production driver button removes one farmer from the field")
	for group in panel.GROUPS:
		for section in panel.GROUPS[group]:
			panel.open(section)
			check(panel.page==section and panel.body.get_child_count()>0,"Journal page "+section)
	panel.open("Shipping")
	check(g.c.get("briefed",false) and t.trade.contracts.is_empty(),"Business forecast")
	check(g.community.next_export_event().is_empty(),"An empty dock never blocks fast forward")
	var signed:=false
	for button in panel.body.find_children("*","Button",true,false):
		if button.text=="Sign and load" and not button.disabled:
			button.pressed.emit()
			signed=true
			break
	check(signed and t.trade.loading!=0,"Sign and load first export")
	await process_frame
	var passed=false
	for button in panel.body.find_children("*","Button",true,false):
		if "Pass to competitive bids" in button.text and not button.disabled:
			button.pressed.emit()
			passed=true
			break
	check(passed and panel.page=="Sealed bids" and t.civic.auctions.front().passed_by==0,"Pass opens Competitive bids with the declined offer first")
	main.management.leave(true)
	main.story.card.close()
	check(main.company.competition.active and main.day.prologue(),"Explore with raid protection until payment")
	if not signed:
		quit(1)
		return
	var order=t.trade.contracts[0]
	# Advance physical worker tasks with game-time minutes. The separate night
	# suite exercises actual raids, and test_bahia exercises dock combat.
	for i in 3600:
		if t.minute>=1440.:
			t.payday()
			t.next_day()
		if not t.trade.voyages.is_empty(): break
		t.tick(2./3.,1.)
	check(t.trade.voyages.size()==1 and t.trade.voyages[0].good==20,"Twenty real farm crates sailed together")
	if t.trade.voyages.is_empty():
		print("BLOCKER ",order," store ",t.count("store")," pier ",t.count("ship"), " hands ",t.count("hands")," farm ", t.plants(), " crew ",t.hired())
		quit(1)
		return
	var departure=t.trade.now()
	var payment_event=g.community.next_export_event()
	check(payment_event.get("title")=="Payment in" and payment_event.left==ceili(order.return_at-departure),"Cash at close on the exploration HUD")
	print("First convoy departed at minute ",departure)
	var restored=preload("res://scripts/town/town.gd").new()
	restored.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	check(restored.trade.voyages.size()==1 and restored.trade.voyages[0].good==20,"Reloaded the same voyage")
	for town in [t,restored]:
		for i in 2500:
			if town.minute>=1440.:
				town.payday()
				town.next_day()
			town.tick(1.,1.)
			if town.trade.contracts[0].state=="done": break
		check(town.trade.contracts[0].state=="done" and town.trade.contracts[0].paid==125,"Havana paid exactly $125")
		check(town.minute==1439. and town.trade.now()>=departure+960.,"Payment closes after the 16-hour voyage")
		var cash=town.money
		town.trade.tick()
		check(town.money==cash,"No duplicate payment")
	check(t.money==restored.money,"Same cash after reloading at sea")
	check(main.company.competition.active and main.company.competition.s.start==opened,"Race continues through payment")
	print("First payment on day ",t.day," at ",t.minute," cash ",t.money)
	t.stock.add("scrap_metal",3)
	t.stock.add("wood",8)
	var balance=t.money
	g.church_plan()
	check(main.story.card.choose("Build the church") and t.money==balance-180 and t.civic.has("repair_until"),"Order a church at the marked site")
	main.story.card.close()
	check(not q.room.visible and not q.done("remedios"),"Church closed during construction")
	t.civic.repair_until=t.day*1440.+t.minute
	hints._process(1.)
	check(q.done("remedios") and q.room.visible and main.world.village.get_node("Chapel").visible and main.world.village.get_node("Chapel/Solid").collision_layer==1,"Church opens with room and collision")
	print("CHARTER OPENING FAILURES ",errors)
	quit(errors)
