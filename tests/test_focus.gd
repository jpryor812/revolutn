extends SceneTree
## Slow motion and marked shots (scripts/combat/focus.gd), and how alien squads split up:
## rushers close in, supporters keep shooting from cover.
## Run: Godot --headless --path . -s res://tests/test_focus.gd

const PlayerScript = preload("res://scripts/player.gd")
const DirectorScript = preload("res://scripts/combat/combat_director.gd")
var failures := 0
var arena: Node3D
var p: CharacterBody3D

func check(what: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = pos
	arena.add_child(body)
	return body

## Points the camera at a world position (it sits over the shoulder, so a few passes).
func _aim(at: Vector3) -> void:
	for i in 30:
		p.focus._turn_to(at, 1.0)
		await physics_frame

func _bone(alien: Node, i: int, up := 0.0) -> Vector3:
	return alien.rig.sk.to_global(alien.rig.pose[i] * Vector3(0, up, 0))

## Aliens that stand still, to aim at.
func _dummies(d: Node, spots: Array) -> Array:
	var made: Array = []
	for at in spots:
		var a: Node = d.spawn_squad("assault", 1, at, at, 0.0)[0]
		a.set_physics_process(false)
		made.append(a)
	return made

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	p = CharacterBody3D.new()
	p.set_script(PlayerScript)
	p.use_device_input = false
	p.position = Vector3(0, 0.05, 12)
	arena.add_child(p)
	var d: Node3D = DirectorScript.new()
	arena.add_child(d)
	await _frames(20)
	var f: Node = p.focus

	# --- Starting, draining, stopping ---------------------------------------------
	check("starts with a full bar at normal speed", f.energy == 100.0 and not f.active and Engine.time_scale == 1.0)
	p.intent.focus = true
	await _frames(2)
	check("Q slows the world", f.active and is_equal_approx(Engine.time_scale, f.SLOW))
	await _frames(60)
	check("a real second of it costs about 14 (%.1f left)" % f.energy, absf(f.energy - 86.0) < 1.5)
	p.intent.focus = true
	await _frames(2)
	check("Q again goes back to normal", not f.active and Engine.time_scale == 1.0)
	var low: float = f.energy
	await _frames(60)
	check("the bar refills slowly", f.energy > low + 2.0 and f.energy < low + 3.0)
	f.energy = 10.0
	check("too little focus won't start", not f.start())
	f.energy = 20.0
	f.start()
	await _frames(100)
	check("running out ends it", not f.active and Engine.time_scale == 1.0)

	# --- Marking body parts -------------------------------------------------------
	f.energy = 100.0
	var two := _dummies(d, [Vector3(-2, 0.02, 0), Vector3(2.5, 0.02, -4)])
	await _frames(3)
	f.start()
	await _aim(_bone(two[0], 2, 0.1))
	p.intent.mark = true
	await _frames(1)
	check("a mark on the head", f.marks.size() == 1 and f.marks[0].alien == two[0] and f.marks[0].head)
	await _aim(_bone(two[0], 4))
	p.intent.mark = true
	await _frames(1)
	check("one on the leg", f.marks.size() == 2 and not f.marks[1].head and f.marks[1].bone in [3, 4])
	await _aim(_bone(two[1], 2, 0.1))
	p.intent.mark = true
	await _frames(1)
	p.intent.mark = true
	await _frames(1)
	check("two on another alien's head", f.marks.size() == 4 and f.marks[3].alien == two[1])
	await _aim(Vector3(0, 8, -40))
	p.intent.mark = true
	await _frames(1)
	check("nothing to mark in the sky", f.marks.size() == 4)
	var was: Vector3 = f.mark_point(f.marks[0])
	two[0].global_position.x += 1.0
	check("marks follow the alien as it moves", is_equal_approx(f.mark_point(f.marks[0]).x, was.x + 1.0))
	for i in 5:
		f.marks.append(f.marks[0])
	check("no more marks than loaded rounds", not f.add_mark())
	f.marks.resize(4)

	# --- Firing them ----------------------------------------------------------------
	var mag: int = p.mag
	p.intent.fire = true
	await _frames(2)
	check("the fire button starts the shots", f.firing)
	p.intent.fire = false
	var taken := 0
	while f.active and taken < 240:
		taken += 1
		await physics_frame
	check("all done in under 2.5 real seconds (%.1f)" % (taken / 60.0), taken < 150 and not f.active)
	check("four rounds gone", p.mag == mag - 4)
	check("head + leg on the first: 60 of its 75 health", is_equal_approx(two[0].health.health, 15.0))
	check("two in the head kills the second", not two[1].is_alive())
	check("the kill gives some focus back, and speed is normal", Engine.time_scale == 1.0)
	check("the trigger works again after", p.mag == mag - 4 and not f.firing)

	# --- Walls still stop bullets, and dead aliens drop their marks -------------------
	p.mag = 6
	f.energy = 100.0
	await _frames(5)
	f.start()
	await _aim(_bone(two[0], 1))
	p.intent.mark = true
	await _frames(1)
	check("marked again", f.marks.size() == 1)
	var wall := _box(Vector3(two[0].global_position.x * 0.5, 1.5, 6), Vector3(6, 3, 0.3))
	await _frames(3)
	p.intent.fire = true
	await _frames(2)
	p.intent.fire = false
	for i in 120:
		await physics_frame
	check("a wall in the way takes the shot", p.mag == 5 and is_equal_approx(two[0].health.health, 15.0))
	wall.queue_free()
	await _frames(3)
	f.start()
	await _aim(_bone(two[0], 1))
	p.intent.mark = true
	await _frames(1)
	two[0].health.apply(1000)
	await _frames(2)
	check("a dead alien's marks go", f.marks.is_empty() and f.active)
	p.take_damage(1000, Vector3.ZERO, Vector3.ZERO, {"head": false})
	check("dying ends slow motion", not f.active and Engine.time_scale == 1.0)
	p.respawn()

	# --- Hip fire scatters, aiming down sights doesn't ----------------------------------
	for a in d.alive.duplicate():
		d.despawn(a)
	var hud: Node = load("res://scripts/ui/game_hud.gd").new()
	root.add_child(hud)
	p.global_position = Vector3(0, 0.05, 12)
	var target := _box(Vector3(0, 10, -3), Vector3(60, 60, 0.2))  # 15 m away
	p.orbit.rotation = Vector3.ZERO
	await _frames(60)
	var spread := {}
	for aimed in [false, true]:
		p.intent.aim = aimed
		await _frames(60)
		hud.set_spread(p.current_spread(), p.aiming)
		check("%s center dot %s" % ["aiming: the" if aimed else "from the hip: no", "shows" if aimed else ""], hud.reticle.dot == aimed)
		var widest := 0.0
		var total := 0.0
		for i in 60:
			p.mag = 6
			p.bloom = 0.0
			p._shake = 0.0
			p.orbit.rotation = Vector3.ZERO
			p._recoil = 0.0
			await physics_frame
			var cam: Transform3D = p.player_camera.get_camera_transform()
			var hit: Dictionary = p.fire()
			var off := rad_to_deg((-cam.basis.z).angle_to(hit.position - cam.origin))
			widest = maxf(widest, off)
			total += off
		spread[aimed] = widest
		print("  %s: average %.2f, widest %.2f degrees off" % ["aimed" if aimed else "hip", total / 60.0, widest])
	check("aimed shots go exactly where the dot is", spread[true] < 0.06)
	check("hip shots stray, but stay inside the crosshair", spread[false] > 1.0 and spread[false] < 2.6)
	p.intent.aim = false
	await _frames(20)
	var still: float = p.shot_spread()
	p.intent.move = Vector2(1, 0)
	await _frames(20)
	check("running makes it worse", p.shot_spread() > still * 1.3)
	p.intent.move = Vector2.ZERO
	target.queue_free()
	hud.queue_free()
	await _frames(20)

	# --- Squads -----------------------------------------------------------------------
	p.global_position = Vector3(0, 0.05, 20.2)
	for at in [Vector3(-8, 0.6, -2), Vector3(-3, 0.6, -4), Vector3(3, 0.6, -1), Vector3(8, 0.6, -4)]:
		_box(at, Vector3(2.4, 1.2, 0.5))
	_box(Vector3(0, 0.6, 19), Vector3(3, 1.2, 0.5))
	seed(7)
	var squad: Array = d.spawn_squad("assault", 6, Vector3(0, 0.1, -9), Vector3(0, 0, 20), 6.0, 40)
	var support := squad.filter(func(a): return a.role == "support")
	var rush := squad.filter(func(a): return a.role == "rush")
	check("half rush, half support", support.size() == 3 and rush.size() == 3)
	check("rushers take both sides", rush.any(func(a): return a._strafe_sign > 0) and rush.any(func(a): return a._strafe_sign < 0))
	var down := 0
	var covered := 0
	var nearest := INF
	var blind := 0
	for i in 60 * 16:
		p.health.health = 100.0
		p.intent.crouch_hold = i % 180 < 90  # you use cover too
		await physics_frame
		for a in support:
			covered += 1 if a.cover else 0
			down += 1 if a.crouching else 0
			blind += 1 if a.cover and a._burst_left > 0 and p.crouching else 0
		for a in rush:
			nearest = minf(nearest, a.global_position.distance_to(p.global_position))
	check("supporters use cover (%d%% of the time)" % (100 * covered / (3 * 960)), covered > 3 * 960 * 0.3)
	check("but are rarely down behind it (%d%%)" % (100 * down / (3 * 960)), down < 3 * 960 * 0.3)
	var shots := 0
	for a in support:
		shots += a.shots_fired
	check("they keep shooting (%d each in 16 s), also while you're ducked" % (shots / 3), shots > 3 * 11 and blind > 0)
	check("rushers get close (%.1f m)" % nearest, nearest < 9.0)
	for a in rush:
		a.health.apply(1000)
	await _frames(3)
	check("when the rushers die, one supporter charges", d.alive.filter(func(a): return a.role == "rush").size() == 1)
	for a in d.alive.duplicate():
		a.health.apply(1000)

	print("FOCUS TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
