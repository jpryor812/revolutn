extends SceneTree

func _initialize():
	start.call_deferred()

func start():
	var main=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/harbor_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	main.story._accept()
	var t=main.company.home
	t.civic.shipping=true
	t.civic.first_signed=true
	t.money=2000
	main.management.enter()
	await create_timer(1.).timeout
	var panel=main.management.panel
	panel.open("Shipping")
	await process_frame
	var icons=panel.body.find_children("*","Control",true,false).filter(func(x):return x.get_script()==preload("res://scripts/ui/boat_icon.gd"))
	assert(icons.size()==4)
	assert(t.trade.fleet()==["schooner"] and t.civic.free_starter and t.trade.resale(0)==0)
	assert(get_nodes_in_group("hale_launch").size()==1)
	var ship=main.town_world.ship
	assert(abs(ship.mesh.get_aabb().size.z-22)<.5)
	assert(ship.mesh.surface_get_material(0).vertex_color_use_as_albedo)
	var colors=ship.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var teal=false
	var gold=false
	for color in colors:
		if color.g>.15 and color.b>.15 and color.r<.03: teal=true
		if color.r>.9 and color.g>.4 and color.b<.1: gold=true
	assert(teal and gold)
	print("PASS Free starter schooner with teal and gold paint")
	for text in ["Buy $150","Retire free starter","Buy $75","Buy $150","Buy another $75","Buy $150","Buy $150"]:
		var options=panel.body.find_children("*","Button",true,false).filter(func(x):return x.text==text and not x.disabled)
		assert(options.size()>0,text)
		options[0].pressed.emit()
		await process_frame
	assert(t.trade.boats()==6 and main.town_world._fleet.size()==5)
	assert(abs(ship.mesh.get_aabb().size.z-24)<.5)
	assert(t.money==1250)
	print("PASS Four fleet icons, buy and retire, six moorings, both model lengths, Hale launch")
	quit()
