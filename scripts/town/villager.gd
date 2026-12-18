extends CharacterBody3D
## One person of the village, in the flesh. The rules (town.gd) say where they are and what
## they're doing; this walks them there, gives them something to do with their hands, and in
## a raid lets guards throw bananas and anyone get bonked. Nobody is ever killed.

const VL = preload("res://scripts/world/village_layout.gd")
const Art = preload("res://scripts/town/town_art.gd")
const Rig = preload("res://scripts/anim/frontier_rig.gd")
const Knockout = preload("res://scripts/town/knockout.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const HealthScript = preload("res://scripts/combat/health.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")

const HEIGHT := 1.82
const SIGHT := 52.0
const GUN := "38_revolver"
var work_gesture := ""

var town: RefCounted
var world: Node3D                 # town_world.gd
var person: Dictionary
var health: Node
var rig: Node3D
var visual: Node3D
var label: Label3D
var crouching := false            # soldiers' aim reads these, as on the player
var sprinting := false
var shots_fired := 0
var hits := 0
var pocket := 0                   # bananas a guard has on them
var _look := Vector2(0, 1)
var _last := Vector3.ZERO
var _speed := 0.0
var _gun := ""
var _target: Node3D
var _aim := Vector3.ZERO
var _think := 0.0
var _cool := 0.0
var _recoil := 0.0
var _duck := 0.0
var _duck_for := 0.0
var _burst := 0
var _y := 0.0
var _ground_in := 0
var _skip := 0
var _clock := 0.0
var _knock: Node3D
var _flinch := 0.0
var _rng := RandomNumberGenerator.new()

func setup(the_town: RefCounted, the_world: Node3D, who: Dictionary) -> void:
	town = the_town
	world = the_world
	person = who
	name = String(who.id).capitalize()

func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	_rng.seed = hash(person.id)
	_clock = _rng.randf() * 10.0
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = HEIGHT
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position.y = HEIGHT * 0.5
	add_child(c)
	visual = Node3D.new()
	add_child(visual)
	var actor := Art.person(person.art, person.tint)
	actor.scale = Vector3.ONE * float(actor.get_meta("stature", 1.0))
	visual.add_child(actor)
	rig = Rig.new()
	visual.add_child(rig)
	rig.setup(actor)
	health = HealthScript.new()
	add_child(health)
	_heal()
	health.died.connect(_on_out)
	add_to_group("humans")
	add_to_group("combatants")
	label = Label3D.new()
	label.text = person.name
	label.font_size = 30
	label.outline_size = 9
	label.pixel_size = 0.0042
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("fff3cf")
	label.position.y = 2.12
	label.visibility_range_end = 13.0
	label.visibility_range_end_margin = 2.0
	label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(label)
	_place(true)
	if person.bonked > 0.0:
		_fall(Vector3.BACK)

## After loading a save: the same person, in a fresh record.
func adopt(who: Dictionary) -> void:
	person = who
	rig.stand_up()
	work_gesture = ""
	if _knock:
		_knock.queue_free()
		_knock = null
	_heal()
	if person.bonked > 0.0:
		_fall(Vector3.BACK)

func _heal() -> void:
	var stats := CombatData.human("default").duplicate()
	stats["health"] = float(town.data().raid.guard_health)
	health.configure(stats)

func is_alive() -> bool:
	return visible and person.state != "bonked"

func aim_point() -> Vector3:
	return global_position + Vector3.UP * (0.75 if crouching else 1.2)

func head_point() -> Vector3:
	return global_position + Vector3.UP * (1.05 if crouching else 1.66)

func take_damage(amount: float, _point: Vector3 = Vector3.ZERO, _normal: Vector3 = Vector3.ZERO, info: Dictionary = {}) -> void:
	if not is_alive():
		return
	_flinch = 1.0
	health.apply(amount, info)

func _on_out(info: Dictionary) -> void:
	var from = info.get("source")
	var push := Vector3.BACK
	if from is Node3D and is_instance_valid(from):
		push = global_position - (from as Node3D).global_position
		push.y = 0.0
	_fall(push.normalized())
	Sfx.play(self, "oof", global_position + Vector3.UP * 1.4, -2.0, 0.15, 60.0)
	town.bonk(person.id)

func _fall(push: Vector3) -> void:
	remove_from_group("humans")
	_target = null
	crouching = false
	_knock = Knockout.start(self, rig, push, velocity, 1000.0, 0.3 if _rng.randf() < 0.5 else -0.3)
	_knock.up.connect(_on_up)

func _on_up() -> void:
	_knock = null
	_heal()
	add_to_group("humans")

func _hold(id: String) -> void:
	if id != _gun:
		_gun = id
		rig.set_gun(id)

func _physics_process(dt: float) -> void:
	if not world.live or not visible:
		return
	_clock += dt
	if _knock:
		if person.state != "bonked" and _knock.lying():
			# The rules say they've come round: up they get, then back to work.
			person.task = {"kind": "waking", "to": person.pos, "left": _knock.rise_seconds()}
			person.path = PackedVector2Array()
			_knock.rise()
		return
	if person.state == "bonked":
		_fall(-visual.global_basis.z if visual else Vector3.BACK)
		return
	_place(false)
	if person.job == "guard" and person.hired and not person.has("away"):
		_guard(dt)
	else:
		_hold("")
		_target = null
		crouching = person.state == "hiding" and not person.moving and town.alarm
	# Far away, fewer poses a second do.
	var cam := get_viewport().get_camera_3d()
	var far: float = cam.global_position.distance_to(global_position) if cam else 0.0
	_skip += 1
	var every := 1 if far < 30.0 else (2 if far < 60.0 else 4)
	if _skip % every == 0:
		_pose(dt * every, far)

## Puts the body where the rules say, with its feet on whatever is there.
func _place(now: bool) -> void:
	var at := VL.at(person.pos)
	_ground_in -= 1
	if now or (_ground_in <= 0 and (person.moving or person.state == "driving")):
		_ground_in = 3
		_y = world.ground_at(at.x, at.z, global_position.y if not now else INF)
	if not town.rally.is_finite() and person.job == "guard" and town.towers.has(person.post) and person.pos.distance_to(town.post_at(person)) < 0.4:
		_y = town.towers[person.post].deck
	at.y = _y if now else lerpf(global_position.y, _y, 0.3)
	if person.state == "hauling":
		var scene: Node=world.main.company.scene
		at=scene.wagon.to_global(scene.seat)
		person.facing=Vector2(scene.wagon.basis.z.x,scene.wagon.basis.z.z)
	elif person.state == "driving" and world.cart_node:
		at = world.cart_node.to_global(world.seat)
	global_position = at
	if now:
		_last = at
	velocity = (at - _last) / maxf(get_physics_process_delta_time(), 0.001)
	if velocity.length() > 9.0:
		velocity = Vector3.ZERO
	_last = at
	if _target == null:
		_look = person.facing

var hammer:Node3D

func _pose(dt: float, far: float) -> void:
	label.scale = Vector3.ONE * clampf(far / 8.0, 0.4, 1.0)
	_flinch = maxf(_flinch - dt * 3.0, 0.0)
	_recoil = maxf(_recoil - dt * 7.0, 0.0)
	_duck = lerpf(_duck, 1.0 if crouching else 0.0, 1.0 - exp(-12.0 * dt))
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(_look.x, _look.y), 1.0 - exp(-9.0 * dt))
	var busy: String = person.state
	var bend := _duck
	var gesture: String = "" if person.moving else {"repairing":"hoe","chopping":"hoe","tending":"hoe","planting":"plant","harvesting":"pick","driving":"drive","hauling":"drive"}.get(busy,"")
	if gesture != work_gesture or (gesture != "" and rig.gesture != gesture):
		if gesture != "":
			rig.play_gesture(gesture, true)
		elif work_gesture != "":
			rig.stop_gesture()
		work_gesture = gesture
	if busy in ["lifting","loading","stowing"] and not person.moving:
		bend = 0.55 * absf(sin(_clock * 2.4))
	var aiming := _target != null and not crouching
	rig.update({
		"velocity": Vector3.ZERO if busy in ["driving","hauling"] else Vector3(velocity.x, 0, velocity.z),
		"sprint": town.alarm and person.moving,
		"crouch": bend, "cover": _duck * 0.6,
		"aiming": 1.0 if aiming else 0.0,
		"aim_point": _aim if aiming else global_position + Vector3(_look.x, 0.15, _look.y) * 30.0 + Vector3.UP * 1.4,
		"recoil": _recoil, "flinch": 0.2 * _flinch,
		"plant": person.moving and far < 18.0,
	}, dt)
	if busy=="repairing" and not person.moving:
		if not hammer:
			hammer=Node3D.new()
			visual.add_child(hammer)
			Art._box(hammer,Vector3(.04,.44,.04),"995631",Vector3.UP*.18)
			Art._box(hammer,Vector3(.12,.11,.25),"566372",Vector3.UP*.4)
		hammer.show()
		hammer.position=rig.pose[15].origin
		hammer.rotation.x=.8+.7*sin(_clock*6.)
	elif hammer: hammer.hide()
	if gesture == "" and far < 45.0 and _arms_busy(busy):
		rig.apply_pose()

