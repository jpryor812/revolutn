extends SceneTree
## Full late-game turn with live turrets, a real ballistic shot, material
## purchases, damage, a mid-battle save and the morning accounts.
var errors=0
const VL=preload("res://scripts/world/village_layout.gd")
var m
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1
func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func spawn(id,x,z):
	return m.build_mode.spawn_by_id(id,"furniture",Vector3i(x,z,0))

func play():
	m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://offensive.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	var g=m.estate
	var w=m.town_world
	var t=g.t
	var raid=w.raid
	var guns=m.campaign.turrets
	for d in [5,10,15,20,25,30,100]:
		check(g.major(d) and not g.major(d+1) and g.strength(d)>g.strength(d-1) and g.fronts(d).size()==(2 if d==5 else 3),"Offensive escalates on night %d"%d)
	check(g.strength(1)==10 and g.strength(2)==12 and g.strength(3)==12 and g.attackers(3)==["fast"],"First three nights stay accessible")
	for role in g.DEBUT:
		var start=g.DEBUT[role]
		check(role not in g.attackers(start-1) and role in g.attackers(start),"First "+role+" on night "+str(start))
	check(not g.workshop.research("coastal"),"Weapons research requires a lab")
	g.clock.day=15
	t.day=15
	m.day.last_garrison=14
	t.book(12000,"finds","Test capital")
	t.stock.add("scrap_metal",80)
	spawn("research_bench",7,-17)
	var p=t.with_job("farmer").back()
	t.assign(p.id,"botanist")
	var cannon=spawn("hand_peel",0,-16)
	var mortar=spawn("mortar",-9,-19)
	var storage=spawn("warehouse",12,-12)
	var cash=t.money
	var metal=t.stock.count("scrap_metal")
	m.management.panel.open("Lab")
	check(g.workshop.research("coastal") and not g.workshop.research("piercing") and t.money==cash-450 and t.stock.count("scrap_metal")==metal-6,"One real paid defense upgrade per day")
	m.management.panel.open("Defense")
	g.end_day()
	var siege=g.siege
	check(raid.active and siege.pending() and siege.data.kind=="naval","Night 15 deploys the battleship")
	if not siege.pending():
		quit(1)
		return
	var routes={}
	for row in raid.soldiers: routes[row.approach]=true
	check(routes.size()==3 and raid.sent==g.state.order,"Live first wave on all three fronts")
	var person=w.bodies[t.home_guards()[0].id]
	var id=person.person.id
	var hp=person.health.health
	var before=m.survivor.health.effective()
	g.blast(person.global_position,2.,10.,"Bomb")
	g.blast(m.survivor.global_position,1.,10.,"Rocket")
	g.blast(storage.global_position,2.,31.,"Field gun")
	check(person.health.health<hp and m.survivor.health.effective()<before and t.storage_limit()==60,"Blasts injure people and reduce actual storage")
	hp=person.health.health
	m.save_settlement()
	m.load_settlement()
	check(g.state.coastal and w.bodies[id].health.health==hp and t.storage_limit()==60 and siege.pending(),"Reload preserves upgrade, injury, damage and guns")
	guns.set_physics_process(false)
	# Separate the test battery from infantry and avoid incidental hits.
	cannon=m.build_grid.furniture[Vector3i(0,-16,0)]
	mortar=m.build_grid.furniture[Vector3i(-9,-19,0)]
	cannon.global_position=w._on_ground(Vector2(4,55))+Vector3.UP*5.
	mortar.global_position=w._on_ground(Vector2(-8,22))+Vector3.UP*3.
	cannon.rounds=30
	mortar.rounds=30
	for i in 3: await physics_frame
	var part=siege.parts.port
	var target=guns._battery_target(cannon)
	check(target!=null,"Coastal guard acquires the ship")
	var shot=guns.shoot(cannon,part.aim_point(),w.bodies[id],20.)
	check(shot.get("heavy",false) and cannon.rounds==27 and part.health<180,"Coastal cannon hits a live ship mount for three bananas")
	part=siege.parts.starboard
	var launch=guns.shoot(mortar,part.aim_point(),m.survivor,20.)
	check(launch.get("launched",false) and mortar.rounds==25,"Mortar can reach a target beyond 80 metres")
	# The crossing takes about three seconds. Wait for actual flight with a
	# four-second bound independent of the project's physics tick rate.
	for i in 4*Engine.physics_ticks_per_second:
		await physics_frame
		if part.health<180 or get_nodes_in_group("defense_shells").is_empty(): break
	check(part.health<180,"Ballistic shell connects with the turret")
	for mount in ["port","starboard"]:
		siege.parts[mount].take_damage(500.,Vector3.ZERO,Vector3.UP,{"kind":"coastal"})
	for i in 420:
		if not raid.active: break
		for row in raid.soldiers.duplicate():
			if is_instance_valid(row.who) and row.who.is_alive(): row.who.take_damage(10000.)
		await physics_frame
	for i in 5: await process_frame
	g.end_day()
	m.story.card.close()
	check(g.planning() and t.day==16 and g.state.closed==15 and not g.siege.pending(),"Offensive resolves exactly once into next morning")
	check(g.state.get("debrief","").contains("blasts") and g.Turn.actions(g).has("Defense"),"Morning reviews damage")
	if g.planning():
		m.management.panel.open("Defense")
		check(g.damage.repair_all() and t.storage_limit()==80,"Restore damaged warehouse with resources")
		check(g.workshop.research("piercing"),"Second upgrade available on the next turn")
	if g.planning():
		await unguarded_plaza(g)
	print("OFFENSIVE FAILURES ",errors)
	quit(errors)

func unguarded_plaza(g):
	# A guard must actually return to interrupt a fifth-night capture.
	var front=m.company.front
	var raid=m.town_world.raid
	var t=g.t
	g.clock.day=20
	t.day=20
	m.day.last_garrison=19
	g.end_day()
	check(g.siege.pending() and g.siege.data.kind=="artillery","Night 20 combines land battery and all fronts")
	var flag=front.sites.port
	var pos=flag.plaza+Vector2(26,0)
	m.survivor.global_position=m.town_world._on_ground(pos)
	var guards=t.home_guards()
	for p in guards: p.pos=pos
	front.check_flag("port",true,12.)
	check(front.alert().contains("13s"),"Distant guards cannot hold the flag")
	guards[0].pos=flag.plaza
	front.check_flag("port",true,1.)
	check(front.state.sites.port.hold==0.,"Guard at the plaza interrupts capture")
	guards[0].pos=pos
	m.survivor.global_position=m.town_world._on_ground(flag.plaza)
	front.check_flag("port",true,12.)
	check(front.state.sites.port.hold==0.,"Player can defend personally")
	m.survivor.global_position=m.town_world._on_ground(pos)
	var plants=t.plants().size()
	front.check_flag("port",true,25.)
	check(raid.retreating and g.state.failed and not g.siege.pending() and plants-t.plants().size()==4,"Overrun loses four trees and stops the battery")
	for i in 240:
		if not raid.active: break
		raid.combat_minutes+=1.
		await physics_frame
	for i in 4: await process_frame
	check(g.cleared() and t.day==20,"Defeat waits for End Day")
	g.end_day()
	m.story.card.close()
	check(g.planning() and t.day==21 and g.state.history[0][0].contains("Overrun"),"Defeat closes once and permits recovery")
