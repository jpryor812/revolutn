extends SceneTree
## Run with --headless --fixed-fps 30 -s res://tests/test_charter_interception.gd
## Stage day two and place the player at each stop. Use the live encounter,
## marked player shots, nearby interaction choices and settlement saves.
const VL=preload("res://scripts/world/village_layout.gd")
var game
var town
var player
var failures=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
	return ok

func _initialize():
	run.call_deferred()

func run():
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path="user://charter_interception_%d.json"%OS.get_process_id()
	root.add_child(game)
	current_scene=game
	for i in 10: await physics_frame
	game._enter_settlement()
	game.story._accept()
	for i in 3: await physics_frame
	town=game.town_world.town
	player=game.survivor
	game.day.first_due=-2.
	game.day.second_done=true
	game.day.clock.day=2
	town.day=2
	set_minute(1050.)
	game.company.s.invited=true
	town.civic.shipping=true
	game.company.competition.launch()
	game.story.card.close()
	player.equip("38_revolver",20)
	await intercept()
	DirAccess.remove_absolute(game.save_path)
	print("CHARTER INTERCEPTION FAILURES ",failures)
	quit(failures)

func set_minute(value):
	game.day.clock.minute=value
	town.minute=value
	game.town_world._last_minute=value

func use_nearest(key):
	var actions=game.interactions
	actions.target=actions.best()
	return actions.target.get("key","")==key and actions.use()

func on_ground(pos):
	var ray=PhysicsRayQueryParameters3D.create(pos+Vector3.UP,pos-Vector3.UP,1)
	var hit=player.get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and absf(hit.position.y-pos.y)<.25

func intercept():
	var ex=game.expedition
	var trail=ex.trail
	ex.rng.seed=73
	seed(137)
	trail.schedule()
	var q=town.civic.convoy
	check(town.civic.trails.is_empty(),"No side mission spawns")
	town.set_facilities({"warehouse":1})
	town.minute=q.start-(town.day-1)*1440-45
	trail.update_convoy()
	town.minute=q.start-(town.day-1)*1440+210
	var crossing=trail.crossing(q)
	check(q.intel and ex.pins().any(func(pin):return pin[1]=="Banana wagon" and pin[0]==crossing),"Road report marks the banana shipment")
	player.global_position=trail.point(crossing+Vector2(0,12))
	player.orbit.rotation=Vector3.ZERO
	trail.update_convoy()
	if not check(is_instance_valid(trail.wagon) and trail.cargo_guards.size()==3 and q.left==3,"Three escorts at the jungle crossing"):return
	var wagon=trail.wagon
	check(on_ground(wagon.global_position) and wagon.global_position.distance_to(trail.point(crossing))<.1 and game.world.terrain.water_depth(q.x,q.z)<.1,"Wagon on dry ground at the marked crossing")
	check(not game.interactions.options(crossing-VL.RL.CENTER).any(func(o):return o.key=="seize"),"No seizure while guarded")
	trail.claim(false)
	check(not q.done and not town.civic.has("freight"),"Claim blocked before the fight")
	var kills=game.company.competition.s.kos
	var shots=0
	for frame in 360:
		await physics_frame
		if q.left==0 or player.dead or paused:break
		if player._fire_cooldown>0 or player.reloading():continue
		if player.mag==0:
			player.start_reload()
			continue
		var living=trail.cargo_guards.filter(func(a):return is_instance_valid(a) and a.is_alive())
		if living.is_empty():break
		var guard=living.front()
		var hit=player.fire({"alien":guard,"point":guard.head_point(),"head":true})
		if hit.get("collider") in living:shots+=1
	if not check(q.left==0 and not player.dead and shots>=3 and game.company.competition.s.kos==kills+3,"Player clears the escort with %d firearm hits"%shots):return
	check(town.civic.drops.size()==3,"Each escort leaves one bag")
	game.save_settlement()
	game.load_settlement()
	if not check(trail!=ex.trail,"Load reconstructs trail events from the save"):return
	trail=ex.trail
	q=town.civic.convoy
	trail.update_convoy()
	if not check(q.left==0 and not q.done and trail.cargo_guards.is_empty() and town.civic.drops.size()==3,"Reload preserves the secured wagon and uncollected loot"):return
	for bag in town.civic.drops.duplicate():
		player.global_position=game.town_world._on_ground(Vector2(bag.x,bag.z))
		var sites=game.campaign.works.sites.get_children()
		check(sites.any(func(n):return not n.is_queued_for_deletion() and n.global_position.distance_to(player.global_position)<.1 and on_ground(n.global_position)),"Restored loot sits on the collision surface")
		var cash=town.money
		var ammo=player.ammo.bananas
		if not check(use_nearest("bag_0"),"Loot reachable at the fallen escort"):return
		game.campaign.collect(bag)
		check(town.money==cash+bag.money and player.ammo.bananas==ammo+bag.ammo,"Cash and ammunition collected exactly once")
	player.global_position=trail.point(trail.pos(q))
	if not check(use_nearest("seize") and game.story.card.choose("Send all to storage"),"Inspect and dispatch through the wagon menu"):return
	trail.claim(true)
	var stored=town.count("store")
	var loose=town.count("loose")
	if not check(q.done and town.civic.get("freight",{}).get("n")==4 and town.count("pack")==0,"Single four-crate dispatch despite duplicate claim"):return
	var expected=town.trade.now()+60.
	game.save_settlement()
	game.load_settlement()
	if not check(trail!=ex.trail and town.civic.convoy.done and town.civic.has("freight") and town.civic.drops.is_empty(),"Dispatch and collected bags survive reload"):return
	trail=ex.trail
	check(is_equal_approx(town.civic.freight.due,expected),"Dispatch arrives one game hour after seizure")
	var due=town.civic.freight.due-1440.
	set_minute(due-1.)
	trail._process(.5)
	check(town.count("store")==stored and town.civic.has("freight"),"No premature delivery")
	set_minute(due)
	trail._process(.5)
	trail._process(.5)
	check(town.count("store")==stored and town.count("loose")==loose+4 and not town.civic.has("freight"),"No warehouse • four crates arrive once as loose cargo")
	player.global_position=game.town_world._on_ground(VL.PLAZA)
	for i in 12: await physics_frame
	check(ex.at_home() and game.exploring and player.active and not paused and not player.dead and not game.story.card.is_open,"Back in town with exploration active")
	check(not is_instance_valid(trail.wagon) and not ex.pins().any(func(pin):return pin[1]=="Banana wagon"),"Shipment cleared from the scene and map")
