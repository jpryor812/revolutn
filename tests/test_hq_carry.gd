extends "res://tests/test_hq_live_input.gd"

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	g.auto_path="user://test-carry-auto.save"
	g.save_path="user://test-carry-manual.save"
	root.add_child(g)
	current_scene=g
	await frames(5)
	await tap(KEY_TAB)
	var c=g.combat
	var e=g.economy
	var stock=g.s.econ
	var store=g.pos(g.sites("warehouse").front())+Vector2.DOWN*7.
	var dock=g.pos(g.sites("dock").front())+Vector2.DOWN*12.
	var field=g.pos(g.sites("farm").front())
	var road=Vector2(0,28)
	c.player.position=c.ground(store)
	e.put(stock,1,"Cavendish",1.,"added")
	e.put(stock,2,"Gros Michel",3.,"added")
	await frames(5)
	verify(g.status().contains("Cavendish"),"Storage prompt names the oldest crate")
	await tap(KEY_F)
	verify(c.shooter.burdened and g.crates.model.visible and not c.shooter.rig.gun.visible and stock.today.close==2,"F takes exactly one packed crate and moves it into the founder’s arms")
	verify(not g.ui.site_prompt.visible,"Delivery takes priority over the building menu")
	press_key(KEY_SHIFT,true,true)
	press_key(KEY_W,true,true)
	await frames(10)
	verify(not c.motion.sprinting and c.motion.stamina==100.,"Carrying a crate blocks sprint")
	press_key(KEY_SHIFT,false,true)
	press_key(KEY_W,false,true)
	await frames(5)
	await tap(KEY_G)
	verify(not c.shooter.riding and c.shooter.burdened,"Cannot ride away with arms full")
	c.player.position=c.ground(road)
	await tap(KEY_E)
	verify(g.s.manual_case.has("point") and not c.shooter.burdened and c.shooter.rig.gun.visible,"Set the crate down and return to carrying the gun")
	verify(g.save_game() and g.load_game(),"Save and load with dropped crate")
	stock=g.s.econ
	await tap(KEY_TAB)
	c.player.position=c.ground(road)
	await tap(KEY_E)
	verify(c.shooter.burdened and g.s.manual_case.born==1.,"Pick the dropped crate back up after loading")
	c.player.position=c.ground(store)
	await tap(KEY_E)
	verify(not g.s.has("manual_case") and stock.today.close==3 and stock.lots.front().fruit=="Cavendish" and stock.lots.front().born==1.,"Return preserves stock, freshness, variety and FIFO order")
	c.player.position=c.ground(field)
	await tap(KEY_F)
	verify(g.s.manual_case.fruit=="Gros Michel" and stock.today.close==2,"Farm offers only its own variety from packed stock")
	var cash=g.s.cash
	c.player.position=c.ground(dock)
	await tap(KEY_E)
	verify(g.s.cash==cash+2 and not g.s.has("manual_case") and stock.today.close==2,"Deliver a single crate to Hale at the dock")
	await tap(KEY_E)
	verify(g.page=="Build" and g.build.materials,"Empty hands still open Hale's market")
	await tap(KEY_ESCAPE)
	c.player.position=c.ground(store)
	await tap(KEY_F)
	mouse(MOUSE_BUTTON_RIGHT,true)
	await frames(4)
	verify(not c.shooter.burdened and c.shooter.aiming and g.s.manual_case.has("point"),"Aiming frees both hands and drops the crate")
	mouse(MOUSE_BUTTON_RIGHT,false)
	var ammo=g.s.ammo
	await tap(KEY_O)
	verify(g.s.ammo==ammo+30 and stock.today.close==1 and not g.s.has("manual_case"),"O opens a nearby crate once for ammunition")
	await tap(KEY_F)
	e.sign(stock.offers.front().id)
	c.player.position=c.ground(dock)
	var earlier=stock.fleet[0].at
	stock.fleet[0].at=g.now()+24.
	verify(g.crates.action(g).key=="store","The dock does not offer loading while the only eligible ship is away")
	stock.fleet[0].at=earlier
	verify(g.crates.action(g).key=="queue","An eligible hull is required to queue a hand-carried crate")
	await tap(KEY_E)
	verify(not g.s.has("manual_case") and stock.today.close==1 and stock.lots.front().born==3. and g.s.cash==cash+2,"A matching contract keeps fruit in the shared export queue with its packing date")
	c.player.position=c.ground(store)
	verify(e.staged(stock)==1 and e.stored(stock)==0 and not g.crates.action(g),"Loaded fruit cannot be picked up or spent twice")
	e.add_crates(1)
	await tap(KEY_F)
	e.add_crates(e.road.storage)
	await tap(KEY_E)
	verify(g.s.manual_case.has("point") and e.stock(stock)==e.road.storage and stock.today.close==e.stock(stock),"Full storage leaves the crate beside the store")
	g.s.manual_case.born=g.now()-e.shelf_life()
	await frames(3)
	verify(not g.s.has("manual_case") and not g.crates.model.visible and stock.lost==1,"A loose crate still spoils on schedule")
	print("SUMMARY ",failures," errors")
	quit(failures)
