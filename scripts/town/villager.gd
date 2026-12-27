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

const CoverSpot = preload("res://scripts/combat/cover_spot.gd")
const HEIGHT := 1.82
const LOW := 1.04
const SIGHT := 52.0
## How a citizen does with each gun: harm and wait against the revolver's, how far they throw
## straight, and how far they'll try. The Repeater is slow, but every banana counts double.
const GUNS := {"38_revolver": {"harm": 1.0, "wait": 1.0, "straight": 25.0, "sight": SIGHT},
	"hunting_rifle": {"harm": 2.1, "wait": 1.8, "straight": 45.0, "sight": 68.0}}
var work_gesture := ""
var work = preload("res://scripts/town/work_motion.gd").new()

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
var _last_pose_frame := -1
var _pose_dt := 0.0
var _clock := 0.0
var _spot: CoverSpot              # the wall, boulder or barricade a guard is fighting from
var _spot_in := 0.0               # seconds until they look for another
var _unseen := 0.0
var _bursts := 0
var _old_spot := Vector3.INF
var _body: CollisionShape3D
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
	_body = c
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
	work.clear()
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
	work.clear()
	if hammer: hammer.hide()
	remove_from_group("humans")
	_target = null
	_drop_spot()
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
	if town.traveling(person):
		var player_at:Vector3=world.main.survivor.global_position
		var goal:=Vector2(player_at.x,player_at.z)-VL.RL.CENTER
		var mine=world.main.company.competition.mine
		if mine.inside:goal=mine.portal()-VL.RL.CENTER
		var distance:float=goal.distance_to(person.pos)
		person.moving=distance>3.1 and (distance>11. or not is_instance_valid(_target))
		if person.moving:
			person.facing=person.pos.direction_to(goal)
			person.pos=goal+Vector2(2,1) if distance>48 else person.pos.move_toward(goal,dt*(17. if distance>7 else 6.))
		person.state="guarding"
	_place(false)
	if person.job == "guard" and person.hired and not person.has("away"):
		_guard(dt)
	else:
		_hold("")
		_target = null
		_drop_spot()
		crouching = person.state == "hiding" and not person.moving and town.alarm
	_stance()
	# Far away, fewer poses a second do.
	var cam := get_viewport().get_camera_3d()
	var far: float = cam.global_position.distance_to(global_position) if cam else 0.0
	# Keep steering and combat at physics rate. Only solve the skeleton once
	# per displayed frame and spread distant work across different frames.
	_pose_dt += dt
	var frame:=Engine.get_process_frames()
	if frame==_last_pose_frame: return
	var interval:=1 if far<24. else (2 if far<52. else 3)
	if cam and far>8. and not cam.is_position_in_frustum(global_position+Vector3.UP):
		interval=4
	if _last_pose_frame>=0 and (frame+get_instance_id())%interval!=0 and _pose_dt<.14: return
	_last_pose_frame=frame
	_pose(_pose_dt,far)
	_pose_dt=0.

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
	if far < 45. and not _target:
		work.worker(person, town.data().work, dt)
		bend = maxf(bend, work.crouch)
		if work.action == "pick" and rig.gesture == "pick":
			# Cut just once. The normal looping gesture would put the fruit back.
			rig.acting.t = minf(2.12, work.phase * 2.8) - dt
	else:
		work.clear()
	var aiming := _target != null and not crouching
	var pose := {
		"velocity": Vector3.ZERO if busy in ["driving","hauling"] else Vector3(velocity.x, 0, velocity.z),
		"sprint": town.alarm and person.moving,
		"crouch": bend, "cover": _duck * 0.6,
		"aiming": 1.0 if aiming else 0.0,
		"aim_point": _aim if aiming else global_position + Vector3(_look.x, 0.15, _look.y) * 30.0 + Vector3.UP * 1.4,
		"recoil": _recoil, "flinch": 0.2 * _flinch,
		"plant": person.moving and far < 18.0,
	}
	rig.idles = work.action.is_empty()
	if not work.action.is_empty(): pose.work_pose = work
	rig.update(pose, dt)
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

