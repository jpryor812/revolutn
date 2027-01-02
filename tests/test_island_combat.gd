extends SceneTree
var g
var failures=0
var guard
var rival_guard
func actor(i,id):
	if i==3 and id==0:return rival_guard
	return guard if i==0 and id==1 else null
func check(ok,label):
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize():
	run.call_deferred()

func set_clock(t):
	g.now=t
	g.day=1+floori(t/1440.)
	g.minute=fmod(t,1440.)

func shoot(point):
	# A null marked actor removes spread without bypassing physical cover.
	g.survivor.position=point+Vector3(0,-1.18,10.)
	return g.survivor.fire({"point":point,"alien":null,"head":false}).get("collider")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scripts/island/game.gd").new()
	g.set_process(false)
	g.set_physics_process(false)
	# Minimal playfield with original live actors.
	g.land=preload("res://scripts/island/land.gd").new()
	g.land.setup(g)
	g.preview_names=g.names.duplicate()
	for i in 5:g.firms.append(g.make_firm(i))
	g.island=preload("res://scripts/island/island.gd").new()
	root.add_child(g.island)
	g.island.setup(g)
	g.economy=g.module("economy")
	for f in g.firms:g.economy.prepare(f)
	g.survivor=preload("res://scripts/player.gd").new()
	root.add_child(g.survivor)
	g.survivor.position=g.land.dock(0)
	var c=preload("res://scripts/island/combat.gd").new()
	root.add_child(c)
	g.combat=c
	c.setup(g)
	for key in ["cottage","well","coop","radio_post"]:
		check(not c.raid_objective(key,false,"rifle",false) and c.raid_objective(key,true,"rifle",false),"Civilian target reserved for major attacks: "+key)
	check(c.raid_objective("road",false,"saboteur",true) and not c.raid_objective("road",false,"rifle",false),"Saboteurs can cut the road")
	check(c.raid_objective("warehouse",false,"thief",true) and not c.raid_objective("warehouse",false,"rifle",false),"Looters target storage")
	check(c.raid_objective("tower",false,"rocket",false) and c.raid_objective("wall",false,"rifle",false),"Regular attacks breach defenses")
	for f in g.firms:
		g.land.build(f,"warehouse",Vector2i(4,6))
		f.crates=8
	g.survivor.position=g.land.dock(1)
	var e=InputEventKey.new()
	e.physical_keycode=KEY_E
	e.pressed=true
	check(c.handle(e) and c.angry(g.firms[1]) and g.firms[0].crates==14 and g.firms[1].crates==2,"Stealing and retaliation")
	check(not c.handle(e),"No repeated steals during lockdown")
	g.survivor.position=g.land.center(0)+Vector3.UP
	set_clock(g.firms[1].retaliate)
	c.schedule()
	check(c.waves[0].source==1 and not g.firms[1].retaliate,"Robbed company sends one reprisal")
	c.finish(0,c.waves[0])
	c.data.next_patrol=10000.
	c.data.next_theft=10000.
	seed(711)
	var start=4*1440.
	set_clock(start+1350.)
	c.schedule()
	var landings=c.data.raids.values().map(func(order):return order.at-start)
	landings.sort()
	check(landings.size()==5 and c.data.raids[0].at<=start+1410.,"Home first on the fifth night")
	for i in 4:
		check(landings[i+1]>=1410.+70*i and landings[i+1]<=1480.+70*i,"Staggered rival landing %d"%i)
	set_clock(start+1410.)
	c.tick(.1)
	check(c.waves.has(0) and c.remaining(0)>=20 and c.waves[0].major,"Major offensive at home")
	for j in 150:
		set_clock(g.now+.05)
		c.tick(.05)
		await physics_frame
	var a=c.waves[0].soldiers[0]
	a.take_damage(1000.,a.position,Vector3.UP,{"source":g.survivor})
	check(c.bags.size()==1 and g.firms[0].stats.kills==1,"Knockout rewards supplies")
	var cash=g.firms[0].cash
	g.survivor.position=c.bags[0].node.position
	g.survivor.reserve=10
	check(c.handle(e) and c.bags.is_empty() and g.firms[0].cash==cash+8 and g.survivor.reserve==18,"Collect supplies in person")
	check(not c.handle(e) and g.firms[0].cash==cash+8,"Supplies can only be collected once")
	g.survivor.position=g.land.center(0)
	for minute in [1440.,1480.,1550.,1620.,1690.]:
		set_clock(start+minute)
		c.tick(.05)
	check(c.data.raids.is_empty() and g.firms.all(func(f):return f.raided==5),"All firms attacked by early morning")
	check(c.waves.values().any(func(w):return w.major and w.day==5 and w.start>start+1555.),"Late fifth-night fight available after defending home")
	set_clock(start+1840.)
	c.tick(.05)
	check(c.waves.is_empty(),"Raids clear")
	c.schedule()
	check(c.waves.is_empty() and c.data.raids.is_empty(),"No second landing for completed night")
	await process_frame
	await process_frame
	check(get_nodes_in_group("aliens").is_empty(),"No live soldiers left after withdrawal")
	guard=Node3D.new()
	root.add_child(guard)
	guard.position=g.land.center(0)
	g.crew=self
	var employee=g.firms[0].workers[0]
	employee.job="guard"
	c.sync_crew(g.firms[0],true)
	c.raid(0,2,true)
	var w=c.waves[0]
	c.spawn(0,w,0)
	var enemy=w.soldiers[0]
	enemy.position=guard.position+Vector3.RIGHT*5.
	c.defend(g.firms[0])
	var hp=enemy.health.health
	check(hp<enemy.health.max_health and employee.aim_at==enemy.aim_point(),"Assigned guard aims and fires on raider")
	c.defend(g.firms[0])
	check(enemy.health.health==hp,"Guard cannot fire twice during cooldown")
	set_clock(employee.ready_at)
	c.defend(g.firms[0])
	check(enemy.health.health<hp,"Guard fires again when ready")
	c.crew_hitboxes[0][1].take_damage(90.)
	check(not g.worker(g.firms[0],"guard") and employee.down==g.now+45.,"Downed guards leave their posts")
	var home=g.firms[0]
	var thief=g.firms[2]
	home.cart_load=home.crates-1
	home.dock_crates=4
	thief.crates=78
	enemy.position=g.land.point(home,home.buildings[0])+Vector3.RIGHT*2.
	enemy.set_meta("act",g.now)
	c.act(home,w,enemy)
	check(w.loot==2 and thief.stats.stolen==2 and thief.crates==80 and enemy.is_queued_for_deletion(),"Rival attacker escapes with only what fits its warehouse")
	check(home.crates==home.cart_load and home.dock_crates==3,"Theft protects loaded cart and takes remaining stock from dock")
	home.level=3
	var turret=g.land.build(home,"auto_peel",Vector2i(11,8))
	var tower=g.land.build(home,"tower",Vector2i(12,10))
	g.builder={"sites":{}}
	for b in [turret,tower]:
		var site=StaticBody3D.new()
		c.add_child(site)
		g.builder.sites["0/%d"%b.id]=site
	c.spawn(0,w,1)
	var intruder=w.soldiers[1]
	intruder.position=guard.position+Vector3.RIGHT*5.
	c.defend(home)
	check(not turret.has("ready_at") and not tower.has("ready_at"),"No power or watchman leaves defenses idle")
	g.land.build(home,"generator",Vector2i(1,2))
	turret.hp*=.5
	c.defend(home)
	check(intruder.health.health<intruder.health.max_health and is_equal_approx(turret.ready_at,g.now+2.8),"Generator enables turret and damage doubles cooldown")
	g.survivor.position=g.land.dock(0)
	g.survivor.reserve=20
	check(c.handle(e) and g.survivor.reserve==56 and not c.handle(e),"Dock resupply respects cooldown")
	set_clock(c.data.ammo)
	check(c.handle(e) and g.survivor.reserve==72,"Dock resupply caps at 72 rounds")
	intruder.target=g.survivor
	intruder.state="engage"
	g.survivor.position=g.land.center(3)
	c.tick(.1)
	check(g.survivor.is_in_group("port_3") and not g.survivor.is_in_group("port_0") and intruder.target==null and intruder.state=="advance","Leaving the port breaks pursuit")
	c.finish(0,w)
	var rival=g.firms[3]
	rival_guard=Node3D.new()
	c.add_child(rival_guard)
	rival_guard.position=g.land.center(3)
	c.sync_crew(rival,true)
	var body=c.crew_hitboxes[3][0]
	var art=preload("res://scripts/island/site_art.gd")
	var own=art.create(c,home,home.buildings[0])
	var rival_site=art.create(c,g.firms[4],g.firms[4].buildings[0])
	await physics_frame
	check(shoot(body.aim_point())==body and body.hp<58. and c.angry(rival),"A revolver bullet strikes a rival guard and provokes the company")
	check(shoot(own.position+Vector3.UP*1.18)==own and own.site.hp==own.site.max_hp,"Own warehouse stops the bullet without friendly damage")
	check(shoot(rival_site.position+Vector3.UP*1.18)==rival_site and rival_site.site.hp<rival_site.site.max_hp and c.angry(rival_site.firm),"Hitting a rival warehouse causes damage and a reprisal")
	# Exercise the approach against a solid warehouse. The soldier must walk
	# within reach of the outside wall without getting to its centre.
	thief.crates=77
	c.raid(0,2,true)
	var run_in=c.waves[0]
	run_in.reserve=run_in.reserve.filter(func(order):return order.kind=="thief")
	c.spawn(0,run_in,0)
	var burglar=run_in.soldiers[0]
	burglar.position=own.position+Vector3.BACK*13.
	burglar.set_meta("act",g.now)
	for step in 240:
		set_clock(g.now+.025)
		c.act(home,run_in,burglar)
		if burglar.is_queued_for_deletion():break
		await physics_frame
	check(run_in.loot==3 and thief.crates==80 and home.dock_crates==0 and c.remaining(0)==0,"A moving thief reaches the warehouse wall and escapes with cargo")
	c.finish(0,run_in)
	g.crew=null
	guard.queue_free()
	for i in 10:await process_frame
	c.free()
	g.survivor.free()
	g.island.free()
	g.panorama.free()
	g.free()
	quit(failures)
