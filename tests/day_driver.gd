extends RefCounted
## Plays the real game the way a person would: walks the player along real paths, faces
## things, uses E, picks choices on cards, aims and throws. Shared by test_day_one.gd and
## test_raid_numbers.gd. With `shots` set (and a window), it takes a picture of each beat.

const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")

var tree: SceneTree
var main: Node3D
var p: CharacterBody3D
var town: RefCounted
var world: Node3D
var card: CanvasLayer
var shots := ""
var teleports := 0
var walked := 0.0
var speed := 8.0                  # game seconds per real second (physics stays at 1/60 s)
var rng := RandomNumberGenerator.new()
var thrown := 0
var landed := 0
var _shot_n := 0
var _quick := false

func start(the_tree: SceneTree, save := "user://saves/test_day_one.json") -> void:
	tree = the_tree
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = save
	tree.root.add_child(main)
	tree.current_scene = main
	for i in 8:
		await tree.physics_frame
	main._enter_settlement()
	p = main.survivor
	p.use_device_input = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	world = main.town_world
	town = world.town
	card = main.story.card
	rng.seed = 1910
	fast(true)

## Runs the game quicker without making its steps any bigger.
func fast(on: bool) -> void:
	var k := speed if on else 1.0
	_quick = on
	Engine.time_scale = k
	Engine.physics_ticks_per_second = int(60 * k)
	Engine.max_physics_steps_per_frame = 64

func stop() -> void:
	speed = 1.0
	fast(true)
	main.queue_free()

func here() -> Vector2:
	return Vector2(p.global_position.x, p.global_position.z) - RL.CENTER

## One physics step; returns how much game time passed. The game's own T (waiting) sets the
## time scale too, and puts it back to 1 when it ends.
func step() -> float:
	if _quick and not main.day.waiting and Engine.time_scale != speed:
		Engine.time_scale = speed
	await tree.physics_frame
	return Engine.time_scale / Engine.physics_ticks_per_second

func wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		left -= await step()

## Waits until `ready` is true, for at most `seconds` of game time.
func until(ready: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if ready.call():
			return true
		left -= await step()
	return ready.call()

func look_at(at: Vector3) -> void:
	var from := p.global_position + Vector3.UP * 1.6
	var to := at - from
	p.orbit.rotation.y = atan2(-to.x, -to.z)
	p.orbit.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.5)

## Walks (really) to a local spot. Counts a teleport if it can't get there.
func go(to: Vector2, close := 1.2, run := true) -> bool:
	var path: PackedVector2Array = world.nav.path(here(), to)
	var length := 0.0
	var from := here()
	for q in path:
		length += from.distance_to(q)
		from = q
	var budget := length / 3.0 + 8.0
	var i := 0
	var last := here()
	while i < path.size() and budget > 0.0:
		var at := here()
		var goal: Vector2 = path[i]
		var last_leg := i == path.size() - 1
		if at.distance_to(goal) < (close if last_leg else 0.7):
			i += 1
			continue
		var d := goal - at
		p.orbit.rotation.y = lerp_angle(p.orbit.rotation.y, atan2(-d.x, -d.y), 0.35)
		p.orbit.rotation.x = -0.1
		p.intent.move = Vector2(0, -1)
		p.intent.sprint = run
		p.intent.jump = budget < length / 3.0 and int(budget * 60.0) % 90 == 0   # a nudge over whatever's in the way
		await tree.physics_frame
		walked += here().distance_to(last)
		last = here()
		budget -= 1.0 / 60.0
		if p.dead:
			break
	p.intent.move = Vector2.ZERO
	p.intent.sprint = false
	p.intent.jump = false
	var ok := here().distance_to(to) < close + 2.2
	if not ok and not p.dead:
		teleports += 1
		print("    (stuck at %s on the way to %s: moved there)" % [here(), to])
		p.global_position = world._on_ground(to) + Vector3.UP * 0.1
		p.velocity = Vector3.ZERO
		await wait(0.2)
	return ok

func face(at: Vector2) -> void:
	var w := VL.at(at)
	look_at(Vector3(w.x, p.global_position.y + 1.2, w.z))
	await wait(0.1)

## Uses whatever E offers here if its words contain `words`.
func use(words: String) -> bool:
	for i in 30:
		await tree.process_frame
		var t: Dictionary = main.interactions.best()
		if not t.is_empty() and words.to_lower() in String(t.text).to_lower():
			main.interactions.target = t
			return main.interactions.use()
	print("    (wanted '%s', E offers '%s')" % [words, main.interactions.best().get("text", "nothing")])
	return false

func choose(words: String) -> bool:
	for i in 10:
		await tree.process_frame
		if card.is_open and card.choose(words):
			await tree.process_frame
			return true
	print("    (no choice '%s' on '%s')" % [words, card.spec.get("title", "no card")])
	return false

