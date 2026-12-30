extends "res://tests/test_hq_controls.gd"
const Trade=preload("res://scripts/hq/company_trade.gd")
const Firms=Trade.Firms

func shot(local):
	for i in 7:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://"+local+".png")

func run():
	seed(84)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	var ui=g.ui
	g.show_page("Shipping")
	await shot("shipping")
	verify(button(ui.body,"Vehicles") and button(ui.body,"Add packing house"),"Shipping uses the actionable operations table")
	await click(button(ui.body,"Increase storage"))
	await shot("storage")
	verify(g.page=="Production" and g.economy.view.expanded=="small_warehouse","Capacity opens the actual warehouse choices")
	g.show_page("Hiring")
	await shot("crew")
	g.close_page()
	g.build.show_materials()
	await shot("materials")
	g.close_page()
	g.landing.drill.orders_card(g.workers("guard").front())
	await shot("guard")
	g.landing.drill.card.close()
	await shot("overhead")
	verify(ui.rivals.visible and ui.rivals.get_child_count()==3,"Three overhead companies")
	var badge=ui.rivals.get_child(0)
	await click(badge)
	await shot("negotiation")
	var room=ui.pop.get_node_or_null("Diplomacy")
	if not room:
		verify(false,"A badge opens negotiations")
		quit(1)
		return
	var f=g.s.rivals[0]
	verify(room.port.ships.size()==1 and Trade.briefing(f)=="","Harbor without private data")
	await click(button(room,"+    Cash now"))
	await click(button(room.lists[1],"+"+"    Cash per week"))
	verify(room.draft==[{"cash":100},{"weekly":100}],"Inventory text buttons add the correct sides")
	var field=room.panel.find_child("cash",true,false)
	if field:field.value=1500
	await shot("loan")
	var initial=g.s.cash
	await click(button(room,"Propose deal"))
	verify(g.s.cash==initial+1500 and f.cash==6500 and g.s.agreements.size()==1,"Credit issued immediately and once")
	await click(button(room,"Agreements"))
	await shot("agreements")
	await click(button(room,"Espionage"))
	await shot("espionage")
	verify(not Trade.investigate(g,0,"cash"),"Cannot buy a report without a skill")
	g.s.founder={"1":true,"20":true,"35":true}
	room.show_info("Espionage")
	for key in Trade.INTEL:
		await process_frame
		await process_frame
		var price=Trade.INTEL[key][1]
		var budget=g.s.cash
		await click(button(room,"Fund   $%d"%price))
		verify(key in f.intel and g.s.cash==budget-price and not Trade.investigate(g,0,key),"One-time per company • "+key)
	verify(Trade.briefing(f).contains("$6500") and not Trade.briefing(g.s.rivals[1]),"Other firms remain private")
	await click(room.survey_button)
	await shot("port")
	verify(room.port.survey and not room.board.visible,"Visit a harbor")
	var pos=room.port.lens.position
	room.port.pan(Vector2(8,6))
	verify(pos!=room.port.lens.position,"Pan around modeled docks")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await shot("intel")
	verify(not ui.pop.visible and badge.get_node("Intel").text.contains("$6500"),"Return to planning and reveal only funded fields")
	for i in [1,2]:
		await click(ui.rivals.get_child(i))
		var meeting=ui.pop.get_node_or_null("Diplomacy")
		verify(meeting and meeting.index==i and not g.page,"Direct switch to "+Firms.LEADERS[i])
		await shot("rival"+str(i))
		await key(KEY_ESCAPE)
	var store=g.s.wood
	var rival_wood=f.wood
	verify(not Trade.sign(g,0,[{"wood":5},{"cash":1}],15) and g.s.wood==store,"Refused offer makes no partial transfer")
	verify(Trade.sign(g,0,[{"wood":5},{"cash":120}],15) and g.s.wood==store+5 and f.wood==rival_wood-5,"Two-sided inventory transfer")
	var resident=g.s.people.front()
	var prospect=Trade.workers(g,0,false).front()
	var workers=g.population()
	verify(Trade.sign(g,0,[{"person":prospect.id},{"person":resident.id,"cash":200}],15),"Employee exchange")
	verify(g.s.people.back().name==prospect.name and g.s.people.back().role=="idle" and g.population()==workers and f.roster.back().name==resident.name,"Worker identity and hiring state preserved")
	verify(Trade.workers(g,0,false).size()==2,"Taking a volunteer does not expose the whole workforce")
	verify(not Trade.sign(g,0,[{"weekly":1},{"cash":15}],0),"Invalid term rejected")
	var file="user://diplomacy-check.save"
	verify(g.write_save(file) and g.load_game(file) and g.s.agreements.size()==1 and g.s.rivals[0].intel.size()==3,"Save and restore agreements and reports")
	var prior=g.s.cash
	for n in 15:
		g.s.week+=1
		Trade.collect(g)
		Trade.collect(g)
	verify(g.s.cash==prior-1500 and not g.s.agreements,"Fifteen installments without double billing")
	prior=g.s.cash
	verify(Trade.sign(g,1,[{"weekly":100},{"cash":1500}],15),"Rival can borrow too")
	g.s.rivals[1].cash=10
	g.s.week+=1
	Trade.collect(g)
	verify(g.s.agreements.front().arrears==90,"Arrears persist")
	g.s.rivals[1].cash=2000
	g.s.week+=1
	Trade.collect(g)
	verify(g.s.rivals[1].cash==1810 and not g.s.agreements.front().arrears,"Arrears collected before expiry")
	for n in 13:
		g.s.week+=1
		Trade.collect(g)
	verify(g.s.cash==prior and not g.s.agreements and g.s.rivals[1].cash==510,"Rival repaid all fifteen installments including the overdue balance")
	verify(g.economy.Market.room(g.s.rivals[0],1)<320,"Single starter ship declines a large order before expansion")
	for company in g.s.rivals:company.fleet=3
	g.race.daily()
	verify(g.s.rivals.all(func(c):return Firms.active(c)>0 and c.last_run==g.s.week),"Private orders enter all three firms")
	g.s.week+=1
	g.race.daily()
	verify(g.s.rivals.any(func(c):return c.voyages.size()>0),"Cargo sails in a real hull")
	var test_firm=g.s.rivals[1]
	test_firm.book.clear()
	test_firm.voyages.clear()
	test_firm.fruit=480
	Firms.accept(test_firm,{"id":992,"city":"Havana","n":480,"tier":0,"window":96,"hours":16},8,g.s.week)
	Firms.dispatch(g.economy,test_firm,g.s.week,1)
	verify(test_firm.voyages.size()==1 and test_firm.voyages.front().berths.size()==2 and test_firm.fruit==0,"An order actually occupies two berths")
	g.pending.clear()
	g.ui.pop.hide()
	g.ui.open_trade(1)
	var visit=g.ui.pop.get_node("Diplomacy")
	visit.survey()
	await shot("convoy")
	verify(visit.port.ships.size()==1 and visit.port.crew.size()>0,"Only the remaining vessel is in harbor, with a moving crew")
	visit.leave()
	var balance=test_firm.cash
	var completed=test_firm.orders
	Firms.settle(test_firm,g.s.week+1)
	verify(not test_firm.voyages and test_firm.cash==balance+3840,"Payment arrives with the fleet")
	Firms.sell(test_firm,100)
	verify(test_firm.orders==completed+1,"Local surplus sales do not count as completed export contracts")
	g.s.week=92
	test_firm.fleet=9
	test_firm.plots=20
	test_firm.partners=4
	test_firm.specials=5
	Firms.grow(test_firm,48,1)
	test_firm.orders=100
	test_firm.score=Firms.milestones(test_firm,g.s.week)
	var endgame=test_firm.duplicate()
	endgame.orders=125
	verify(Firms.milestones(endgame,120)==25,"All 25 rival milestones are attainable")
	g.ui.open_trade(1)
	visit=g.ui.pop.get_node("Diplomacy")
	visit.survey()
	await shot("grown")
	verify(visit.port.ships.size()==9,"Mature harbor with full fleet")
	visit.leave()
	g.set_third(true)
	await process_frame
	verify(not ui.rivals.visible,"Rival panel hidden in combat view")
	print("SUMMARY ",failures," errors")
	quit(int(failures>0))
