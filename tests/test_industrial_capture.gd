extends SceneTree
## Run windowed at default Balanced, without --fixed-fps, in a disposable project.
const VL=preload("res://scripts/world/village_layout.gd")
var m
var invalid=false
func _initialize(): run.call_deferred()
func sample(label):
	for j in 20: await process_frame
	var times=[]
	var gpu=0.
	var cpu=0.
	var physics=0.
	var stopped=0
	var prev=Time.get_ticks_usec()
	for j in 90:
		await process_frame
		if paused or Engine.max_fps!=30: stopped+=1
		var now=Time.get_ticks_usec()
		gpu+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cpu+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		physics+=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.
		times.append((now-prev)/1000.)
		prev=now
	times.sort()
	if stopped:
		invalid=true
		push_error("%s invalid, %d frames paused or outside 30 FPS mode"%[label,stopped])
	print("STATE ",label," stopped ",stopped," scale ",root.scaling_3d_scale," minute ",m.day.clock.minute," soldiers ",m.town_world.raid.standing())
	print("COST ",label," GPU ",gpu/90.," CPU render ",cpu/90.," physics ",physics/90.," primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," slow ",times.filter(func(x):return x>36).size())
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://sample_"+label+".jpg",.9)
	print("FRAME ",label," fps ",90000./times.reduce(func(x,y):return x+y,0.)," median ",times[45],"ms p95 ",times[85],"ms static MiB ",Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.," draw calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
func shot(page):
	m.management.panel.open(page)
	for j in 8: await process_frame
	print("PAGE ",page," ",m.management.panel.size," body ",m.management.panel.body.size)
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("res://"+page+".png")
	print("CAPTURE ",path," result ",root.get_texture().get_image().save_png(path))
func run():
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	seed(310)
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://industrial_capture.json"
	root.add_child(m)
	current_scene=m
	for j in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	m.story.card.close()
	var t=m.company.home
	t.civic.shipping=true
	t.civic.first_signed=true
	t.money=500000
	t.civic.bay="race"
	t.civic.crew=[0,1]
	m.company.s.invited=true
	var g=m.company.competition
	if not g.active: g.launch()
	for kind in ["coaster","freighter","liner","coaster","freighter"]: t.trade.buy_boat(kind)
	m.town_world._moor()
	print("PROFILE ",DisplayServer.get_name()," max ",Engine.max_fps," size ",root.size," fleet ",t.trade.fleet())
	await sample("harbor")
	m.survivor.global_position=m.town_world._on_ground(VL.PLAZA+Vector2(4,5))
	await sample("home")
	var freight=t.Freight
	var keys=["bay"]
	for j in 3:
		var v=g.s.villages[j]
		g.find_village(v,0)
		v.owner=0
		v.hired=1
		g.Councils.initialize(g,v)
		keys.append(v.site)
	for k in keys:
		var site=freight.active(t)[k]
		site.capacity=160
		site.trees=12
		site.plots=12
		site.stock=[{"n":75,"strain":"Gros Michel","origin":k,"born":t.trade.now(),"batch":"demo-"+k}]
		freight.connect_site(t,k)
	for worker in ["chencho","tomas"]:
		t.hire(worker,"farmer")
		var id=freight.buy(t,"train" if worker=="chencho" else "truck")
		freight.set_stops(t,id,keys if worker=="chencho" else [keys[1],keys[2],keys[3],keys[0]])
		freight.assign(t,id,worker)
		freight.routes(t)[id].next=t.trade.now()
	freight.tick(t)
	print("LOADED ",freight.routes(t).values().map(func(r):return [r.driver,r.step,freight.count(r.cargo)]))
	m.management.enter()
	await create_timer(1.1).timeout
	for title in ["Production","Logistics","Markets","Revolution"]: await shot(title)
	m.management.panel.open("Logistics")
	await sample("remote service")
	m.management.leave(true)
	m.survivor.global_position=m.town_world._on_ground(Vector2(0,-48))
	m.survivor.orbit.rotation=Vector3.ZERO
	# Keep real attacks and hit reactions running without the tutorial pausing the sample.
	m.survivor.health.damaged.connect(func(_damage,_info): m.survivor.health.heal(100.))
	m.town_world.raid.begin({"port":40 if "--stress" in OS.get_cmdline_user_args() else 24})
	for j in 10: await physics_frame
	print("IN VIEW ",m.town_world.raid.soldiers.filter(func(s):return root.get_camera_3d().is_position_in_frustum(s.who.global_position+Vector3.UP)).size())
	print("COMBAT ",m.town_world.raid.sent)
	await sample("combat")
	await sample("advance")
	m.day.clock.minute=1320
	await sample("night")
	if "--yard" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await yard()
	quit(int(invalid))

# Temporary set on the north building plot. Use the actual time-of-day
# environment and gameplay geometry, independent of a player's saved town.
func yard():
	var focus=m.town_world._on_ground(Vector2(-10,-24))
	var cam=Camera3D.new()
	m.add_child(cam)
	cam.position=focus+Vector3(3,5.5,10)
	cam.look_at(focus+Vector3.UP)
	cam.current=true
	var ids=["warehouse","icehouse","research_bench","coop","generator","stand","bakery","dairy","workbench","hand_peel"]
	for i in ids.size():
		var piece=preload("res://scripts/build/buildable.gd").new()
		piece.setup(preload("res://scripts/build/piece_catalog.gd").get_def(ids[i]))
		m.add_child(piece)
		piece.global_position=m.town_world._on_ground(Vector2(-10+(i%5-2)*2.55,-26+floori(i/5.)*3.8))
		if ids[i]=="hand_peel": piece.rotation.y=PI*.76
	for minute in [720,1120,1200,1330]:
		m.day.clock.minute=minute
		for i in 12: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://sample_yard%d.jpg"%minute,.93)
