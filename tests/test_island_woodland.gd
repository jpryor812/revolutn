extends SceneTree
## The same physical stand is shared by all five rotated parcel grids.
## Save checks must run inside the project's disposable test harness.
var g
var errors=0

func _initialize():
	run.call_deferred()

func check(ok,what):
	if not ok:
		print("FAIL ",what)
		errors+=1

func scene():
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.set_process(false)

func run():
	scene()
	g.start()
	var land=g.land
	var island=g.island
	var woods=island.woodland
	var tile=Vector2i(16,5)
	for f in g.firms:
		check(island.get_node("EdgePlants/SurveyStakes"+str(f.id)).multimesh.instance_count==30,"Survey markers with an open pier")
		check(woods.cells[f.id].has(tile) and woods.cells[f.id].has(Vector2i(-1,5)),"Wood on both sides, port %d"%f.id)
		for id in woods.trees:
			var p=woods.trees[id].at
			var c=land.cell(f.id,p)
			check(not land.owned(f,c),"No trees on the starter lot")
			for side in [-1,1]:
				var neighbor=land.center(posmod(f.id+side,5))
				check(Geometry3D.get_closest_point_to_segment(p,land.center(f.id),neighbor).distance_to(p)>=7.,"Clear view between lots")
				check(Geometry3D.get_closest_point_to_segment(p,land.dock(f.id),neighbor).distance_to(p)>=3.5,"Clear view from dock")
	var home=g.firms[0]
	g.survivor.position=land.at(0,tile)
	check(island.wood_yield(home,land.parcel(tile))==8,"Expansion preview quotes timber in this parcel")
	check(not island.chop() and not home.wood,"Cannot cut unclaimed timber")
	check(land.buy_land(home,tile),"Buy woodland")
	await process_frame
	await process_frame
	check(island.get_node("EdgePlants/SurveyStakes0").multimesh.instance_count==34,"Survey markers move to the new edge")
	var cash=home.cash
	check("Tree" in land.problem(home,"well",tile) and not land.build(home,"well",tile) and home.cash==cash,"A deed alone does not clear a tree")
	check("Chop tree" in g.combat.prompt(),"Visible harvest prompt")
	var key=InputEventKey.new()
	key.pressed=true
	key.physical_keycode=KEY_E
	check(g.route_input(key) and home.wood==woods.WOOD,"E fells the tree and collects wood")
	check(not island.chop() and home.wood==woods.WOOD,"No double collection")
	check(island.wood_yield(home,land.parcel(tile))==4,"Timber estimate follows clearing")
	check(land.build(home,"well",tile),"Freed tile is buildable")
	woods.animate(.8)
	var tree_id=woods.cells[0][tile]
	var falling_tree=woods.trees[tree_id]
	check(woods._pose(falling_tree,woods.falling[tree_id]).origin.y<falling_tree.at.y,"Felled tree drops below the ground")
	woods.animate(.3)
	check(woods.falling.is_empty(),"Finished felling")
	for f in g.firms.slice(1):
		check(land.buy_land(f,tile),"Neighbor buys a grove")
		var before=f.cash
		f.cash=0
		check(not land.build(f,"dirt",tile) and not f.wood,"No clearing on failed transactions")
		f.cash=before
		g.survivor.position=land.at(f.id,tile)
		check(not island.chop(),"No cutting your neighbor's trees")
		check(land.build(f,"dirt",tile) and f.wood==woods.WOOD,"Rival clears when building")
		g.economy.assign(f,f.workers[0],"logger")
	var worker=home.workers[0]
	g.economy.assign(home,worker,"logger")
	worker.down=g.now+1.
	island.log_trees(woods.MINUTES)
	check(home.wood==woods.WOOD,"Knocked out loggers rest")
	worker.down=g.now
	for step in 450: g.crew.tick(.15)
	var logger=g.crew.actor(0,worker.id)
	check(logger.position.distance_to(island.logger_target(home))<1.6,"Logger walks to the tree being cut")
	island.log_trees(woods.MINUTES-.5)
	check(home.wood==woods.WOOD and island.logger_target(home)!=null,"Unfinished logging work")
	var disposable=ProjectSettings.get_setting("application/config/name").begins_with("BananaTest-")
	if disposable:
		check(g.save_game(),"Save cut and standing trees")
		g.free()
		scene()
		check(g.restore(),"Resume woodland")
		home=g.firms[0]
		island=g.island
		woods=island.woodland
		check(woods.trees[woods.cells[0][tile]].cut and not island.wood_problem(home,tile),"Saved clearing persists")
	island.log_trees(.5)
	island.log_trees(woods.MINUTES*10.)
	woods.animate(1.1)
	for f in g.firms:
		check(f.wood==2*woods.WOOD and island.logger_target(f)==null,"Finite stock at port %d"%f.id)
	var count=0
	for stand in woods.stands.values():
		count+=stand.batch.visible_instance_count
		for n in stand.ids.size():
			var tree=woods.trees[stand.ids[n]]
			check(not tree.cut and tree.slot==n and tree.pose.is_equal_approx(woods._pose(tree,0.)),"Standing trees retain their original transforms and slots")
	check(count==woods.trees.size()-10,"Exactly ten trees felled")
	home.erase("cleared_trees")
	island.refresh_woodland()
	check(woods.trees[woods.cells[0][tile]].cut and home.wood==2*woods.WOOD,"Older saves do not grow trees inside buildings or issue free wood")
	print("WOODLAND FAILURES ",errors)
	quit(int(errors>0))
