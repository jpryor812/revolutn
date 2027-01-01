extends SceneTree
## Real inventory, economy, buildings, raid damage and save roundtrip.
var errors:=0
var main

func check(ok:bool,title:String):
	print("PASS " if ok else "FAIL ",title)
	if not ok: errors+=1

func _initialize():
	play.call_deferred()

func spawn(id,x,z):
	return main.build_mode.spawn_by_id(id,"furniture",Vector3i(x,z,0))

func play():
	main=load("res://scenes/standalone.tscn").instantiate()
	main.save_path="user://damage_test.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main._enter_settlement(true)
	var game=main.estate
	var t=game.t
	var stock=t.stock
	var mode=main.build_mode
	var grid=main.build_grid
	var cm=main.campaign.community
	var damage=game.damage
	var store=spawn("warehouse",0,-16)
	var site=store.key
	var where=store.global_position
	var cost=t.money
	var home=spawn("cottage",8,-18)
	var coop=spawn("coop",-8,-18)
	var generator=spawn("generator",6,-9)
	var ice=spawn("icehouse",9,-9)
	var gun=spawn("hand_peel",-6,-10)
	check(t.storage_limit()==120 and damage.targets().has(where),"A live warehouse is targetable and powered refrigeration adds 40 slots")
	check(cm.levels()[1][1]==16 and cm.levels()[5][1]==15,"Food and shelter before attack")
	damage.hit(where,3.,24.)
	check(t.storage_limit()==120 and damage.efficiency(store)==1.,"76% intact retains full output")
	damage.hit(where,3.,1.)
	check(t.storage_limit()==100 and damage.efficiency(store)==.75,"75% health cuts 80 storage to 60")
	damage.hit(where,3.,25.)
	check(t.storage_limit()==80 and damage.efficiency(store)==.5,"50% health halves 80 storage to 40")
	for i in 12: t._new_crate("store",t.storage_sites[0])
	damage.hit(where,3.,25.)
	check(not t.storage_limit() and not t.storage_sites and t.count("store")==12 and damage.needs_warehouse_repair(),"25% shuts doors and blocks intake, preserving existing cargo")
	damage.hit(where,3.,25.)
	check(store.health==0 and store.has_node("Ruins") and not damage.targets().has(where),"Ruins need rebuilding and do not attract fire")
	check(store.scrap_yield().wood==0 and not damage.summary().is_empty(),"Ruins cannot be dismantled for full value")
	var bill=store.repair_cost()
	stock.set_counts({"wood":bill.wood,"stone":bill.stone-1})
	check(not damage.repair(store) and stock.count("wood")==bill.wood,"Repairs with insufficient stone are atomic")
	damage.hit(ice.global_position,2.,50.)
	check(is_equal_approx(t.facility_rate("icehouse"),.5),"Refrigeration capacity scales independently")
	damage.hit(coop.global_position,2.,50.)
	damage.hit(home.global_position,2.,50.)
	check(cm.levels()[1][1]==14 and cm.levels()[5][1]==13,"Damaged coop and cottage reduce food and beds")
	t.civic.lead=2
	check(cm.levels()[5][1]==14,"Leader adds a second bed to a half-operating four-bed cottage")
	t.civic.erase("lead")
	damage.hit(gun.global_position,2.,100.)
	check(damage.efficiency(gun)==0. and gun.has_node("Ruins"),"Turret destroyed in place")
	game.state.reinforced=true
	damage.hit(generator.global_position,2.,100.)
	check(generator.health==generator.max_health*.25 and not cm.count("icehouse"),"Reinforcement cuts 100% damage to 75%. Offline generator breaks cold chain")
	main.save_settlement()
	main.load_settlement()
	await process_frame
	store=grid.furniture[site]
	check(store.has_node("Ruins") and not t.storage_limit() and t.count("store")==12,"Ruins, operating state and cargo survive JSON reload")
	check(game.Turn.actions(game).has("Defense"),"Defense is flagged for repairs")
	var panel=main.management.panel
	panel.open("Defense")
	await process_frame
	var link=panel.body.find_children("*","Button",true,false).filter(func(b):return b.text=="Buy materials")
	if link: link[0].pressed.emit()
	check(link.size()==1 and panel.page=="Build" and panel.body.find_children("*","Button",true,false).any(func(b):return "Buy 1 wood" in b.text),"Repair shortage leads to materials counter")
	stock.set_counts({"wood":100,"stone":100,"scrap_metal":100})
	panel.open("Defense")
	await process_frame
	var buttons=panel.body.find_children("*","Button",true,false).filter(func(b):return b.text=="Repair all")
	var total=damage.quote(damage.repairs())
	if buttons: buttons[0].pressed.emit()
	check(buttons.size()==1 and not damage.has_damage() and t.money==cost,"Defense journal rebuilds ruined pieces in place with no cash deduction")
	for k in total:
		check(stock.count(k)==100-total[k],"Deduct exact "+k+" cost")
	check(t.storage_limit()==120 and t.count("store")==12 and store.health==store.max_health and not store.has_node("Ruins"),"Rebuilding restores storage and the structure model")
	game.state.reinforced=false
	damage.hit(store.global_position,2.,50.)
	mode._repair_target(store)
	mode.place()
	check(t.storage_limit()==120 and not damage.has_damage(),"Point-and-repair uses the same real grid and crew")
	var wall=mode.spawn_by_id("wood_wall","edge",Vector4i(5,-12,0,0))
	wall.take_damage(9999.)
	check(grid.edges.has(wall.key) and wall.has_node("Ruins") and not grid.is_wall(wall.key),"Destroyed wall remains rebuildable but cannot shelter a home")
	check(damage.repair(wall) and grid.is_wall(wall.key),"Repaired wall restores shelter")
	var shop=spawn("stand",-13,-14)
	var customers=t.Shops.visitors(t,"stand",1)
	var lab=spawn("research_bench",12,-14)
	var worker=t.with_job("farmer").front()
	t.assign(worker.id,"botanist")
	var days=t.Shops.LAB.research_days(t,"Cavendish")
	damage.hit(lab.global_position,1.,50.)
	damage.hit(shop.global_position,1.,50.)
	check(customers>0 and t.Shops.visitors(t,"stand",1)==customers/2,"Shop throughput follows damage")
	check(days>0 and t.Shops.LAB.research_days(t,"Cavendish")==2*days,"Half-power lab doubles effective research time")
	check(damage.repair_all() and t.Shops.visitors(t,"stand",1)==customers and t.Shops.LAB.research_days(t,"Cavendish")==days,"Full repair restores original services")
	# The actual discounted receipt, condition and power priority persist.
	# Full capacity is 80 + 80 + 40. Damaging one warehouse reduces it to 160.
	var more=spawn("warehouse",-15,-5)
	more.set_meta("receipt",{"cost":{"wood":8,"stone":4},"cash":40,"parts":{"gear":2}})
	damage.hit(more.global_position,1.,50.)
	check(t.storage_limit()==160 and more.repair_cost()=={"wood":2,"stone":1},"Second warehouse uses its own receipt and health")
	var extra=spawn("auto_peel",5,-6)
	var gen=grid.furniture[Vector3i(6,-9,0)]
	check(cm.live.has(extra) and cm.used_power(gen)==4,"Intact generator runs icehouse and automatic gun")
	damage.hit(gen.global_position,1.,26.)
	check(cm.output(gen)==3 and cm.count("icehouse")==1 and not cm.live.has(extra),"Reduced generator preserves cooling but cannot power the automatic gun")
	var station=grid.furniture[Vector3i(-6,-10,0)]
	station.rounds=30
	damage.hit(station.global_position,1.,50.)
	var defense=cm.levels()[3][1]
	main.save_settlement()
	main.load_settlement()
	await process_frame
	more=grid.furniture[Vector3i(-15,-5,0)]
	station=grid.furniture[Vector3i(-6,-10,0)]
	check(station.rounds==30 and cm.levels()[3][1]==defense and cm.count("icehouse")==1 and cm.count("auto_peel")==0,"Reload preserves power routing, loaded rounds and damaged defense")
	check(more.scrap_yield()=={"wood":4,"stone":2} and more.repair_cost()=={"wood":2,"stone":1},"Saved receipt limits both repair cost and scrapping")
	for i in 109: t._new_crate("store",t.storage_sites[0])
	check(t.storage_free()==39 and mode.Designs.protected(mode,more)!="","Cannot leave one extra crate without space")
	t._move(t.crates_at("store")[0],"eaten")
	var wood=stock.count("wood")
	var money=t.money
	var gears=t.civic.get("gear",0)
	mode._set_hover(more)
	mode.scrap()
	mode.scrap()
	check(t.storage_limit()==120 and t.storage_used()==120 and not grid.furniture.has(more.key),"Freeing the damaged warehouse requires only its remaining capacity")
	check(stock.count("wood")==wood+4 and t.money==money+20 and int(t.civic.get("gear",0))==gears+1,"Dismantling refunds condition-adjusted materials, cash and parts only once")
	print("DAMAGE FAILURES ",errors)
	quit(errors)