## Carry both crates in the same frame as the hands, including the tilt of the stack.
func carry_spot(i: int) -> Transform3D:
	var box: Transform3D = work.box if work.action != "" else Transform3D(Basis.IDENTITY, work.REST)
	return visual.global_transform * box.translated_local(Vector3.UP * (.4*i))

# ---------------------------------------------------------------- guards

## Bullets that clear the wall clear a crouching guard too.
func _stance() -> void:
	var h := LOW if crouching else HEIGHT
	if _body.shape.height == h: return
	_body.shape.height = h
	_body.position.y = h * 0.5

func _local(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z) - VL.RL.CENTER

func _drop_spot() -> void:
	if _spot == null: return
	_old_spot = _spot.anchor
	_spot = null
	_spot_in = _rng.randf_range(0.5, 1.0)
	if person.has("shelter") and not person.has("turret"):
		person.erase("shelter")
		person.task = {}

## Something solid nearby that stops a soldier's aim and can be thrown over or round. Looks outward
## from where they stand and from a ring of points about them, since the posts are out in the open.
const COVER_RUN := 14.0
func _find_spot() -> void:
	_spot_in = _rng.randf_range(0.8, 1.3)
	var foe := _target.global_position
	var to := foe - global_position
	to.y = 0.0
	var apart := to.length()
	if apart < 8.0: return
	to = to.normalized()
	var space := get_world_3d().direct_space_state
	var eyes: Vector3 = _target.head_point()
	var chest := global_position + Vector3.UP * 0.88
	var looks := []
	for angle in [0.0, 0.31, -0.31, 0.64, -0.64, 1.0, -1.0, 1.35, -1.35]:
		looks.append([chest, to.rotated(Vector3.UP, angle) * 9.0])
	for far in [5.0, 10.0]:
		for i in 8:
			looks.append([chest + to.rotated(Vector3.UP, TAU * (i + 0.5) / 8.0) * far, to * 6.0])
	var mates: Array = town.with_job("guard").filter(func(p): return p != person and p.has("shelter"))
	var found := []
	for look in looks:
		var hit := CoverSpot.ray(space, look[0], look[0] + look[1])
		if hit.is_empty() or hit.normal.dot(to) > -0.45: continue
		var spot := CoverSpot.new()
		if not spot.configure(space, hit, global_position.y) or spot.blocked: continue
		var run := spot.distance_to(global_position, false)
		if run > COVER_RUN or spot.anchor.distance_to(_old_spot) < 1.5 or spot.peek.distance_to(foe) < 6.0: continue
		if mates.any(func(p): return p.shelter.distance_to(_local(spot.anchor)) < 1.4): continue
		if CoverSpot.ray(space, spot.anchor + Vector3.UP * 0.94, eyes).get("collider") != spot.wall: continue
		if not CoverSpot.ray(space, spot.peek + Vector3.UP * 1.5, _target.aim_point()).is_empty(): continue
		# Close by is best, and nobody runs at the enemy to get behind something.
		found.append([run + spot.distance_to(spot.peek, false) + maxf(0.0, apart - spot.anchor.distance_to(foe)), spot])
	found.sort_custom(func(a, b): return a[0] < b[0])
	for pair in found.slice(0, 3):
		var at := _local(pair[1].anchor)
		if town.paths.is_valid() and pair[0] > 2.0:   # a way round that isn't a long detour
			var way: PackedVector2Array = town.paths.call(person.pos, at)
			var length := 0.0
			var from: Vector2 = person.pos
			for p in way:
				length += from.distance_to(p)
				from = p
			if from.distance_to(at) > 1.8 or length > COVER_RUN * 1.5: continue
		_spot = pair[1]
		_bursts = 0
		_unseen = 0.0
		person.shelter = at
		person.task = {}
		return

