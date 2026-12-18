extends SceneTree
## Windowed pictures of the first village's four requests: the bench, the broken chapel doors,
## the new doorway and back room, the burned lot and the well. Run without --headless.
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
	main.save_path = "/tmp/capture_quests_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	var e := InputEventKey.new(); e.physical_keycode = KEY_ENTER; e.pressed = true
	Input.parse_input_event(e)
	await create_timer(.8).timeout
	var town = main.town_world.town
	var q: Node = main.campaign.quests
	main.story._accept()
	main.day.raided = true
	main.day.first_due = -2.0
	main.story.beats["raid_1"] = true
	main.survivor.global_position = VL.at(VL.PLAZA + Vector2(0, 8))
	await create_timer(.6).timeout
	var p := func(v: Vector2, h: float) -> Vector3: return VL.at(v) + Vector3.UP * h
	main.story.craft("38_revolver")
	main.survivor.global_position = VL.at(town.person("chencho").pos + Vector2(2, 2))
	await create_timer(.6).timeout
	await shot("hud_nudge", p.call(town.person("chencho").pos + Vector2(4, 5), 2.4), p.call(town.person("chencho").pos, 1.2))
	main.story.talk_person("chencho")
	await shot("card_chencho", p.call(town.person("chencho").pos + Vector2(4, 5), 2.4), p.call(town.person("chencho").pos, 1.2), true)
	main.story.card.choose("I'll do it")
	await shot("card_chencho_steps", p.call(town.person("chencho").pos + Vector2(4, 5), 2.4), p.call(town.person("chencho").pos, 1.2), true)
	main.story.card.close()
	paused = false
	q.state().erase("chencho")
	await shot("bench", p.call(VL.FAMILY + Vector2(-2.5, 5.5), 2.2), p.call(Vector2(4.9, 37.2), .8))
	await shot("lot", p.call(VL.LOT + Vector2(10, 8), 7.0), p.call(VL.LOT, 0.5))
	await shot("well_broken", p.call(q.WELL + Vector2(4, 4), 2.6), p.call(q.WELL, .4))
	await shot("chapel_broken", p.call(q.DOOR + Vector2(9, 4), 3.0), p.call(q.DOOR, 1.2))
	q.state()["chencho"] = "done"
	q.state()["remedios"] = "heard"
	main.build_grid.scrapped_world[q.DOORS_ID] = true
	q.broken.set_retired(true)
	await create_timer(.4).timeout
	await shot("chapel_frame", p.call(q.DOOR + Vector2(9, 4), 3.0), p.call(q.DOOR, 1.2))
	q.finish("remedios")
	await create_timer(.4).timeout
	await shot("chapel_fixed", p.call(q.DOOR + Vector2(9, 4), 3.0), p.call(q.DOOR, 1.2))
	await shot("room_outside", p.call(q.ROOM + Vector2(-3, 8), 3.5), p.call(q.ROOM, 1.2))
	q.room.get_child(1).visible = false   # lift the roof off to look in
	await shot("room_inside", p.call(q.ROOM + Vector2(.5, 2.0), 6.0), p.call(q.ROOM, 0.3))
	q.room.get_child(1).visible = true
	q.state()["lupe"] = "heard"
	q.finish("lupe")
	await create_timer(.4).timeout
	await shot("well_fixed", p.call(q.WELL + Vector2(4, 4), 2.6), p.call(q.WELL, .8))
	await shot("overview", p.call(Vector2(-14, 52), 26.0), p.call(Vector2(-16, 32), 0.0))
	quit()
