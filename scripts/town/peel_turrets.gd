extends Node
## The Peel turret: a swivelling banana gun that somebody has to stand behind.
## Carry crates to it (E) to load it, 120 bananas at most. You work it with E and the left mouse
## button; during a raid a free guard does it by themself. Fifteen hits break it (buildable.gd),
## and it's repaired in build mode (build_mode.gd). Auto turrets are community.gd's.

const VL = preload("res://scripts/world/village_layout.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const CAPACITY := 120
const STAND := 1.65              # how far behind the middle whoever works it stands
const RANGE := 70.0
const GUARD_RANGE := 48.0
const BURST := 8                 # a guard's burst, then a breath
const BREATH := 1.1

var g: Node                      # campaign.gd
var player: Node3D
var gun: Node3D                  # the turret you're working, or null
var _rate := 8.0                 # shots a second: twice the revolver's
var _damage := 20.0
var _cool := 0.0
var _think := 0.0
var _walked_off := false         # the keys you came with have been let go

func setup(campaign: Node) -> void:
	g = campaign
	player = g.player
	var revolver: Dictionary = player.weapon_stats("38_revolver")
	_rate = float(revolver.rate) * 2.0
	_damage = float(revolver.damage)
	process_physics_priority = 5   # after the player has moved

## Turrets have no names, so they're known by where they stand.
static func key(piece: Node3D) -> String:
	return "%d,%d" % [roundi(piece.global_position.x * 2.0), roundi(piece.global_position.z * 2.0)]

func all() -> Array:
	return g.community.structures.get("hand_peel", []).filter(func(n): return is_instance_valid(n) and not n.is_queued_for_deletion())

static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z) - VL.RL.CENTER

## Where to stand to aim it along `dir` (hilltop-local).
static func stand(piece: Node3D, dir: Vector3) -> Vector2:
	return flat(piece.global_position) - Vector2(dir.x, dir.z).normalized() * STAND

static func facing(piece: Node3D) -> Vector3:
	return -piece.head.global_basis.z

# ---------------------------------------------------------------- loading and manning

func interactions(add: Callable) -> void:
	for piece in all():
		var at := flat(piece.global_position)
		if absf(player.global_position.y - piece.global_position.y) > 2.5: continue
		var key := "turret" + str(piece.key)
		if piece.health <= 0.0:
			add.call(key, "Turret broken   •   Press B and aim at it to repair", at, 3.2, 0.0, g.main.build_mode.set_enabled.bind(true))
		elif g.world.carried > 0:
			if piece.rounds + g.town.shots_per_crate() > CAPACITY:
				add.call(key, "Turret full   •   %d of %d bananas" % [piece.rounds, CAPACITY], at, 3.2, 0.0, g.main.hud.toast.bind("No room for a whole crate yet"), -3.0)
			else:
				add.call(key, "Load the turret   •   %d of %d bananas" % [piece.rounds, CAPACITY], at, 3.2, 0.0, load_carried.bind(piece), -3.0)
		elif piece.rounds <= 0:
			add.call(key, "Turret empty   •   Carry a banana crate here", at, 3.2, 0.0, g.main.hud.toast.bind("Pick up a crate at the storehouse and bring it here"))
		else:
			add.call(key, "Use the turret   •   %d of %d bananas" % [piece.rounds, CAPACITY], at, 3.2, 0.0, man.bind(piece), -1.0)

func load_carried(piece: Node3D) -> void:
	var id: int = g.world.carried
	if id <= 0 or piece.health <= 0.0 or piece.rounds + g.town.shots_per_crate() > CAPACITY: return
	if not g.town.load_crate(id, "turret"): return
	g.world.carried = 0
	piece.rounds += g.town.shots_per_crate()
	Sfx.play(piece, "reload", piece.global_position + Vector3.UP, -3.0, 0.05, 40.0)
	g.main.hud.toast("Turret loaded   •   %d of %d bananas" % [piece.rounds, CAPACITY])

