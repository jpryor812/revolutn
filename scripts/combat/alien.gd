extends CharacterBody3D
## A soldier of General Bombardon's army (the file, class and "aliens" group keep the names
## they had in the game this grew from). Stats come from data/combat/combatants.json:
## march on the village, fight people it can see, shoot through walls in its way, and help
## itself to bananas (scripts/town/raid.gd sends it on that errand). At 0 health it's only
## knocked out: stars, then home at a run.
## In a squad half of them rush and half fight from cover (see the role constants).
## The brain only knows "my team" and "the enemy team" groups, so settlers can reuse it.

signal died(alien: Node)

const CoverSpot = preload("res://scripts/combat/cover_spot.gd")
const Pass := preload("res://scripts/world/ranch_pass.gd")
const StepUp = preload("res://scripts/core/step_up.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const HealthScript = preload("res://scripts/combat/health.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const Knockout = preload("res://scripts/town/knockout.gd")
const WallDamage = preload("res://assets/fx/wall_damage.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")

const GRAVITY := 26.0
const ACCEL := 20.0
const THINK_INTERVAL := 0.2
# Scale the model and its gameplay landmarks together, leaving the physics body unscaled.
const SCOUT_SCALE := 1.12
const HEIGHT := 1.9 * SCOUT_SCALE
const RADIUS := 0.35 * SCOUT_SCALE
const HEAD_FROM := 1.5 * SCOUT_SCALE        # hits this far above the feet count as headshots
const EYE := 1.6 * SCOUT_SCALE
# Detection still starts at full sight range. Close in before committing to a burst.
const OPEN_FIRE := 28.0
const BREAK_FIRE := 31.0
const HOLD_NEAR := 16.0
const HOLD_FAR := 24.0
const STUCK_TIME := 0.8
const LOST_TARGET_TIME := 4.0
const SPRINTING_TARGET_SCALE := 0.7
## Night horde (docs/daily-clock-spec.md): marches at one pace until it reaches the settlement.
const MARCH_SPEED := 3.5
const WAYPOINT_REACHED := 10.0
const ARRIVE_RADIUS := 150.0
const DETACHED_LOST_TIME := 20.0
const NIGHT_SIGHT := 40.0
const NIGHT_SIGHT_CROUCHED := 20.0
const HEARING := 100.0
# Squad roles (the director hands them out): "rush" closes in on an arc and fires on the run,
# "support" fights from cover: up for a few bursts, a quick duck, up again, then on to the
# next piece of cover. When the last rusher dies a supporter takes over, so nobody camps.
const DUCK_MIN := 0.3
const DUCK_MAX := 0.75
const PEEK_BURSTS_MIN := 2
const PEEK_BURSTS_MAX := 3
const PEEK_TIME := 3.4            # longest it stays up
const COVER_BURST_PAUSE := 0.6    # between bursts while up
const PEEK_REACTION := 0.15       # it already knows where you are
const SUPPRESS_TIME := 3.5        # keeps shooting at where it last saw you
const SUPPRESS_REACH := 4.0       # as long as the bullets land this close to there
const PEEKS_PER_SPOT := 3
const SPOT_MEMORY := 5.0
# Lots of fire, less of it accurate: pressure rather than extra damage.
const COVER_ACCURACY := 0.5
const RUN_ACCURACY := 0.55

var kind := "assault"
var stats: Dictionary = {}
var team_group := "aliens"
var enemy_group := "humans"
## Where to march when nobody is in sight (the settlement).
var goal := Vector3.ZERO
var health: Node
var state := "advance"         # advance, engage, hunt, breach, cover
var target: Node3D = null
var target_structure: Node3D = null
var last_seen := Vector3.ZERO
var shots_fired := 0
var rng_seed := 0             # non-zero = repeatable behaviour (tests)
## Waypoints still to march through (night horde only). Empty once it has arrived.
var route: Array = []
var follow_pass := false
var lane_offset := 0.
## Part of the night horde's column; only a few may break off to chase (see director).
var column := false
var detached := false
var arrived := false
## Set by whoever spawned it; used for the detachment budget.
var director: Node = null

# Solo encounters retain their normal preferred distance.
var assignment:=""  # set only by the standalone government raid
var inspired:=false
var role := "solo"
var officer := false              # one per squad: parrot, bugle, bright plume. Looks only.
var cover: CoverSpot
var crouching := false
var _body: CollisionShape3D
var _cover_phase := ""
var _phase_left := 0.
var _duck_pose := 0.
var _search_in := 0.
var _blind_time := 0.
var _bursts_left := 0
var _peeks_left := 0
var _old_spot := Vector3.INF      # the cover it just left; it picks another
var _old_spot_left := 0.
var _weave := 0.
var _in_range := false
var _visible_point := Vector3.ZERO
var _think := 0.0
var _seen_for := 0.0
var _lost_for := 0.0
var _burst_left := 0
var _burst_timer := 0.0
var _cycle_timer := 0.0
var _stuck := 0.0
var _detour := 0.0
var _detour_sign := 1.0
var _strafe_sign := 1.0
var _strafe_timer := 0.0
var _look := Vector3.FORWARD
var _flash := 0.0
var _flinch := 0.0
var _impact_side := 0.
var _impact_high := false
var _sight := Vector3.ZERO
var _kick := 0.0
var _hit_dir := Vector3.ZERO      # world direction the last bullet was travelling
static var _last_alert_ms := 0
var rng := RandomNumberGenerator.new()
var visual: Node3D
var rig: Node3D
## Points to walk through next, in the world (raid.gd): to a crate, or home with one.
var errand: Array = []
## On the way home: doesn't stop to fight.
var leaving := false
var busy := false               ## raid.gd: on his way to carry someone off; doesn't stop to fight
const SHAKEN := 0.5             # a rusher below this much health gets behind something, once
var _sheltered := false
var hold := false               ## raid.gd: stand here (a rocket man taking aim)
## Sees no further than this (0 = the usual): soldiers sent for bananas keep their minds on it.
var blinkers := 0.0
var punch := 1.0                  # how hard his bananas land: the first days go easier on you (raid.gd)
const DOWN_TIME := 4.0
const RUN_HOME := 5.6
var _knock: Node3D

func setup(alien_kind: String, march_to: Vector3) -> void:
	kind = alien_kind
	goal = march_to


func _ready() -> void:
	stats = CombatData.alien(kind)
	if stats.is_empty():
		push_warning("Unknown alien kind %s" % kind)
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	add_to_group(team_group)
	add_to_group("combatants")
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	var col := CollisionShape3D.new()
	_body = col
	col.shape = shape
	col.position.y = HEIGHT * 0.5
	add_child(col)
	health = HealthScript.new()
	health.name = "Health"
	add_child(health)
	health.configure(stats)
	health.died.connect(_on_died)
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	_think = rng.randf() * THINK_INTERVAL
	_strafe_sign = 1.0 if rng.randf() < 0.5 else -1.0
	_detour_sign = _strafe_sign
	_cycle_timer = rng.randf() * float(stats.get("burst_cycle", 1.25))
	_build_visual()


# ---------------------------------------------------------------- targeting helpers

func aim_point() -> Vector3:
	return global_position + Vector3.UP * (.69 if crouching else 1.15 * SCOUT_SCALE)

func head_point() -> Vector3:
	return global_position + Vector3.UP * (.94 if crouching else 1.7 * SCOUT_SCALE)

func is_alive() -> bool:
	return health != null and not health.dead

func take_damage(amount: float, point: Vector3 = Vector3.ZERO, _normal: Vector3 = Vector3.ZERO, info: Dictionary = {}) -> void:
	if not is_alive():
		return
	if not info.has("head") and point != Vector3.ZERO:
		info["head"] = point.y - global_position.y >= (.84 if crouching else HEAD_FROM)
	if has_meta("landing"):
		get_meta("landing").call()
		return
	if has_meta("boathouse") and info.get("head",false): amount=999.
	var source_node = info.get("source")
	if source_node is Node3D and is_instance_valid(source_node):
		_hit_dir = _flat(global_position - (source_node as Node3D).global_position).normalized()
	elif point != Vector3.ZERO:
		_hit_dir = _flat(global_position - point).normalized()
	var local := visual.to_local(point) if point!=Vector3.ZERO else Vector3.ZERO
	_impact_side = clampf(-local.x*4.7,-1.,1.)
	if absf(_impact_side)<.16: _impact_side = -.41 if rig.cycle>.5 else .41
	_impact_high = info.get("head",false)
	health.apply(amount, info)
	_flash = 1.0
	_flinch = 1.
	if is_alive():
		Sfx.play(self, "hit_alien", global_position + Vector3.UP * 1.2, -4.0, 0.12, 60.0)
	# Getting shot turns it toward the shooter.
	var source = info.get("source")
	if is_alive() and source is Node3D and is_instance_valid(source) and source.is_in_group(enemy_group):
		if target == null:
			_set_target(source)
		last_seen = source.global_position


## Returns the point on `who` this alien can see (chest, else head), or null.
func _sight_point(who: Node3D):
	var space := get_world_3d().direct_space_state
	var eye := global_position + Vector3.UP * (.94 if crouching else EYE)
	for p in [who.aim_point(), who.head_point()]:
		var q := PhysicsRayQueryParameters3D.create(eye, p, 1, [get_rid()])
		if space.intersect_ray(q).is_empty():
			return p
	return null


func _set_target(who: Node3D) -> void:
	if who != target:
		target = who
		_in_range = false
		_seen_for = 0.0
		# A screech when one spots you (not every alien at once).
		var now := Time.get_ticks_msec()
		if who and who.is_in_group("humans") and now - _last_alert_ms > 1500:
			_last_alert_ms = now
			Sfx.play(self, "alien_alert", global_position + Vector3.UP * 1.6, -2.0, 0.15, 90.0)
	_lost_for = 0.0


# ---------------------------------------------------------------- decisions

var priority_guard: Node3D

func _wants_cover() -> bool:
	return role=="support" or (role=="rush" and not _sheltered and health.health<health.max_health*SHAKEN)

# Hearing can draw attention from behind. Sight rays still have to clear cover.
static func notices_motion(distance:float, facing_dot:float, speed:float, low:bool) -> bool:
	var hearing:=0. if low or speed<.25 else (14. if speed>5. else 8.)
	return distance<=hearing or (facing_dot>=.38 and (not low or distance<=22.))

func _decide() -> void:
	if leaving or busy:
		target = null
		target_structure = null
		state = "advance"
		return
	var sight := float(stats.get("sight", 80.0))
	if blinkers > 0.0:
		sight = minf(sight, blinkers)
	if CombatData.night:
		sight = minf(sight, 56. if assignment and has_meta("marksman") else NIGHT_SIGHT)
	if target and (not is_instance_valid(target) or not target.is_alive()):
		target = null
	# Prefer the nearest enemy it can actually see.
	var best: Node3D = null
	var best_d := INF
	var best_point = null
	for who in get_tree().get_nodes_in_group(enemy_group):
		if not (who is Node3D) or not who.has_method("is_alive") or not who.is_alive():
			continue
		if assignment and who.get("person")!=null and who.person.job!="guard": continue
		if has_meta("first_party"):
			if is_instance_valid(priority_guard) and priority_guard.is_alive():
				if who!=priority_guard: continue
			elif who.get("person")!=null and who.person.job!="guard": continue
		var d := global_position.distance_to(who.global_position)
		var limit := sight
		if has_meta("boathouse"):
			if who.get("intent")==null:continue
			limit=minf(limit,13. if who.crouching else 19.)
		if who is CharacterBody3D and who.get("intent")!=null and who!=target:
			var low:bool=who.get("crouching")==true or who.get("cover")!=null
			var speed:float=Vector2(who.velocity.x,who.velocity.z).length()
			var facing:=_flat(_look if _look.length_squared()>.01 else goal-global_position)
			var quiet=who.has_method("founder_skill") and who.founder_skill(15)
			if not notices_motion(d*2 if quiet and not low else d,facing.dot(_flat(who.global_position-global_position)),speed,low): continue
		if CombatData.night and who.get("crouching") == true:
			limit = minf(limit, NIGHT_SIGHT_CROUCHED)
		if d > limit or (d >= best_d and who!=priority_guard):
			continue
		var p = _sight_point(who)
		if p != null:
			best = who
			best_d = d
			best_point = p
			if who==priority_guard: break
	if best and not _may_chase():
		best = null
	if best:
		_set_target(best)
		_visible_point = best_point
		last_seen = best.global_position
		state = "engage"
		return
	if is_instance_valid(target_structure) and target_structure.visible and target_structure.health>0.:
		if not target or _flat_dist(target_structure.global_position)<3.:
			state = "breach"
			return
	else:
		target_structure = null
	if target and not _may_chase():
		target = null
	if target:
		_in_range = false
		_seen_for = 0.
		_sight = Vector3.ZERO
		state = "hunt"
		return
	state = "advance"


func _physics_process(delta: float) -> void:
	if not is_alive():
		_after_knockout(delta)
		return
	if has_meta("trip"):
		var left=float(get_meta("trip"))-delta
		if visual:visual.rotation.x=-.9*clampf(minf(left,2.-left)*5.,0.,1.)
		if left>0:
			set_meta("trip",left)
			return
		remove_meta("trip")
	_think -= delta
	_search_in -= delta
	_weave += delta
	_old_spot_left -= delta
	if _think <= 0.0 and not cover:
		_think = THINK_INTERVAL
		_decide()
		if _wants_cover() and not hold and state in ["engage","hunt"] and is_on_floor() and _search_in<=0. and _flat_dist(last_seen)<_fire_range()+7.:
			_find_spot()
	var dir := Vector3.ZERO
	var speed := float(stats.get("speed", 4.0))
	if column and not arrived and not detached:
		speed = minf(speed, MARCH_SPEED)
	if leaving:
		speed = RUN_HOME
	speed *= _wade_factor()*float(get_meta("pace",1.))
	if inspired: speed *= 1.12
	match state:
		"cover":
			dir = _cover_dir(delta,speed)
		"advance":
			dir = _march_dir(_next_waypoint(), delta)
			_look = dir if dir.length() > 0.1 else _look
		"hunt":
			dir = _march_dir(last_seen, delta)
			if role=="rush" and _flat_dist(last_seen)<4.5:
				# Look round the end where the target disappeared.
				var across := _flat(last_seen-global_position).cross(Vector3.UP)
				dir = across*_strafe_sign
			_lost_for += delta
			var give_up := DETACHED_LOST_TIME if detached else LOST_TARGET_TIME
			if (global_position.distance_to(last_seen) < 3.0 and not detached and role!="rush") or _lost_for > give_up:
				target = null
				state = "advance"
				_rejoin()
			_look = dir if dir.length() > 0.1 else _look
		"engage":
			if target and is_instance_valid(target):
				dir = _engage_dir(delta)
				_look = _flat(target.global_position - global_position)
				var limit := 56. if has_meta("marksman") else (BREAK_FIRE if _in_range else OPEN_FIRE)
				_in_range = global_position.distance_squared_to(target.global_position) <= limit * limit
				if _in_range:
					_shoot(delta, _visible_point, target)
				else:
					_seen_for = 0.0
					_burst_left = 0
					_sight = Vector3.ZERO
		"breach":
			if target_structure and is_instance_valid(target_structure):
				var p := target_structure.global_position + Vector3.UP * 1.2
				_look = _flat(p - global_position)
				_seen_for = maxf(_seen_for, float(stats.get("reaction", 0.4)))
				_shoot(delta, p, target_structure)
	if has_meta("gallery") and not leaving:
		# Stay on sentry duty. Never pursue through rock or around the pipe bypass.
		dir=Vector3.ZERO
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(dir.x, dir.z) * speed, ACCEL * delta)
	if cover:
		flat = Vector2(dir.x,dir.z)*speed
	velocity.x = flat.x
	velocity.z = flat.y
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else -0.5
	StepUp.try(self, delta, 0.5)  # porch steps, floor lips: no jumping needed
	move_and_slide()
	_check_stuck(dir, delta)
	_animate(delta)


