extends SceneTree
## Health math, the Assault alien and waves (docs/alien-combat-spec.md), in a small arena.
## Run: Godot --headless --path . -s res://tests/test_combat.gd

const PlayerScript = preload("res://scripts/player.gd")
const HealthScript = preload("res://scripts/combat/health.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const AlienScript = preload("res://scripts/combat/alien.gd")
var failures := 0
var arena: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	arena.add_child(body)
	return body

var _seed := 0

func _alien(pos: Vector3, goal: Vector3) -> CharacterBody3D:
	var a := CharacterBody3D.new()
	a.set_script(AlienScript)
	a.setup("assault", goal)
	_seed += 1
	a.rng_seed = 1900 + _seed  # same rolls every run
	a.position = pos
	arena.add_child(a)
	return a

func _run() -> void:
	# --- Health math -------------------------------------------------------------
	var h := HealthScript.new()
	root.add_child(h)
	h.configure(CombatData.human("default"))
	h.apply(9)
	_check("default human: 9 damage takes 9 of 100 health", is_equal_approx(h.health, 91.0))
	h.apply(9, {"head": true})
	_check("default human: headshots do double", is_equal_approx(h.health, 73.0))
	h.configure(CombatData.human("rare_armor"))
	h.apply(9)
	_check("rare armor: 30% protection, soaked by armor first", is_equal_approx(h.armor, 100.0 - 6.3) and is_equal_approx(h.health, 100.0))
	h.configure(CombatData.human("rare_armor"))
	h.apply(150, {"kind": "explosion"})
	_check("rare armor survives a 150 blast with 95 health", is_equal_approx(h.health, 95.0) and h.armor == 0.0)
	_check("rare armor is worth its 30% on top", absf(h.effective() - 95.0 / 0.7) < 0.01)
	h.configure(CombatData.human("default"))
	h.apply(150, {"kind": "explosion"})
	_check("a 150 blast kills a default human", h.dead)
	h.configure(CombatData.human("default"))
	h.heal(50)
	_check("no healing past max health", h.health == 100.0)
	_check("hit chance interpolates (Assault at 20 m is 52.5%)", is_equal_approx(CombatData.chance_at(CombatData.alien("assault").hit_chance, 20.0), 0.525))
	h.queue_free()

	# --- Arena -------------------------------------------------------------------
	arena = Node3D.new()
	root.add_child(arena)
	_box(Vector3(0, -0.5, 0), Vector3(600, 1, 600))
	var grid: Node3D = load("res://scripts/build/build_grid.gd").new()
	arena.add_child(grid)
	var build_mode: Node3D = load("res://scripts/build/build_mode.gd").new()
	arena.add_child(build_mode)
	var p := CharacterBody3D.new()
	p.set_script(PlayerScript)
	p.use_device_input = false
	p.position = Vector3(0, 0.05, 30)
	arena.add_child(p)
	build_mode.setup(grid, p, null)
	await _frames(4)

	# --- Killing an Assault alien ---------------------------------------------------
	var a := _alien(Vector3(200, 0.1, 0), Vector3(200, 0, 0))
	await _frames(3)
	for i in range(3):
		a.take_damage(20, a.aim_point(), Vector3.ZERO, {"source": p})
	_check("3 revolver body shots don't kill an Assault alien", a.is_alive())
	a.take_damage(20, a.aim_point(), Vector3.ZERO, {"source": p})
	_check("the 4th one does", not a.is_alive())
	var b := _alien(Vector3(210, 0.1, 0), Vector3(210, 0, 0))
	await _frames(3)
	for i in range(2):
		b.take_damage(20, b.head_point(), Vector3.ZERO, {"source": p})
	_check("2 revolver headshots kill an Assault alien", not b.is_alive())

	# --- An alien fights a player in the open ------------------------------------------
	# The stationary player is behind this patrol. Test both the blind side
	# and the transition to armed aiming when the patrol turns around.
	var c := _alien(Vector3(0, 0.1, 0), Vector3(0, 0, -100))
	await _frames(24)
	_check("stationary player behind a marching patrol stays hidden", c.target == null and c.shots_fired == 0)
	c._look=Vector3.BACK
	c.goal=Vector3(0,0,100)
	await _frames(int(60 * 8))
	_check("the alien sees the player and engages", c.state == "engage" and c.target == p)
	_check("the attacker raises his weapon to aim", c.rig.reach>.9)
	_check("it fires bursts and hurts the player (health %d)" % int(p.health.health), c.shots_fired >= 12 and p.health.health < 100.0)
	_check("it keeps to its preferred range (%.1f m)" % c.global_position.distance_to(p.global_position), c.global_position.distance_to(p.global_position) > 15.0)
	c.health.apply(1000)
	await _frames(2)

	# --- Cover: a wall between them takes the bullets ---------------------------------
	p.respawn()
	p.global_position = Vector3(0, 0.05, 30)
	var wall: Node = build_mode.spawn_by_id("wood_wall", "edge", Vector4i(-1, 13, 0, 0), 0)  # z = 26, x -2..2
	var shooter := _alien(Vector3(0, 0.1, 6), Vector3(0, 0, 6))
	await _frames(3)
	var before: float = p.health.health
	for i in range(10):
		shooter.fire_at(p.aim_point(), p)
	_check("a wall in the way soaks the shots (wall %d/200)" % int(wall.health), wall.health < 200.0 and p.health.health == before)
	_check("walls take half damage from Assault rifles", fmod(200.0 - wall.health, 6.75 * 0.5) < 0.01)
	shooter.health.apply(1000)
	await _frames(2)

	# --- Walking into walls: shoots through them -----------------------------------
	p.global_position = Vector3(300, 0.05, 300)  # far away and out of sight
	var keys := [Vector4i(-2, -5, 0, 0), Vector4i(-1, -5, 0, 0), Vector4i(0, -5, 0, 0), Vector4i(1, -5, 0, 0)]
	var row: Array = []
	for k in keys:
		row.append(build_mode.spawn_by_id("wood_wall", "edge", k, 0))
	var breacher := _alien(Vector3(1, 0.1, -4), Vector3(1, 0, -40))
	var breached := false
	for i in range(60 * 40):
		await physics_frame
		if row.any(func(w): return not is_instance_valid(w) or w.is_queued_for_deletion()):
			breached = true
			break
	_check("an alien blocked by walls shoots its way through", breached and grid.edges.size() < keys.size() + 1)
	var through := false
	for i in range(60 * 10):
		await physics_frame
		if breacher.global_position.z < -12.0:
			through = true
			break
	_check("then keeps marching on the settlement", through)
	breacher.health.apply(1000)

	# --- Player death, respawn, fall damage --------------------------------------
	p.global_position = Vector3(-200, 0.05, -200)
	await _frames(3)
	p.take_damage(250, Vector3.ZERO, Vector3.ZERO, {"head": false})
	_check("enough damage kills the player", p.dead and not p.is_in_group("humans"))
	p.respawn()
	await _frames(2)
	_check("respawn restores a full-health survivor", not p.dead and p.health.health == 100.0 and p.is_in_group("humans"))
	p.global_position = Vector3(-200, 12.0, -200)
	p.velocity = Vector3.ZERO
	await _frames(120)
	var lost: float = 100.0 - p.health.health
	var fall:=CombatData.fall()
	var expected:float=(p.last_landing_speed - float(fall.safe_speed))*float(fall.per_mps)
	_check("a 12 m fall uses the landing speed and damage curve (%.2f damage)" % lost, is_equal_approx(lost,expected) and lost>0. and lost<100.)
	p.respawn()
	p.global_position = Vector3(-200, 0.05, -200)
	await _frames(3)
	p.intent.jump = true
	await _frames(1)
	p.intent.jump = false
	await _frames(90)
	_check("a normal jump doesn't hurt", p.health.health == 100.0)

	# --- Waves end only when every alien is dead --------------------------------------
	var director: Node3D = load("res://scripts/combat/combat_director.gd").new()
	arena.add_child(director)
	var cleared := [false]
	director.wave_cleared.connect(func(): cleared[0] = true)
	var sent: int = director.start_wave(1, Vector3(-150, 0, 150), Vector3(-150, 0, 100))
	_check("Night 1 sends 15 Assault aliens from the Hordes tab", sent == 15 and director.alive.size() == 15)
	await _frames(3)
	var squad: Array = director.alive.duplicate()
	for i in range(14):
		squad[i].health.apply(1000)
	await _frames(2)
	_check("the wave isn't over while one alien lives", not cleared[0] and director.wave_active)
	squad[14].health.apply(1000)
	await _frames(2)
	_check("the wave ends when the last alien dies", cleared[0] and not director.wave_active)

	print("COMBAT TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _check(label: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1