## Hands that do the job: carrying, hoeing, cutting, holding the reins.
func _arms_busy(busy: String) -> bool:
	var chest: Transform3D = rig.pose[1]
	var f := chest.basis.z
	var hands: Array = []
	if not person.carrying.is_empty():
		for side in [-1.0, 1.0]:
			hands.append(chest.origin + Vector3(side * 0.27, 0.0, 0.0) + f * 0.4 - Vector3.UP * 0.02)
	elif person.moving:
		return false
	else:
		match busy:
			"lifting", "loading", "stowing":
				hands = [rig.pose[0].origin + Vector3(-0.28, 0.0, 0.42), rig.pose[0].origin + Vector3(0.28, 0.0, 0.42)]
			_:
				return false
	for j in 2:
		var side := float(j * 2 - 1)
		rig._solve(6 + 7 * j, hands[j], Vector3(side * 0.6, -0.8, -0.4), Basis.from_euler(Vector3(-1.2, 0.0, 0.1 * side)))
		rig.fingers_pose(j, rig.pose[8 + 7 * j].basis, 0.6, 0.0)
	return true

## Where a crate in these arms sits (world).
func carry_spot(i: int) -> Transform3D:
	var b := Basis(Vector3.UP, visual.rotation.y)
	return Transform3D(b, global_position + b * Vector3(0, 0.98 + 0.4 * i, 0.42))

