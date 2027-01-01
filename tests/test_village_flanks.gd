extends SceneTree
## Exercise the nightly route draw and real soldier movement separately
## from the week-long calendar test, which clears waves immediately.
var errors:=0
const VL=preload("res://scripts/world/village_layout.gd")

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func formation(raid):
	var sectors={}
	var spots=[]
	var rush_flanks={}
	for row in raid.soldiers:
		if not is_instance_valid(row.who) or not row.who.is_alive(): continue
		var at=raid._local(row.who)
		var side=at-VL.PLAZA
		sectors[Vector2(signf(side.x),signf(side.y))]=true
		if row.who.role=="rush": rush_flanks[signf(side.x)]=true
		check(absf(side.x)>33. and raid.world.nav.is_open(at) and not row.who.follow_pass and not row.who.has_meta("road"),"Open forest entry "+str(at))
		check(row.who.errand and row.who.errand[-1].distance_to(VL.at(VL.PLAZA))<2.,"Reachable plaza route")
		spots.append(at)
	check(sectors.size()==4,"Attack from four directions")
	check(rush_flanks.size()==2,"Both flanks have soldiers pushing toward the flag")
	return spots

func play():
	var main=load("res://scenes/standalone.tscn").instantiate()
	main.save_path="user://flanks.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main._enter_settlement(true)
	var day=main.day
	var game=main.estate
	var raid=main.town_world.raid
	var counts={"road":0,"dock":0,"forest":0}
	day.river_seed=371
	for i in range(1,10001):
		counts[day.approach(i)]+=1
	check(abs(counts.road-5000)<200 and abs(counts.dock-2500)<200 and abs(counts.forest-2500)<200,"10,000 nights approach the requested proportions "+str(counts))
	for seed in 64:
		day.river_seed=seed
		if day.approach(1)=="forest": break
	var forecast=game.forecast()
	main.save_settlement()
	day.river_seed=371
	main.management.leave(true)
	main.load_settlement()
	check(game.forecast()==forecast and not forecast.contains("Forest"),"Planning reload conceals the next route")
	game.end_day()
	check(raid.active and raid.forest and not raid.river and not raid.northern and raid.garrison and raid.standing()==10,"Ten regulars deploy in a forest assault")
	check(main.company.front.alert().contains("Forest"),"Combat alert matches the forecast")
	game.lanterns.update(main,0.)
	var hot=game.lanterns.lamps.filter(func(l):return l.light.light_color==game.lanterns.RED)
	check(hot.size()==2 and hot.all(func(l):return l.route=="forest"),"Lanterns mark both flanks")
	var spots=formation(raid)
	# Once they spot a target soldiers can strafe, take cover or give
	# ground. Track actual progress during the approach, not a single
	# snapshot two seconds after they spawn.
	var advanced={}
	for frame in 300:
		await physics_frame
		for i in spots.size():
			var who=raid.soldiers[i].who
			if is_instance_valid(who) and raid._local(who).distance_to(VL.PLAZA)<spots[i].distance_to(VL.PLAZA)-2.:
				advanced[i]=true
		if advanced.size()>=4: break
	check(advanced.size()>=4,"Forest squads actually march inward")
	raid.soldiers[0].who.take_damage(10000.)
	var left=raid.standing()
	var positions=raid.soldiers.slice(1).map(func(row):return row.who.global_position)
	main.save_settlement()
	main.load_settlement()
	check(raid.active and raid.forest and raid.standing()==left and raid.soldiers.size()==positions.size(),"Live reload preserves the remaining wave and reserves")
	for i in mini(raid.soldiers.size(),positions.size()):
		check(positions[i].distance_to(raid.soldiers[i].who.global_position)<.01,"Survivor stays in position")
	for s in raid.soldiers.duplicate(): s.who.take_damage(10000.)
	for i in 40:
		if raid.remaining("port")>raid.reserves.port.size(): break
		await physics_frame
	var reinforcements=formation(raid)
	check(reinforcements.size()==5 and reinforcements!=spots,"Reinforcements scatter to new locations")
	for s in raid.soldiers.duplicate():
		if is_instance_valid(s.who) and s.who.is_alive(): s.who.take_damage(10000.)
	for i in 40:
		if game.planning(): break
		await physics_frame
	game.end_day()
	main.story.card.close()
	check(game.planning() and day.clock.day==2 and game.state.history[0][0].contains("Forest"),"Forest assault closes once and returns to planning")
	print("VILLAGE FLANKS FAILURES ",errors)
	quit(errors)