func man(piece: Node3D) -> void:
	if piece.health <= 0.0 or player.dead or g.main.company.riding: return
	gun = piece
	player.mounted = true
	player._leave_cover()
	_walked_off = false
	_cool = 0.25
	for p in g.town.people:
		if p.get("turret") == piece: _free(p)

func leave() -> void:
	gun = null
	player.mounted = false

func prompt() -> String:
	return "Leave the turret   •   Click to fire   •   %d of %d bananas" % [gun.rounds, CAPACITY]

func _physics_process(dt: float) -> void:
	if not g.world.live: return
	_think -= dt
	if _think <= 0.0:
		_think = 0.5
		_post_guards()
	if gun == null: return
	if not is_instance_valid(gun) or gun.is_queued_for_deletion() or gun.health <= 0.0 or player.dead or not player.active or player._building():
		leave()
		return
	var move: Vector2 = player.intent.move
	if move.length() < 0.2: _walked_off = true
	elif _walked_off and move.length() > 0.5:
		leave()
		return
	# You swing round behind it as you aim.
	var aim: Vector3 = -player.orbit.global_basis.z
	aim.y = 0.0
	if aim.length() < 0.01: return
	aim = aim.normalized()
	var spot := stand(gun, aim) + VL.RL.CENTER
	var step := Vector3(spot.x - player.global_position.x, 0, spot.y - player.global_position.z).limit_length(9.0 * dt)
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	if not player.test_move(player.global_transform.translated(Vector3.UP * 0.12), step): player.global_position += step
	var point := _player_aim()
	turn(gun, point, dt)
	_cool -= dt
	if player.intent.fire and _cool <= 0.0:
		_cool = maxf(_cool, -dt) + 1.0 / _rate   # carries the odd fraction of a frame over
		if gun.rounds <= 0:
			_cool = 0.6
			Sfx.play(player, "empty", gun.global_position + Vector3.UP, -6.0, 0.05, 20.0)
			g.main.hud.toast("Turret empty. Carry a banana crate to it")
			return
		var gunsmith: float = 1.0 + 0.15 * g.community.rank("Gunsmith")
		var hit := shoot(gun, point, player, _damage * gunsmith)
		player.add_shake(0.09)
		var who = hit.get("collider")
		if hit.get("enemy", false):
			var kind := "kill" if not is_instance_valid(who) or not who.is_alive() else "hit"
			g.main.hud.hitmarker(kind)
			Sfx.play_ui(player, "hitmarker" if kind == "hit" else kind, -10.0)

