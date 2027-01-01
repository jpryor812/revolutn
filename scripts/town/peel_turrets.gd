extends Node
## The Peel turret: a swivelling banana gun that somebody has to stand behind.
## Carry crates to it (E) to load it, 120 bananas at most. You work it with E and the left mouse
## button; during a raid a free guard does it by themself. Fifteen hits break it (buildable.gd),
## and it's repaired in build mode (build_mode.gd). Auto turrets are community.gd's.

signal discharge(piece: Node3D, operator_name: String, rounds: int, hit: bool)
const VL = preload("res://scripts/world/village_layout.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const CAPACITY := 120
const STAND := 1.65              # how far behind the middle whoever works it stands
const Mortar=preload("res://scripts/town/mortar.gd")
const RANGE:=45.
const AUTO_RANGE:=35.
const BAY_RANGE:=145.  # Dedicated tutorial set piece in the bay.
var arc:MeshInstance3D
var scope:=Camera3D.new()
var sight:=preload("res://scripts/town/gatling_sight.gd").new()
const GUARD_RANGE := RANGE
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
	player.load_emplacement=load_six
	var revolver: Dictionary = player.weapon_stats("38_revolver")
	_rate = 3.125
	add_child(scope)
	scope.fov=44
	scope.current=false
	var layer:=CanvasLayer.new()
	add_child(layer)
	layer.add_child(sight)
	sight.hide()
	_damage = float(revolver.damage)
	process_physics_priority = 5   # after the player has moved

## Turrets have no names, so they're known by where they stand.
static func key(piece: Node3D) -> String:
	return "%d,%d" % [roundi(piece.global_position.x * 2.0), roundi(piece.global_position.z * 2.0)]

func all() -> Array:
	return (g.community.structures.get("hand_peel", [])+g.community.structures.get("mortar",[])).filter(func(n): return is_instance_valid(n) and not n.is_queued_for_deletion())

static func is_mortar(piece) -> bool:
	return piece.def.base_id=="mortar"

static func ammo_cost(piece) -> int:
	return Mortar.COST if is_mortar(piece) else 1

static func reach(piece) -> float:
	if is_mortar(piece): return Mortar.RANGE
	if piece.def.base_id=="auto_peel": return AUTO_RANGE
	return RANGE if piece.player_built else BAY_RANGE

static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z) - VL.RL.CENTER

# Mortar crews can dial in a marked enemy battery beyond their ordinary
# range. A Gatling only gets extended range against the siege machinery.
func _siege() -> bool:
	return g.main.standalone and g.world.raid.active and g.main.estate.siege.pending()

func _ready_fraction(piece) -> float:
	if not g.main.standalone or not piece.player_built or not piece.has_method("efficiency"):
		return 1. if piece.health>0. else 0.
	return piece.efficiency()

func _tech(key:String) -> bool:
	return g.main.standalone and g.town.civic.get("estate",{}).get(key,false)

func battery_range(piece) -> float:
	if piece.def.base_id=="auto_peel": return AUTO_RANGE
	return Mortar.BATTERY_RANGE if is_mortar(piece) or (_tech("coastal") and piece.rounds>=3) else 145.

# The researched cannon sits beside the original rotating Gatling barrel.
# Keep both on the same pivot and feed, including after a saved game loads.
func _mount_cannon(piece):
	if piece.def.base_id!="hand_peel" or not piece.head or piece.head.has_node("Coastal"): return
	var art=preload("res://scripts/town/town_art.gd")
	var frame=preload("res://scripts/town/district_art.gd")
	var mount=frame.node(piece.head,Vector3(.47,0,0))
	mount.name="Coastal"
	frame.block(mount,Vector3(-.15,0,-.25),Vector3(.6,.38,.72),"245447")
	var barrel=frame.node(mount)
	barrel.name="Barrel"
	var turn=Vector3(PI*.5,0,0)
	art._tube(barrel,.18,.13,2.4,"233747",Vector3(0,0,-1.3),turn)
	for z in [-.58,-1.12,-2.36]:
		art._tube(barrel,.21,.21,.13,"e0ac49",Vector3(0,0,z),turn)
	art._tube(barrel,.177,.177,.22,"54717a",Vector3(0,0,-2.53),turn)
	art._tube(barrel,.13,.13,.012,"0d1923",Vector3(0,0,-2.646),turn)
	frame.bake(barrel)

