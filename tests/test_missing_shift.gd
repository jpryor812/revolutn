extends SceneTree
var errors=0
var m
var p
var g
var mine
func check(condition,label):
	if not condition:errors+=1
	print("PASS " if condition else "FAIL ",label)
func _initialize():run.call_deferred()
func use(point,key):
	p.global_position=mine.stage.position+point
	var opt=m.interactions.best()
	check(opt.get("key","")=="mine_"+key,"E • "+key+" "+str(opt.get("key","")))
	if opt:opt["do"].call()

func wing(lower,uv,key):
	var point=mine.Depths.at(lower,uv)
	p.player_camera.look_at(mine.stage.position+point+Vector3.UP)
	use(point+Vector3(1,.1,0),key)

func run():
	seed(310)
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://mine_test.json"
	root.add_child(m)
	current_scene=m
	for i in 10:await physics_frame
	m._enter_settlement()
	m.story._accept()
	m.story.card.close()
	m.day.first_due=-2
	var t=m.company.home
	t.civic.crew=[0,1]
	t.civic.bay="race"
	m.company.s.invited=true
	g=m.company.competition
	g.launch()
	p=m.survivor
	mine=g.mine
	p.health.damaged.connect(func(_x,_y):p.health.heal(100.))
	var old={"owner":-1,"tasks":[{"key":"pump"}]}
	mine.prepare(old)
	check(not old.has("mine"),"Legacy council untouched")
	check(g.s.heroes.all(func(h):return g.profession(h)==t.JOB_NAMES[g.wants(h)]),"Hiring titles")
	g.ui.show("Map")
	check(m.story.card.is_open,"Map opens with undiscovered HQ hints")
	m.story.card.close()
	var sites=g.posts.places.duplicate()
	for i in [1,2,3]:
		p.global_position=m.company.scene.point(sites[i])+Vector3.UP*.1
		g.posts.timer=0
		g.posts._process(.01)
		check(g.posts.posts.has(i) and g.s.firms[i].visited_office,"Discover "+g.firm(i))
		var opt=m.interactions.best()
		check(opt.get("key","")=="office"+str(i),"Office interaction")
		g.posts.meeting(i)
		check(m.story.card.is_open,"Meet company representative")
		m.story.card.close()
		await physics_frame
	check(m.expedition.pins().filter(func(pin):return pin[1].ends_with(" HQ")).size()==3,"Three discovered offices on map")
	p.global_position=m.company.scene.point(g.place(7))+Vector3.UP*.1
	g.interact(7)
	check(m.story.card.choose("get them out"),"Accept in person")
	check(mine.q.until>0 and g.quest_rings().size()==1,"Timed claim and tracking")
	var cutoff=mine.q.until
	g.ui.show("Map")
	check(m.story.card.is_open,"Map opens with all three marked offices")
	m.story.card.close()
	var door=m.company.scene.point(mine.portal())
	p.global_position=door+Vector3.UP*.2
	await physics_frame
	var enter=m.interactions.best()
	check(enter.get("key","")=="shaft","Enter from the portal")
	mine.enter()
	for i in 24:await physics_frame
	check(mine.inside and p.is_on_floor(),"Shaft entry and solid floor")
	var d=mine.Depths
	var w0=mine.stage.position
	var gate_ray=PhysicsRayQueryParameters3D.create(w0+Vector3(0,4,1),w0+Vector3(0,4,-3),1)
	check(not p.get_world_3d().direct_space_state.intersect_ray(gate_ray).is_empty(),"Cistern gate physically locks descent")
	for lower in [false,true]:
		var opening=d.at(lower,Vector2.ZERO)+Vector3.UP
		var ray_in=PhysicsRayQueryParameters3D.create(w0+opening+Vector3.RIGHT*1.5,w0+opening-Vector3.RIGHT*2,1)
		check(p.get_world_3d().direct_space_state.intersect_ray(ray_in).is_empty(),"Open branch "+str(lower))
	wing(false,d.RATIONS,"lunch")
	var before=p.ammo.bananas
	mine.depths.eat(mine,0)
	check(p.ammo.bananas==before,"Shift lunch cannot be farmed")
	for j in [1,2,1,0]:wing(false,d.VALVES[j],"valve"+str(j))
	check(d.pressure(mine.q)==11,"Recover from excess pressure")
	mine.update_props(1.2)
	check(mine.depths.flags.map(func(flag):return flag.text)==["OPEN","SHUT","OPEN"],"Valve indicators match actual flow")
	check(is_equal_approx(mine.depths.needle.rotation.z,-.525),"Needle aligns with the green mark")
	p.global_position=w0+Vector3(0,6.15,9.8)
	p.orbit.rotation=Vector3.ZERO
	for i in 24:await physics_frame
	check(p.get_world_3d().direct_space_state.intersect_ray(gate_ray).is_empty(),"Sluice lifts gate")
	p.use_device_input=false
	p.intent.move=Vector2.UP
	var levels=[false,false]
	for i in 440:
		await physics_frame
		if p.climbing:levels[0 if mine.local().z>0 else 1]=true
		if mine.local().z< -4.3:break
	p.intent.move=Vector2.ZERO
	print("DESCENT ",mine.local()," ladders ",levels)
	check(mine.local().z< -4 and levels[0] and levels[1],"Walk down both ladders")
	use(Vector3(-2,.1,-5),"cart")
	for i in 32:await physics_frame
	check(mine.q.cart>0,"Cart moves")
	var w=mine.stage.position
	var ray=PhysicsRayQueryParameters3D.create(w+Vector3(0,1.3,-5),w+Vector3(0,1.3,-29),1)
	check(not p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"Ore cart blocks fire")
	p.global_position=w+Vector3(4,.16,-6.)
	p.intent.crouch_hold=true
	p.intent.move=Vector2.UP
	for i in 620:
		await physics_frame
		if mine.local().z< -27.3:break
	p.intent.move=Vector2.ZERO
	p.intent.crouch_hold=false
	check(mine.local().z< -27 and mine.guards[2].shots_fired==0,"Pipe bypass reaches the feed without gunfire")
	p.use_device_input=true
	# The released wagon stops at -26. Test both sides of its load.
	p.global_position=w+Vector3(0,.08,-22.6)
	for i in 144:await physics_frame
	check(mine.guards[2].shots_fired==0,"Parked wagon still screens the firing arc")
	p.global_position=w+Vector3(0,.08,-28.3)
	for i in 144:await physics_frame
	print("GUNNER ",mine.windup," shots ",mine.guards[2].shots_fired," cart ",mine.q.cart," player ",mine.local())
	check(mine.guards[2].shots_fired>=3,"Gunner fires a burst in the exposed gallery")
	mine.guards[0].health.apply(500,{})
	check(mine.q.down==1,"Sentry knockout")
	m.town_world.raid.start(2)
	var leave=InputEventKey.new()
	leave.physical_keycode=KEY_BACKSPACE
	leave.pressed=true
	root.push_input(leave)
	check(not mine.inside and m.town_world.raid.active and m.town_world.raid.soldiers.size()==2,"Backspace preserves an independent home raid")
	m.town_world.raid.retreat()
	mine.enter()
	check(not mine.guards.has(0) and mine.q.until==cutoff,"No duplicate enemy or claim renewal")
	use(Vector3(2.37,.1,-27.1),"cut")
	use(Vector3(-2.83,.1,-33),"locked")
	check(not mine.q.powder,"Locked blasting locker")
	wing(true,d.VENT,"vent")
	check(not mine.guards.has(6),"Steam clears lower patrol")
	wing(true,d.SLATE,"ledger")
	for j in [2,1,2]:wing(true,d.CHIMES[j],"bell"+str(j))
	check(mine.q.chime==1,"Bell lock reset on wrong note")
	m.save_settlement()
	m.load_settlement(true)
	for i in 4:await physics_frame
	check(mine.q.chime==1 and mine.q.steam and not mine.guards.has(5) and d.room(true,mine.local()),"Reload below in bell hall")
	for j in [0,1]:wing(true,d.CHIMES[j],"bell"+str(j))
	wing(true,d.LATCH,"key")
	p.player_camera.look_at(p.player_camera.global_position+Vector3.FORWARD)
	use(Vector3(-2.83,.1,-33),"locker")
	p.ammo.bananas=0
	use(Vector3(-.7,.1,-33),"bench")
	check(mine.q.ready and p.ammo.bananas==0,"Lunch replacement")
	use(Vector3(4.3,.1,-35.8),"pipe")
	check(mine.q.signal,"Signal")
	p.global_position=w+Vector3(2.6,.12,-34)
	for i in 24:await physics_frame
	p.player_camera.global_position=w+Vector3(2.6,1.6,-32.9)
	p.player_camera.look_at(w+Vector3(0,1.6,-39))
	mine.throw_grenade()
	mine.update_props(.8)
	check(not mine.q.open and mine.q.ready and mine.throwing<=0,"Retry miss")
	p.player_camera.look_at(w+mine.SEAM)
	mine.throw_grenade()
	mine.update_props(.8)
	check(mine.q.open,"Clear seam")
	# Keep the test camera facing down the main axis for nearby controls.
	p.player_camera.look_at(w+Vector3(2.6,1.6,-48))
	use(Vector3(4,.1,-42.5),"points")
	use(Vector3(.65,.1,-45),"brake")
	mine.update_props(6.5)
	var count=mine.q.crew
	check(count>0 and count<6,"Interrupt boarding")
	m.save_settlement()
	m.load_settlement(true)
	for i in 4:await physics_frame
	check(mine.inside and mine.q.crew==count and mine.q.until==cutoff and mine.q.open and mine.q.off,"Load at hoist")
	check(sites==g.posts.places and g.s.firms[3].visited_office,"Office save stability")
	mine.update_props(7.)
	use(Vector3(-2,.2,-44.3),"up")
	check(not mine.inside and mine.q.saved and mine.v.owner==-1,"Offer can be deferred")
	p.global_position=m.company.scene.point(g.place(7))+Vector3.UP*.2
	g.interact(7)
	check(m.story.card.choose("Start defense"),"Request defense by flag")
	m.story.card.close()
	var village=mine.v
	mine.sign_contract()
	check(village.owner==-1 and village.get("paid",false) and village.defense_at==g.now()+60,"Rescue followed by an hour to prepare")
	g._fights[4]=[]
	g._village_fights()
	check(village.owner==0 and village.picks[0].talent=="miner" and village.picks[0].name==mine.CREW[0],"Rescued miner on real roster")
	g.pick(village,0)
	g.welcome(village)
	g.Councils.sync(g)
	g.delivery(village,village.hired+2)
	check(t.civic.estates.v4.stock.size()==1 and t.civic.estates.v4.stock[0].n==3,"Mine deliveries")
	m.load_settlement(true)
	mine.q.off=false
	mine.exit_mine()
	for field in ["sluice","chime","steam","key","rations","slate"]:mine.q.erase(field)
	mine.enter()
	check(not mine.depths and mine.q.open and mine.q.until==cutoff and not mine.guards.has(3),"Classic save resumes without extra gates")
	mine.guards[2].health.apply(1000,{})
	check(mine.safe(mine.q),"Knockout is an alternative to the feed lever")
	var c=mine.v
	c.aid[1]=55
	c.found=g.now()-4*g.DAY
	g.s.firms[1].cash=5000000
	mine.q.saved=false
	check(not mine.rival_rescue(c,1),"Priority protects crew")
	mine.q.until=g.now()-1
	check(mine.rival_rescue(c,1) and not mine.inside,"Funded rival rescue and safe exit")
	m.story.card.close()
	for i in 15:await physics_frame
	current_scene=null
	m.queue_free()
	for i in 5:await process_frame
	print("SHIFT FAILURES ",errors)
	quit(int(errors>0))
