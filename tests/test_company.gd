extends SceneTree
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var main: Node
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func shot(id: String) -> void:
	if DisplayServer.get_name()=="headless": return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(960,600)
	img.save_jpg("/tmp/banana-"+id+".jpg",.88)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/test_company_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main.founder.text = "Mango"
	main.firm.text = "Tropic Express"
	main._enter_settlement()
	var game: Node = main.campaign
	var world: Node3D = main.town_world
	var town: RefCounted = world.town
	var clock: Node = main.day.clock
	var p: Node3D = main.survivor
	var card: CanvasLayer = main.story.card
	await process_frame
	var co: Node=main.company
	check(not co.unlocked() and co.north.people.size()==6 and not co.s.discovered,"Independent village starts unknown")
	main.story._accept()
	main.day.raided=true
	main.story.beats.raid_1=true
	town.civic.first_defense=true
	for k in ["grove","church","home","pump"]: town.civic.projects[k]=true
	town.civic.briefed=true
	town.person("nico").arrives=1   # Paloma no longer lives here; Nico ships
	town.civic.shipping=true
	for pair in [["chencho","farmer"],["lupe","guard"],["beto","guard"],["nico","shipper"],["tomas","logger"]]: town.hire(pair[0],pair[1])
	town.money=137
	p.global_position=VL.at(VL.ELDER)+Vector3(0,.15,2)
	main.story.talk_elder()
	check(card.choose("Buy Canela") and co.s.horse,"Personal invitation unlocks Canela")
	await key(KEY_G)
	check(co.riding and p.riding,"Mount")
	p.global_position=VL.at(VL.STOREHOUSE)+Vector3.UP*.2
	for i in 3: town._new_crate("store",VL.STOREHOUSE)
	co.ui.show(co.ui.stores)
	check(card.choose("0 / 3: Pack"),"Pack donation")
	check(co.s.food==3 and town.count("store")==0,"Physical transfer at warehouse")
	card.close()
	town.stock.add("wood",15)
	town.stock.add("scrap_metal",8)
	town.stock.add("cloth",6)
	for id in ["wood","scrap_metal","cloth"]: co.pack_item(id,false)
	check(co.s.pack.wood>=10 and co.s.pack.scrap_metal>=4 and not co.s.wild,"Pack bridge and mill materials from the warehouse")
	p.global_position=co.scene.loc(Vector2(0,16))+Vector3.UP*.2
	p.orbit.rotation.y=0
	p.orbit.rotation.x=-.2
	for i in 25: await physics_frame
	await shot("horse")
	await key(KEY_G)
	check(co.s.discovered and not co.s.met and not main.build_grid.north_allowed,"Discovery before building rights")
	p.global_position=co.scene.loc(co.Road.LEADER)+Vector3(0,.2,1)
	for i in 3: await physics_frame
	check(main.interactions.best().get("key","")=="luz","Luz reachable")
	co.meet()
	await shot("council")
	check(co.s.met and co.sign_problem()!="","Council blocks premature agreement")
	for id in co.PACK: co.pack_item(id,true)
	card.refresh()
	check(card.choose("crossing   +20: Complete") and co.s.quests.has("bridge"),"Bridge")
	check(card.choose("sawmill   +25: Complete") and co.s.quests.has("mill"),"Mill")
	check(card.choose("crates   +15: Complete") and co.s.trust==65,"Donate")
	check(card.choose("Negotiate the charter"),"Negotiate")
	await shot("charter")
	var score: int=co.score()
	check(card.choose("Daily wage ($)     2: +") and co.score()==score+7,"Live council score")
	check(card.choose("Sign with Luz") and co.s.signed and town.money==95 and co.north.hired().size()==4,"Signed deal, upfront grant and hires")
	check(co.s.wild,"Charter includes a red cutting")
	if not co.s.signed:
		print(co.s)
		quit(1)
		return
	co.ui.show(co.ui.crew)
	await shot("northcrew")
	check(card.choose("Mateo") and card.choose("Appoint") and co.s.manager==1,"Appoint manager")
	card.close()
	await key(KEY_K)
	check(card.is_open and card.spec.title==("Heroes" if main.company.competition.active else "Company overview"),"Company shortcut")
	await shot("company")
	card.close()
	co.ui.focus(true)
	await create_timer(1.2).timeout
	check(main.management.active and main.management.chart.known(co.scene.loc(Vector2.ZERO)),"Overhead map discovers the village")
	await shot("ridge")
	main.management.leave(true)
	await physics_frame
	var b: Node=main.build_mode
	b.set_enabled(true)
	b.select(7)
	co.stock.add("wood",50)
	var n: int=co.stock.count("wood")
	var port: int=town.stock.count("wood")
	var pt: Vector3=co.scene.loc(Vector2(13,1))
	b._compute_target({"position":pt,"normal":Vector3.UP},null,Vector3.FORWARD)
	check(b.target.reason=="","Local floor "+str(b.target))
	b.place()
	check(town.stock.count("wood")==port and co.stock.count("wood")<n,"Construction uses northern stock")
	b.set_enabled(false)
	b.spawn_by_id("guard_tower","furniture",Vector3i(-46,-248,0))
	var post: int=co.north.people[3].post
	check(co.north.towers.has(post) and town.towers.is_empty() and co.pick_post(post)==10 and not co.pick_post(post),"Local tower and supply tree")
	var base:=Vector4i(-41,-236,0,0)
	for e in [Vector4i(0,0,0,0),Vector4i(1,0,0,0),Vector4i(0,1,0,0),Vector4i(2,0,0,1),Vector4i(0,0,0,1)]:
		b.spawn_by_id("wood_wall","edge",base+e)
	b.spawn_by_id("wood_doorway","edge",base+Vector4i(1,1,0,0))
	for x in 2:
		var cell:=Vector3i(base.x+x,base.y,0)
		b.spawn_by_id("wood_floor","cell",cell)
		b.spawn_by_id("metal_roof","cell",cell+Vector3i(0,0,1))
		b.spawn_by_id("bed","furniture",cell)
	co.finish("beds")
	check(co.beds()==2 and co.s.quests.has("beds") and game.capital_beds().is_empty(),"Custom housing counted only in San Plátano")
	co.s.route=false
	co.plant(0)
	check(not co.s.wild and co.s.grove[0]-co.now()>1439,"New red tree")
	for i in 140: co.work(.5)
	check(co.s.fruit==3,"Local farmer picks ready fruit")
	n=co.stock.count("wood")
	clock.advance(240.)
	check(co.stock.count("wood")==n+15,"Mill yield in four hours")
	check(co.pick_post(post)==10,"Tower crop replenishes")
	co.s.route=true
	clock.advance(.1)
	co.s.route=false
	check(co.s.driver==2 and co.s.cart.get("fruit")==2 and co.s.cart.duration<60,"Automatic freight crew and manager bonus")
	if co.s.cart.is_empty():
		quit(1)
		return
	clock.advance(30.)
	await physics_frame
	main.save_settlement()
	main.load_settlement()
	check(co.s.signed and co.s.cart.out and co.s.manager==1 and co.s.fruit==1 and co.north.hired().size()==4,"Restore charter, crew and outbound shipment")
	clock.advance(30.)
	var reds: Array=town.crates_at("store").filter(func(c):return c.get("red",false))
	check(reds.size()==2 and town.stock.count("wood")>port,"Red fruit and timber arrive at capital")
	if not reds.is_empty():
		var value: int=town.offer(reds[0])
		check(value==town.offer({})+3,"Red fruit premium")
		town._sell(reds[0])
		check(co.s.revenue==value and co.s.first_sale,"Revenue share")
	if reds.size()==2:
		var trade: RefCounted=town.trade
		var deal: Dictionary=trade.offers[0]
		deal.crates=1
		trade.accept(deal.id,"ridge")
		var before: int=co.s.revenue
		town._sell(reds[1])
		check(co.s.revenue==before+3,"Pier premium recognized at delivery")
		trade._sail()
		if not trade.voyages.is_empty(): trade._land(trade.voyages[0])
		check(co.s.revenue==before+3+deal.price,"Red sales share includes contract settlement")
	clock.advance(60.)
	check(co.s.trips==1 and co.s.driver==-1,"Return journey")
	main.day.next_day()
	clock.advance(main.day.bugle_minute()-clock.minute+.01)
	check(main.day.warned and co.s.raid_north and not world.raid.active,"Three hours warning before northern raid")
	clock.advance(180.)
	check(world.raid.active and world.raid.northern and town.alarm and co.north.alarm and world.raid.sent==8 and world.raid.targets.size()==2,"One eight-person raid split across two towns")
	for i in 20: await physics_frame
	main.save_settlement()
	main.load_settlement()
	check(world.raid.active and world.raid.northern,"Save during raid")
	for x in world.raid.soldiers: x.who.take_damage(10000.)
	for i in 40: await physics_frame
	check(not world.raid.active and not co.north.alarm and co.s.report.contains("Collectors"),"Local raid resolves")
	town.money=0
	co.payroll()
	check(co.s.strike and co.s.owed>=12,"Unpaid strike")
	town.money=100
	co.settle()
	check(not co.s.strike and not co.s.owed,"Back pay resolves strike")
	main.day.next_day()
	check(co.next_north() and co.next_size()==11,"Day three splits eleven between both villages")
	co.s.deadline=clock.day
	co.payroll()
	check(co.s.penalty,"Late clinic costs trust")
	for id in co.COST.clinic: co.stock.add(id,co.COST.clinic[id])
	co.finish("clinic")
	check(co.s.built_clinic and co.scene.clinic.visible,"Clinic opens")
	print("COMPANY FAILURES ",failures)
	quit(1 if failures else 0)
