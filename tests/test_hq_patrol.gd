extends SceneTree
## Run the six tutorial soldiers with the real HQ ridge and both barricades.
## Then isolate a single live rifle on level ground for a sustained fire sample.
var failures=0

func check(value,words):
	print("PASS " if value else "FAIL ",words)
	if not value:failures+=1

func _initialize():run.call_deferred()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	var g=load("res://scenes/hq.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	g.ui.choose(g.begin)
	g.place("small_warehouse",Vector2(-16,36))
	for post in g.landing.Course.POSTS:g.place("barricade",post)
	for person in g.workers("guard"):
		person.watch="road"
		person.gun="38_revolver"
	g.land.refresh()
	g.s.crafted=true
	check(g.s.ammo==60,"New games start with 60 bananas")
	var c=g.combat
	c.first_warning()
	g.landing.restore()
	c.plan_patrol()
	g.ui.choose(c.join_patrol)
	check(c.running and c.raid.tutorial and c.foes.size()==6 and g.third,"Actual first patrol musters in third person")
	var start=c.player.position
	var across=c.ground(Vector2(4,-18))
	c.player.position=c.ground(Vector2(4,-13))
	check(not c.obstructed(across,c.player.position),"Standing at the barricade leaves the founder exposed")
	c.shooter.tucked=true
	check(c.obstructed(across,c.player.position),"Taking cover behind the same barricade blocks enemy fire")
	c.shooter.tucked=false
	c.player.position=start
	var first_ranges={}
	var last_shots={}
	var intervals=[]
	var advancing={}
	var prompts=0
	for frame in 400:
		if not c.running:break
		c.frame(1./30.)
		for a in c.foes:
			if a.hp<=0 or not a.cycling_rifle or a.recoil<.16:continue
			if not a.support and a.velocity.z>0.:advancing[a.slot]=true
			var dist=a.position.distance_to(a.aim-Vector3.UP*1.25)
			if not first_ranges.has(a.slot):first_ranges[a.slot]=snappedf(dist,.1)
			if last_shots.has(a.slot):intervals.append(frame-last_shots[a.slot])
			last_shots[a.slot]=frame
		if g.ui.pop.visible:
			prompts+=1
			check(g.frozen() and "Press H" in g.ui.dialog.get_child(1).text,"First wound pauses for healing instructions")
			g.paused=true # Simulate losing window focus while reading the prompt.
			var before=c.hp
			var ammo=g.s.ammo
			var event=InputEventKey.new()
			event.keycode=KEY_H
			event.pressed=true
			g._unhandled_input(event)
			check(c.hp==before+10 and g.s.ammo==ammo-1 and not g.frozen(),"H trades one banana for 10 HP and play resumes")
	print("First-wave firing distances in metres ",first_ranges," intervals in frames ",intervals)
	check(first_ranges.size()==6 and first_ranges.values().min()>30 and intervals.count(30)>=30,"Collectors engage repeatedly while marching around the bend")
	check(advancing.size()==4,"All four front soldiers keep moving as they fire in the first attack")
	check(prompts==1,"The healing lesson appears exactly once")
	# Keep one member of the same patrol, preserving the tutorial branch.
	var rifle=c.foes.filter(func(a):return a.hp>0 and not a.support).front()
	for other in c.foes:
		if other!=rifle:other.hp=0
	for ally in c.friends:ally.hp=0
	c.hp=100
	c.player_down=0.
	c.player.position=c.ground(Vector2(-16,39))
	var emergency=InputEventKey.new()
	emergency.keycode=KEY_O
	emergency.pressed=true
	g.s.ammo=0
	check(c.resupply_point().is_finite() and "Open a crate" in c.context_hint(),"Empty gun highlights the warehouse before the first harvest")
	g._unhandled_input(emergency)
	g._unhandled_input(emergency)
	check(g.s.ammo==30 and not c.raid.emergency_case,"Opening lesson provides exactly one emergency crate")
	g.economy.add_crates(1)
	var old_stock=g.economy.stored(g.economy.e)
	var old_ammo=g.s.ammo
	var key=InputEventKey.new()
	key.physical_keycode=KEY_O
	key.pressed=true
	g._unhandled_input(key)
	check(g.s.ammo==old_ammo+30 and g.economy.stored(g.economy.e)==old_stock-1,"O opens exactly one warehouse crate during the first battle")
	c.player.position=c.ground(Vector2(105,30))
	rifle.position=c.ground(Vector2(105,-16))
	rifle.hp=2
	rifle.column_lane=0.
	rifle.cooldown=0.
	rifle.tracking_founder=true
	c.decide_enemy(rifle)
	check(rifle.cooldown==0.,"No shot beyond 45 metres")
	rifle.position=c.ground(Vector2(105,-14))
	check(absf(rifle.position.distance_to(c.player.position)-44.)<.3,"Test sightline spans 44 metres")
	c.decide_enemy(rifle)
	check(rifle.cooldown==1.,"First-wave soldier fires at 44 metres")
	# Hold both positions on the unobstructed sightline and advance 20 s.
	# Use actual AI tick and pose cooldowns for this cadence measurement.
	var times=[]
	for tick in 600:
		c.hp=100
		rifle.position=c.ground(Vector2(105,-14))
		c.frame(1./30.)
		if rifle.recoil>.16:times.append(tick)
	print("Clear sightline shot frames ",times)
	check(times==range(0,600,30),"After the initial shot, all 19 repeat shots occur at one-second intervals")
	var shots=0
	var hits=0
	c.rng.seed=7734
	for i in 2000:
		c.hp=100
		rifle.cooldown=0.
		c.decide_enemy(rifle)
		if rifle.cooldown==1.:shots+=1
		if c.hp<100:hits+=1
		if i%100==0:await process_frame
	print("Exposed founder at 44 m: ",hits," / ",shots," = ",hits/20.,"%")
	check(shots==2000 and hits>=580 and hits<=740 and c.RIFLE_ACCURACY==.33,"Unobstructed fire follows the 33% hit chance")
	check(not g.ui.pop.visible,"Later hits do not interrupt the battle")
	print("SUMMARY ",failures," errors")
	quit(failures)
