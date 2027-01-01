extends SceneTree
## Real home garrison. Direct command steps isolate decisions and timers
## from random rifle hits, player movement and render rate.
const Tactics=preload("res://scripts/town/raid_tactics.gd")
const VL=preload("res://scripts/world/village_layout.gd")
var errors:=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://standalone_tactics.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	m.management.leave(true)
	var game=m.estate
	var t=game.t
	var raid=m.town_world.raid
	var tower=m.build_mode.spawn_by_id("guard_tower","furniture",Vector3i(-3,-15,0))
	game.damage.refresh()
	for night in [1,5,10,20]:
		var kinds=game.attackers(night)
		while kinds.size()<40: kinds.append("rifle")
		var plan=Tactics.muster(kinds,game.fronts(night))
		var duties=plan.map(func(row):return row.assignment)
		check(duties.count("support")==10 and duties.count("assault")==20 and duties.count("raider")==10,"Night %d • 25/50/25 assignments"%night)
		if night>=5:
			check(plan.slice(20).any(func(row):return row.kind!="rifle"),"Reinforcements include specialists")
		check(plan.all(func(row):return row.kind=="rifle" or row.assignment==Tactics.duty(row.kind,0)),"Specialists use their preferred role")
	game.clock.day=10
	t.day=10
	game.state.night=10
	game.state.barrage={"hits":0,"wounded":[],"trees":0}
	raid.begin({"port":32},false,false,{},"garrison")
	var units=raid.soldiers
	check(raid.active and units.size()==16 and raid.reserves.port.size()==16,"Half the force is in reserve")
	for side in ["road","dock","forest"]:
		var squad=units.filter(func(row):return row.approach==side)
		check(squad and squad.all(func(row):
			var p=raid._local(row.who)
			match side:
				"road": return p.y< -70
				"dock": return p.y>110
				_: return absf(p.x)>=33 and not row.who.column
		),"Soldiers enter from "+side)
	check(units.all(func(row):return row.who._may_chase()),"All fronts can engage without sharing a detach quota")
	var scout=units[1]
	var pos=raid._local(scout.who)
	var clock_before=raid.combat_minutes
	Tactics.blocked(raid,scout,pos)
	raid.combat_minutes+=11./m.day.clock.REAL_SECONDS_PER_GAME_MINUTE
	check(not Tactics.blocked(raid,scout,pos) and scout.progress.has("rerouted"),"Stuck attacker receives a fresh route first")
	scout.who.shots_fired+=1
	raid.combat_minutes+=15./m.day.clock.REAL_SECONDS_PER_GAME_MINUTE
	check(not Tactics.blocked(raid,scout,pos),"Active shooters are not stragglers")
	raid.combat_minutes+=25./m.day.clock.REAL_SECONDS_PER_GAME_MINUTE
	check(Tactics.blocked(raid,scout,pos),"An inactive, trapped attacker cannot block the next wave forever")
	raid.combat_minutes=clock_before
	var sniper=units.filter(func(row):return row.kind=="sniper")[0]
	var heavy=units.filter(func(row):return row.kind=="heavy")[0]
	check(sniper.who.role=="support" and sniper.who._wants_cover() and sniper.who._fire_range()>=45.,"Sniper stays back and searches for cover")
	check(heavy.who.role=="rush" and heavy.who.health.protection>0 and not heavy.who._wants_cover(),"Heavy assault closes with armor")
	heavy.who.health.health=heavy.who.health.max_health*.4
	check(heavy.who._wants_cover(),"Wounded assault looks for shelter")
	var captor=units.filter(func(row):return row.kind=="snatcher")[0]
	var person=t.home_guards()[0]
	t.bonk(person.id,50.)
	person.down_for=raid.carry_after()*.5
	captor.who.global_position=VL.at(person.pos)
	raid._watch_downed()
	check(captor.get("fetch","")==person.id and captor.who.busy,"Captor pursues a downed guard")
	raid._command(captor)
	check(captor.get("captive","")==person.id and captor.phase=="home","Raider carries guard to the exit")
	captor.who.take_damage(10000.)
	check(not person.has("away"),"Stopping the captor frees the guard")
	var thief=units.filter(func(row):return row.kind=="thief")[0]
	var at=Vector2(0,21)
	var box=t._new_crate("loose",at)
	var second=t._new_crate("loose",at+Vector2.RIGHT)
	thief.who.global_position=VL.at(at)
	raid._command(thief)
	check(thief.phase=="grab","Thief chooses nearby stock")
	thief.left=0.
	raid._command(thief)
	check(box.at=="soldier","Stolen crate leaves inventory")
	raid._command(thief)
	check(thief.phase=="grab" and thief.who.hold and thief.want.id==second.id,"Thief stops to pick up a second crate")
	thief.left=.55
	var cargo_state=raid.save_state()
	t._move(box,"loose",at)
	raid.load_state(cargo_state)
	thief=raid.soldiers.filter(func(row):return row.kind=="thief")[0]
	check(thief.crates==[box.id] and box.at=="soldier" and box.soldier==thief.who and thief.phase=="grab" and is_equal_approx(thief.left,.55),"Mid-theft reload preserves cargo and unfinished pickup")
	thief.who.take_damage(10000.)
	check(box.at=="loose","Intercepted thief drops the cargo")
	var demo=raid.soldiers.filter(func(row):return row.kind=="saboteur")[0]
	demo.who.global_position=tower.global_position+Vector3.RIGHT*2
	demo.who.follow_pass=false
	raid._command(demo)
	check(demo.has("fuse") and demo.who.hold,"Saboteur stays exposed to arm the charge")
	if not demo.has("fuse"):
		quit(1)
		return
	for i in 4: raid._command(demo)
	var state=raid.save_state()
	var plan=state.live.port.map(func(row):return [row.assignment,row.approach])
	demo.who.take_damage(10000.)
	check(not demo.has("fuse") and tower.health==tower.max_health,"Knockout disarms a charge without damage")
	raid.load_state(state)
	check(raid.save_state().live.port.map(func(row):return [row.assignment,row.approach])==plan,"Active and reserve assignments persist")
	demo=raid.soldiers.filter(func(row):return row.kind=="saboteur")[0]
	check(is_equal_approx(demo.fuse,3.) and demo.who.hold,"Live bomb fuse survives reload")
	for i in 12: raid._command(demo)
	check(raid.report.blasted==1 and game.state.barrage.hits==1 and tower.health>0 and tower.health<tower.max_health*.5,"One explosion damages the actual tower")
	raid._rocket_land(tower.global_position,{"site":"port"})
	check(raid.report.blasted==2 and tower.health==0.,"Rocket explosion finishes damaged tower")
	var near=raid.soldiers[0]
	var officer=raid.soldiers[1]
	officer.kind="officer"
	officer.who.global_position=near.who.global_position+Vector3.BACK
	Tactics.inspire(raid.soldiers)
	check(near.who.inspired,"Officer rallies nearby soldiers")
	officer.who.take_damage(10000.)
	Tactics.inspire(raid.soldiers)
	check(not near.who.inspired,"Officer bonus stops after knockout")
	print("VILLAGE TACTICS FAILURES ",errors)
	quit(errors)
