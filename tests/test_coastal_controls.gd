extends SceneTree
func _initialize(): run.call_deferred()

func key(code):
	var ev=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=true
	root.push_input(ev,true)
	await process_frame
	ev=ev.duplicate()
	ev.pressed=false
	root.push_input(ev,true)
	await process_frame

func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/controls_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	for i in 5: await physics_frame
	var game=m.company.competition
	var p=m.survivor
	var card=m.story.card
	m.company.s.horse=true
	m.company.mount(true)
	for i in 180:
		p.sprinting=true
		p.velocity=Vector3.FORWARD*15.
		p._animate(1./30)
		if i>15: assert(p.rig.gesture=="ride" and p.rig.acting.w>.99)
	m.company.mount(false)
	p.velocity=Vector3.ZERO
	print("PASS riding through multiple sprint cycles")
	for launched in [false,true]:
		if launched:
			m.company.s.invited=true
			game.launch()
		for k in [KEY_M,KEY_ESCAPE]:
			await key(KEY_M)
			assert(card.is_open and card.spec.get("map_toggle",false))
			await key(k)
			assert(not card.is_open and not paused)
		print("PASS map toggle ",launched)
		p.global_position=m.company.scene.point(game.place(5))+Vector3.UP*.3
		var option=m.interactions.best()
		assert(option.key=="luz")
		option.do.call()
		assert(card.is_open)
		if launched: assert(game.ui.page=="Council" and game.ui.index==2 and game.s.villages[2].seen[0])
		else: assert(card.spec.title=="San Plátano")
		card.close()
		print("PASS council ",launched)
	var fleet=m.campaign.bay.fleet
	var dock=m.campaign.bay.Dock
	fleet.start(m.campaign,dock)
	for man in fleet.crew:
		fleet.hit(man)
		fleet.hit(man)
	assert(fleet.boats.all(func(b):return b.pending.size()==10))
	for i in 160: fleet.advance(.25)
	assert(fleet.crew.is_empty() and fleet.boats.size()==2)
	assert(fleet.boats.all(func(b):return b.body.position.z==dock.z-2. and b.pending.is_empty()))
	var bags=m.campaign.c.drops
	assert(bags.size()==20)
	for bag in bags:
		var spot=Vector2(bag.x,bag.z)+m.campaign.bay.VL.RL.CENTER
		assert(absf(spot.x-dock.x)>3.5 and is_equal_approx(bag.deck_height,.76))
	m.campaign.collect(bags[0])
	fleet.reset()
	fleet.restore_loot(m.campaign,dock)
	assert(bags.size()==19 and fleet.boats.size()==2)
	print("PASS two empty launches dock, 20 bags on deck, pickup survives restore")
	quit()
