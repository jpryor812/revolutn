extends SceneTree
## Controller support: a simulated PlayStation pad drives movement, sprint toggle, jump,
## aiming, firing and stick look with aim assist.
## Run: Godot --headless --path . -s res://tests/test_gamepad.gd

const PlayerScript = preload("res://scripts/player.gd")
const AlienScript = preload("res://scripts/combat/alien.gd")
const Pad = preload("res://scripts/core/gamepad.gd")
var failures := 0
var p: CharacterBody3D

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func _axis(axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)

func _button(button: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)

func _tap(button: int) -> void:
	_button(button, true)
	await _frames(2)
	_button(button, false)
	await _frames(2)

func _speed() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()

func _run() -> void:
	Pad.forced_device = 0
	await _frames(2)
	_check("a controller is detected", Pad.device() == 0)
	_axis(JOY_AXIS_LEFT_X, 0.08)
	_axis(JOY_AXIS_LEFT_Y, -0.1)
	_check("small stick drift is ignored (dead zone)", Pad.left(0) == Vector2.ZERO)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)

	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	shape.shape = box
	floor.add_child(shape)
	floor.position.y = -0.5
	root.add_child(floor)
	p = CharacterBody3D.new()
	p.set_script(PlayerScript)
	p.position = Vector3(0, 0.05, 0)
	root.add_child(p)
	p.active = true  # without set_active, so headless mouse capture doesn't matter
	await _frames(4)

	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(40)
	_check("left stick forward jogs (%.2f m/s)" % _speed(), absf(_speed() - p.JOG_SPEED) < 0.2)
	await _tap(Pad.L3)
	await _frames(40)
	_check("L3 toggles sprint (%.2f m/s)" % _speed(), p.sprinting and absf(_speed() - p.SPRINT_SPEED) < 0.2)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(20)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(30)
	_check("letting go of the stick ends the sprint toggle", not p.sprinting)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(20)

	var y0 := p.global_position.y
	_button(Pad.CROSS, true)
	await _frames(12)
	_check("Cross jumps", p.global_position.y - y0 > 0.5)
	_button(Pad.CROSS, false)
	await _frames(70)

	_axis(Pad.L2, 1.0)
	await _frames(30)
	_check("L2 aims down sights", p.aiming)
	var mag: int = p.mag
	_axis(Pad.R2, 1.0)
	await _frames(3)
	_axis(Pad.R2, 0.0)
	await _frames(3)
	_check("R2 fires", p.mag == mag - 1)
	_axis(Pad.L2, 0.0)
	await _frames(20)

	var yaw: float = p.orbit.rotation.y
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(30)
	var turned_first := absf(p.orbit.rotation.y - yaw)
	yaw = p.orbit.rotation.y
	await _frames(30)
	var turned_second := absf(p.orbit.rotation.y - yaw)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_check("right stick turns the camera", turned_first > 0.5)
	_check("holding full tilt speeds the turn up (%.2f then %.2f rad)" % [turned_first, turned_second], turned_second > turned_first * 1.3)
	await _frames(5)

	# Aim assist: an alien right under the crosshair slows the stick down.
	p.orbit.rotation = Vector3.ZERO
	await _frames(3)
	var cam: Transform3D = p.player_camera.global_transform
	var alien := CharacterBody3D.new()
	alien.set_script(AlienScript)
	alien.setup("assault", Vector3.ZERO)
	var ahead: Vector3 = cam.origin - cam.basis.z * 25.0
	alien.position = Vector3(ahead.x, 0.05, ahead.z)
	root.add_child(alien)
	await _frames(2)
	p.orbit.rotation.x = 0.0
	var to: Vector3 = alien.aim_point() - p.player_camera.global_position
	p.orbit.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())  # look straight at its chest
	await _frames(1)
	p.last_input = "pad"
	_check("aim assist slows look while the crosshair is on an alien", p.aim_assist_scale() < 1.0)
	p.last_input = "mouse"
	_check("aim assist never helps the mouse", p.aim_assist_scale() == 1.0)
	p.last_input = "pad"
	p.orbit.rotation.y = 0.6
	await _frames(1)
	_check("no slowdown when the crosshair is off the alien", p.aim_assist_scale() == 1.0)

	print("GAMEPAD TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _check(label: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1
