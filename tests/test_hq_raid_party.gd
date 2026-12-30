extends SceneTree
## End-to-end raid simulation on the real estate navigation and warehouse.
var failures=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1

func _initialize():run.call_deferred()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(8364)
	var g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	g.s.healing_lesson=true
	var c=g.combat
	var sim=g.economy
	sim.add_crates(6)
	var store=g.pos(g.sites("warehouse")[0])
	g.start_home("thieves",8)
	for ally in c.friends:ally.armed=false
	c.player.position=c.free_spot(store+Vector2.RIGHT*13)
	var holders=c.foes.filter(func(a):return a.support)
	check(holders.size()>=2 and holders.size()<=3,"Rear file has between 20 and 40 percent of the raid")
	var intercepted=false
	var escaping=false
	for i in 1800:
		c.hp=100
		c.frame(1./30.)
		for soldier in c.foes:
			if not soldier.carrying_crate or soldier.velocity.is_zero_approx():continue
			if not intercepted:
				check(sim.stock(sim.e)==6 and c.raid.stolen==0 and soldier.rig.gesture=="carry_crate","Crate visibly carried, loss pending until escape")
				c.damage(soldier,2)
				intercepted=true
			elif not escaping and c.planar(soldier.position).distance_to(store)>14.:
				escaping=true
		if c.raid.stolen>0 or not c.running:break
	check(intercepted and escaping and c.raid.stolen>0,"Thieves reach the warehouse, lift cargo and retreat along a traversable route")
	check(c.friends.all(func(a):return a.hp==100),"Warehouse thieves leave unarmed residents alone")
	check(sim.stock(sim.e)==6-c.raid.stolen and sim.e.today.used==c.raid.stolen,"Only escaped crates leave the books")
	for i in 900:
		if not c.running:break
		c.hp=100
		c.frame(1./30.)
	check(not c.running,"Rear file withdraws once the last thief escapes")
	if c.running:c.resolve(false)
	g.ui.pop.hide()
	g.start_home("naval",12)
	c.player.position=c.ground(store+Vector2(0,7.))
	g.s.ammo=0
	var stock=sim.stock(sim.e)
	check(c.resupply_point().is_finite(),"A depleted player is guided to the warehouse")
	var key=InputEventKey.new()
	key.keycode=KEY_O
	key.pressed=true
	g._unhandled_input(key)
	check(g.s.ammo==30 and sim.stock(sim.e)==stock-1 and c.shooter.reserve+c.shooter.mag==30,"O immediately refills the gun from one real crate during a normal raid")
	for ally in c.friends:ally.armed=false
	for i in 360:
		c.hp=100
		c.frame(1./30.)
	check(c.foes.size()==12 and c.foes.all(func(a):return not a.has_meta("deck") and absf(a.position.x+9.)<20. and (a.support or a.position.z<72.)),"Every soldier reaches the beach and the assault group moves inland")
	sim.consume_crates(sim.stored(sim.e))
	sim.add_crates(1)
	g.s.ammo=0
	var thief=c.foes.front()
	c.Party.grab(c,thief)
	check("Stop the crate thief" in c.context_hint() and not c.resupply_point().is_finite(),"When the last crate is being carried, the prompt points to the thief")
	g._unhandled_input(key)
	check(g.s.ammo==0 and sim.stored(sim.e)==1,"An escaping crate cannot be spent twice")
	c.damage(thief,2)
	check("Open a crate" in c.context_hint(),"The warehouse prompt returns immediately after interception")
	g._unhandled_input(key)
	check(g.s.ammo==30 and sim.stored(sim.e)==0,"A recovered crate can be opened once")
	c.resolve(false)
	print("SUMMARY ",failures," errors")
	quit(failures)
