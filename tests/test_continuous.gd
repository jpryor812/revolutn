extends SceneTree
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var main: Node

func _initialize() -> void:
	run.call_deferred()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)
	await physics_frame

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+label)
	if not ok: failures += 1

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/continuous_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main._enter_settlement()
	var w: Node = main.town_world
	var t: RefCounted = w.town
	var b: Node = main.build_mode
	var g: Node = main.build_grid
	var p: Node = main.survivor
	var clock: Node = main.day.clock
	p.use_device_input = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	t.stock.add("wood",100)
	t.stock.add("stone",100)
	main.story._accept()
	await key(KEY_B)
	await key(KEY_9)
	await key(KEY_RIGHT)
	check(b.enabled and b.current_def().id=="bed","9 then right selects bed")
	if DisplayServer.get_name()!="headless":
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(960,600)
		img.save_jpg("/tmp/banana-bed.jpg",.9)
	for i in 4:
		check(b.current_def().bed and b.current_def().cost.cloth==2,"Bed cloth "+str(i))
		await key(KEY_M)
	b.select(7)
	var pt := Vector3(-11,6,-43)
	b._compute_target({"position":pt,"normal":Vector3.UP},null,Vector3.FORWARD)
	check(b.target.reason=="","Floor allowed "+str(b.target))
	var slot: Vector3i = b.target.key
	b.place()
	await physics_frame
	var floor_piece: Node = g.slabs.get(slot)
	if floor_piece==null:
		quit(1)
		return
	b.set_enabled(false)
	p.global_position = pt+Vector3(0,.1,2.2)
	p.orbit.rotation.y = 0
	p.intent.move = Vector2(0,-1)
	for i in 90:
		await physics_frame
		if p.global_position.z<=pt.z: break
	p.intent.move = Vector2.ZERO
	check(p.global_position.z<=pt.z and absf(p.global_position.y-6)<.1,"Walk across floor "+str(p.global_position))
	p.global_position = pt+Vector3(0,.1,3)
	await physics_frame
	b.set_enabled(true)
	b.select(9)
	var cloth: int = t.stock.count("cloth")
	b._compute_target({"position":pt+Vector3.UP*.035,"normal":Vector3.UP},floor_piece,Vector3.FORWARD)
	check(b.target.reason=="","Bed on floor "+str(b.target.reason))
	b.place()
	check(g.furniture.has(slot) and t.stock.count("cloth")==cloth-2,"Bed placed with cloth")
	pt.x+=4
	b.select(11)
	b._compute_target({"position":pt,"normal":Vector3.UP},null,Vector3.FORWARD)
	check(b.target.reason=="","Staircase allowed "+str(b.target.reason))
	var foot: Vector3i = b.target.key
	var landing: Vector3i = foot+Vector3i(0,-2,1)
	b.place()
	check(g.has_support("cell",landing),"Upper landing supported")
	b.select(7)
	for i in 3: b.change_material()
	b._compute_target({"position":pt,"normal":Vector3.UP},g.furniture[foot],Vector3.FORWARD)
	check(b.target.key==landing and b.target.reason=="","Floor snaps to upper landing")
	b.place()
	b.set_enabled(false)
	for offset in [0.0,-.5,.5]:
		p.velocity = Vector3.ZERO
		p.orbit.rotation.y = 0
		p.global_position = pt+Vector3(offset,.1,1.7)
		p.intent.move = Vector2(0,-1)
		for i in 145:
			await physics_frame
			if p.global_position.z<=pt.z-3.6: break
		p.intent.move = Vector2.ZERO
		check(p.global_position.y>8.9 and p.global_position.z<pt.z-3.5,"Walk up stairs "+str(p.global_position))
	for item in main.world_objects.values():
		if item.visible and main.interactions.is_wreck(item):
			for i in 10: await process_frame
			var start := Time.get_ticks_usec()
			main.interactions.scrap(item)
			var us := Time.get_ticks_usec()-start
			var last := start
			var longest := 0
			for i in 12:
				await process_frame
				var now := Time.get_ticks_usec()
				longest = maxi(longest,now-last)
				last = now
			check(longest < 500000,"Longest frame after scrap %d µs"%longest)
			check(g.scrapped_world.has(item.world_id) and us<100000,"Scrap in %d µs"%us)
			break
	t.person("nico").arrives=1
	t.hire("nico","logger")
	main.day.raided=true
	main.story.beats["raid_1"]=true
	clock.advance(1320-clock.minute)
	for i in 3: await physics_frame
	p.global_position = Vector3(-11,6.1,-41)
	t.civic.awake = 970
	p.velocity = Vector3.ZERO
	for i in 2: await process_frame
	print("Sleep state ",p.global_position," tired ",p.tired," dead ",p.dead," clock ",clock.label()," reason ",main.story.sleep_problem())
	check(main.story.sleep_problem()=="" and p.tired,"Rest available near bed")
	var before: int = t.stock.count("wood")
	await key(KEY_Z)
	check(main.story.card.choose("Sleep for eight hours"),"Optional sleep")
	check(not p.tired and clock.day==2 and t.day==2 and absf(clock.minute-360)<1,"Sleep through midnight")
	check(t.stock.count("wood")==before+20,"Two lumber deliveries during sleep")
	main.story.sleep_now()
	check(main.day.warned and not main.day.raided and not w.raid.active,"Bugle wakes player before raid")
	main.save_settlement()
	main.load_settlement()
	check(g.slabs.has(landing) and g.slabs[landing].def.id=="wood_floor__stone" and g.furniture.has(slot),"Building, materials and bed persist")
	await create_timer(1.5).timeout
	print("CONTINUOUS FAILURES ",failures)
	quit(failures)