static var _terrain: Node = null
static var _terrain_looked := false
var _wade := 1.0
var _wade_check := 0.0

## Slower wading the creek round the ranch, so the land bridge is the quick way in.
func _wade_factor() -> float:
	_wade_check -= get_physics_process_delta_time()
	if _wade_check <= 0.0:
		_wade_check = 0.25
		if not _terrain_looked or not is_instance_valid(_terrain):
			_terrain_looked = true
			_terrain = get_tree().get_first_node_in_group("ranch_terrain")
		_wade = 1.0
		if _terrain and _terrain.wading_at(global_position):
			_wade = 0.55
	return _wade

## Column members may break off only while the director's detachment budget allows.
func _may_chase() -> bool:
	# A home-defense squad already has a job and an approach. Applying the
	# exploration march's detach quota here can leave a whole flank unable
	# to fire while an unrelated column is engaging elsewhere.
	if assignment or not column or arrived or detached:
		return true
	if director and director.has_method("request_detach") and director.request_detach(self):
		detached = true
		return true
	return false

func _rejoin() -> void:
	if detached:
		detached = false
		if director and director.has_method("release_detach"):
			director.release_detach(self)
		# Pick up the route again from the nearest waypoint ahead.
		var best := 0
		var best_d := INF
		for i in range(route.size()):
			var d := _flat_dist(route[i])
			if d < best_d:
				best_d = d
				best = i
		route = route.slice(best)

