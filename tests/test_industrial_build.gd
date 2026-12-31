extends SceneTree
## Real grid, community scan and campaign save. Use a dedicated disposable save.
const Catalog=preload("res://scripts/build/piece_catalog.gd")
# Five crates above the warehouse + cold storage limit, so the rack is essential.
const STOCK:=125
var main
var cm
var t
var mode
var grid
var errors:=0
var passed:=0

func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1
	else: passed+=1

func _initialize():
	run.call_deferred()

func spawn(id:String,x:int,z:int):
	return mode.spawn_by_id(id,"furniture",Vector3i(x,z,0))

func power():
	var warehouse=spawn("warehouse",0,-16)
	cm.scan()
	check(t.storage_limit()==80 and t.storage_rate()==1.,"A warehouse opens 80 spaces")
	var vents=spawn("vents",4,-16)
	var rack=spawn("rack",2,-16)
	cm.scan()
	check(t.storage_limit()==120 and is_equal_approx(t.storage_rate(),.9),"A rack adds 40 slots and ventilation slows aging")
	var power=spawn("generator",0,-20)
	var ice=spawn("icehouse",2,-20)
	cm.scan()
	check(t.storage_limit()==160 and is_equal_approx(t.storage_rate(),.75),"Powered cold storage adds 40 slots and supersedes ventilation")
	var cold=spawn("industrial",0,-22)
	var turret=spawn("auto_peel",-2,-20)
	cm.scan()
	check(cm.used_power(power)==4 and cm.count("industrial")==1 and cm.count("icehouse")==1,"Cold equipment uses four units on one generator")
	check(cm.count("auto_peel")==0 and cm.wire_problem(turret.global_position,"auto_peel")!="","Cannot overload generator with turret")
	check(t.storage_limit()==160 and is_equal_approx(t.storage_rate(),.5),"Industrial cooling halves aging without adding slots")
	for i in STOCK: t._new_crate("store",Vector2.ZERO)
	var x=t.crate(1)
	t.minute+=90.
	power.take_damage(99999.)
	cm.scan()
	check(is_equal_approx(t.trade.age(x),45.) and is_equal_approx(t.storage_rate(),.9),"Supply outage settles accrued age before reverting to ventilation")
	vents.take_damage(99999.)
	cm.scan()
	check(t.storage_rate()==1.,"Losing ventilation too restores normal aging")
	t.minute+=60.
	power.health=power.max_health
	cm.scan()
	check(is_equal_approx(t.trade.age(x),105.) and is_equal_approx(t.storage_rate(),.5),"Repair restores cooling without resetting age")
	rack.take_damage(99999.)
	cm.scan()
	check(t.count("store")==STOCK and t.count("loose")==0 and t.storage_limit()==120 and t.storage_free()==0,"Broken rack blocks intake and keeps existing stock")
	rack.health=rack.max_health
	cm.scan()
	mode._set_hover(rack)
	mode.scrap()
	check(grid.furniture.has(rack.key) and t.count("store")==STOCK,"Cannot dismantle rack protecting excess cargo")
	warehouse.health=warehouse.max_health-32.
	check(Catalog.get_def("wood_wall__stone").health>Catalog.get_def("wood_wall").health,"Material improves durability")
	ice.health=0.
	cm.scan()
	check(t.storage_rate()==1.,"Broken icehouse disables industrial cooling")
	ice.health=ice.max_health
	vents.health=vents.max_health
	cm.scan()
	check(cold.get_meta("powered",false),"Repaired cold system receives power")

func run():
	main=load("res://scenes/main.tscn").instantiate()
	main.save_path="user://test_saves/industrial_build_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	if main.day==null:
		quit(1)
		return
	main._enter_settlement()
	main.day.clock.running=false
	t=main.town_world.town
	cm=main.campaign.community
	mode=main.build_mode
	grid=main.build_grid
	t.money=5000
	t.stock.set_counts({"wood":100,"scrap_metal":80,"stone":30,"cloth":25})
	t.civic.gear=5
	t.civic.crystal=3
	power()
	paid_pieces()
	var store=grid.furniture[Vector3i(0,-16,0)]
	var hp=store.health
	main.save_settlement()
	main.load_settlement()
	await process_frame
	cm.scan()
	check(grid.furniture[Vector3i(0,-16,0)].health==hp,"Partial damage survives JSON save")
	check(t.count("store")==STOCK and t.storage_limit()==160 and is_equal_approx(t.storage_rate(),.5),"Stock, capacity and wiring survive save")
	refunds()
	place_blueprint()
	occupancy()
	await weapons()
	DirAccess.remove_absolute(main.save_path)
	print("SUMMARY ",passed," passed, ",errors," failed")
	quit(errors)

