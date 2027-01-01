extends SceneTree
## Exercise live battery collisions, salvo persistence and the raid completion
## gate. Step reloading and flight directly so the test needn't wait 72 seconds.
var errors:=0
const VL=preload("res://scripts/world/village_layout.gd")

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func clear_shot(piece):
	var target=piece.aim_point()
	var from=target+Vector3.UP*12.
	var hit=piece.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,target,1|4))
	return hit.get("collider")==piece

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://siege_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	var g=m.estate
	var battery=g.siege
	var raid=m.town_world.raid
	check(range(1,12).all(func(i):return g.siege_kind(i)=="") and g.siege_kind(12)=="artillery" and g.siege_kind(15)=="naval","Early nights free of heavy guns")
	g.end_day()
	check(raid.active and not battery.pending(),"Ordinary raid")
	battery.start("artillery")
	await physics_frame
	check(battery.pending() and battery.targets().size()==3,"One gun, two gunners")
	for piece in battery.targets(): check(clear_shot(piece),"Unobstructed mortar shot at "+piece.id)
	battery.parts.left.take_damage(60.)
	check(battery.pending(),"Remaining gunner can fire")
	battery.tick(7.1)
	check(battery.rounds.size()==1 and g.state.barrage.hits==0,"Incoming salvo marked before dealing damage")
	if not battery.rounds:
		quit(1)
		return
	var to=battery.rounds[0].landing
	battery.tick(2.)
	var peak=battery.rounds[0].shell.global_position
	var eta=battery.data.flight[0].remaining
	var gun_at=battery.parts.gun.global_position
	check(peak.y>to.y+15. and eta>1.,"Live arcing shell")
	m.save_settlement()
	m.load_settlement()
	check(battery.parts.gun.global_position.distance_to(gun_at)<.01,"Saved battery retains placement on the hill")
	check(battery.data.hp.left==0 and battery.rounds.size()==1 and battery.rounds[0].landing.distance_to(to)<.001 and absf(battery.data.flight[0].remaining-eta)<.001,"Crew loss, projectile and warning time survive save and reload")
	battery.parts.right.take_damage(60.)
	check(battery.pending() and battery.targets().is_empty(),"Crew knockout does not erase shells already fired")
	battery.tick(eta+.1)
	battery.tick(.2)
	check(not battery.pending() and g.state.barrage.hits==1 and not battery.rounds,"Only one impact, no second shot after crew knockout")
	battery.start("artillery")
	battery.parts.gun.take_damage(180.,Vector3.ZERO,Vector3.UP,{"kind":"mortar"})
	check(not battery.pending(),"Destroying the gun also stops bombardment")
	battery.start("naval")
	await physics_frame
	check(battery.targets().size()==3 and battery.targets().all(func(p):return p.aim_point().distance_to(VL.at(VL.PLAZA))<200.),"Broadside in range of the plaza")
	for id in ["port","starboard"]: check(clear_shot(battery.parts[id]),"Can hit "+id+" separately")
	battery.parts.port.take_damage(40.,Vector3.ZERO,Vector3.UP,{"kind":"coastal","ap":true})
	check(battery.data.hp.port==120 and battery.data.hp.starboard==180,"Armor piercing bonus on intended gun only")
	battery.parts.port.take_damage(120.,Vector3.ZERO,Vector3.UP,{"kind":"coastal"})
	battery.tick(8.)
	check(battery.pending() and battery.data.shots==0,"Disabled mount misses its turn")
	battery.tick(4.1)
	check(battery.data.shots==1,"Second mount keeps firing")
	battery.parts.hull.take_damage(600.,Vector3.ZERO,Vector3.UP,{"kind":"mortar"})
	check(battery.targets().is_empty() and battery.pending(),"Sinking disarms both turrets without deleting incoming fire")
	battery.tick(5.1)
	check(not battery.pending() and not battery.parts.hull.visible,"Ship sinks")
	battery.start("naval")
	for id in ["port","starboard"]: battery.parts[id].take_damage(180.,Vector3.ZERO,Vector3.UP,{"kind":"mortar"})
	check(not battery.pending() and battery.data.hp.hull==600.,"Both mounts disabled, hull intact")
	battery.start("naval")
	for i in 140:
		if not raid.active or raid.standing()==0: break
		for row in raid.soldiers.duplicate():
			if is_instance_valid(row.who) and row.who.is_alive(): row.who.take_damage(10000.)
		await physics_frame
	for i in 8: await physics_frame
	check(raid.active and raid.standing()==0 and battery.pending(),"Infantry defeated, siege still active")
	m.save_settlement()
	m.load_settlement()
	check(raid.active and not raid.standing() and battery.pending() and battery.targets().size()==3,"Loading after infantry defeat still requires the broadside")
	# Preserve a returning mortar round through a save made mid-arc.
	var mortar=m.build_mode.spawn_by_id("mortar","furniture",Vector3i(-9,-19,0))
	var cannon=m.build_mode.spawn_by_id("hand_peel","furniture",Vector3i(0,-16,0))
	var turrets=m.campaign.turrets
	turrets.set_physics_process(false)
	g.state.coastal=true
	cannon.rounds=2
	check(turrets.battery_range(cannon)==145.,"Nearly empty Gatling cannot fire the 220 m heavy shot")
	cannon.rounds=3
	check(turrets.battery_range(cannon)==220.,"Three bananas enable coastal fire")
	mortar.rounds=5
	mortar.global_position=m.town_world._on_ground(Vector2(-8,22))+Vector3.UP*3.
	var aim=battery.parts.starboard.aim_point()
	turrets.man(mortar)
	turrets.scope.global_position=mortar.head.global_position+Vector3.UP*5.
	turrets.scope.look_at(battery.parts.hull.to_global(Vector3(24.,2.,0.)))
	check(turrets._mortar_range(turrets._player_aim())==220.,"Mortar sight locks onto the far end of a broadside")
	turrets.scope.look_at(aim)
	var solution=turrets._player_aim()
	check(solution.distance_to(aim)<.01,"Scope can target a specific turret")
	turrets.leave()
	check(turrets.shoot(mortar,solution,m.survivor,20.).get("launched",false),"Counterfire leaves the mortar")
	for i in 18: await physics_frame
	if not battery.data.get("counterfire",[]):
		check(false,"In-flight shell tracked")
		quit(1)
		return
	var elapsed=battery.data.counterfire[0].elapsed
	m.save_settlement()
	m.load_settlement()
	mortar=m.build_grid.furniture[Vector3i(-9,-19,0)]
	check(mortar.rounds==0 and battery.data.counterfire.size()==1 and absf(battery.data.counterfire[0].elapsed-elapsed)<.001,"Counterfire resumes once without a second charge")
	for i in 4*Engine.physics_ticks_per_second:
		await physics_frame
		if not battery.data.counterfire: break
	check(not battery.data.counterfire and battery.data.hp.starboard==80.,"One resumed shot hits the intended mount")
	for i in 75:
		m.survivor.health.heal(100.)
		battery.tick(1.)
	check(battery.data.shots==10 and not battery.pending() and not battery.targets(),"Finite five salvos from each surviving mount")
	for i in 90:
		if g.planning(): break
		await physics_frame
	g.end_day()
	m.story.card.close()
	check(g.planning() and g.clock.day==2 and not battery.data and get_nodes_in_group("siege_targets").is_empty(),"Raid cleanup and next day")
	# Start the first land bombardment through the same end-turn path as a player.
	g.clock.day=12
	g.t.day=12
	m.day.last_garrison=11
	g.t.book(5000,"finds","Test payroll")
	var warehouse=m.build_mode.spawn_by_id("warehouse","furniture",Vector3i(12,-12,0))
	var hp=warehouse.health
	g.end_day()
	check(raid.active and battery.pending() and battery.data.kind=="artillery","Night 12 automatically deploys the battery")
	if battery.pending():
		battery.tick(7.1)
		check(battery.rounds and battery.rounds[0].landing.distance_to(warehouse.global_position)<2.5,"First salvo targets a real building")
		battery.tick(4.1)
		check(warehouse.health<hp,"An undefended battery damages the warehouse")
		battery.tick(10.)
		check(battery.rounds.size()==1,"Shell still aloft at retreat")
		raid.retreat()
		for i in 3: await physics_frame
		check(not battery.pending() and not battery.rounds and not battery.data and get_nodes_in_group("siege_targets").is_empty(),"Retreat cancels outstanding salvos and targeting")
	print("VILLAGE SIEGE FAILURES ",errors)
	quit(errors)