func _next_waypoint() -> Vector3:
	if hold and not leaving:
		return global_position
	while not errand.is_empty() and _flat_dist(errand[0]) < 0.9:
		errand.pop_front()
	if not errand.is_empty():
		return errand[0]
	if column and not arrived:
		# The broad arrival radius covers the lower bend. Finish the cut
		# before releasing the column to move independently on the ramp.
		if follow_pass and global_position.z < Pass.TURN:
			var ahead := global_position.z+5.5
			if global_position.z>=Pass.NORTH-6.:
				return Vector3(Pass.x_at(ahead)+lane_offset,0,ahead)
			if route.is_empty() or route[0].z >= Pass.NORTH:
				return Vector3(lane_offset,0,Pass.NORTH)
		if _flat_dist(goal) < ARRIVE_RADIUS:
			arrived = true
			route.clear()
			if director and director.has_method("on_alien_arrived"):
				director.on_alien_arrived(self)
		else:
			while route.size() > 1 and _flat_dist(route[0]) < WAYPOINT_REACHED:
				route.pop_front()
			if follow_pass and global_position.z < Pass.NORTH and (route.is_empty() or route[0].z >= Pass.NORTH):
				return Vector3(lane_offset,0,Pass.NORTH)
			if not route.is_empty():
				return route[0]
	# Once through the cut, press into the yard even when nobody is
	# visible from the crest. Use the public yard location, never player position.
	if follow_pass and arrived:
		var yard := Pass.RL.to_world(Vector2(lane_offset*3.,29.))
		return Vector3(yard.x,Pass.RL.HILL,yard.y)
	return goal

