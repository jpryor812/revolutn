extends SceneTree
## Run from a disposable copy with a graphical display. Only the project copy
## receives images. Exercise the actual title, cameras, purchases and menus.
var g
func _initialize():
	seed(31)
	run.call_deferred()
func shot(id):
	for i in 8: await process_frame
	if id in ["arrival","growing","watch"] and "--profile" in OS.get_cmdline_user_args():
		var start=Time.get_ticks_usec()
		for i in 90: await process_frame
		print("PROFILE ",id," ms/frame ",(Time.get_ticks_usec()-start)/90000.," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," objects ",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://"+id+".png")
	print("Captured ",id)
func run():
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	await shot("title")
	if "--title-only" in OS.get_cmdline_user_args():
		quit()
		return
	g.title.launch()
	await shot("arrival")
	g.next_step()
	await shot("builder")
	g.builder.close()
	var f=g.firms[0]
	for item in [["cottage",2,7],["well",2,5],["coop",2,10],["warehouse",6,9],["tower",4,3],["hand_peel",6,4],["park",10,10],["generator",13,10],["radio_post",12,10]]:
		var built=g.land.build(f,item[0],Vector2i(item[1],item[2]))
		if item[0]=="cottage":
			for bit in g.land.HOUSE_PARTS: g.land.add_piece(f,built,bit)
	for z in range(12,16): g.land.build(f,"road",Vector2i(7,z))
	for i in 16:
		g.land.plant(f,g.land.build(f,"dirt",Vector2i(10+i%4,5+i/4)))
	g.economy.buy_cart(f)
	g.market.sign(f,f.offers[0])
	g.advance(300.)
	g.survivor.position=Vector3(18,14.2,77)
	g.survivor.orbit.rotation=Vector3(-.08,-.94,0)
	await shot("rival")
	g.survivor.position=Vector3(-3,14.2,112)
	g.survivor.orbit.rotation=Vector3(-.14,0,0)
	await shot("orchard")
	g.survey(true)
	await shot("island")
	g.survey(false)
	g.advance(78.)
	g.survivor.position=Vector3(12,14.2,109)
	g.survivor.orbit.rotation=Vector3(-.17,.51,0)
	await shot("growing")
	g.builder.open("Defense","tower")
	await shot("tower")
	g.builder.close()
	g.hud.boards=[true,true,true]
	g.hud.refresh()
	await shot("boards")
	g.hud.boards=[false,false,false]
	for panel in ["Staff","Ledger","Contracts","Research","Scouts","Companies","Fleet","Help"]:
		g.open_page(panel)
		await shot(panel)
		g.desk.close()
		g.set_modal(false)
	g.advance(1352.-g.minute)
	g.survivor.position=Vector3(-2,14.2,87)
	g.survivor.orbit.rotation=Vector3(-.14,0,0)
	if not g.combat.remaining(0):g.combat.raid(0)
	for k in 260: await physics_frame
	for attacker in g.combat.waves.get(0,{}).get("soldiers",[]):
		if is_instance_valid(attacker) and attacker.is_alive():
			var delta=attacker.position-g.survivor.position
			g.survivor.orbit.rotation.y=atan2(-delta.x,-delta.z)
			break
	await shot("watch")
	quit()
