extends Node3D
## Spawns aliens and tracks a wave. A wave is over only when every alien sent is dead
## (docs/alien-combat-spec.md, "Waves"). The night clock will call start_wave() later;
## for now debug keys do.

signal wave_started(count: int)
signal wave_cleared
signal alive_changed(count: int)
## The first alien of a marching horde reached the settlement.
signal horde_arrived

## At most this many column aliens chase someone at once: a quarter of the column, max 8.
const DETACH_MAX := 8

const Pass := preload("res://scripts/world/ranch_pass.gd")
const AlienScript = preload("res://scripts/combat/alien.gd")
const Content = preload("res://scripts/core/content.gd")

var alive: Array = []

func _ready() -> void:
	add_to_group("combat_director")
var wave_active := false
var horde_marching := false
var _detach_budget := 0
var _detached: Array = []

## Spawns `count` aliens of `kind` scattered around `center`, marching on `goal`.
func spawn_squad(kind: String, count: int, center: Vector3, goal: Vector3, spread: float = 12.0, seed_base := 0, orders:Array=[]) -> Array:
	var made: Array = []
	var space := get_world_3d().direct_space_state
	for i in range(count):
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		var p := center + Vector3(cos(a) * r, 0, sin(a) * r)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 500, p.z), Vector3(p.x, -300, p.z), 1))
		p.y = (hit.position.y if not hit.is_empty() else center.y) + 0.1
		var alien := CharacterBody3D.new()
		alien.set_script(AlienScript)
		# Deterministic simulation tests must seed before _ready draws its initial timers.
		if seed_base != 0:
			alien.rng_seed = seed_base + i
		alien.setup(kind, goal)
		alien.director = self
		alien.officer = (orders[i].kind=="officer") if orders else (i==0 and count>1)
		if count>1 and kind=="assault":
			alien.role = "support" if i%2==0 else "rush"
		alien.name = "%s_%d" % [kind, alive.size() + i]
		alien.position = p
		add_child(alien)
		alien.died.connect(_on_alien_died)
		alive.append(alien)
		if alien.role == "rush":
			alien._strafe_sign = 1.0 if i % 4 == 1 else -1.0  # alternate sides, to pin you between them
		made.append(alien)
	alive_changed.emit(alive.size())
	return made

## Spawns a whole night's horde from the spreadsheet's Hordes tab.
func start_wave(night: int, center: Vector3, goal: Vector3) -> int:
	var row := Content.horde_for_night(night)
	var counts: Dictionary = row.get("counts", {})
	var total := 0
	for kind in counts:
		var n := int(counts[kind])
		if n <= 0:
			continue
		if kind != "assault":
			push_warning("%s aliens aren't implemented yet; sending Assault instead" % kind)
		for alien in spawn_squad("assault", n, center, goal, 25.0):
			alien.column = true
			alien.arrived = true  # debug wave: already at the settlement, fights right away
		total += n
	wave_active = total > 0
	wave_started.emit(total)
	return total

## Sends a night's horde out of the Hive, split between the march routes
## (data/day/routes.json, converted to Godot points by the caller). It marches at one
## pace and only fights properly once it reaches the settlement.
func start_march(night: int, routes: Array, goal: Vector3) -> int:
	var row := Content.horde_for_night(night)
	var counts: Dictionary = row.get("counts", {})
	var total := 0
	for kind in counts:
		total += int(counts[kind])
	if total <= 0 or routes.is_empty():
		return 0
	var made: Array = []
	for r in range(routes.size()):
		var points: Array = routes[r]
		var share := total / routes.size() + (1 if r < total % routes.size() else 0)
		for alien in spawn_squad("assault", share, points[0], goal, 18.0):
			alien.column = true
			alien.route = points.slice(1)
			_assign_road(alien,made.size())
			made.append(alien)
	_detach_budget = mini(DETACH_MAX, ceili(made.size() / 4.0))
	_detached.clear()
	wave_active = true
	horde_marching = true
	wave_started.emit(made.size())
	return made.size()

func _assign_road(alien: CharacterBody3D, index: int) -> void:
	if not get_tree().has_group("ranch_terrain"): return
	alien.follow_pass = true
	alien.lane_offset = (index%3-1)*1.36

## A small party (the Day 1 scouts) marching from `start` through `route` to `goal`,
## counted as tonight's wave.
func start_party(count: int, start: Vector3, route: Array, goal: Vector3, local_attack:=false, orders:Array=[]) -> Array:
	var in_cut := not local_attack and get_tree().has_group("ranch_terrain") and start.z>=Pass.NORTH and start.z<Pass.TURN
	if in_cut: start.x=Pass.x_at(start.z)
	var made := spawn_squad("assault", count, start, goal, 1.4 if in_cut else 10.0,0,orders)
	for i in made.size():
		var alien: CharacterBody3D = made[i]
		if not local_attack: _assign_road(alien,i)
		alien.column = true
		alien.route = route.duplicate()
	_detach_budget = mini(DETACH_MAX, ceili(made.size() / 4.0))
	_detached.clear()
	wave_active = true
	horde_marching = true
	wave_started.emit(made.size())
	return made

func request_detach(alien: Node) -> bool:
	if _detached.has(alien):
		return true
	if _detached.size() >= _detach_budget:
		return false
	_detached.append(alien)
	return true

func release_detach(alien: Node) -> void:
	_detached.erase(alien)

func detached_count() -> int:
	return _detached.size()

func on_alien_arrived(_alien: Node) -> void:
	if horde_marching:
		horde_marching = false
		horde_arrived.emit()

## Removes an alien without a death (bands left far behind).
func despawn(alien: Node) -> void:
	alive.erase(alien)
	_detached.erase(alien)
	alien.queue_free()
	alive_changed.emit(alive.size())
	_check_cleared()

## Every alien within earshot of a gunshot learns where the shooter is.
func gunshot(shooter: Node3D, at: Vector3) -> void:
	for alien in alive:
		if is_instance_valid(alien):
			alien.hear_shot(shooter, at)

## With the rushers dead, a third of the aliens still fighting from cover charge instead.
func _keep_pressure() -> void:
	var living := alive.filter(func(a): return is_instance_valid(a) and a.is_alive())
	if living.any(func(a): return a.role == "rush"):
		return
	var waiting := living.filter(func(a): return a.role == "support" and not a.assignment)
	for i in ceili(waiting.size() / 3.0):
		waiting[i].start_rush()

func _on_alien_died(alien: Node) -> void:
	alive.erase(alien)
	_keep_pressure()
	alive_changed.emit(alive.size())
	_check_cleared()

func _check_cleared() -> void:
	if alive.filter(func(a): return a.column).is_empty() and wave_active:
		wave_active = false
		horde_marching = false
		wave_cleared.emit()