func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

## Gunfire gives away where the shooter is to aliens within earshot.
func hear_shot(shooter: Node3D, at: Vector3) -> void:
	if assignment=="raider" and blinkers>0 and global_position.distance_to(at)>blinkers: return
	if has_meta("gallery") and global_position.distance_to(at)>13.:return
	if has_meta("boathouse") and global_position.distance_to(at)>12.:return
	if not is_alive() or state == "engage" or global_position.distance_to(at) > HEARING:
		return
	if not (shooter is Node3D) or not shooter.is_in_group(enemy_group) or not _may_chase():
		return
	if target == null:
		_set_target(shooter)
	last_seen = at

func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 0.001 else Vector3.ZERO


func _march_dir(to: Vector3, delta: float) -> Vector3:
	var dir := _flat(to - global_position)
	if Vector2(to.x - global_position.x, to.z - global_position.z).length() < (0.5 if leaving or (not errand.is_empty() and state == "advance") else 4.0):
		return Vector3.ZERO
	if _detour > 0.0:
		_detour -= delta
		dir = dir.rotated(Vector3.UP, deg_to_rad(70.0) * _detour_sign)
	return dir


# ---------------------------------------------------------------- squad cover

func _stance(low: bool) -> void:
	if crouching == low:
		return
	crouching = low
	var h := CoverSpot.LOW if low else HEIGHT
	_body.shape.height = h
	_body.position.y = h*.5

func _release_spot() -> void:
	cover = null
	_cover_phase = ""
	_stance(false)
	_search_in = rng.randf_range(.6,1.15)
	_seen_for = 0.
	_burst_left = 0
	_sight = Vector3.ZERO
	_think = 0.
	state = "hunt" if is_instance_valid(target) else "advance"

## Sends a supporter in (the director calls this when the rushers are dead).
func start_rush() -> void:
	role = "rush"
	if cover:
		_release_spot()

func _reserved(at: Vector3) -> bool:
	if _old_spot_left > 0. and _old_spot.distance_squared_to(at) < 4.:
		return true
	if not is_instance_valid(director):
		return false
	for mate in director.alive:
		if mate!=self and is_instance_valid(mate) and mate.cover and mate.cover.anchor.distance_squared_to(at)<2.25:
			return true
	return false

func _fire_range() -> float:
	return 50. if assignment and has_meta("marksman") else OPEN_FIRE