func _battery_target(piece) -> Node3D:
	if not _siege(): return null
	var at:Vector3=piece.head.global_position
	var best:Node3D
	var score:=INF
	for target in g.main.estate.siege.targets():
		var point:Vector3=target.aim_point()
		var d:=at.distance_to(point)
		if d>battery_range(piece): continue
		if is_mortar(piece):
			if not Mortar.eligible(at,point,battery_range(piece)): continue
		else:
			var query=PhysicsRayQueryParameters3D.create(at,point,1|4,[piece.get_rid()])
			if piece.get_world_3d().direct_space_state.intersect_ray(query).get("collider")!=target: continue
		# Prefer the firing parts. Don't waste five bananas on a hull when
		# a single mortar shell could silence the last surviving turret.
		if target.kind=="hull": d+=500.
		if target.kind=="crew": d+=50.
		if d<score:
			best=target
			score=d
	return best

## Where to stand to aim it along `dir` (hilltop-local).
static func stand(piece: Node3D, dir: Vector3) -> Vector2:
	return flat(piece.global_position) - Vector2(dir.x, dir.z).normalized() * STAND

static func facing(piece: Node3D) -> Vector3:
	return -piece.head.global_basis.z

# ---------------------------------------------------------------- loading and manning

func usable() -> Array:
	return all()+get_tree().get_nodes_in_group("village_guns").filter(func(n):return not n.get_parent().is_queued_for_deletion())

func remember(piece):
	if piece.has_meta("work"): piece.get_meta("work").rounds=piece.rounds

func load_six() -> bool:
	if not g.world.live or g.world.carried>0 or player.dead or player._building() or g.main.company.riding: return false
	var closest=gun
	if not is_instance_valid(closest):
		var distance:=3.2
		for piece in usable()+g.community.structures.get("auto_peel",[]):
			if not is_instance_valid(piece) or _ready_fraction(piece)<=0.: continue
			var d:float=player.global_position.distance_to(piece.global_position)
			if d<=distance:
				closest=piece
				distance=d
	if not is_instance_valid(closest): return false
	if closest.rounds+6>CAPACITY:
		g.main.hud.toast("Turret needs six empty spaces")
	elif int(player.ammo.get("bananas",0))<6:
		g.main.hud.toast("Need 6 spare bananas")
	else:
		player.add_ammo("bananas",-6)
		closest.rounds+=6
		remember(closest)
		if closest==gun: sight.feed(closest.rounds)
		Sfx.play(closest,"reload",closest.global_position+Vector3.UP,-3.,.05,40.)
		g.main.hud.toast("Loaded 6 bananas • %d / %d"%[closest.rounds,CAPACITY])
	return true

func interactions(add: Callable) -> void:
	for piece in usable():
		var at := flat(piece.global_position)
		if absf(player.global_position.y - piece.global_position.y) > 2.5: continue
		var key := "turret" + str(piece.key)
		if _ready_fraction(piece)<=0.:
			add.call(key, "Turret offline   •   Press B and aim at it to repair", at, 3.2, 0.0, g.main.build_mode.set_enabled.bind(true))
		elif g.world.carried > 0:
			if piece.rounds + g.town.shots_per_crate() > CAPACITY:
				add.call(key, "Turret full   •   %d of %d bananas" % [piece.rounds, CAPACITY], at, 3.2, 0.0, g.main.hud.toast.bind("No room for a whole crate yet"), -3.0)
			else:
				add.call(key, "Load the turret   •   %d of %d bananas" % [piece.rounds, CAPACITY], at, 3.2, 0.0, load_carried.bind(piece), -3.0)
		elif piece.rounds < ammo_cost(piece):
			add.call(key, "Turret empty   •   R to load six bananas", at, 3.2, 0.0, g.main.hud.toast.bind("R loads six spare bananas, or bring a crate"))
		else:
			add.call(key, "Use %s   •   %d of %d bananas   •   R loads 6" % [piece.def.name,piece.rounds, CAPACITY], at, 3.2, 0.0, man.bind(piece), -1.0)

func load_carried(piece: Node3D) -> void:
	var id: int = g.world.carried
	if id <= 0 or _ready_fraction(piece)<=0. or piece.rounds + g.town.shots_per_crate() > CAPACITY: return
	if not g.town.load_crate(id, "turret"): return
	g.world.carried = 0
	piece.rounds += g.town.shots_per_crate()
	remember(piece)
	Sfx.play(piece, "reload", piece.global_position + Vector3.UP, -3.0, 0.05, 40.0)
	g.main.hud.toast("Turret loaded   •   %d of %d bananas" % [piece.rounds, CAPACITY])