func direct_target(key,shift=0.):
	var d=mode.current_def()
	var xf=mode.piece_transform(d,d.slot,key,0)
	xf.origin.x+=shift
	mode.target={"slot":d.slot,"key":key,"transform":xf,"reason":"","offset":[shift,0]}

func paid_pieces():
	mode.select(mode.pieces.find_custom(func(d):return d.id=="coop"))
	direct_target(Vector3i(-3,-15,0))
	mode.place()
	var p=grid.furniture[Vector3i(-3,-15,0)]
	check(t.money==4940 and t.stock.count("wood")==96 and p.get_meta("receipt",{}).get("cash")==60,"Paid coop records actual cash and supplies")
	mode._set_hover(p)
	mode.navigate(KEY_V)
	direct_target(Vector3i(-6,-15,0),.55)
	mode.place()
	check(not grid.furniture.has(Vector3i(-3,-15,0)) and grid.furniture.get(Vector3i(-6,-15,0))==p and t.money==4940,"V moves original without a second charge")
	mode._set_hover(p)
	mode.navigate(KEY_C)
	direct_target(Vector3i(-8,-15,0))
	mode.place()
	check(grid.furniture.has(Vector3i(-8,-15,0)) and t.money==4880,"C places a separately paid duplicate")
	mode.navigate(KEY_Z)
	check(not grid.furniture.has(Vector3i(-8,-15,0)) and t.money==4940 and t.stock.count("wood")==96,"Z refunds last construction once")
	mode.select(mode.pieces.find_custom(func(d):return d.id=="generator"))
	direct_target(Vector3i(-8,-9,0))
	mode.place()
	check(t.civic.gear==2 and t.civic.crystal==1,"Generator consumes salvaged parts")
	var base=mode.spawn_by_id("wood_floor","cell",Vector3i(3,-10,0))
	mode.spawn_by_id("wood_wall","edge",Vector4i(3,-10,0,0))
	mode._set_hover(base)
	mode.navigate(KEY_F6)
	check(t.civic.get("blueprint",[]).size()==2,"F6 captures nearby modular pieces only")

func refunds():
	var location=Vector3i(-6,-15,0)
	var coop=grid.furniture.get(location)
	if not is_instance_valid(coop):
		check(false,"Moved coop survives save")
		return
	var original=mode.piece_transform(coop.def,coop.slot,location,0).origin
	check(is_equal_approx(coop.global_position.x-original.x,.55),"Free placement offset survives save")
	mode._set_hover(coop)
	mode.scrap()
	mode.scrap()
	check(t.money==5000 and t.stock.count("wood")==100 and not grid.furniture.has(location),"Refund after load cannot repeat")
	mode._set_hover(grid.furniture[Vector3i(-8,-9,0)])
	mode.scrap()
	check(t.civic.gear==5 and t.civic.crystal==3 and t.stock.count("scrap_metal")==80,"Full paid parts and materials refund after load")
	check(t.civic.get("blueprint",[]).size()==2,"Saved blueprint persists")
	mode.select(mode.pieces.find_custom(func(d):return d.id=="wood_floor"))
	direct_target(Vector3i(3,-10,0))
	var before=grid.all_pieces().size()
	mode.navigate(KEY_F7)
	mode.navigate(KEY_F7)
	check(t.stock.count("wood")==100 and grid.all_pieces().size()==before,"Blocked blueprint stays atomic")

func place_blueprint():
	var before=grid.all_pieces().size()
	var wood=t.stock.count("wood")
	for x in range(-7,8):
		direct_target(Vector3i(x,-11,0))
		mode.navigate(KEY_F7)
		mode.navigate(KEY_F7)
		if grid.all_pieces().size()>before: break
	check(grid.all_pieces().size()==before+2 and t.stock.count("wood")<wood,"F7 places both components and charges once")
	if grid.all_pieces().size()>before:
		mode.navigate(KEY_Z)
		check(grid.all_pieces().size()==before and t.stock.count("wood")==wood,"Undo reverses the entire design")
	mode.navigate(KEY_PAGEUP)
	mode.navigate(KEY_PAGEUP)
	check(mode.floor_override==1,"Page Up selects upper floor")
	mode.navigate(KEY_HOME)
	check(mode.floor_override==-1,"Home returns to automatic floor")