# Probe near the direction of travel at decision rate, never across the map.
# A useful face blocks the last known threat while low and offers a clear peek.
func _find_spot() -> void:
	_search_in = rng.randf_range(.56,.88)
	var to := _flat(last_seen-global_position)
	var space := get_world_3d().direct_space_state
	var chest := global_position+Vector3.UP*.88
	var enemy := last_seen+Vector3.UP*1.52
	var best := INF
	for angle in [0.,.31,-.31,.64,-.64,1.,-1.,1.35,-1.35]:
		var dir := to.rotated(Vector3.UP,angle)
		var hit := CoverSpot.ray(space,chest,chest+dir*8.)
		if hit.is_empty() or hit.normal.dot(to)>-.45:
			continue
		var spot := CoverSpot.new()
		if not spot.configure(space,hit,global_position.y) or spot.blocked:
			continue
		var d := spot.peek.distance_to(last_seen)
		if d<7. or d>_fire_range() or _reserved(spot.anchor):
			continue
		var hide := spot.anchor+Vector3.UP*.94
		if CoverSpot.ray(space,hide,enemy).get("collider")!=spot.wall:
			continue
		if not CoverSpot.ray(space,spot.peek+Vector3.UP*1.35*SCOUT_SCALE,enemy).is_empty():
			continue
		if not CoverSpot.ray(space,chest,hide).is_empty():
			continue
		var cost := spot.distance_to(global_position,false)+spot.distance_to(spot.peek,false)+absf(d-(38. if _fire_range()>OPEN_FIRE else 19.))*.25
		if cost < best:
			best = cost
			cover = spot
	if cover:
		state = "cover"
		_sheltered = true
		_cover_phase = "move"
		_peeks_left = PEEKS_PER_SPOT
		_phase_left = cover.distance_to(global_position,false)/3.+.85
		_blind_time = 0.
		_sight = Vector3.ZERO

func _duck() -> void:
	_cover_phase = "duck"
	_phase_left = rng.randf_range(DUCK_MIN,DUCK_MAX)
	_stance(true)
	_sight = Vector3.ZERO
	_burst_left = 0
	_seen_for = 0.

func _cover_dir(dt: float, speed: float) -> Vector3:
	if not is_instance_valid(target) or not target.is_alive() or not cover.intact(get_world_3d().direct_space_state):
		_release_spot()
		return Vector3.ZERO
	_look = _flat(last_seen-global_position)
	_phase_left -= dt
	_blind_time += dt
	var distance := _flat_dist(last_seen)
	if distance<6. or distance>maxf(_fire_range(),BREAK_FIRE) or _blind_time>5.+SUPPRESS_TIME:
		_release_spot()
		return Vector3.ZERO
	match _cover_phase:
		"move":
			if cover.distance_to(global_position,false)<.16:
				_blind_time = 0.
				_duck()
			elif _phase_left<=0.:
				_release_spot()
				return Vector3.ZERO
			else:
				_cover_fire(dt,false)  # shoots on the way there
		"duck":
			if _phase_left<=0.:
				# Moves up once it has fought from here a while, or if you can see behind it.
				var flanked: bool = cover.distance_to(global_position,false)<.22 and _sight_point(target)!=null
				if _peeks_left<=0 or flanked:
					_old_spot = cover.anchor
					_old_spot_left = SPOT_MEMORY
					_release_spot()
					return Vector3.ZERO
				if cover.distance_to(global_position,false)>.22:
					_release_spot()
					return Vector3.ZERO
				_stance(false)
				_cover_phase = "peek"
				_phase_left = 1.25
				_cycle_timer = 0.
		"peek":
			if _phase_left<=0.:
				_release_spot()
				return Vector3.ZERO
			if cover.distance_to(global_position,true)<.14 and _duck_pose<.2:
				_cover_phase = "burst"
				_phase_left = PEEK_TIME
				_bursts_left = rng.randi_range(PEEK_BURSTS_MIN,PEEK_BURSTS_MAX)
				_peeks_left -= 1
				_seen_for = maxf(0.,float(stats.get("reaction",.4))-PEEK_REACTION)
		"burst":
			var before := shots_fired
			var fired := _cover_fire(dt,true)
			if fired and shots_fired>before and _burst_left==0:
				_bursts_left -= 1
				_cycle_timer = COVER_BURST_PAUSE
			# With nothing to shoot at, look over the edge for a beat before ducking.
			if _bursts_left<=0 or _phase_left<=0. or (not fired and _phase_left<PEEK_TIME-.4):
				_duck()
	var exposed := _cover_phase in ["peek","burst"]
	return cover.motion(global_position,exposed,speed)/speed

## Shoots at whoever it can see, or (with `suppress`) at where it last saw them. Never follows
## an unseen player through a wall, and never fires through a teammate.
func _cover_fire(dt: float, suppress: bool) -> bool:
	var point = _sight_point(target)
	if point != null and global_position.distance_to(target.global_position)<=maxf(BREAK_FIRE,_fire_range()):
		last_seen = target.global_position
		_visible_point = point
		_blind_time = 0.
		if not _lane_clear(point):
			return false
		_shoot(dt,point,target)
		return true
	if not suppress or _blind_time>SUPPRESS_TIME:
		return false
	var spot := last_seen+Vector3.UP*1.2
	if not _lane_clear(spot):
		return false
	_shoot(dt,spot,null)
	return true

## No teammate in the way, and anything solid that is stands close to the mark.
func _lane_clear(point: Vector3) -> bool:
	var origin := global_position+Vector3.UP*1.35*SCOUT_SCALE
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,point,1|4,[get_rid()]))
	return hit.is_empty() or (not hit.collider.is_in_group(team_group) and hit.position.distance_to(point)<SUPPRESS_REACH)