func man(piece: Node3D) -> void:
	if _ready_fraction(piece)<=0. or player.dead or g.main.company.riding: return
	gun = piece
	player.mounted = true
	player.visual.hide()
	scope.global_transform=Transform3D(player.orbit.global_basis,gun.head.global_position+Vector3.UP*.5-player.orbit.global_basis.z*.68)
	scope.make_current()
	sight.feed(gun.rounds)
	sight.show()
	player._leave_cover()
	_walked_off = false
	_cool = 0.25
	for p in g.town.people:
		if p.get("turret") == piece: _free(p)

func leave() -> void:
	if gun!=null:
		player.visual.show()
		if scope.current: player.player_camera.make_current()
	sight.hide()
	if is_instance_valid(arc): arc.hide()
	gun = null
	player.mounted = false

func prompt() -> String:
	if _siege() and is_mortar(gun): return "Leave mortar   •   Aim at battery up to 220 m   •   %d shells"%int(gun.rounds/5)
	if _siege() and _tech("coastal") and gun.rounds>=3: return "Leave cannon   •   3 per heavy shot   •   %d bananas"%gun.rounds
	if is_mortar(gun): return "Leave mortar   •   Aim at ground 12–80 m   •   %d shells"%int(gun.rounds/5)
	if _siege() and _tech("coastal"): return "Leave cannon   •   R loads 6   •   Light fire only until reloaded"
	if _siege(): return "Leave Gatling   •   145 m vs batteries   •   %d bananas"%gun.rounds
	return "Leave the Gatling   •   Hold fire   •   %d bananas" % gun.rounds

func _physics_process(dt: float) -> void:
	if not g.world.live: return
	_think -= dt
	if _think <= 0.0:
		_think = 0.5
		_post_guards()
	if gun == null: return
	if not is_instance_valid(gun) or gun.is_queued_for_deletion() or _ready_fraction(gun)<=0. or player.dead or not player.active or player._building():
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
	scope.global_transform=Transform3D(player.orbit.global_basis,gun.head.global_position+Vector3.UP*.5-player.orbit.global_basis.z*.68)
	var point := _player_aim()
	turn(gun, point, dt)
	if is_mortar(gun):
		arc=Mortar.preview(g.world,arc,gun.head.global_position+Vector3.UP*.9,point,_mortar_range(point))
	_cool -= dt*_ready_fraction(gun)
	if player.intent.fire and _cool <= 0.0:
		_cool = maxf(_cool, -dt) + (.8 if g.town.learned(9) else 1.) / _rate   # carries the odd fraction of a frame over
		if gun.rounds < ammo_cost(gun):
			_cool = 0.6
			Sfx.play(player, "empty", gun.global_position + Vector3.UP, -6.0, 0.05, 20.0)
			g.main.hud.toast("Turret empty. Carry a banana crate to it")
			return
		var gunsmith: float = 1.0 + 0.15 * g.community.rank("Gunsmith")
		var hit := shoot(gun, point, player, _damage * gunsmith)
		if hit.get("heavy",false): _cool=1.45
		if is_mortar(gun):
			if not hit.get("launched",false):
				g.main.hud.toast("Aim at the ground between 12 and 80 metres")
				return
			_cool=Mortar.RELOAD
		player.add_shake(0.09)
		var who = hit.get("collider")
		if hit.get("enemy", false):
			var kind := "kill" if not is_instance_valid(who) or not who.is_alive() else "hit"
			g.main.hud.hitmarker(kind)
			Sfx.play_ui(player, "hitmarker" if kind == "hit" else kind, -10.0)

func _mortar_range(point:Vector3) -> float:
	if _siege():
		for part in g.main.estate.siege.targets():
			if point.distance_squared_to(part.aim_point())<4.: return Mortar.BATTERY_RANGE
	return Mortar.RANGE

