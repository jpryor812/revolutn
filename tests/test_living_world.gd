extends "res://tests/test_industrial_capture.gd"
## Windowed Balanced art and timing fixture. Use in an isolated copy.
var cam=Camera3D.new()
func verify(ok,reason):
	print("PASS " if ok else "FAIL ",reason)
	if not ok:invalid=true

func frame_at(id,eye,target,measure=false):
	cam.global_position=eye
	cam.look_at(target)
	cam.make_current()
	for i in 9: await process_frame
	if measure:
		await sample(id)
	else:
		if DisplayServer.get_name()=="headless":return
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://sample_"+id+".jpg",.94)
func run():
	seed(310)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://living_world_fixture.json"
	root.add_child(m)
	current_scene=m
	for j in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	m.story.card.close()
	m.day.first_due=-2
	m.day.clock.minute=560 if "--industry" in OS.get_cmdline_user_args() else 895
	m.hud.hide()
	root.add_child(cam)
	cam.fov=54
	var b=m.campaign.bay
	var t=m.company.home
	t.civic.bay="ready"
	t.civic.fed=2
	t.civic.crew=[0,1]
	m.survivor.global_position=b.Nest+Vector3(-3,.2,1)
	m.survivor.health.damaged.connect(func(_damage,_info):m.survivor.health.heal(100.))
	print("PROFILE ",DisplayServer.get_name()," max ",Engine.max_fps," size ",root.size)
	if "--industry" in OS.get_cmdline_user_args():
		await industry(t)
	else:
		await frame_at("strand",Vector3(118,4.5,73),Vector3(152,2.6,54))
		await frame_at("bay",Vector3(133,16,88),Vector3(156,2,58),true)
		await frame_at("shed",Vector3(152,3,69),Vector3(156,3,57))
		await frame_at("bench",Vector3(156,2.88,58.8),Vector3(156,2,54))
		b.place_gun()
		b.fleet.start(m.campaign,b.Dock)
		b.fleet.advance(12.)
		await frame_at("approach",Vector3(131,8,100),Vector3(153,1,117))
		b.fleet.advance(7.)
		b.phase="fight"
		await frame_at("landing",Vector3(153,4.4,69),Vector3(156,1,93),true)
		await frame_at("portside",Vector3(156,3.4,88),Vector3(149,1,97))
		m.day.clock.minute=1230
		await frame_at("lanterns",Vector3(166,5.9,78),Vector3(153,2.5,57),true)
	quit(int(invalid))