## Fighting from cover: crouched behind it between bursts, up (or a step round the end) to throw.
## Returns true when they're up and may throw.
func _use_spot(dt: float) -> bool:
	if not _spot.intact(get_world_3d().direct_space_state):
		_drop_spot()
		return false
	_unseen = 0.0 if _target else _unseen + dt
	var close := _target != null and _target.global_position.distance_to(global_position) < 5.0
	var flanked := false
	if crouching and _target and _spot.distance_to(global_position, false) < 0.4:
		flanked = CoverSpot.ray(get_world_3d().direct_space_state, global_position + Vector3.UP * 0.9, _target.head_point()).is_empty()
	if _unseen > 4.0 or close or flanked or _bursts >= 5:   # nothing to see, rushed, or here too long
		_drop_spot()
		return false
	if person.moving:
		crouching = false
		return false
	var up: bool = _target != null and _duck_for <= 0.0 and pocket > 0
	var want := _local(_spot.peek if up else _spot.anchor)
	if person.pos.distance_to(want) > 3.2: return false   # still walking over
	person.shelter = want
	person.pos = person.pos.move_toward(want, 3.0 * dt)
	var there: bool = person.pos.distance_to(want) < 0.15
	crouching = not up and there
	return up and there

func _guard(dt: float) -> void:
	var gun: String = town.gun_of(person)
	if gun == "" and world.raid.active and world.raid.opening: gun = "38_revolver"   # lent for the first defense
	_hold(gun)
	_cool -= dt
	_think -= dt
	_duck_for -= dt
	if _think <= 0.0:
		_think = 0.3 + _rng.randf() * 0.1
		_target = _find()
	if _target == null or not is_instance_valid(_target) or not _target.is_alive():
		_target = null
	var alarm: bool = town.alarm and not town.traveling(person)
	if person.has("turret"):
		_drop_spot()
		if world.main.campaign.turrets.guard_works(self, _target, dt):
			crouching = false
			if _target:
				_aim = _target.aim_point()
				_look = Vector2(_aim.x - global_position.x, _aim.z - global_position.z).normalized()
			return
	elif gun == "":   # nothing to throw with: head down where the enemy can see them
		_drop_spot()
		crouching = alarm and _target != null and not person.moving
		return
	elif alarm and not town.towers.has(person.post) and not (world.raid.opening and world.raid.active):
		_spot_in -= dt
		if _spot == null and _target and _spot_in <= 0.0: _find_spot()
	elif _spot: _drop_spot()
	var up := true
	if _spot:
		up = _use_spot(dt)
	elif _target: crouching = _duck_for > 0.0
	if _target == null:
		if _spot == null: crouching = false
		return
	_aim = _target.aim_point()
	var to := _aim - global_position
	_look = Vector2(to.x, to.z).normalized()
	if pocket <= 0 and _spot and _cool <= 0.0: _reload()   # fills up behind the wall
	if not up or crouching or _cool > 0.0 or person.moving:
		return
	if pocket <= 0 and not _reload():
		crouching = true
		return
	throw_at(_target)
	_cool = float(town.data().raid.guard_gap) * _fit().wait * town.guard_interval_factor(person) * _rng.randf_range(0.8, 1.25)
	_burst += 1
	if _burst >= 3:
		_burst = 0
		_bursts += 1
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

func _fit() -> Dictionary:
	return GUNS.get(_gun, GUNS["38_revolver"])

func _find() -> Node3D:
	var best: Node3D = null
	var best_d: float = _fit().sight
	var space := get_world_3d().direct_space_state
	var eye := (_spot.peek if _spot and not person.moving else global_position) + Vector3.UP * 1.55   # they look round it
	for a in get_tree().get_nodes_in_group("aliens"):
		if not a.is_alive():
			continue
		var d := global_position.distance_to(a.global_position)
		if d >= best_d:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, a.aim_point(), 1)
		if space.intersect_ray(q).is_empty():
			best = a
			best_d = d
	return best

func hit_chance(d: float) -> float:
	# A guard's level is how many of ten throws land: level 2 hits about one in five.
	# Long throws (past 25 m with a revolver, 45 m with a Repeater) lose some of that.
	var straight: float = _fit().straight
	var base: float = town.guard_accuracy(person)
	return base * (1.0 if d <= straight else clampf(1.0 - (d - straight) / 40.0, .4, 1.0))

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
		hit.collider.take_damage(float(town.data().raid.guard_damage) * _fit().harm, hit.position, hit.normal, {"defender": true, "source": self, "kind": "bullet", "head": false})
