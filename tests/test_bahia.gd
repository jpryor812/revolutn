extends SceneTree

func _initialize():run.call_deferred()

func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/bahia_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10:await physics_frame
	m._enter_settlement()
	var g=m.campaign
	var b=g.bay
	m.story._accept()
	m.day.first_due=-2
	assert(g.quests.current()=="")
	m.story.beats.raid_1=true
	assert(g.quests.current()=="chencho")
	g.quests.finish("chencho")
	await physics_frame
	await physics_frame
	assert(b.phase=="fish")
	var player=g.player
	player.global_position=Vector3(67.3,1.18,62)
	player.orbit.rotation.y=-PI/2
	for i in 12:await physics_frame
	player._enter_cover()
	assert(player.cover==null)
	player.sprinting=true
	player.velocity=Vector3(7,0,0)
	player._enter_cover()
	assert(player.cover!=null and player._cover_slide>0)
	for i in 36:await physics_frame
	assert(player.cover!=null and player._cover_slide==0 and player.cover.distance_to(player.global_position,false)<.25)
	player._leave_cover()
	print("PASS sprint slide into distant cover")
	g.player.global_position=b.Emilio+Vector3.UP
	b.use()
	assert(m.story.card.choose("Clear the boathouse"))
	await physics_frame
	await physics_frame
	assert(b.watch.size()==6)
	for i in 30:await physics_frame
	for guard in b.watch:
		assert(guard.target==null)
		guard.hear_shot(g.player,b.Emilio)
		assert(guard.target==null)
	assert(b.watch[0].global_position.distance_to(b.Emilio)>23.)
	for i in 3:
		var guard=b.watch[i]
		for j in range(i+1,6):
			b.watch[j].hear_shot(g.player,guard.global_position)
			assert(b.watch[j].target==null)
		guard.take_damage(1,guard.global_position+Vector3.UP*2)
	print("PASS safe conversation and three isolated sentries")
	for i in range(3,6):
		var guard=b.watch[i]
		guard.take_damage(1,guard.global_position+Vector3.UP*2)
	assert(g.c.drops.size()==6)
	await physics_frame
	await physics_frame
	assert(b.phase=="radio")
	print("PASS six headshots")
	b.use()
	assert(m.story.card.choose("Take the parts"))
	g.player.global_position=b.Nest+Vector3(0,.3,-2)
	b.use()
	b.use()
	m.save_settlement()
	b.use()
	m.load_settlement(true)
	await physics_frame
	await physics_frame
	assert(b.phase=="load" and b.gun.rounds==75)
	print("PASS half-loaded checkpoint")
	b.use()
	b.use()
	await physics_frame
	await physics_frame
	assert(b.fleet.left()==30 and b.fleet.crew.size()==30 and b.gun.rounds==150 and g.turrets.scope.current)
	print("PASS scope and landings")
	var f=b.fleet
	var a=f.crew[0].body
	g.turrets.scope.look_at(a.aim_point())
	for i in 2:g.turrets.shoot(b.gun,a.aim_point(),g.player,10)
	assert(f.left()==29)
	var hull=f.boats[0].body.global_position
	g.turrets.scope.look_at(hull)
	for i in 20:g.turrets.shoot(b.gun,hull,g.player,10)
	assert(f.left()==29 and b.gun.rounds==128 and not f.boats[0].body.has_meta("launch"))
	print("PASS passenger hit and 20 harmless hull hits")
	await physics_frame
	for i in 6:f.advance(.25)
	assert(f.crew[0].state=="swim")
	assert(absf(f.boats[0].body.rotation.z)>0.001)
	for i in 209:f.advance(.25)
	assert(f.left()==29 and f.crew.all(func(man):return man.state=="dock"))
	print("PASS both launches moor and survivors disembark")
	for man in f.crew.duplicate():
		man.body.take_damage(1)
		man.body.take_damage(1)
	await physics_frame
	await physics_frame
	assert(b.phase=="choose" and not g.player.mounted)
	assert(f.crew.all(func(man):return man.state=="down"))
	b.use()
	assert(m.story.card.choose("Choose"))
	assert(m.story.card.choose("Choose"))
	assert(m.story.card.choose("Welcome new citizens"))
	assert(g.c.sharing==1 and g.c.shipping)
	for id in ["nico","nena"]:
		var worker=g.town.person(id)
		for job in ["farmer","shipper","guard","logger","miner","recruiter","botanist"]:
			assert(g.town.level(worker,job)==(3 if job==worker.talent else 1))
	print("PASS partnership and primary/secondary levels")
	for i in 10:await physics_frame
	g.quests.finish("alcazar")
	assert(g.town.person("nena").job=="farmer")
	g.town.set_facilities({"warehouse":1})
	var dock_id=g.town.Freight.buy_cart(g.town)
	for p in g.town.field_farmers():
		if g.town.Freight.assign(g.town,dock_id,p.id): break
	g.sign_lesson()
	assert(g.c.has("guidance") and "Captain Hale" in g.export_hint())
	g.c.guidance=30.
	assert("explore" in g.export_hint())
	g.c.guidance=60.
	assert("specialists" in g.export_hint())
	print("PASS contract guidance sequence")
	# This fixture skips construction. Let the completed-housing save fallback run.
	for i in 2: await physics_frame
	assert(m.company.competition.active and m.day.prologue())
	m.story.card.close()
	g.town.minute=1350
	for i in 20:g.town._sell(g.town._new_crate("rig",b.VL.DOCK,dock_id))
	g.town.next_day()
	assert(not g.town.trade.voyages.is_empty())
	g.town.trade._land(g.town.trade.voyages[0])
	await physics_frame
	await physics_frame
	assert(m.company.competition.active and g.c.sharing==1)
	print("PASS housing and competition")
	for i in 100:f.advance(.25)
	assert(g.c.drops.size()==36 and f.crew.is_empty())
	assert(g.c.drops.filter(func(bag):return bag.get("deck_height",0)>1.15).size()==29)
	assert(g.c.drops.filter(func(bag):return is_equal_approx(bag.get("deck_height",0.),.76)).size()==1)
	assert(f.boats.size()==2 and f.boats.all(func(boat):return boat.body.position.z==b.Dock.z-2.))
	var bag=g.c.drops.back()
	g.collect(bag)
	f.reset()
	f.restore_loot(g,b.Dock)
	assert(f.boats.size()==2 and f.crew.is_empty())
	assert(g.c.drops.size()==35)
	print("PASS beach retreats, 36 loot drops and no duplicate on restore")
	quit()