## Presses a small button on a line of the card: choose_row("Lupe", "Guard").
func choose_row(row: String, button: String) -> bool:
	for i in 10:
		await tree.process_frame
		for b: Button in card._root.find_children("*", "Button", true, false):
			var words: PackedStringArray = String(b.get_meta("words", "")).split(": ")
			if not b.disabled and words.size() == 2 and row in words[0] and words[1].begins_with(button):
				b.pressed.emit()
				await tree.process_frame
				return true
	return false

func picture(name: String, settle := 0.4, middle := 1.0) -> void:
	if shots == "":
		return
	var was := tree.paused
	var quick := _quick
	fast(false)
	for i in int(settle * 60.0) + 3:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	_shot_n += 1
	_small(tree.root.get_texture().get_image(), middle).save_png("%s/%02d_%s.png" % [shots, _shot_n, name])
	print("    picture %02d_%s  (%d fps)" % [_shot_n, name, Engine.get_frames_per_second()])
	assert(was == tree.paused)
	fast(quick)

# ---------------------------------------------------------------- the fight

## Out of bananas: runs to the storehouse, breaks open a crate, runs back to the pass.
var refills := 0
var posing := false               # a picture is being taken: the player holds fire
func restock() -> void:
	await go(VL.STOREHOUSE + Vector2(-1.5, -2.0), 1.0)
	await face(VL.STOREHOUSE)
	if not p.dead and await use("storehouse"):
		await choose("Break open a crate")
		card.close()
	if not p.dead:
		await go(Vector2(0.5, -2.0), 1.5)

## Who is still about, when a raid won't end.
func stragglers() -> void:
	for s in world.raid.soldiers:
		if is_instance_valid(s.who):
			print("    still here: %s %s at %s, state %s, leaving %s, errand %d" % [s.phase, s.want.get("kind", "-"), world.raid._local(s.who), s.who.state, s.who.leaving, s.who.errand.size()])

func nearest_soldier(reach := 60.0) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	var cam: Camera3D = p.player_camera
	for a in main.director.alive:
		if not is_instance_valid(a) or not a.is_alive():
			continue
		var d: float = p.global_position.distance_to(a.global_position)
		if d < best_d and p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, a.aim_point(), 1, [p.get_rid()])).is_empty():
			best = a
			best_d = d
	return best

## Throws at soldiers until the raid ends. `skill`: the share of throws aimed true.
func fight(skill: float, seconds := 200.0, spend := 999) -> void:
	var cool := 0.0
	var shots_left := spend
	var left := seconds
	while world.raid.active and left > 0.0:
		if card.is_open and card.spec.get("title","")=="Banana break": card.close()
		left -= 1.0 / 60.0
		cool -= 1.0 / 60.0
		if p.dead or posing:
			p.intent.aim = false
			await tree.physics_frame
			continue
		if p.mag + p.reserve == 0 and town.count("store") > 0 and refills > 0:
			refills -= 1
			p.intent.aim = false
			await restock()
			continue
		var who := nearest_soldier()
		p.intent.aim = who != null
		if who:
			look_at(who.aim_point() + (p.global_position + Vector3.UP * 1.6 - p.player_camera.global_position) * Vector3(0, 1, 0) * 0.0)
			if cool <= 0.0 and not p.reloading() and shots_left > 0:
				cool = rng.randf_range(0.7, 1.2)
				if p.mag <= 0:
					p.start_reload()
				else:
					# Aim the way the camera really sees it, then miss like a person.
					var cam: Vector3 = p.player_camera.global_position
					var to: Vector3 = who.aim_point() - cam
					if rng.randf() > skill:
						to += to.normalized().cross(Vector3.UP) * rng.randf_range(0.6, 1.4) * (1.0 if rng.randf() < 0.5 else -1.0)
					p.orbit.rotation.y = atan2(-to.x, -to.z)
					p.orbit.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.5)
					p._update_camera(0.0)
					var hit: Dictionary = p.fire()
					thrown += 1
					shots_left -= 1
					if not hit.is_empty() and hit.collider.is_in_group("aliens") or (not hit.is_empty() and hit.collider.get("leaving") != null):
						landed += 1
		await tree.physics_frame
	p.intent.aim = false
	if world.raid.active:
		stragglers()

## `middle`: keep only that share of the picture, round the centre (a zoom).
func _small(image: Image, middle: float) -> Image:
	if middle < 1.0:
		var keep := Vector2i(Vector2(image.get_size()) * middle)
		image = image.get_region(Rect2i((image.get_size() - keep) / 2, keep))
	image.resize(960, 600, Image.INTERPOLATE_LANCZOS)
	return image