func industry(t):
	t.civic.bay="race"
	t.civic.shipping=true
	t.civic.first_signed=true
	t.money=500000
	m.company.s.invited=true
	if not m.company.competition.active:m.company.competition.launch()
	var f=t.Freight
	var site=f.active(t).bay
	site.capacity=900
	site.stock=[{"n":600,"strain":"Gros Michel","origin":"bay","born":t.trade.now(),"batch":"demo"}]
	f.connect_site(t,"bay")
	var ids=[]
	for name in ["chencho","tomas","lupe"]:
		t.hire(name,"farmer")
		var id=f.buy(t,["train","truck","large"][ids.size()])
		ids.append(id)
		f.set_stops(t,id,["bay"])
		if name=="chencho":
			for j in 2: f.add_car(t,id)
		var assigned=f.assign(t,id,name)
		assert(assigned)
		f.routes(t)[id].next=t.trade.now()
	f.tick(t)
	var traffic=m.town_world.traffic
	m.survivor.global_position=Vector3(76,3,61)
	for i in 40:await process_frame
	for i in 3:
		var r=f.routes(t)[ids[i]]
		r.next=t.trade.now()+r.duration*[.86,.57,.69][i]
		for j in 4: await process_frame
		var model=traffic.rigs[ids[i]].units[0]
		var at=model.global_position
		print("RIG ",r.kind," ",at," ",r.step," ",r.duration," ",f.count(r.cargo))
		await frame_at(r.kind,at+Vector3(-16,5,20) if i==0 else at+Vector3(-6,2.5,-7),at+Vector3(-19 if i==0 else -2,1,0))
		if i==0:
			r.next=t.trade.now()+r.duration*1.0
			await sample("transit")
			r.next=t.trade.now()+r.duration*.29
	m.survivor.global_position=m.town_world._on_ground(VL.STOREHOUSE+Vector2(4,6))
	await frame_at("overview",Vector3(6,24,14),Vector3(12,6,25))
	# Empty the receiving bay before a fresh truck delivery, even at a slow frame rate.
	for c in t.crates_at("store"):t._move(c,"seed")
	for id in ids:
		var r=f.routes(t)[id]
		r.next=t.trade.now() if r.kind=="truck" else t.trade.now()+r.duration*.67
	f.tick(t)
	for j in 34:await process_frame
	await frame_at("handoff",Vector3(15,8,20),Vector3(11,7,25))
	var clerk=m.town_world.get_node("ReceivingClerk")
	print("CLERK ",clerk.pending," ",clerk.last," ",clerk.route," nav ",m.town_world.nav.ready_to_use()," free ",t.storage_free())
	verify(clerk.visible and clerk.parcel.visible,"The receiving clerk takes a crate off the delivery")
	verify(not m.town_world.bodies.tomas.visible,"The truck driver is away from the field")
	await frame_at("yard",Vector3(15,9,18),Vector3(12,7,26),true)
	var services=["generator","industrial","icehouse","research_bench","warehouse","rack"]
	var focus=Vector2(-9,-26)
	for i in services.size():
		var piece=preload("res://scripts/build/buildable.gd").new()
		piece.setup(preload("res://scripts/build/piece_catalog.gd").get_def(services[i]))
		m.add_child(piece)
		piece.global_position=m.town_world._on_ground(focus+Vector2((i-3)*2.35,0))
		m.build_grid.furniture[Vector3i(-90+i,12,0)]=piece
	m.campaign.community.scan()
	var lab=m.town_world._on_ground(focus)
	m.survivor.global_position=lab+Vector3(6,0,4)
	var p=t.person("beto")
	p.pos=focus+Vector2(-.43,1.2)
	t.hire("beto","botanist")
	for i in 30:await process_frame
	await frame_at("mill",lab+Vector3(3,3.3,9),lab+Vector3(-1.,1.,0),true)
	verify(p.state=="researching","Working at the research bench")
	verify(m.town_world.floor_art.motors.size()==3,"Both compressor rotors and the icehouse fan have power")
	verify(m.town_world.floor_art.bays.size()==20,"Dynamic warehouse and rack slots")
	await frame_at("lab",lab+Vector3(-2.7,2.1,3.4),lab+Vector3(0,1.15,.6))
	m.survivor.global_position=m.town_world.pier_end()
	var tr=t.trade
	var order=tr.starter(0,t.day+2)
	tr.offers.append(order)
	order.crates=12
	order.due=tr.now()+1440.*5
	var accepted=tr.accept(order.id)
	assert(accepted)
	for i in 12:t._append_crate("ship",VL.DOCK)
	var end=VL.at(VL.SHIP)
	end.y=1
	m.day.clock.minute=590.
	for j in 53:await process_frame
	await frame_at("hoist",end+Vector3(14,7,-18),end+Vector3(6,2,-8))
	for j in 76:await process_frame
	var quay=m.town_world.get_node("ExportQuay")
	verify(quay.loaded.get(0,0)>0 and quay.loaded[0]+quay.stack.multimesh.visible_instance_count==12,"Crane transfers staged fruit onto the deck")
	verify(t.count("ship")==12,"Deck display leaves game inventory intact")
	m.day.clock.minute=600.1
	for j in 4:await process_frame
	verify(tr.voyages.size()==1 and tr.voyages[0].good==12,"10 AM dispatch still accounts for every crate")
	await frame_at("sailing",end+Vector3(32,10,20),end+Vector3(8,3,-1))
	await sample("steam")
	verify(quay.boats[m.town_world.ship].cargo.multimesh.visible_instance_count==12,"Crates aboard the departing schooner")
	var generator=m.campaign.community.structures.generator.front()
	generator.health=0
	m.campaign.community.scan()
	m.town_world.floor_art.refresh()
	verify(m.town_world.floor_art.motors.is_empty(),"Unpowered cold storage stops turning")
	var farmer=t.person("nico")
	farmer.arrives=t.day
	var q=t.plants().front()
	farmer.pos=q.pos+Vector2(1,.4)
	t.hire(farmer.id,"farmer")
	m.town_world.sync()
	q.growth=1.
	t._restage(q)
	for c in t.crates_at("store"):t._move(c,"seed")
	await start_pick(t,farmer,q)
	var harvest=farmer.carrying.size()
	var actor=m.town_world.bodies[farmer.id]
	m.survivor.global_position=m.town_world._on_ground(q.pos+Vector2(-6,2))
	await frame_at("harvest",actor.global_position+Vector3(4,1.9,5),actor.global_position+Vector3(0,1,1))
	verify(harvest>0 and actor.visible and not farmer.carrying.is_empty(),"Farmer carries the harvest away from the grove")


func start_pick(t,farmer,q):
	t.harvest(q.i,farmer.pos,farmer)