func _player_aim() -> Vector3:
	var cam: Transform3D = scope.get_camera_transform()
	var far:float=105. if is_mortar(gun) else reach(gun)
	if _siege():
		far=battery_range(gun)
		if is_mortar(gun):
			# Mortars arc over low cover. Snap the preview to the nearest
			# marked gun within two degrees of the reticle.
			var lock:=Vector3.INF
			var dot:=cos(deg_to_rad(2.))
			for part in g.main.estate.siege.targets():
				var point:Vector3=part.aim_point()
				# A mortar can see a broadside through the rangefinder even
				# when a roof hides its waterline. Test the length of the hull,
				# leaving the high turrets individually selectable.
				var sight=point
				if part.kind=="hull":
					sight=Geometry3D.get_closest_points_between_segments(
						cam.origin,cam.origin-cam.basis.z*far,
						part.to_global(Vector3(-26.,2.,0.)),part.to_global(Vector3(26.,2.,0.)))[1]
				var aim:float=-cam.basis.z.dot(cam.origin.direction_to(sight))
				if aim>dot:
					dot=aim
					lock=point
			if lock.is_finite(): return lock
	var to := cam.origin - cam.basis.z * far
	var ray := PhysicsRayQueryParameters3D.create(cam.origin, to, 1 | 4, [player.get_rid(), gun.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	# Something between the camera and the gun isn't what you're aiming at.
	if hit.is_empty() or (hit.position - gun.global_position).dot(-cam.basis.z) < 1.5: return to
	# The broadside and conning tower extend beyond the center lock. Aiming
	# at any visible part of the ship is a valid long-range mortar solution.
	if is_mortar(gun) and hit.collider.is_in_group("siege_targets"): return hit.collider.aim_point()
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
	if _ready_fraction(piece)<=0 or piece.rounds<ammo_cost(piece): return {"enemy":false}
	if is_mortar(piece):
		var battery_state:Dictionary=g.main.estate.siege.data if _siege() else {}
		var launched:=Mortar.launch(piece,point,by,by!=player,damage,_mortar_range(point),_tech("piercing"),battery_state)
		if launched:
			discharge.emit(piece,"player" if by==player else "guard",Mortar.COST,false)
			Sfx.play(piece,"shot",piece.global_position,-1.,.08,300.)
			if by==player: sight.feed(piece.rounds)
		return {"enemy":false,"launched":launched}
	var distance:=reach(piece)
	if _siege(): distance=battery_range(piece)
	piece.rounds -= 1
	remember(piece)
	piece.barrel = -piece.barrel
	if piece.rotor:
		piece.create_tween().tween_property(piece.rotor,"rotation:z",PI/3,.22).as_relative().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var head: Node3D = piece.head
	var dir: Vector3 = (point - head.global_position).normalized()
	var muzzle: Vector3 = head.global_position + dir * 1.0 + head.global_basis.x * 0.2 * piece.barrel
	dir = (point - muzzle).normalized()
	var query := PhysicsRayQueryParameters3D.create(head.global_position, head.global_position + dir * distance, 1 | 4, [piece.get_rid()])
	if by==player:
		sight.feed(piece.rounds)
		query.from=scope.global_position
		query.to=query.from-scope.global_basis.z*distance
		query.exclude=[piece.get_rid(),player.get_rid()]
	var hit: Dictionary = piece.get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.position if not hit.is_empty() else head.global_position + dir * reach(piece)
	var who = hit.get("collider")
	var battery:bool=who!=null and who.is_in_group("siege_targets")
	if not battery and who!=null and query.from.distance_to(end)>reach(piece):
		who=null
		hit.clear()
		end=query.from+query.from.direction_to(query.to)*reach(piece)
	var enemy: bool = battery or (who != null and who.is_in_group("aliens"))
	var heavy:bool=battery and _tech("coastal") and piece.rounds>=2
	if heavy:
		piece.rounds-=2
		remember(piece)
		if by==player: sight.feed(piece.rounds)
		hit.heavy=true
		_mount_cannon(piece)
		var barrel=piece.head.get_node_or_null("Coastal/Barrel")
		if barrel:
			muzzle=barrel.to_global(Vector3(0,0,-2.65))
			barrel.position.z=.38
			barrel.create_tween().tween_property(barrel,"position:z",0.,.4)
	var mark: Vector3 = hit.get("normal", Vector3.UP)
	var world: Node3D = g.world
	Bananas.shot(piece, muzzle, end, func(): if not hit.is_empty(): Bananas.splat(world, end, mark, enemy), 3. if heavy else 1.2)
	Fx.burst(piece, "muzzle_revolver", muzzle, dir)
	Sfx.play(piece, "rifle" if heavy else "shot", muzzle, -3.0, 0.12, 300.0)
	get_tree().call_group("combat_director", "gunshot", by, by.global_position)

	if battery:
		who.take_damage(damage*(4. if heavy else 1.),hit.position,mark,{"defender":by!=player,"source":by,"kind":"coastal","ap":_tech("piercing")})
		if heavy: preload("res://scripts/estate/blast.gd").burst(world,end,3.)
	elif enemy: who.take_damage(damage, hit.position, mark, {"defender": by!=player, "source": by, "kind": "bullet"})
	discharge.emit(piece,"player" if by==player else "guard",3 if heavy else 1,enemy)
	hit["enemy"] = enemy
	return hit

# ---------------------------------------------------------------- guards

## In a raid each loaded turret gets the nearest guard who isn't up a tower.
func _post_guards() -> void:
	var town: RefCounted = g.town
	var guards: Array = town.home_guards()
	var fighting: bool = town.alarm and not g.world.raid.opening
	town.stations = {}
	for piece in all():
		if _tech("coastal"): _mount_cannon(piece)
		town.stations[key(piece)] = stand(piece, facing(piece))
	for p in town.people:
		if not p.has("turret"): continue
		var mine = p.turret
		if not fighting or not guards.has(p) or p.bonked > 0.0 or not is_instance_valid(mine) or _ready_fraction(mine)<=0. or mine.rounds < ammo_cost(mine) or mine == gun:
			_free(p)
	if not fighting: return
	for piece in all():
		if _ready_fraction(piece)<=0. or piece.rounds < ammo_cost(piece) or piece == gun or guards.any(func(p): return p.get("turret") == piece): continue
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
	if not is_instance_valid(piece) or _ready_fraction(piece)<=0.: return false
	if p.moving or p.pos.distance_to(flat(piece.global_position)) > STAND + 1.4: return false
	if is_mortar(piece):
		target=mortar_target(piece)
	elif _siege() and (not target or target.global_position.distance_to(piece.global_position)>GUARD_RANGE):
		target=_battery_target(piece)
	var point: Vector3 = target.aim_point() if target else piece.head.global_position + facing(piece) * 20.0
	if target: turn(piece, point, dt)
	p.shelter = stand(piece, facing(piece))
	p.pos = p.pos.move_toward(p.shelter, 3.0 * dt)
	var ready_in: float = float(piece.get_meta("cool", 0.0)) - dt*_ready_fraction(piece)
	piece.set_meta("cool", ready_in)
	if target == null or ready_in > 0.0 or piece.rounds < ammo_cost(piece): return true
	var d: float = piece.head.global_position.distance_to(point)
	if d > (battery_range(piece) if target.is_in_group("siege_targets") else reach(piece)) or facing(piece).dot((point - piece.head.global_position).normalized()) < 0.97: return true
	if not is_mortar(piece) and not target.is_in_group("siege_targets") and randf() >= body.hit_chance(d):
		point += Vector3(randf_range(-1, 1), randf_range(-0.2, 0.8), randf_range(-1, 1)).normalized() * randf_range(0.7, 1.5)
	var hit := shoot(piece, point, body, _damage)
	if hit.enemy: body.hits += 1
	if hit.get("heavy",false):
		piece.set_meta("cool",1.45)
		body.shots_fired+=1
		return true
	body.shots_fired += 1
	if is_mortar(piece):
		piece.set_meta("cool",Mortar.RELOAD)
		return true
	var n: int = int(piece.get_meta("burst", 0)) + 1
	piece.set_meta("burst", n % BURST)
	piece.set_meta("cool", 1.0 / _rate + (BREATH if n >= BURST else 0.0))
	return true

# Evaluate clusters at most twice per second, including targets beyond rifle sight.
func mortar_target(piece) -> Node3D:
	var until:=int(piece.get_meta("target_until",0))
	if Time.get_ticks_msec()<until:
		var cached=piece.get_meta("cluster",null) if piece.has_meta("cluster") else null
		if is_instance_valid(cached) and cached.is_alive(): return cached
		return null
	piece.set_meta("target_until",Time.get_ticks_msec()+500)
	var battery=_battery_target(piece)
	if battery:
		piece.set_meta("cluster",battery)
		return battery
	var candidates:=get_tree().get_nodes_in_group("aliens").filter(func(x):return x.is_alive() and Mortar.eligible(piece.global_position,x.global_position))
	var best:Node3D
	var score:=0
	for target in candidates:
		var hits:=0
		for other in candidates:
			if target.global_position.distance_squared_to(other.global_position)<=Mortar.RADIUS*Mortar.RADIUS: hits+=1
		if hits>score:
			score=hits
			best=target
	piece.set_meta("cluster",best)
	return best

func automatic(piece,foe) -> bool:
	if not is_instance_valid(foe) or not foe.is_alive() or _ready_fraction(piece)<=0. or not g.community.live.has(piece): return false
	var origin:Vector3=piece.head.global_position
	var point:Vector3=foe.aim_point()
	if origin.distance_to(point)>AUTO_RANGE: return false
	var ray:=PhysicsRayQueryParameters3D.create(origin,point,1|4,[piece.get_rid()])
	var contact:Dictionary=piece.get_world_3d().direct_space_state.intersect_ray(ray)
	if contact.get("collider")!=foe: return false
	var c:Dictionary=g.town.civic
	if int(c.get("turret_stock",0))<=0:
		if not g.town.fire_crate("turret"): return false
		c.turret_stock=g.town.shots_per_crate()
	c.turret_stock-=1
	piece.rounds=1
	turn(piece,point,1.)
	shoot(piece,point,piece,14.)
	return true
