extends SceneTree
## Exercise the live Five Shores turn controller, including transitions at
## which the economy must not advance and an offensive across a friendly port.
var failures=0
var g

func _initialize():
	seed(313)
	run.call_deferred()

func check(ok,why):
	print("PASS " if ok else "FAIL ",why)
	if not ok: failures+=1

func use():
	var event=InputEventKey.new()
	event.pressed=true
	event.physical_keycode=KEY_E
	return g.combat.handle(event)

func complete(f,b):
	for bit in g.land.HOUSE_PARTS:
		if not b.parts&bit: check(g.land.add_piece(f,b,bit),"Enclose floor")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.start()
	g.set_process(false)
	var f=g.firms[0]
	var t=g.turns
	var land=g.land
	var eco=g.economy
	var firm=g.firms[1]
	check(not t.attack(1) and not t.end_day(),"No skipping defense")
	var room=land.build(f,"cottage",Vector2i(2,5))
	complete(f,room)
	var wing=land.build(f,"cottage",Vector2i(4,5))
	complete(f,wing)
	check(land.links(f,room,0)==2 and land.links(f,wing,0)==8 and eco.beds(f)==8,"Shared walls open in both directions")
	g.builder.open("Shelter","upper")
	check(g.builder.purchase(Vector2i(2,5)) and eco.beds(f)==8,"Upper deck keeps downstairs beds")
	check(g.builder.chosen=="house_wall","An upstairs room requires no external door")
	for i in 5:
		check(g.builder.purchase(Vector2i(2,5)),"Finish upper room in builder")
	g.builder.close()
	check(eco.beds(f)==12 and land.links(f,room,1)==0,"One upper room, three finished rooms")
	g.builder.sync()
	g.survivor.position=land.point(f,room)+Vector3.UP*.2
	check(use() and g.survivor.position.y-land.point(f,room).y>3.,"Climb inside a house")
	check(use() and g.survivor.position.y-land.point(f,room).y<1.,"Return to ground floor")
	for item in [["well",6,7],["coop",10,6],["warehouse",6,9]]:
		check(land.build(f,item[0],Vector2i(item[1],item[2])),"Build "+item[0])
	for z in range(12,16): land.build(f,"road",Vector2i(7,z))
	for x in range(1,5):
		for z in range(9,12):
			var plot=land.build(f,"dirt",Vector2i(x,z))
			if plot: land.plant(f,plot)
	eco.buy_cart(f)
	g.builder.sync()
	var store=land.get_at(f,Vector2i(6,9))
	var bay=g.builder.sites["0/%d"%store.id].get_child(0).get_node("Cargo")
	check(bay.get_child_count() and bay.get_children().all(func(piece):return not piece.visible),"Warehouse shelves start empty")
	g.crew.tick(.1)
	check(g.crew.ports[0].carts.front().position.distance_to(land.at(0,eco.route(f).front()))<.1,"Cart parks at the loading end")
	check(t.pact(1) and not t.pact(4) and t.can_reach(2) and not t.can_reach(3),"One alliance extends reach exactly one port")
	land.build(firm,"warehouse",Vector2i(0,9))
	firm.crates=10
	firm.fruit=[{"age":24.,"n":10,"strain":"Plantain"}]
	var total=f.cash+firm.cash
	check(t.trade(true) and not firm.crates and f.crates==10 and f.fruit[0].strain=="Plantain","Trade preserves the actual fruit")
	g.builder.sync()
	check(bay.get_children().any(func(piece):return piece.visible),"Stored inventory appears on shelves")
	check(t.trade(false) and f.crates==0 and firm.crates==10 and f.cash+firm.cash==total,"Trade conserves crates and cash")
	g.market.sign(f,f.offers.front())
	g._process(6.)
	check(g.now==0. and not f.stats.grown and g.firms[4].buildings,"Rivals build during untimed planning")
	var previous=f.duplicate(true)
	g.open_page("Night")
	var projection=g.desk.forecast
	check(not g.desk.shipping_alert and projection.inventory[5][1][0]==12 and previous==f,"Night review uses signed forecast without side effects")
	check(t.launch() and not t.launch(),"Only one dispatch")
	t.tick(5.)
	check(g.firms.slice(1).all(func(co):return co.stats.shipped>0),"Every rival can export during dispatch")
	check(g.combat.waves.size()==5 and g.combat.remaining(0)==6 and t.phase==t.HOLD,"All five ports under attack")
	check(not t.end_day() and not t.attack(2),"Defend before raiding")
	g.combat.finish(0,g.combat.waves[0])
	t.tick(.4)
	check(t.phase==t.FREE and g.day==1 and f.stats.shipped==12,"Defense leaves time to loot")
	check(not t.attack(1) and not t.attack(3) and t.attack(2),"Ally grants access to second neighbor")
	var target=g.firms[2]
	# Force one extra free hull even when the other boats have sailed.
	target.ships.append({"kind":"schooner","back":0.,"left":0.,"city":""})
	var hulls=target.ships.size()
	check(use() and target.ships.size()==hulls-1 and not t.charges,"Sink a docked ship")
	var cash=f.cash+target.cash
	var stock=f.crates+f.dock_crates+target.crates+target.dock_crates
	var previous_theft=f.stats.stolen
	check(use() and target.retaliate>0 and f.stats.stolen>previous_theft,"Steal cargo and provoke a response")
	check(target.cash+f.cash==cash and stock==f.crates+f.dock_crates+target.crates+target.dock_crates,"Theft conserves cash and stock")
	var warehouse=target.buildings.filter(func(b):return b.key=="warehouse").front()
	g.combat.damage_building(target,warehouse,999.)
	check(not warehouse.hp,"Enemy warehouse disabled")
	g.crew.tick(.1)
	var worker=target.workers.front()
	var actor=g.crew.actor(2,worker.id)
	g.survivor.position=actor.position
	g.combat.sync_crew(target,true)
	g.combat.crew_hitboxes[2][worker.id].take_damage(100.)
	check(use() and f.workers.has(worker) and not target.workers.has(worker),"Take one downed employee")
	t.retreat()
	check(not t.attack(4) and not g.combat.can_hit(target),"Retreat closes the offensive for the day")
	if ProjectSettings.get_setting("application/config/name").begins_with("BananaTest-"):
		for i in g.combat.waves.keys(): g.combat.finish(i,g.combat.waves[i])
		var saved=g.save_game()
		check(saved,"Save after an allied raid")
		if saved:
			g.reload_save()
			await scene_changed
			g=current_scene
			g.set_process(false)
			t=g.turns
			f=g.firms[0]
			firm=g.firms[1]
			eco=g.economy
			check(t.phase==t.FREE and t.ally==1 and t.attacked and not t.attack(4),"Reload keeps the alliance and spent offensive")
			check(g.firms[2].retaliate>0 and eco.beds(f)==12,"Retaliation and connected floors survive reload")
	check(t.end_day() and g.day==2 and t.phase==t.PLAN and not t.end_day(),"Close remaining rival fights and settle exactly once")
	check(f.yesterday_grown==projection.inventory[1][1][0],"Forecast matches the full harvest")
	check(t.launch(),"Start second night")
	t.tick(5.)
	check(g.combat.remaining(0)>0,"Night two attack guaranteed")
	g.combat.finish(0,g.combat.waves[0])
	t.tick(.4)
	check(g.combat.waves.has(0) and g.combat.waves[0].source==2,"Target sends a reprisal after government attack")
	for i in g.combat.waves.keys(): g.combat.finish(i,g.combat.waves[i])
	t.tick(.4)
	check(t.end_day(),"Return to planning")
	for building in f.buildings:
		if building.key=="well": building.hp=0.
	f.unmet=1
	var leaver=f.workers.back()
	for b in g.firms[4].buildings: b.hp=0.
	check(eco.happiness(firm)>eco.happiness(g.firms[4]) and "Day 3" in eco.warning(f),"Shortage deadline and neighbor happiness")
	eco.midnight(f)
	check(not f.workers.has(leaver) and firm.workers.has(leaver),"An actual resident moves to the happier adjacent company")
	print("TURN FAILURES ",failures)
	quit(failures)