func _engage_dir(delta: float) -> Vector3:
	var to := target.global_position - global_position
	var d := Vector2(to.x, to.z).length()
	var pref: Array = stats.get("preferred_range", [18, 40])
	var toward := _flat(to)
	var outer := minf(float(pref[1]), HOLD_FAR)
	var inner := minf(float(pref[0]), HOLD_NEAR)
	if role == "rush":
		# Close decisively while the other half of the squad covers the run.
		var flank := toward.cross(Vector3.UP)*_strafe_sign
		if d>8.:
			# Out wide and weaving once it's in the open, so the pair comes at you from both sides.
			var wide := .15
			if d<HOLD_FAR and _detour<=0.:
				wide = .5+.3*sin(_weave*4.2)
			return (_march_dir(target.global_position,delta)+flank*wide).normalized()
		return (flank*.5+toward*clampf((d-6.)*.45,-.8,.8)).limit_length(1.)
	var firing_distance:=_fire_range()
	if firing_distance>OPEN_FIRE:
		inner=32.
		outer=42.
	if d > firing_distance:
		return _march_dir(target.global_position, delta)
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = rng.randf_range(1.5, 3.0)
		_strafe_sign = -_strafe_sign
	# Blend into the orbit over the last few metres to avoid stuttering at the boundary.
	var lateral := toward.cross(Vector3.UP) * _strafe_sign * 0.5
	var close_in := smoothstep(outer - 1.0, firing_distance, d)
	var retreat := 1.0 - smoothstep(inner - 3.0, inner, d)
	return lateral.lerp(toward, close_in).lerp(-toward * 0.8, retreat)


## Walking into something: a wall gets shot down, terrain gets walked around.
func _check_stuck(dir: Vector3, delta: float) -> void:
	if state != "advance" and state != "hunt" and not (state == "engage" and (not _in_range or role=="rush")):
		_stuck = 0.0
		return
	var moving := Vector2(velocity.x, velocity.z).length()
	if dir.length() > 0.1 and moving < 0.6:
		_stuck += delta
	else:
		_stuck = maxf(_stuck - delta, 0.0)
	if _stuck < (.38 if role=="rush" else STUCK_TIME):
		return
	_stuck = 0.0
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 1.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 1.6, 1, [get_rid()]))
	# A runner caught on the end of a panel should clear the corner.
	# Continuous fortifications still require breaching.
	if role=="rush" and not hit.is_empty():
		var across := _flat(hit.normal).cross(Vector3.UP)
		for step in [1.,2.,3.]:
			for side in [1.,-1.]:
				var edge: Vector3 = from + across*step*side
				if not CoverSpot.ray(space,from,edge).is_empty():
					continue
				if CoverSpot.ray(space,edge,edge-_flat(hit.normal)*2.).is_empty():
					_detour_sign = signf(dir.signed_angle_to(across*side,Vector3.UP))
					_detour = .32+step*.28
					return
	if not hit.is_empty() and hit.collider and hit.collider.has_method("damage_fraction"):
		target_structure = hit.collider
		state = "breach"
	else:
		_detour = 2.0
		_detour_sign = -_detour_sign


# ---------------------------------------------------------------- shooting

func _shoot(delta: float, aim: Vector3, at: Node3D) -> void:
	_sight = aim
	_seen_for += delta
	if _seen_for < float(stats.get("reaction", 0.4)):
		return
	_cycle_timer -= delta
	if _cycle_timer <= 0.0:
		_cycle_timer = float(stats.get("burst_cycle", 1.25))
		_burst_left = int(stats.get("burst", 1))
		_burst_timer = 0.0
	if _burst_left <= 0:
		return
	_burst_timer -= delta
	if _burst_timer <= 0.0:
		_burst_left -= 1
		_burst_timer = float(stats.get("burst_gap", 0.12))
		fire_at(aim, at)


