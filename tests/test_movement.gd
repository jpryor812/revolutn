extends SceneTree
## Player controller (docs/movement-spec.md): jog, sprint and stamina, jump height,
## jump buffer, crouch, slide, mantle, firing and reloading. Drives the player through
## its `intent` dictionary in a small test arena, not the real map.
## Run: Godot --headless --path . -s res://tests/test_movement.gd

const PlayerScript = preload("res://scripts/player.gd")
var failures := 0
var p: CharacterBody3D
var arena: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _box(pos: Vector3, size: Vector3, script: GDScript = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	if script:
		body.set_script(script)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	arena.add_child(body)
	return body

func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func _reset(at: Vector3 = Vector3(0, 0.05, 0)) -> void:
	for k in p.intent:
		p.intent[k] = Vector2.ZERO if k == "move" else false
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.orbit.rotation = Vector3.ZERO
	p.stamina = p.STAMINA_MAX
	p.stamina_locked = false
	p.crouch_toggled = false
	p.sliding = false
	if p.crouching:
		p._set_crouched(false)
	await _frames(4)

func _speed() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()

func _run() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))                   # floor
	_box(Vector3(40, 0.6, -6), Vector3(6, 1.2, 4))                    # 1.2 m ledge, north side at z = -4 .. -8
	var target_script := GDScript.new()
	target_script.source_code = "extends StaticBody3D\nvar damage := 0.0\nfunc take_damage(amount: float, _p: Vector3, _n: Vector3, _i: Dictionary = {}) -> void:\n\tdamage += amount\n"
	target_script.reload()
	var target := _box(Vector3(-60, 3, -20), Vector3(12, 6, 1), target_script)
	p = CharacterBody3D.new()
	p.set_script(PlayerScript)
	p.use_device_input = false
	root.add_child(p)
	await _reset()

	# Jog and sprint.
	p.intent.move = Vector2(0, -1)
	await _frames(45)
	_check("jog speed is about 5.2 m/s (got %.2f)" % _speed(), absf(_speed() - p.JOG_SPEED) < 0.15)
	p.intent.sprint = true
	await _frames(45)
	_check("sprint speed is about 7.4 m/s (got %.2f)" % _speed(), absf(_speed() - p.SPRINT_SPEED) < 0.15)
	_check("sprinting drains stamina", p.stamina < p.STAMINA_MAX - 5.0)
	p.stamina = 0.5
	await _frames(10)
	_check("running out of stamina drops you to a jog", p.stamina_locked and absf(_speed() - p.JOG_SPEED) < 0.3)
	p.intent.sprint = false
	p.intent.move = Vector2.ZERO
	await _frames(int(60 * (p.STAMINA_REGEN_DELAY + 0.2)) + int(60 * p.STAMINA_RESUME / p.STAMINA_REGEN) + 5)
	_check("stamina refills and unlocks sprint", not p.stamina_locked and p.stamina >= p.STAMINA_RESUME)
	p.intent.move = Vector2(1, 0)
	p.intent.sprint = true
	await _frames(30)
	_check("no sprinting sideways", not p.sprinting)

	# Stopping is quick.
	await _reset()
	p.intent.move = Vector2(0, -1)
	p.intent.sprint = true
	await _frames(40)
	p.intent.move = Vector2.ZERO
	p.intent.sprint = false
	await _frames(14)
	_check("stops from a sprint in about 0.2 s", _speed() < 0.5)

	# Jump height and jump buffer.
	await _reset()
	var ground_y := p.global_position.y
	p.intent.jump = true
	await _frames(1)
	p.intent.jump = false
	var apex := ground_y
	for i in range(60):
		await physics_frame
		apex = maxf(apex, p.global_position.y)
	var rise := apex - ground_y
	_check("jump rises about 1.3 m (got %.2f)" % rise, rise > 1.15 and rise < 1.4)
	await _reset()
	p.intent.jump = true
	await _frames(1)
	p.intent.jump = false
	var landed_jump := false
	for i in range(90):
		await physics_frame
		if p.velocity.y < -3.0 and p.global_position.y - ground_y < 0.35:
			p.intent.jump = true  # pressed just before touching down
			await _frames(1)
			p.intent.jump = false
			for j in range(8):
				await physics_frame
				if p.velocity.y > 4.0:
					landed_jump = true
			break
	_check("a jump pressed just before landing still happens (buffer)", landed_jump)

	# Crouch and slide.
	await _reset()
	p.intent.crouch_hold = true
	await _frames(3)
	_check("crouch shrinks the capsule to 1.2 m", p.crouching and is_equal_approx(p.capsule.height, p.CROUCH_HEIGHT))
	p.intent.move = Vector2(0, -1)
	await _frames(30)
	_check("crouch speed is about 2.6 m/s", absf(_speed() - p.CROUCH_SPEED) < 0.15)
	p.intent.crouch_hold = false
	await _frames(3)
	_check("releasing crouch stands you up", not p.crouching)
	await _reset()
	p.intent.move = Vector2(0, -1)
	p.intent.sprint = true
	await _frames(45)
	p.intent.crouch_hold = true
	await _frames(2)
	_check("crouching while sprinting slides at 9.2+ m/s (got %.2f)" % _speed(), p.sliding and _speed() >= p.SLIDE_BOOST - 0.3)
	var slide_frames := 0
	while p.sliding and slide_frames < 300:
		await physics_frame
		slide_frames += 1
	_check("a slide on flat ground ends after about 1 s (%d frames)" % slide_frames, slide_frames > 40 and slide_frames < 110)

	# Mantle onto the 1.2 m ledge.
	await _reset(Vector3(40, 0.05, 0.5))
	p.intent.move = Vector2(0, -1)
	await _frames(20)
	p.intent.jump = true
	p.intent.jump_held = true
	await _frames(1)
	p.intent.jump = false
	var mantled := false
	for i in range(60):
		await physics_frame
		mantled = mantled or p.mantling
	await _frames(20)
	_check("jumping into a 1.2 m ledge mantles you on top (y=%.2f)" % p.global_position.y, mantled and p.global_position.y > 1.1)
	p.intent.jump_held = false

	# Aim, fire, reload.
	await _reset(Vector3(-60, 0.05, 0))
	p.intent.aim = true
	await _frames(40)
	_check("aiming zooms the camera in", p.aiming and p.player_camera.fov < p.CAM_FOV - 10.0 and p.spring.spring_length < 2.2)
	_check("aiming still and settled gives a perfect first shot", p.current_spread() == 0.0)
	var start_mag: int = p.mag
	p.fire()
	_check("a shot hits the target and deals damage", target.damage > 0.0)
	_check("firing uses a round", p.mag == start_mag - 1)
	_check("shooting adds bloom", p.current_spread() > 0.0)
	var spare: int = p.reserve
	p.start_reload()
	await _frames(int(60 * float(p.weapon.reload)) + 5)
	_check("reload refills the magazine from spare rounds", p.mag == int(p.weapon.magazine) and p.reserve == spare - 1)
	p.intent.aim = false
	p.intent.move = Vector2(0, -1)
	await _frames(20)
	_check("hip fire while moving spreads wider than aiming", p.current_spread() > p.ADS_SPREAD * 2.0)

	print("MOVEMENT TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _check(label: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1
