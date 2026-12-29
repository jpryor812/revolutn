extends SceneTree
## Test in the same rendered-world geometry the founder's rifle uses.
var failures=0

func check(ok,words):
	print("PASS " if ok else "FAIL ",words)
	if not ok:failures+=1

func _initialize():run.call_deferred()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	var g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	var c=g.combat
	for district in ["farm","fish","timber","mine","stone","industrial","military","commercial"]:
		g.s.council.selected=g.s.villages.find_custom(func(v):return v.kind==district)
		g.visit("village")
		c.rebuild()
		var flag=c.site.point(c.site.FLAG)
		var open=true
		var cottages=c.site.shapes.filter(func(rect):return c.site.heights.get(rect)==3.2)
		var spaced=cottages.size()==4
		for cottage in cottages:
			if cottages.any(func(other):return other!=cottage and other.get_center().distance_to(cottage.get_center())<8.):spaced=false
		check(spaced,"%s has four separate cottages around the flag"%district)
		for i in 18:
			if not c.can_walk(Vector2(0,10-i)):open=false
		c.player.position=flag
		g.fight("village",6)
		var troop=c.foes.front()
		var muster=troop.position.distance_to(flag)
		var clear_time=true
		for i in 180:
			c.frame(1./30.)
			if troop.cycling_rifle:clear_time=false
		check(open and muster>=104. and clear_time and troop.position.distance_to(flag)<91.,"%s has an open council approach and distant advancing column"%district)
		c.clear_units()
		g.battle=false
		g.leave_site()
		await process_frame
	g.visit("cart")
	g.fight("cart",4)
	var site=c.site
	for z in range(-48,52):
		if z>=-25 and z<=-19:continue
		if not c.can_walk(site.on_trail(z)):check(false,"Blocked road at "+str(z))
	var boulder=Vector3(0,1.3,12)
	var solid=c.solid(c.planar(boulder))
	check(solid and solid.height>1.7 and c.trace_shot(boulder+Vector3.BACK*3,boulder+Vector3.FORWARD*3,false).has("position"),"The boulder stops foot travel and rifle fire")
	c.player.position=c.ground(Vector2(0,solid.shape.end.y+.73))
	c.shooter.intent.cover=true
	for i in 20:c.frame(1./30.)
	check(c.shooter.cover and c.shooter.tucked and not c.shooter.cover.blocked,"X finds a real hiding spot at the boulder with room to peek")
	c.motion.release_cover(c.shooter)
	c.player.position=site.point(site.on_trail(-6.))
	c.shooter.crouch_toggled=true
	for i in 30:c.frame(1./30.)
	check(not site.alerted,"Escort won't sense crouched movement behind them")
	c.alert_escort()
	var phases={}
	var hidden=false
	var fired=false
	for tick in 450:
		c.frame(1./30.)
		c.hp=100
		for a in c.foes:
			var phase=a.tactics.phase
			phases[phase]=true
			if phase=="duck" and c.obstructed(a.position,c.player.position):hidden=true
			if phase=="fire" and a.recoil>0.:fired=true
	print("Support phases ",phases)
	check(hidden and fired and phases.has("move") and phases.has("peek"),"Riflemen move to solid cover, duck, peek and fire")
	print("SUMMARY ",failures," errors")
	quit(failures)
