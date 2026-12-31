extends SceneTree
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var main: Node
var m: CanvasLayer

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func shot(id: String) -> void:
	if DisplayServer.get_name()=="headless": return
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(960,600)
	img.save_jpg("/tmp/banana-"+id+".jpg",.88)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/test_management_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	m = main.management
	for i in 10: await physics_frame
	await shot("title")
	await key(KEY_ENTER)
	await create_timer(.45).timeout
	await shot("pier")
	await key(KEY_ESCAPE)
	check(paused and main.story.card.is_open, "Esc opens pause menu")
	main.story.card.close()
	await process_frame
	var at: Vector3 = main.survivor.global_position
	await key(KEY_TAB)
	await create_timer(1.2).timeout
	check(m.active and not paused and m.camera.current and not m.player.active,"Tab opens live overview")
	check(m.chart.known(at) and not m.chart.known(VL.at(VL.ELDER)),"Only pier explored")
	await shot("port")
	m.center = VL.at(VL.ELDER)
	await create_timer(.2).timeout
	check(not m.chart.known(m.center),"Panning does not reveal land")
	await key(KEY_TAB)
	await create_timer(.9).timeout
	check(not paused and m.player.active and m.player.global_position.distance_to(at)<.5,"Player stays at pier")
	m.player.global_position = VL.at(VL.PLAZA+Vector2(0,4))+Vector3.UP*.2
	await create_timer(.5).timeout
	await shot("plaza")
	main.story._accept()
	var tree: Dictionary = m.town.plants()[0]
	tree.growth = 1.0
	m.town._restage(tree)
	m.town.set_facilities({"warehouse":1})
	m.town.put_crate(m.town.harvest(tree.i),VL.STOREHOUSE)
	m.town.earmark()
	await key(KEY_TAB)
	await create_timer(1.1).timeout
	await shot("overview")
	m.panel.open("Hiring")   # hiring lives in the journal now (no separate J page)
	await process_frame
	check(m.panel.visible and m.panel.page=="Hiring","Crew available")
	await key(KEY_0)
	check(Engine.time_scale==.5 and not paused,"Half speed")
	await key(KEY_SPACE)
	check(paused,"Pause in journal")
	await key(KEY_SPACE)
	check(Engine.time_scale==.5 and not paused,"Resume half speed")
	await key(KEY_SPACE)
	await process_frame
	main.story._set_job("lupe","miner")
	main.story.card.close()
	check(paused and m.town.hired().size()==12 and m.town.person("lupe").job=="miner","Crew assignment respects pause")
	await process_frame
	var plot:int=m.town.next_free_plot()
	m.inspect("Field",plot)
	await process_frame
	check(m.panel.visible and click_panel(m.panel,"Plant here") and m.town.plots[plot].planted,"Plant from map")
	main.story.card.close()
	await process_frame
	m.inspect("Books")
	await shot("books")
	main.story.card.close()
	m.set_speed(4)
	var before: float = main.day.clock.minute
	await create_timer(1.5).timeout
	check(main.day.clock.minute > before and not paused,"Run clock in management")
	main.day.bugle.emit(6)
	check(Engine.time_scale == 1. and m.speed==1,"Alert resets speed")
	await key(KEY_SPACE)
	check(paused,"Space pauses")
	m.focus_at(VL.at(VL.FIELD.get_center()))
	m.distance = 81
	await create_timer(.4).timeout
	await shot("field")
	await key(KEY_B)
	check(m.building,"Build mode")
	m.build.select(0)
	await key(KEY_DOWN)   # down moves to the Homes row: cottage, then bed
	await key(KEY_RIGHT)
	check(m.build.current_def().id=="bed","Arrows select bed in management")
	await key(KEY_M)
	check(m.build.current_def().id=="bed__wood","Material switch")
	for i in 3: await key(KEY_M)
	for i in m.build.pieces.size():
		if m.build.pieces[i].id == "barricade": m.desk.choose(i-m.build.selected)
	m.town.stock.add("wood",60)
	m.town.stock.add("scrap_metal",1) # Charter founders bring no metal. One barricade needs one piece.
	var count: int = main.build_grid.all_pieces().size()
	var xp_before=main.campaign.community.progress().xp
	for i in 12:
		var pt: Vector2 = m.camera.unproject_position(VL.at(Vector2(-2,-3+i*2)))
		for down in [true,false]:
			var click := InputEventMouseButton.new()
			click.position = pt
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			root.push_input(click,true)
		if main.build_grid.all_pieces().size()>count: break
	check(main.build_grid.all_pieces().size()>count,"Place construction while paused")
	await create_timer(.3).timeout
	check(main.campaign.community.progress().xp==xp_before+3,"Construction grants 3 XP")
	await shot("build")
	check(m.desk.tools.get_global_rect().position.y>0 and m.desk.tools.get_global_rect().end.y<m.desk.size.y,"Toolbar visible")
	m.set_build(false)
	main.save_settlement()
	check(FileAccess.file_exists(main.save_path),"Save written")
	m.chart.restore([])
	main.load_settlement()
	check(m.chart.known(at) and m.chart.known(VL.at(VL.PLAZA)) and not m.chart.known(Vector3(260,0,150)),"Exploration persists")
	m.leave()
	await create_timer(1.).timeout
	check(m.player.active and not paused and m.player.player_camera.current,"Return to play")
	m.town.crafted["38_revolver"] = true
	main.day.clock.hold_at = INF
	main.day.first_due = -2
	main.day.start_at(17.99)
	await key(KEY_TAB)
	await create_timer(.85).timeout
	m.set_speed(4)
	await create_timer(2.4).timeout
	main.day.clock.advance(1439.-main.day.clock.minute)
	check(not main.story.card.is_open and main.day.paid and m.town.wages_due()==0,"Payday runs without interruption")
	main.day.clock.advance(1441-main.day.clock.minute)
	await process_frame
	check(m.active and not main.story.card.is_open and m.town.day==2 and main.day.clock.day==2,"Midnight preserves management")
	await key(KEY_2)
	check(m.active and m.speed == 2 and not paused,"2x from keyboard")
	await key(KEY_TAB)
	await create_timer(1.).timeout
	check(not paused and Engine.time_scale == 1. and not m.active,"Return while running resets speed")
	var save: String = main.save_path
	main.queue_free()
	await process_frame
	await process_frame
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = save
	root.add_child(main)
	current_scene = main
	for i in 8: await physics_frame
	for b in main.interface.find_children("*","Button",true,false):
		if b.text == "RESUME SAVED GAME":
			b.pressed.emit()
			break
	for i in 8: await physics_frame
	check(main.exploring and main.town_world.town.plot_owned and main.town_world.town.day == 1 and main.management.chart.known(at),"Resume from title restores the saved company")
	print("MANAGEMENT FAILURES ",failures)
	quit(failures)

func click_panel(panel, words:String) -> bool:
	for b in panel.find_children("*","Button",true,false):
		if b.text.strip_edges().begins_with(words) and not b.disabled:
			b.pressed.emit()
			return true
	return false