# ---------------------------------------------------------------- guards

func _guard(dt: float) -> void:
	_hold(GUN)
	_cool -= dt
	_think -= dt
	_duck_for -= dt
	if _think <= 0.0:
		_think = 0.3 + _rng.randf() * 0.1
		_target = _find()
	if _target == null or not is_instance_valid(_target) or not _target.is_alive():
		_target = null
		crouching = false
		return
	crouching = _duck_for > 0.0
	_aim = _target.aim_point()
	var to := _aim - global_position
	_look = Vector2(to.x, to.z).normalized()
	if crouching or _cool > 0.0 or person.moving:
		return
	if pocket <= 0 and not _reload():
		crouching = true
		return
	throw_at(_target)
	town.practice(person)
	_cool = float(town.data().raid.guard_gap) * town.guard_interval_factor(person) * _rng.randf_range(0.8, 1.25)
	_burst += 1
	if _burst >= 3:
		_burst = 0
		_duck_for = _rng.randf_range(0.9, 1.7)

## Twelve of their own a day, then a crate from the storehouse between them.
func _reload() -> bool:
	if world.raid.active and world.raid.opening and not person.id.begins_with("ridge"):
		pocket=6
		return true
	if person.id.begins_with("ridge"):
		var co: Node=world.main.company
		if town.towers.has(person.post) and person.pos.distance_to(town.post_at(person))<.6:
			pocket+=co.pick_post(person.post)
			if pocket>0: return true
		if co.s.fruit<1: return false
		co.take_fruit(1)
		pocket+=town.shots_per_crate()
		return true
	if town.towers.has(person.post) and person.pos.distance_to(town.post_at(person)) < 0.6:
		pocket += world.main.campaign.pick_tree(person.post)
		if pocket > 0: return true
	if world.guard_bananas <= 0 and town.fire_crate("guards"):
		world.guard_bananas += town.shots_per_crate()
	if world.guard_bananas <= 0:
		return false
	var n := mini(6, world.guard_bananas)
	world.guard_bananas -= n
	pocket += n
	_cool = 1.2
	return true

func fresh_morning() -> void:
	pocket = int(town.data().raid.guard_pocket)
	_heal()

func _find() -> Node3D:
	var best: Node3D = null
	var best_d := SIGHT
	var space := get_world_3d().direct_space_state
	for a in get_tree().get_nodes_in_group("aliens"):
		if not a.is_alive():
			continue
		var d := global_position.distance_to(a.global_position)
		if d >= best_d:
			continue
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.55, a.aim_point(), 1)
		if space.intersect_ray(q).is_empty():
			best = a
			best_d = d
	return best

func hit_chance(d: float) -> float:
	# A guard's level is how many of ten throws land: level 2 hits about one in five.
	# Long throws (past 25 m) lose some of that.
	var base: float = town.guard_accuracy(person)
	return base * (1.0 if d <= 25.0 else clampf(1.0 - (d - 25.0) / 40.0, .4, 1.0))

func throw_at(who: Node3D) -> void:
	pocket -= 1
	shots_fired += 1
	_recoil = 1.0
	var from := global_position + Vector3.UP * 1.45
	var aim: Vector3 = who.aim_point()
	var d := from.distance_to(aim)
	var on: bool = _rng.randf() < hit_chance(d)
	if not on:
		aim += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.9), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(0.7, 1.5)
	var space := get_world_3d().direct_space_state
	var dir := (aim - from).normalized()
	var ray := PhysicsRayQueryParameters3D.create(from, from + dir * (d + 12.0), 1 | 4)
	var hit := space.intersect_ray(ray)
	var end: Vector3 = hit.position if not hit.is_empty() else from + dir * (d + 12.0)
	var muzzle: Vector3 = rig.muzzle_position() if rig.gun else from
	Sfx.play(self, "shot", muzzle, -5.0, 0.1, 250.0)
	get_tree().call_group("combat_director", "gunshot", self, global_position)
	var mark: Vector3 = hit.get("normal", Vector3.UP)
	var person_hit: bool = not hit.is_empty() and hit.collider.is_in_group("aliens")
	Bananas.shot(self, muzzle, end, func(): if not hit.is_empty(): Bananas.splat(world, end, mark, person_hit))
	if person_hit:
		hits += 1
		hit.collider.take_damage(float(town.data().raid.guard_damage), hit.position, hit.normal, {"source": self, "kind": "bullet", "head": false})
