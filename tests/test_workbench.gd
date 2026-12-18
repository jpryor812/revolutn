extends SceneTree
## The workbench screen and guns for citizens, driven with real key presses.
## Godot --headless --path . -s res://tests/test_workbench.gd      (add -- --out=/folder, windowed, for pictures)
const VL = preload("res://scripts/world/village_layout.gd")
var failures := 0
var out := ""
var main: Node

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok: failures += 1

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e)
		await process_frame

func shot(id: String) -> void:
	if out == "": return
	for i in 14: await process_frame
	var img := root.get_texture().get_image()
	img.resize(1280, 800, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(out + "/" + id + ".jpg", 0.9)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/test_workbench_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main._enter_settlement()
	var stock: Node = root.get_node("Inventory")
	var t: RefCounted = main.town_world.town
	var p: Node = main.survivor
	var story: Node = main.story
	var bench: Control = story.bench
	p.use_device_input = false
	p.global_position = VL.at(VL.WORKBENCH) + Vector3.UP * 0.3
	main.day.clock.minute = 600.0
	for i in 30: await physics_frame
	var camera := root.get_camera_3d()

	print("The first revolver")
	story.open_workbench()
	check(story.card.is_open and paused and root.get_camera_3d() != camera, "the bench pauses the game and has its own view")
	check(not main.hud.visible and not p.visual.visible, "the usual screen and your body step aside")
	await create_timer(0.35).timeout
	await key(KEY_E)
	check(not t.crafted.has("38_revolver") and "matriarch" in bench.note, "nothing to make before the kit")
	await key(KEY_ESCAPE)
	check(not story.card.is_open and not paused and root.get_camera_3d() == camera and main.hud.visible and p.visual.visible, "Esc puts everything back")
	story._accept()
	if story.card.is_open: story.card.close()
	story.open_workbench()
	await key(KEY_E)
	check(not t.crafted.has("38_revolver"), "the press that opens the bench doesn't craft")
	await create_timer(0.35).timeout
	await shot("kit")
	await key(KEY_E)
	check(t.crafted.has("38_revolver") and p.has_weapon("38_revolver") and not story.card.is_open and root.get_camera_3d() == camera, "E makes yours from Remedios's kit")

	print("Spares")
	stock.add("wood", 30)
	stock.add("scrap_metal", 12)
	var wood: int = stock.count("wood")
	var metal: int = stock.count("scrap_metal")
	story.open_workbench()
	await create_timer(0.35).timeout
	await shot("revolver")
	await key(KEY_E)
	check(t.spares("38_revolver") == 1 and stock.count("wood") == wood - 2 and stock.count("scrap_metal") == metal - 5, "a spare costs 2 wood and 5 metal")
	await shot("crafted")
	await key(KEY_DOWN)
	check(bench.GUNS[bench.gun].id == "hunting_rifle", "down picks the Repeater")
	await key(KEY_E)
	check(t.spares("hunting_rifle") == 0 and "Captain Hale" in bench.note, "the first Repeater has to be bought")
	await key(KEY_DOWN)
	await shot("locked")
	await key(KEY_G)
	check(bench.mode == "guns", "a gun with no drawing can't be given")
	await key(KEY_ESCAPE)
	t.money = 400
	story.buy_repeater()
	check(t.crafted.has("hunting_rifle"), "bought from Hale")
	stock.add("scrap_metal", 30)
	story.open_workbench()
	check(bench.GUNS[bench.gun].id == "hunting_rifle", "it opens on the gun in your hands")
	check(story.card.choose("Craft one") and t.spares("hunting_rifle") == 1, "the mouse works too")

	print("Handing them out")
	for id in ["lupe", "beto", "chencho", "tomas"]: t.hire(id, "guard" if id != "tomas" else "farmer")
	check(t.gun_of(t.person("lupe")) == "38_revolver", "Lupe brings her own")
	check(t.person("chencho").gun == "hunting_rifle" and t.spares("hunting_rifle") == 0, "a new guard takes the best spare")
	check(t.unarmed_guards().is_empty() and t.guns_owned() == 2 + 1 + 3, "every gun counts (%d)" % t.guns_owned())
	await create_timer(0.35).timeout
	await key(KEY_UP)
	await key(KEY_G)
	check(bench.mode == "give", "G asks who")
	check(story.card.choose("Tom"), "pick Tomás")
	await shot("give")
	await key(KEY_E)
	check(t.person("tomas").gun == "38_revolver" and t.spares("38_revolver") == 0, "he has it")
	await key(KEY_E)
	check(t.person("tomas").gun == "" and t.spares("38_revolver") == 1, "and hands it back")
	check(story.card.choose("Chencho"), "pick Don Chencho")
	await key(KEY_E)
	check(t.person("chencho").gun == "38_revolver" and t.spares("hunting_rifle") == 1 and t.guns_owned() == 6, "a swap puts the old one back on the shelf")
	await key(KEY_ESCAPE)
	check(story.card.is_open and bench.mode == "guns", "Esc goes back one step first")
	t.civic.watch = 2
	await key(KEY_X)
	await key(KEY_E)
	check(int(t.civic.gear) == 1 and int(t.civic.watch) == 1, "a watch comes apart into a gear")
	await shot("loot")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(not story.card.is_open, "closed")

	print("Empty hands")
	t.give_gun("chencho", "")
	t.give_gun("lupe", "")
	var body: Node3D = main.town_world.bodies["chencho"]
	check(t.unarmed_guards().size() == 2, "two guards without")
	for i in 20: await physics_frame
	check(body._gun == "", "they hold nothing")
	var Stats := load("res://scripts/core/settlement_stats.gd")
	check(Stats.guard_points(t) == t.level(t.person("beto"), "guard"), "and add nothing to defense")
	t.dismiss("beto")
	check(t.spares("38_revolver") == 3 and t.person("beto").gun == "", "leaving the company leaves the gun")
	t.give_gun("chencho", "hunting_rifle")
	for i in 5: await physics_frame
	check(body._gun == "hunting_rifle" and body._fit().straight > 25.0, "the Repeater is in hand")

	print("Saving")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(kept)
	main.town_world.sync()
	check(t.person("chencho").gun == "hunting_rifle" and t.spares("38_revolver") == 3 and t.person("lupe").gun == "" and t.guns_owned() == 2 + 3 + 1, "guns survive a save")
	for row in kept.people: row.erase("gun")
	t.load_state(kept)
	main.town_world.sync()
	check(t.person("chencho").gun == "38_revolver", "guards in older saves keep a revolver")
	check(t.add_resident("New Face", Vector2.ZERO).gun == "", "newcomers arrive without")
	t.people.pop_back()   # the game gives newcomers a body; this one has none
	main.town_world.sync()

	print("Taken prisoner")
	var front: Node = main.company.front
	t._add_spare("hunting_rifle", 1)
	t.give_gun("chencho", "hunting_rifle")
	var shelf: int = t.spares("hunting_rifle")
	var chencho: Dictionary = t.person("chencho")
	front.status("port", chencho, "carried")
	check(chencho.gun == "hunting_rifle", "carried off, but not gone yet: still theirs")
	front.hold("port", chencho)
	check(chencho.gun == "" and t.spares("hunting_rifle") == shelf + 1, "once taken, the gun stays behind (one, not two)")
	check(front.state.held.chencho.gun == "hunting_rifle", "and the news can say which")
	story.card.close()

	print("The harbor")
	t.money = 3000
	for i in 5: t.trade.buy_boat()
	check(t.trade.boats() == 4 and main.town_world._fleet.size() == 3, "three more ships lie at anchor")
	if out != "":
		main.day.clock.minute = 1380.0
		for i in 40: await physics_frame
		story.open_workbench()
		await shot("night")
		story.card.close()
	print("Built benches")
	story.open_workbench(p.global_position + Vector3(2, 0, 0))
	check(root.get_camera_3d() != camera, "a bench you built works too")
	await shot("built")
	story.card.close()
	check(root.get_camera_3d() == camera, "and gives the view back")
	DirAccess.remove_absolute(main.save_path)
	print("FAILED %d" % failures if failures else "PASS")
	quit(failures)