func _player_aim() -> Vector3:
	var cam: Transform3D = player.player_camera.get_camera_transform()
	var to := cam.origin - cam.basis.z * RANGE
	var ray := PhysicsRayQueryParameters3D.create(cam.origin, to, 1 | 4, [player.get_rid(), gun.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	# Something between the camera and the gun isn't what you're aiming at.
	if hit.is_empty() or (hit.position - gun.global_position).dot(-cam.basis.z) < 1.5: return to
	return hit.position

## Swings the head towards a point.
func turn(piece: Node3D, point: Vector3, dt: float) -> void:
	var to: Vector3 = point - piece.head.global_position
	if Vector2(to.x, to.z).length() < 0.3: return
	var yaw := atan2(-to.x, -to.z)
	var pitch := clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.5, 0.6)
	var k := 1.0 - exp(-16.0 * dt)
	piece.head.global_rotation.y = lerp_angle(piece.head.global_rotation.y, yaw, k)
	piece.head.rotation.x = lerpf(piece.head.rotation.x, pitch, k)

## One banana out of the barrels. Whatever it meets first takes the hit; your own buildings don't.
func shoot(piece: Node3D, point: Vector3, by: Node3D, damage: float) -> Dictionary:
	piece.rounds -= 1
	piece.barrel = -piece.barrel
	var head: Node3D = piece.head
	var dir: Vector3 = (point - head.global_position).normalized()
	var muzzle: Vector3 = head.global_position + dir * 1.0 + head.global_basis.x * 0.2 * piece.barrel
	dir = (point - muzzle).normalized()
	var query := PhysicsRayQueryParameters3D.create(head.global_position, muzzle + dir * RANGE, 1 | 4, [piece.get_rid()])
	var hit: Dictionary = piece.get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.position if not hit.is_empty() else muzzle + dir * RANGE
	var who = hit.get("collider")
	var enemy: bool = who != null and who.is_in_group("aliens")
	var mark: Vector3 = hit.get("normal", Vector3.UP)
	var world: Node3D = g.world
	Bananas.shot(piece, muzzle, end, func(): if not hit.is_empty(): Bananas.splat(world, end, mark, enemy), 1.2)
	Fx.burst(piece, "muzzle_revolver", muzzle, dir)
	Sfx.play(piece, "shot", muzzle, -3.0, 0.12, 300.0)
	get_tree().call_group("combat_director", "gunshot", by, by.global_position)
	if enemy: who.take_damage(damage, hit.position, mark, {"source": by, "kind": "bullet"})
	hit["enemy"] = enemy
	return hit

# ---------------------------------------------------------------- guards

## In a raid each loaded turret gets the nearest guard who isn't up a tower.
func _post_guards() -> void:
	var town: RefCounted = g.town
	var guards: Array = town.with_job("guard")
	var fighting: bool = town.alarm and not g.world.raid.opening
	town.stations = {}
	for piece in all(): town.stations[key(piece)] = stand(piece, facing(piece))
	for p in town.people:
		if not p.has("turret"): continue
		var mine = p.turret
		if not fighting or not guards.has(p) or p.bonked > 0.0 or not is_instance_valid(mine) or mine.health <= 0.0 or mine.rounds <= 0 or mine == gun:
			_free(p)
	if not fighting: return
	for piece in all():
		if piece.health <= 0.0 or piece.rounds <= 0 or piece == gun or guards.any(func(p): return p.get("turret") == piece): continue
		var best := {}
		for p in guards:
			if p.bonked > 0.0 or p.has("away") or p.has("turret") or town.towers.has(int(p.post)): continue
			if p.get("station", "") == key(piece):   # you put them here
				best = p
				break
			if p.get("station", "") != "" and town.stations.has(p.station): continue
			if best.is_empty() or p.pos.distance_to(flat(piece.global_position)) < best.pos.distance_to(flat(piece.global_position)): best = p
		if best.is_empty(): continue
		best.turret = piece
		best.shelter = stand(piece, facing(piece))
		best.task = {}

func _free(p: Dictionary) -> void:
	p.erase("turret")
	p.erase("shelter")
	p.task = {}

## A guard at their turret (villager.gd). Returns false while they're still on the way.
func guard_works(body: Node3D, target: Node3D, dt: float) -> bool:
	var p: Dictionary = body.person
	var piece = p.get("turret")
	if not is_instance_valid(piece) or piece.health <= 0.0: return false
	if p.moving or p.pos.distance_to(flat(piece.global_position)) > STAND + 1.4: return false
	var point: Vector3 = target.aim_point() if target else piece.head.global_position + facing(piece) * 20.0
	if target: turn(piece, point, dt)
	p.shelter = stand(piece, facing(piece))
	p.pos = p.pos.move_toward(p.shelter, 3.0 * dt)
	var ready_in: float = float(piece.get_meta("cool", 0.0)) - dt
	piece.set_meta("cool", ready_in)
	if target == null or ready_in > 0.0 or piece.rounds <= 0: return true
	var d: float = piece.head.global_position.distance_to(point)
	if d > GUARD_RANGE or facing(piece).dot((point - piece.head.global_position).normalized()) < 0.97: return true
	if randf() >= body.hit_chance(d):
		point += Vector3(randf_range(-1, 1), randf_range(-0.2, 0.8), randf_range(-1, 1)).normalized() * randf_range(0.7, 1.5)
	var hit := shoot(piece, point, body, _damage)
	if hit.enemy: body.hits += 1
	body.shots_fired += 1
	var n: int = int(piece.get_meta("burst", 0)) + 1
	piece.set_meta("burst", n % BURST)
	piece.set_meta("cool", 1.0 / _rate + (BREATH if n >= BURST else 0.0))
	if n >= BURST: g.town.practice(p)
	return true
