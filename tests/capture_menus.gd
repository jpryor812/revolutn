extends SceneTree
## Windowed screenshots of the menus: run without --headless.
## Godot --path . -s res://tests/capture_menus.gd -- --out=/some/folder
const VL = preload("res://scripts/world/village_layout.gd")
var main: Node
var out := "user://menus"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	run.call_deferred()

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame

func shot(id: String) -> void:
	for i in 12: await process_frame
	var img := root.get_texture().get_image()
	img.resize(1280, 800)
	img.save_jpg(out + "/" + id + ".jpg", .9)

func hover(c: Control) -> void:
	var m := InputEventMouseMotion.new()
	m.position = c.get_global_rect().get_center()
	root.push_input(m, true)
	await create_timer(0.3).timeout

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/capture_menus_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	await shot("campaign_title")
	await key(KEY_ENTER)
	await create_timer(.6).timeout
	var town = main.town_world.town
	main.survivor.global_position = VL.at(VL.PLAZA + Vector2(0, 4)) + Vector3.UP * .2
	await create_timer(.4).timeout
	main.story._accept()
	main.story.open_crew()
	await shot("jobs_start")
	main.story.card.close()
	for q in town.plants():
		q.growth = 1.0
		town._restage(q)
		town.put_crate(town.harvest(q.i), VL.STOREHOUSE)
	town.money = 140
	main.company.s.signed=true
	main.company.s.discovered=true
	main.company.s.invited=true
	main.company.s.met=true
	main.company.front.state.orders.clear()
	main.company.ui.show(main.company.front.board)
	await shot("war")
	main.story.card.close()
	main.cables.open()
	await create_timer(.4).timeout
	await shot("cables")
	var stamps: Array = main.story.card._root.find_children("*", "Button", true, false).filter(func(b): return String(b.get_meta("words", "")).begins_with("Accept"))
	if not stamps.is_empty():
		await hover(stamps[0].get_parent().get_parent().get_parent())
		await shot("cables_hover")
		stamps[0].pressed.emit()
	main.cables.page = "board"
	main.story.card.refresh()
	await shot("board")
	main.cables.page = "pier"
	main.story.card.refresh()
	await shot("pier")
	main.cables.page = "catalogue"
	main.story.card.refresh()
	await shot("catalogue")
	main.story.card.close()
	main.story.open_crew()
	await create_timer(.3).timeout
	var tags: Array = main.story.card._root.find_children("*", "Button", true, false).filter(func(b): return "Guard" in b.text)
	if not tags.is_empty(): await hover(tags[0])
	await shot("crew")
	main.story.card.choose("Sales & profit")
	await shot("job_sales")
	main.story.card.choose("Payroll")
	await shot("job_pay")
	main.story.card.choose("Jobs")
	main.story.card.choose("Lupe")
	await shot("job_detail")
	main.story.card.close()
	await key(KEY_TAB)
	await create_timer(1.4).timeout
	await shot("overhead")
	await hover(main.management.desk.buttons["Cables"])
	await create_timer(1.0).timeout
	await shot("overhead_tip")
	main.management.inspect("Books")
	await create_timer(.3).timeout
	await shot("books")
	quit()
