extends SceneTree
## Windowed look at a rich Day 3 raid: torch men and rocket men. Run without --headless.
const VL = preload("res://scripts/world/village_layout.gd")
var main: Node
var out := "user://raid"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	run.call_deferred()

func shot(id: String) -> void:
	for i in 6: await process_frame
	var img := root.get_texture().get_image()
	img.resize(1280, 800)
	img.save_jpg(out + "/" + id + ".jpg", .9)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/capture_raid_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	var e := InputEventKey.new(); e.physical_keycode = KEY_ENTER; e.pressed = true
	Input.parse_input_event(e)
	await create_timer(.8).timeout
	var town = main.town_world.town
	main.story._accept()
	town.day = 4
	town.civic.first_defense=true
	main.day.raided=true
	town.money = 320
	for i in 10:
		var n: int = town.next_free_plot()
		if n < 0: break
		town.suckers += 1
		town.plant_at(n)
		town.plots[n].growth = 0.8
		town._restage(town.plots[n])
	for i in 6: town._new_crate("store", VL.STOREHOUSE)
	var size: int = town.raid_size()
	print("RAID SIZE ", size, " ", town.raid_kinds(size))
	main.survivor.global_position = VL.at(VL.FIELD.get_center() + Vector2(0, 14)) + Vector3.UP * .3
	await create_timer(.5).timeout
	main.town_world.raid.start(size, true)
	var cam: Camera3D = main.survivor.player_camera
	for k in 16:
		for j in 10:
			await create_timer(0.5).timeout
			if main.story.card.is_open: main.story.card.close()
			paused = false
		var r: Dictionary = main.town_world.raid.report
		print("t=%d burned=%d blasted=%d standing=%d" % [(k + 1) * 5, int(r.get("burned", 0)), int(r.get("blasted", 0)), main.town_world.raid.standing()])
		var torch: Array = main.director.alive.filter(func(a): return is_instance_valid(a) and a.get_meta("raider", "") != "")
		if not torch.is_empty():
			main.survivor.player_camera.global_position = torch[0].global_position + Vector3(4, 3, 6)
			main.survivor.player_camera.look_at(torch[0].global_position + Vector3.UP)
		if DisplayServer.get_name() != "headless": await shot("raid_%02d" % k)
	quit()
