extends SceneTree
## Windowed picture of a generator wired to a radio tower and a banana peeler.
## Godot --path . --resolution 1440x900 -s res://tests/capture_power.gd -- --out=DIR
var out := "user://power"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	start.call_deferred()

func start() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.save_path = "/tmp/banana_power_%d.json" % OS.get_process_id()
	root.add_child(main)
	current_scene = main
	for i in 10: await physics_frame
	main._enter_settlement()
	await create_timer(.5).timeout
	var p: Node3D = main.survivor
	var cell: Vector2i = main.build_grid.cell_of(p.global_position + p.global_basis.z * -9.0)
	main.build_mode.spawn_by_id("generator", "furniture", Vector3i(cell.x, cell.y, 0))
	main.build_mode.spawn_by_id("radio_post", "furniture", Vector3i(cell.x - 3, cell.y - 2, 0))
	main.build_mode.spawn_by_id("peeler", "furniture", Vector3i(cell.x + 3, cell.y - 1, 0))
	main.campaign.community.scan()
	await create_timer(1.0).timeout
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out + "/generator_wires.jpg", .86)
	quit(0)
