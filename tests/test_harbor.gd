extends SceneTree

var errors:=0

func check(ok:bool,title:String):
	print("PASS " if ok else "FAIL ",title)
	if not ok: errors+=1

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
	t.money=500000
	main.management.enter()
	await create_timer(1.).timeout
	var panel=main.management.panel
	panel.open("Shipping")
	await process_frame
	var icons=panel.body.find_children("*","Control",true,false).filter(func(x):return x.get_script()==preload("res://scripts/ui/boat_icon.gd"))
	check(icons.size()==4,"Four hull icons on fleet page")
	check(t.trade.fleet()==["schooner"] and t.civic.free_starter and t.trade.resale(0)==0,"Zero-resale starter")
	check(get_nodes_in_group("hale_launch").size()==1,"Hale launch")
	var ship=main.town_world.ship
	check(abs(ship.mesh.get_aabb().size.z-22)<.5,"Schooner dimensions")
	check(ship.mesh.surface_get_material(0).vertex_color_use_as_albedo,"Schooner palette")
	var colors=ship.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var teal=false
	var gold=false
	for color in colors:
		if color.g>.15 and color.b>.15 and color.r<.03: teal=true
		if color.r>.9 and color.g>.4 and color.b<.1: gold=true
	check(teal and gold,"Starter paint")
	for text in ["Buy $1500","Retire free starter","Buy $350","Buy $25000","Buy $100000","Buy $100000","Buy $100000"]:
		var options=panel.body.find_children("*","Button",true,false).filter(func(x):return x.text==text and not x.disabled)
		check(not options.is_empty(),"Journal control "+text)
		if options.is_empty():
			print(panel.body.find_children("*","Button",true,false).map(func(x):return x.text))
			quit(1)
			return
		options[0].pressed.emit()
		await process_frame
	var world=main.town_world
	world._moor()
	check(t.trade.boats()==6 and world._fleet.size()==5,"All six moorings populated")
	check(abs(ship.mesh.get_aabb().size.z-24)<.5,"Coaster dimensions")
	check(t.money==173150,"Correct debit for all six hulls, zero for starter")
	var boats=[ship]+world._fleet
	var occupied=[]
	for i in boats.size():
		var vessel=boats[i]
		var shape=vessel.get_node_or_null("Solid/CollisionShape3D")
		var kind=t.trade.fleet()[i]
		check(vessel.mesh!=null and shape!=null and shape.shape.size==world.Ships.DIMENSIONS[kind],"%s berth %d collider"%[kind,i+1])
		if shape==null: continue
		var box=shape.global_transform*AABB(-shape.shape.size*.5,shape.shape.size)
		check(not occupied.any(func(other):return other.intersects(box)),"Clear berth %d at %s"%[i+1,vessel.global_position])
		occupied.append(box)
	var dock=boats[-1].global_position
	var stamp=t.trade.now()
	var voyage={"hull":5,"sail":stamp,"arrive":stamp+5760.,"city":"Liverpool","good":1,"contract":-1,"ids":[]}
	t.trade.voyages.append(voyage)
	t.minute+=15.
	world._moor()
	check(boats[-1].visible and boats[-1].global_position.distance_to(dock)>1,"Liner leaves berth")
	t.minute+=16.
	world._moor()
	check(not boats[-1].visible and boats[-1].get_node("Solid").collision_layer==0,"At sea hull leaves no invisible collision")
	t.day+=4
	t.minute-=31.
	world._moor()
	check(boats[-1].visible and boats[-1].global_position.is_equal_approx(dock) and boats[-1].get_node("Solid").collision_layer!=0,"Returning liner has its berth and collision")
	print("SUMMARY Harbor failures ",errors)
	quit(errors)
