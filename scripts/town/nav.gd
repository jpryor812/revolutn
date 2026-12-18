extends Node
## Finds ways around the village for people, soldiers and anyone else on foot: a 1 m grid
## over the hilltop, the road and the dock, tested against the real colliders. Building or
## scrapping something marks it dirty and it's re-read a slice at a time, without a hitch.
## Everything in and out is hilltop-local metres (village_layout.gd).

const RL = preload("res://scripts/world/ranch_layout.gd")
var AREA := Rect2i(-42, -92, 84, 236)
const CLEARANCE := 0.34
const SLICE := 96               # cells re-read per physics frame
const STEEP := 0.85               # metres of rise per metre: nobody walks up this

var grid := AStarGrid2D.new()
var height: Callable              # (world x, world z) -> ground height
var depth := Callable()           # (world x, world z) -> water depth
var _at := -1                     # next cell to re-read, -1 = up to date
var _again := false
var _shape := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()

func setup(ground: Callable, water := Callable()) -> void:
	height = ground
	depth = water
	grid.region = AREA
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	_shape.radius = CLEARANCE
	_query.shape = _shape
	_query.collision_mask = 1

var dirty := {}

func invalidate_near(body: Node3D) -> void:
	for shape: CollisionShape3D in body.find_children("*","CollisionShape3D",true,false):
		if not shape.shape: continue
		var box := shape.shape as BoxShape3D
		var local := AABB(-box.size*.5,box.size) if box else shape.shape.get_debug_mesh().get_aabb()
		var bounds: AABB = shape.global_transform * local
		var low := Vector2i((Vector2(bounds.position.x,bounds.position.z)-RL.CENTER).floor())-Vector2i.ONE
		var high := Vector2i((Vector2(bounds.end.x,bounds.end.z)-RL.CENTER).ceil())+Vector2i.ONE
		for x in range(low.x,high.x+1):
			for z in range(low.y,high.y+1):
				var c := Vector2i(x,z)
				if AREA.has_point(c): dirty[c]=true

func rescan() -> void:
	if _at >= 0:
		_again = true
	else:
		_at = 0

func scan_now() -> void:
	_at = 0
	while _at >= 0:
		_slice(100000)

func ready_to_use() -> bool:
	return _at < 0 and dirty.is_empty()

func _physics_process(_dt: float) -> void:
	if not dirty.is_empty():
		var space := get_viewport().get_world_3d().direct_space_state
		for c in dirty.keys().slice(0,SLICE):
			grid.set_point_solid(c,_blocked(space,c))
			dirty.erase(c)
	elif _at >= 0:
		_slice(SLICE)

func _slice(cells: int) -> void:
	var space := get_viewport().get_world_3d().direct_space_state
	var total := AREA.size.x * AREA.size.y
	for n in cells:
		if _at >= total:
			_at = 0 if _again else -1
			_again = false
			return
		var c := AREA.position + Vector2i(_at % AREA.size.x, _at / AREA.size.x)
		grid.set_point_solid(c, _blocked(space, c))
		_at += 1

func _blocked(space: PhysicsDirectSpaceState3D, c: Vector2i) -> bool:
	var w := RL.to_world(Vector2(c))
	var y: float = height.call(w.x, w.y)
	for d in [Vector2(0.5, 0), Vector2(0, 0.5)]:
		if absf(float(height.call(w.x + d.x, w.y + d.y)) - float(height.call(w.x - d.x, w.y - d.y))) > STEEP:
			return true
	if depth.is_valid() and float(depth.call(w.x, w.y)) > 1.1:
		return true
	# Knee and chest height, so doorways and low walls both read right.
	for h in [0.78, 1.35]:
		_query.transform = Transform3D(Basis(), Vector3(w.x, y + h, w.y))
		if not space.intersect_shape(_query, 1).is_empty():
			return true
	return false

func is_open(local: Vector2) -> bool:
	var c := Vector2i(local.round())
	return not AREA.has_point(c) or not grid.is_point_solid(c)

func _open_near(local: Vector2) -> Vector2i:
	var c := Vector2i(local.round()).clamp(AREA.position, AREA.end - Vector2i.ONE)
	if not grid.is_point_solid(c):
		return c
	for r in range(1, 7):
		var best := Vector2i.MAX
		var best_d := INF
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var p := c + Vector2i(x, y)
				if AREA.has_point(p) and not grid.is_point_solid(p) and Vector2(p).distance_to(local) < best_d:
					best_d = Vector2(p).distance_to(local)
					best = p
		if best != Vector2i.MAX:
			return best
	return c

## Points to walk through, ending at `to` (or as near as anyone can stand to it).
func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _open_near(from)
	var b := _open_near(to)
	var cells := grid.get_id_path(a, b, true)
	if cells.is_empty():
		return PackedVector2Array([to])
	var out := PackedVector2Array()
	var anchor := Vector2(cells[0])
	var last := anchor
	for i in range(1, cells.size()):
		var p := Vector2(cells[i])
		if not _clear(anchor, p):
			out.append(last)
			anchor = last
		last = p
	out.append(to if is_open(to) and cells[-1] == b else Vector2(cells[-1]))
	return out

func _clear(a: Vector2, b: Vector2) -> bool:
	var steps := int(ceilf(a.distance_to(b) / 0.4))
	for i in range(1, steps + 1):
		if not is_open(a.lerp(b, float(i) / steps)):
			return false
	return true