func occupancy():
	var hut=spawn("cottage",8,-22)
	cm.scan()
	t.civic.burned_huts=3
	cm.allocate()
	mode._set_hover(hut)
	mode.scrap()
	check(grid.furniture.has(hut.key),"Burned huts do not count as available replacement beds")
	t.civic.burned_huts=0
	t.civic.briefed=true
	t.civic.needs_told=true
	for i in 3:t.add_resident("Resident %d"%i,t.VL.PLAZA)
	var before=t.present().size()
	cm.check_needs()
	check(t.civic.has("leave_by") and is_equal_approx(t.civic.leave_by-cm.now(),1440.),"First shortage gives 24 hours of notice")
	if not t.civic.has("leave_by"): return
	t.minute+=1439.
	cm.check_needs()
	check(t.present().size()==before,"No departure before the shortage deadline")
	t.minute+=1.
	cm.check_needs()
	cm.check_needs()
	check(t.civic.has("departure") and t.present().size()==before-1,"One visible departure per deadline")
	check(t.civic.has("leave_by") and is_equal_approx(t.civic.leave_by-cm.now(),1440.),"Continued shortages give 24 hours before another departure")

func weapons():
	var batteries=main.campaign.turrets
	var raid=main.town_world.raid
	var worker=t.person("beto")
	t.hire("beto","guard")
	var guard=main.town_world.bodies.beto
	var mortar=spawn("mortar",5,-20)
	var auto=grid.furniture[Vector3i(-2,-20,0)]
	var generator=spawn("generator",-6,-20)
	# Lift the firing range above terrain to isolate weapon logic and line of sight.
	mortar.global_position=Vector3(18,50,0)
	auto.global_position=Vector3(1,50,0)
	generator.global_position=Vector3(5,50,1)
	cm.scan()
	t.civic.first_defense=true
	var crate=t.crates_at("store")[0]
	main.story.pick_up(crate.id)
	batteries.load_carried(mortar)
	check(mortar.rounds==t.shots_per_crate() and crate.at=="fired","One hand-carried crate loads the mortar")
	batteries.set_physics_process(false)
	cm.set_physics_process(false)
	raid.start(4,true)
	if raid.soldiers.size()<4:
		check(false,"Raid spawns four test opponents")
		return
	var points=[Vector3(1,50,-14),Vector3(18,50,-24),Vector3(17,50,-24),Vector3(19,50,-24)]
	var foes=[]
	for i in 4:
		var foe=raid.soldiers[i].who
		foe.set_physics_process(false)
		foe.global_position=points[i]
		foes.append(foe)
	await physics_frame
	if main.story.card.is_open: main.story.card.close()
	paused=false
	await physics_frame
	await physics_frame
	var stock=t.count("store")
	var hp=foes[0].health.health
	check(batteries.automatic(auto,foes[0]) and t.count("store")==stock-1 and t.civic.turret_stock==t.shots_per_crate()-1,"Powered automatic turret spends one banana from storage")
	check(foes[0].health.health<hp,"Automatic fire hits an actual raider")
	generator.health=0.
	cm.scan()
	check(not batteries.automatic(auto,foes[0]) and t.civic.get("turret_stock",0)==t.shots_per_crate()-1,"Loss of power stops fire and preserves loaded ammunition")
	batteries._post_guards()
	check(worker.get("turret")==mortar,"Guard takes a loaded mortar")
	worker.pos=batteries.stand(mortar,batteries.facing(mortar))
	worker.moving=false
	var selected=batteries.mortar_target(mortar)
	check(selected in foes.slice(1),"Guard targets cluster over isolated enemy")
	batteries.guard_works(guard,foes[0],1.)
	check(mortar.rounds==t.shots_per_crate()-5,"Guard shell costs five bananas")
	var life=foes.slice(1).map(func(f):return f.health.health)
	for i in 110: await physics_frame
	var hits=0
	for i in 3:
		if not is_instance_valid(foes[i+1]) or foes[i+1].health.health<life[i]: hits+=1
	check(hits==3,"Mortar shell hits three clustered raiders")