## One shot. Rolls the hit chance for the distance; a hit flies at the aim point, a miss
## goes wide. Whatever the bullet meets first takes the damage, so cover works.
func fire_at(aim: Vector3, at: Node3D) -> Dictionary:
	if crouching:
		return {}
	# Trace from inside the body: a barrel poking into a wall it's touching would miss it.
	var muzzle := global_position + Vector3.UP * 1.35 * SCOUT_SCALE
	var d := muzzle.distance_to(aim)
	if d > float(stats.get("range", 60.0)):
		return {}
	shots_fired += 1
	var chance := CombatData.chance_at(stats.get("hit_chance", []), d)
	if has_meta("marksman"): chance=maxf(chance,.42)
	if inspired: chance+=.06
	if get_meta("raider","")=="elite": chance+=.09
	if at and at.get("sprinting") == true:
		chance *= SPRINTING_TARGET_SCALE
	if cover:
		chance *= COVER_ACCURACY
	elif role == "rush" and Vector2(velocity.x,velocity.z).length() > 1.5:
		chance *= RUN_ACCURACY
	var is_structure: bool = at != null and at.has_method("damage_fraction")
	var end := aim
	if not is_structure and rng.randf() >= chance:
		var side := _flat(aim - muzzle).cross(Vector3.UP)
		end = aim + side * rng.randf_range(0.7, 1.6) * (1.0 if rng.randf() < 0.5 else -1.0) + Vector3.UP * rng.randf_range(-0.6, 0.9)
	var ray_end := muzzle + (end - muzzle).normalized() * (d + 2.0)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, ray_end, 1 | 2 | 4, [get_rid()]))
	_kick = 1.0
	rig.present(aim)
	var shot_from: Vector3 = rig.muzzle_position()
	if not hit.is_empty() and muzzle.distance_to(hit.position) < muzzle.distance_to(shot_from):
		shot_from = muzzle
	var landing: Vector3 = hit.position if not hit.is_empty() else ray_end
	var stage := get_tree().current_scene if get_tree().current_scene else get_tree().root
	if not hit.is_empty():
		var surface := Fx.surface_of(hit.collider)
		var face: Vector3 = hit.normal
		Bananas.shot(self, shot_from, landing, Fx.impact.bind(stage, landing, face, surface))
		Sfx.play(self, "splat", landing, -9.0, 0.2, 40.0)
	else:
		Bananas.shot(self, shot_from, landing)
	Fx.burst(self, "scout_discharge", shot_from, landing - shot_from)
	Sfx.play(self, "alien_shot", shot_from, -2.0, 0.1, 250.0)
	# A bullet that misses someone close by whistles past them.
	if at and at.is_in_group("humans") and (hit.is_empty() or hit.collider != at):
		var line_end: Vector3 = hit.position if not hit.is_empty() else ray_end
		var near := Geometry3D.get_closest_point_to_segment(at.global_position + Vector3.UP * 1.4, muzzle, line_end)
		if near.distance_to(at.global_position + Vector3.UP * 1.4) < 3.0:
			Sfx.play(self, "whiz", near, -4.0, 0.2, 15.0)
	if not hit.is_empty():
		var victim = hit.collider
		if victim and victim.has_method("take_damage") and not victim.is_in_group(team_group):
			var dmg := float(stats.get("damage", 9))
			if victim.has_method("damage_fraction"):
				dmg *= float(stats.get("structure_multiplier", 0.5))
			var info := {"source": self, "kind": "bullet"}
			if victim is WallDamage.Buildable:
				WallDamage.strike(victim, dmg, hit.position, hit.normal, info)
			else:
				victim.take_damage(dmg * punch * (1.6 if has_meta("marksman") else 1.), hit.position, hit.normal, info)
	return hit


# ---------------------------------------------------------------- knocked out, and looks

func _on_died(_info: Dictionary) -> void:
	cover = null
	if detached and director and director.has_method("release_detach"):
		director.release_detach(self)
	remove_from_group(team_group)
	remove_from_group("combatants")
	collision_layer = 0
	collision_mask = 1
	_stance(false)
	var motion := velocity
	velocity = Vector3.ZERO
	state = "dead"
	launcher_pose=0.
	set_meta("defender_ko",_info.get("defender",false))
	died.emit(self)
	if has_meta("raider"): Uniform.strip(self)
	rig.set_gun("")
	rig.fabric.set_instance_shader_parameter("outfit", -1.0)
	rig.bareheaded = true
	Sfx.play(self, "alien_die", global_position + Vector3.UP * 1.4, 0.0, 0.12, 120.0)
	Bananas.splat(self, aim_point(), Vector3.UP, true)
	var push := _hit_dir if _hit_dir.length()>.1 else -_flat(_look).normalized()
	if push.length()<.1: push = Vector3.BACK
	push = push.rotated(Vector3.UP,_impact_side*.21)
	var space := get_world_3d().direct_space_state
	var hip := global_position+Vector3.UP*.55
	# A wall at the soldier's back redirects the fall along its face.
	var stop := CoverSpot.ray(space,hip,hip+push*1.58)
	if not stop.is_empty():
		var along := Vector3.UP.cross(stop.normal).normalized()
		if along.length()>.5:
			if along.dot(push)<0.: along = -along
			push = (along+_flat(stop.normal)*.18).normalized()
	_knock = Knockout.start(self, rig, push, motion, DOWN_TIME - Knockout.FALL_TIME - 1.15, _impact_side if absf(_impact_side) > 0.1 else 0.3)
	_knock.quick_rise = true
	_knock.up.connect(_run_home)

## Seen enough. Leaves the gun, finds the bridge.
func _run_home() -> void:
	_knock = null
	if has_meta("gallery"):
		queue_free()
		return
	var encounter:=get_tree().get_first_node_in_group("raid")
	if has_meta("rally") and encounter and encounter.active and not encounter.retreating and encounter.soldiers.any(func(s):return s.who==self):
		remove_meta("rally")
		rig.fabric.set_instance_shader_parameter("outfit",0.)
		rig.bareheaded=false
		var kit=get_meta("raider","rifle")
		if kit=="rifle": rig.set_gun("hunting_rifle")
		else: Uniform.equip(self,kit)
		health.configure(stats)
		health.health*=.5
		state="advance"
		collision_layer=4
		collision_mask=1|2|4
		add_to_group(team_group)
		add_to_group("combatants")
		director.alive.append(self)
		encounter.report.knocked_out-=1
		leaving=false
		return
	if has_meta("rally"): get_tree().call_group("raid", "bag_for", self)
	leaving = true
	rig.set_gun("")
	_look = Vector3.FORWARD
	var away: Array = []
	if has_meta("boathouse"):
		var route_x:=maxf(176.,global_position.x+8.) if global_position.x>133. else global_position.x+6.
		if global_position.x>133.:away.append(Vector3(global_position.x,1.15,62))
		away.append(Vector3(route_x,1.15,62))
		away.append(Vector3(route_x+12.,1.,16.))
	else:
		get_tree().call_group("raid", "way_home", self, away)
	errand = away
	_detour = 0.0
	_stuck = 0.0
	var run := _flat(_next_waypoint()-global_position)
	velocity = run * RUN_HOME
	_look = run
	get_tree().create_timer(40.0, false).timeout.connect(queue_free)

