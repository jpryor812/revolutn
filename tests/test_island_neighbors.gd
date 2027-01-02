extends SceneTree
## Use the real founder, purchases, camera controls and crew with a fixed clock.
var g
var failures=0

func _initialize():
	seed(713)
	run.call_deferred()

func check(ok,what):
	print("PASS " if ok else "FAIL ",what)
	if not ok: failures+=1

func tap(code):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		root.push_input(e,true)

func click(at,button):
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=button
		e.pressed=down
		root.push_input(e,true)

func until_minute(minute):
	while g.turns.preview<minute-360.-.0001:
		g._process(minf(.1,(minute-360.-g.turns.preview)/1.5))

func shot(file):
	if DisplayServer.get_name()=="headless" or "--shots" not in OS.get_cmdline_user_args(): return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://"+file+".png")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.start()
	g.set_process(false)
	for i in 5: await physics_frame
	var start=g.survivor.position
	var workers={}
	for i in [1,4]:
		workers[i]=g.crew.actor(i,0).position
	tap(KEY_RIGHT)
	check(g.watched_port==1 and g.panorama.current,"Right follows Imperial Fruit")
	until_minute(375.)
	await shot("landing-right")
	for i in [1,4]:
		var cottage=g.builder.sites["%d/1"%i]
		check(g.crew.actor(i,0).position.distance_to(workers[i])>6.,"Founder %d leaves dock"%i)
		check(cottage.has_node("Scaffold") and cottage.site.key=="cottage" and g.firms[i].cash<2500,"Paid construction at port %d"%i)
	var shell=g.firms[1].buildings.front()
	var raised=shell.parts
	g.open_page("Night")
	g._process(1.)
	check(g.now==0. and is_equal_approx(g.turns.preview,15.) and shell.parts==raised,"Pause holds construction")
	g.desk.close()
	tap(KEY_RIGHT)
	until_minute(400.)
	check(shell.parts>raised and not (shell.parts&16),"Rival walls appear before the roof")
	for i in [1,4]:
		if i==4: tap(KEY_LEFT)
		var founder=g.crew.crews[Vector2i(i,0)]
		check(g.watched_port==i and g.panorama.is_position_in_frustum(founder.node.position),"Port %d founder in frame"%i)
		check(founder.hammer and founder.hammer.mesh.is_visible_in_tree() and founder.build.key=="cottage","Founder %d works at the cottage"%i)
		await shot("works-%d"%i)
		var pos=g.panorama.unproject_position(founder.node.position)
		for step in 5: click(pos,MOUSE_BUTTON_WHEEL_UP)
		check(g.watch_zoom==3. and g.panorama.is_position_in_frustum(founder.node.position),"Port %d zoom tracks cursor"%i)
		await shot("close-%d"%i)
		for step in 5: click(pos,MOUSE_BUTTON_WHEEL_DOWN)
		check(g.watch_zoom==1. and g.watch_center.is_zero_approx(),"Zoom restores framing")
		click(g.panorama.unproject_position(founder.node.position+Vector3.UP*1.7),MOUSE_BUTTON_LEFT)
		check(g.watch_worker==0 and g.watch_zoom==3.,"Follow founder %d"%i)
		await shot("founder-%d"%i)
		click(Vector2(24,90),MOUSE_BUTTON_LEFT)
		check(g.watch_worker==-1 and g.watch_zoom==1.,"Click away to see the whole port")
	tap(KEY_SPACE)
	check(g.overlook and g.watched_port==-1,"Space returns to map")
	var spot=g.panorama.unproject_position(g.land.center(2))
	click(g.hud.port_label(2,spot).get_center(),MOUSE_BUTTON_LEFT)
	check(g.watched_port==2,"Map label selects port")
	tap(KEY_4)
	check(g.watched_port==3,"Number selects another port")
	var third=g.builder.sites["3/1"]
	g.survivor.position=third.position+Vector3.RIGHT*8.
	g.builder.tick(0.)
	check(third.has_node("Scaffold") and third.site.parts==shell.parts and third.find_children("*","CollisionShape3D",true,false).size()>1,"Nearby construction has visible walls and real obstacles")
	g.survivor.position=start
	tap(KEY_5)
	var walker=g.crew.actor(4,0)
	click(g.panorama.unproject_position(walker.position+Vector3.UP*1.7),MOUSE_BUTTON_LEFT)
	var before=g.panorama.position
	until_minute(433.)
	check(g.watch_worker==0 and before.distance_to(g.panorama.position)>2. and g.panorama.is_position_in_frustum(walker.position),"Camera follows the founder leaving the finished cottage")
	tap(KEY_5)
	until_minute(550.)
	check(g.builder.works.is_empty() and not g.builder.sites["1/1"].has_node("Scaffold"),"Completed sites shed their frames")
	check(g.firms[1].buildings.size()>10 and g.firms[4].buildings.size()>10 and g.firms[0].buildings.is_empty(),"Both neighbors keep building independently")
	await shot("orchard-left")
	tap(KEY_TAB)
	check(g.survivor.player_camera.current and not g.overlook and g.survivor.position.is_equal_approx(start),"Return to the same player position")
	tap(KEY_LEFT)
	check(g.watched_port==4,"Left follows Crown & Cane")
	g.combat.raid(0)
	g._process(.05)
	check(not g.overlook and g.survivor.player_camera.current and g.survivor.can_process(),"Home raid hands control back")
	tap(KEY_RIGHT)
	check(not g.overlook,"Stay in control under attack")
	print("NEIGHBOR FAILURES ",failures)
	quit(failures)
