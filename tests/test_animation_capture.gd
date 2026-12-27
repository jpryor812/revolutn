extends "res://tests/test_living_world.gd"
## Windowed in a disposable copy. Pass -- --industry. Each strip samples six
## rendered frames while the simulation runs. GPU readbacks invalidate timings,
## so use test_living_world separately for frame times.
var reel:="--reel" in OS.get_cmdline_user_args()
var sequence:=0
func strip(id:String,view:Callable,interval:=6):
	if DisplayServer.get_name()=="headless":return
	cam.make_current()
	var sheet:=Image.create_empty(1440,600,false,Image.FORMAT_RGB8)
	for i in 6:
		for k in (interval if i else 2):
			await process_frame
			var shot=view.call(i)
			cam.global_position=shot[0]
			cam.look_at(shot[1])
			if reel:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg("res://take_%04d.jpg"%sequence,.94)
				sequence+=1
		if not reel:await RenderingServer.frame_post_draw
		var still=root.get_texture().get_image()
		still.resize(480,300,Image.INTERPOLATE_BILINEAR)
		still.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(still,Rect2i(0,0,480,300),Vector2i(i%3*480,i/3*300))
	verify(sheet.save_jpg("res://motion_"+id+".jpg",.96)==OK,id+" strip")

func sample(_label):
	await process_frame

func frame_at(id,eye,target,measure=false):
	var w=m.town_world
	if id in ["large","truck","train"]:
		var model
		for r in w.traffic.rigs.values():
			if r.spec[0]==id:model=r.units[0]
		var at=model.global_position
		verify(model.visible and model.driver_id!="",id+" has its driver")
		await strip(id,func(i):
			var focus=model.operator.SEATS[id]+Vector3.UP*.35
			var delta=Vector3(3.2,1.,1.5) if id=="train" else Vector3(2.9,1.2,2.7)
			if i>=3:delta=Vector3(6,2.6,4)
			return [model.to_global(focus+delta),model.to_global(focus)])
		verify(at.distance_to(model.global_position)>.2,id+" advances on its route")
		print("TRAVEL ",id," ",at," -> ",model.global_position)
	elif id=="harvest" or id=="handoff":
		var actor=w.bodies.nico if id=="harvest" else w.get_node("ReceivingClerk")
		if id=="harvest":
			for i in 7:await process_frame
		await strip(id,func(_i):
			var focus=actor.global_position+Vector3.UP
			var offset=Vector3(2,1.15,-3) if id=="handoff" else Vector3(2.4,1.1,2.7)
			return [focus+offset,focus],11 if id=="handoff" else 8)
	elif id=="lab":
		var bench=target-Vector3(0,1.15,.6)
		await strip(id,func(_i):return [bench+Vector3(-1.7,1.85,2.25),bench+Vector3(.38,1.26,1.)],14)
	elif id=="overview":
		cam.global_position=eye
		cam.look_at(target)
		for j in 12:await process_frame
	elif measure:
		for j in 30: await process_frame
	else:await process_frame

func industry(t):
	var b=m.campaign.bay
	b.phase="fish"
	m.survivor.global_position=b.Emilio+Vector3(-12,.15,0)
	for i in 16:await process_frame
	m.survivor.global_position=b.Emilio+Vector3(-4,.15,2)
	await strip("angler",func(i):
		var focus=b.Emilio+Vector3.UP*1.2
		return [focus+Vector3(-2.5,.65,2.9) if i<3 else focus+Vector3(5,1.8,-3),focus if i<3 else focus+Vector3(0,.6,1.8)],12)
	m.survivor.global_position=b.Nest+Vector3(-3,.2,1)
	b.place_gun()
	b.phase="fight"
	b.fleet.start(m.campaign,b.Dock)
	b.fleet.advance(13.)
	var man=b.fleet.crew[4]
	for j in 7:await process_frame
	verify(man.body.velocity==Vector3.ZERO,"Stationary feet on a moving launch")
	b.fleet.hit(man)
	b.fleet.hit(man)
	await strip("overboard",func(_i):
		var pos=man.body.global_position+Vector3.UP
		return [pos+Vector3(-4,1.6,2.8),pos],10)
	verify(man.state=="swim","The passenger leaves the launch and swims")
	b.fleet.reset()
	await super.industry(t)

func start_pick(t,farmer,q):
	var actor=m.town_world.bodies[farmer.id]
	t._start(farmer,{"kind":"harvesting","to":farmer.pos,"plot":int(q.i),"face":q.pos,"left":2.35})
	for i in 5:await process_frame
	await strip("picking",func(_i):
		var focus=actor.global_position+Vector3(-.22,1.15,0)
		return [focus+Vector3(1.5,.56,-3.1),focus],11)
	for i in 65:
		if not farmer.carrying.is_empty():break
		await process_frame