func _after_knockout(delta: float) -> void:
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else -0.5
	if leaving:
		if has_meta("boathouse") and global_position.z<26.:
			queue_free()
			return
		if errand.is_empty() or global_position.z < (-521. if has_meta("ridge") else Pass.RL.bridge_foot().y - 45.0):
			if global_position.z < (-521. if has_meta("ridge") else Pass.RL.bridge_foot().y - 45.0):
				queue_free()
				return
			errand = [Vector3(global_position.x * 0.5, 0.0, global_position.z - 25.0)]
		var dir := _march_dir(_next_waypoint(), delta)
		var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(dir.x, dir.z) * RUN_HOME, ACCEL * delta)
		velocity.x = flat.x
		velocity.z = flat.y
		_look = dir if dir.length() > 0.1 else _look
		StepUp.try(self, delta, 0.5)
		move_and_slide()
		if dir.length() > 0.1 and Vector2(velocity.x, velocity.z).length() < 0.6:
			_stuck += delta
			if _stuck > 0.5:
				_stuck = 0.0
				_detour = 1.2
				_detour_sign = -_detour_sign
		_flinch = 0.0
		_sight = Vector3.ZERO
		_animate(delta)
	elif not is_on_floor():
		move_and_slide()


# Presentation only. The raid owns the launcher target and shot timing.
var launcher_target:=Vector3.ZERO
var launcher_pose:=0.
var _pose_elapsed:=0.
var _pose_frame:=-1
func _animate(delta: float) -> void:
	launcher_pose=maxf(launcher_pose-delta,0.)
	var facing=launcher_target-global_position if launcher_pose>0. else _look
	if facing.length() > 0.1:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-10.0 * delta))
	_flash = maxf(_flash - delta * 6.0, 0.0)
	_flinch = maxf(_flinch - delta * 3.22, 0.0)
	_kick = maxf(_kick - delta * 7.5, 0.0)
	_duck_pose = lerpf(_duck_pose,1. if crouching else 0.,1.-exp(-16.*delta))
	var camera := get_viewport().get_camera_3d()
	# Keep aiming, rotation and physics at full rate. Skeletons need one pose
	# per displayed frame at most. Stagger off-camera and far-away updates.
	_pose_elapsed+=delta
	var frame:=Engine.get_process_frames()
	if frame==_pose_frame: return
	if camera and _pose_frame>=0 and _pose_elapsed<.1 and (frame+get_instance_id())%3!=0:
		var distance_sq:=global_position.distance_squared_to(camera.global_position)
		if distance_sq>2500. or not camera.is_position_in_frustum(global_position+Vector3.UP): return
		if distance_sq>225. and _flash<=0. and _kick<=0. and _pose_elapsed<.05 and Engine.max_fps<=30: return
	_pose_frame=frame
	var pose_delta:=_pose_elapsed
	_pose_elapsed=0.
	var engaging := launcher_pose>0. or (state in ["engage","breach","cover"] and _sight != Vector3.ZERO)
	rig.update({
		"crouch": _duck_pose, "cover": _duck_pose,
		"velocity": velocity, "aiming": 1.0 if engaging else 0.0, "sprint": leaving,
		"aim_point": launcher_target if launcher_pose>0. else (_sight if engaging else aim_point()+_look*30.),
		"plant": camera!=null and is_on_floor() and global_position.distance_squared_to(camera.global_position)<625.,
		"ready": 1. if state in ["engage","cover","hunt","breach"] else 0.,
		"reaction": _impact_side*_flinch_envelope(),
		"flash": _flash, "recoil": _kick, "flinch": _flinch_lean(),
	}, pose_delta)


func _flinch_envelope() -> float:
	var t := 1.-_flinch
	return smoothstep(0.,.14,t)*(1.-smoothstep(.14,1.,t))

## A sharp shoulder strike followed by a smaller check in the other direction.
func _flinch_lean() -> float:
	if _flinch <= 0.0:
		return 0.0
	var k := _flinch_envelope()*(1. if _impact_high else .66)-.17*sin(PI*_flinch)
	# Hit from the front leans back, from behind leans forward.
	var facing := Vector3(-sin(visual.rotation.y), 0, -cos(visual.rotation.y))
	var from_front := -signf(facing.dot(_hit_dir)) if _hit_dir.length() > 0.1 else 1.0
	return .29 * k * from_front


const Uniform=preload("res://scripts/anim/army_uniform.gd")
const OFFICER := preload("res://assets/models/characters/cast/officer.scn")
const SOLDIERS := [preload("res://assets/models/characters/cast/soldier_a.scn"),
	preload("res://assets/models/characters/cast/soldier_b.scn"), preload("res://assets/models/characters/cast/soldier_c.scn")]
const PLUMES := [Color("e5281f"), Color("fff6e0"), Color("ffc21a"), Color("3fbf45")]

func _build_visual() -> void:
	visual = Node3D.new()
	visual.name = "AlienVisual"
	add_child(visual)
	var pick := absi(hash(name))
	var actor: Skeleton3D = (OFFICER if officer else SOLDIERS[pick%SOLDIERS.size()]).instantiate()
	visual.add_child(actor)
	actor.get_node("Tailored").set_instance_shader_parameter("plume", PLUMES[(pick/7)%PLUMES.size()])
	actor.rotation.y = PI
	actor.scale = Vector3.ONE * SCOUT_SCALE
	rig = preload("res://scripts/anim/frontier_rig.gd").new()
	visual.add_child(rig)
	rig.setup(actor,true)
