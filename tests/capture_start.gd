extends SceneTree
## Windowed pictures of the first morning: the small field, the smashed chapel doors and
## Captain Hale's "come back later". Run without --headless.
const VL = preload("res://scripts/world/village_layout.gd")
var main: Node
var out := "user://quests"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	run.call_deferred()

func shot(id: String, from: Vector3, at: Vector3, keep_card := false) -> void:
	var cam: Camera3D = main.survivor.player_camera
	for i in 8:
		cam.global_position = from
		cam.look_at(at)
		if main.story.card.is_open and not keep_card: main.story.card.close()
		if not keep_card: paused = false
		await process_frame
	var img := root.get_texture().get_image()
	img.resize(1280, 800)
	img.save_jpg(out + "/" + id + ".jpg", .88)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/capture_start_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	var e := InputEventKey.new(); e.physical_keycode = KEY_ENTER; e.pressed = true
	Input.parse_input_event(e)
	await create_timer(.8).timeout
	var town = main.town_world.town
	var p := func(v: Vector2, h: float) -> Vector3: return main.town_world._on_ground(v) + Vector3.UP * h
	await shot("captain_early", p.call(main.town_world.CAPTAIN + Vector2(4, 4), 2.2), p.call(main.town_world.CAPTAIN, 1.2))
	main.story.open_dock()
	await shot("captain_later", p.call(main.town_world.CAPTAIN + Vector2(4, 4), 2.2), p.call(main.town_world.CAPTAIN, 1.2), true)
	main.story.card.close()
	main.story._accept()
	await create_timer(.5).timeout
	await shot("field", p.call(Vector2(14, 30), 8.0), p.call(Vector2(14, 14), 0.0))
	await shot("field_high", p.call(Vector2(14, 36), 24.0), p.call(Vector2(14, 10), 0.0))
	await shot("chapel_doors", p.call(Vector2(-14, 42), 2.6), p.call(Vector2(-20.3, 37), 1.3))
	await shot("countdown", p.call(Vector2(0, 30), 3.0), p.call(Vector2(0, 40), 1.0))
	quit(0)
