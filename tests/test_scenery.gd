extends SceneTree
## Exercise scenery against a real world, including a return to an early save.
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	seed(310)
	var main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "user://test_saves/scenery_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 8: await physics_frame
	main._enter_settlement()
	var land = main.world.terrain
	var company = main.company
	var game = company.competition
	var early = company.save_state()
	var obstacles := hash(land.obstacles)
	company.s.invited = true
	game.launch()
	var current = company.save_state()
	var rect = land.ground_material.get_shader_parameter("council_rect")
	check(rect.z == land.REGION.size.x,"Ground paint covers the playable island")
	var mask = land.ground_material.get_shader_parameter("council_mask").get_image()
	var count := 0
	for k in range(3,3+game.VILLAGES.size()):
		if k==5: continue # San Plátano already has a handmade square.
		var center: Vector2 = game.place(k)
		var pixel := Vector2i((center-land.REGION.position).floor())
		if mask.get_pixelv(pixel).r>.9 and land.jungle._in_yard(center):
			count += 1
	check(count==game.VILLAGES.size()-1,"Every generated village has a paved clearing")
	var cottages = game.huts.map(func(body):return body.global_transform)
	var home = main.town_world
	home.town.buy_plot()
	home._draw_plants()
	var expected = home.town.plots.filter(func(q): return q.planted or home.town.available(q.i))
	check(home._mound_set[0][0].multimesh.visible_instance_count==expected.size(),"One bed for each planted or open plot")
	company.restore(early)
	check(land.ground_material.get_shader_parameter("council_rect")==Vector4.ZERO,"No empty plazas on an early save")
	company.restore(current)
	check(land.ground_material.get_shader_parameter("council_rect")==rect,"Village paths return with the campaign")
	check(cottages==game.huts.map(func(body):return body.global_transform),"Cottage colliders keep their positions")
	check(obstacles==hash(land.obstacles),"Scenery leaves the obstacle list intact")
	quit(1 if failures else 0)
