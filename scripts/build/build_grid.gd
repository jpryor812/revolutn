extends Node3D
## Settlement building grid: occupancy, structural support and the shelter rule.
##
## Cells are CELL x CELL metres; each storey is STORY metres.
## Keys: edge = Vector4i(i, j, level, axis) where axis 0 runs along X at z = j*CELL
## and axis 1 runs along Z at x = i*CELL; cell and furniture = Vector3i(i, j, level).
## w also carries the course for half-height walls: w + 2 is a second one standing on the
## first (COURSE metres up), so two stone walls stack on the same edge.
## A slab at level L is the floor of storey L and the roof of storey L-1.
##
## Shelter rule: roofed cells are grouped into rooms (connected through edges without a wall).
## A room is shelter when at least SHELTER_RATIO of its outer edges are walls,
## so one cell needs a roof and 3 of 4 walls.

signal shelter_changed
var homes: Array[Vector3] = []

const CELL := 2.0
const STORY := 3.0
const SHELTER_RATIO := 0.75
## Height of a half wall, and so how far up the one stacked on it sits.
const COURSE := 1.2
## Side order used everywhere: -Z, +Z, -X, +X.
const SIDE_OFFSETS := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]

## Buildable area in world X/Z (inside the settlement fence).
var territory := Rect2(-22.0, -30.0, 44.0, 46.0)
## Optional finer test inside `territory` (x, z) -> bool, e.g. the ranch's funnel-shaped hilltop.
var territory_shape := Callable()
## Height of level 0 (the ranch sits on a hill, so its ground floor is above sea level).
var base_y := 0.0
var edges: Dictionary = {}
var slabs: Dictionary = {}
var furniture: Dictionary = {}
var stairs := {}
var sheltered: Dictionary = {}
## world_id -> true for imported world objects the player has scrapped.
var scrapped_world: Dictionary = {}
var room_count := 0
var overlay_visible := false
var _overlay: Node3D
var _roofed: Dictionary = {}

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

func level_of(y: float) -> int:
	return maxi(0, floori((y - base_y + 0.3) / STORY))

func cell_sides(i: int, j: int, level: int) -> Array:
	return [Vector4i(i, j, level, 0), Vector4i(i, j + 1, level, 0), Vector4i(i, j, level, 1), Vector4i(i + 1, j, level, 1)]

static func is_upper(slot: String, key) -> bool:
	return slot == "edge" and (key as Vector4i).w >= 2

## The edge slot on top of a half wall, and the one below it.
static func above(k: Vector4i) -> Vector4i:
	return Vector4i(k.x, k.y, k.z, k.w | 2)

static func below(k: Vector4i) -> Vector4i:
	return Vector4i(k.x, k.y, k.z, k.w & 1)

## The two cells an edge separates.
func edge_cells(k: Vector4i) -> Array:
	if k.w & 1 == 0:
		return [Vector2i(k.x, k.y - 1), Vector2i(k.x, k.y)]
	return [Vector2i(k.x - 1, k.y), Vector2i(k.x, k.y)]

func nearest_edge(p: Vector3, level: int) -> Vector4i:
	var c := cell_of(p)
	var fx := p.x / CELL - c.x
	var fz := p.z / CELL - c.y
	var dist := [fz, 1.0 - fz, fx, 1.0 - fx]
	var best := 0
	for k in range(1, 4):
		if dist[k] < dist[best]:
			best = k
	return cell_sides(c.x, c.y, level)[best]

func slot_transform(slot: String, key, rotation_steps: int = 0) -> Transform3D:
	match slot:
		"edge":
			var k: Vector4i = key
			var y := base_y + k.z * STORY + (COURSE if k.w >= 2 else 0.0)
			if k.w & 1 == 0:
				return Transform3D(Basis(), Vector3((k.x + 0.5) * CELL, y, k.y * CELL))
			return Transform3D(Basis(Vector3.UP, PI / 2), Vector3(k.x * CELL, y, (k.y + 0.5) * CELL))
		"cell":
			var c: Vector3i = key
			return Transform3D(Basis(), Vector3((c.x + 0.5) * CELL, base_y + c.z * STORY, (c.y + 0.5) * CELL))
		"furniture":
			var f: Vector3i = key
			var lift := 0.035 if slabs.has(f) else 0.0
			return Transform3D(Basis(Vector3.UP, rotation_steps * PI / 2), Vector3((f.x + 0.5) * CELL, base_y + f.z * STORY + lift, (f.y + 0.5) * CELL))
	return Transform3D()

func _store(slot: String) -> Dictionary:
	match slot:
		"edge":
			return edges
		"cell":
			return slabs
		"furniture":
			return furniture
	return {}

func stair_end(key: Vector3i, turns: int) -> Vector3i:
	var dir := Basis(Vector3.UP, turns * PI/2) * Vector3.FORWARD
	return key + Vector3i(roundi(dir.x),roundi(dir.z),0)

func over_stairwell(key: Vector3i) -> bool:
	var below_key := key - Vector3i(0,0,1)
	return stairs.has(below_key) or (furniture.has(below_key) and furniture[below_key].def.shape == "stairs")

func is_occupied(slot: String, key) -> bool:
	if slot=="furniture" and stairs.has(key): return true
	return _store(slot).has(key)

var north_allowed:=false

func in_territory(slot: String, key) -> bool:
	var origin := slot_transform(slot, key).origin
	if north_allowed and preload("res://scripts/world/north_road.gd").north(origin): return true
	if not territory.has_point(Vector2(origin.x, origin.z)):
		return false
	return not territory_shape.is_valid() or bool(territory_shape.call(origin.x, origin.z))

func register(piece) -> void:
	_store(piece.slot)[piece.key] = piece
	if piece.def.get("shape","") == "stairs": stairs[stair_end(piece.key,piece.rotation_steps)] = piece

func unregister(piece) -> void:
	if piece.def.get("shape","") == "stairs": stairs.erase(stair_end(piece.key,piece.rotation_steps))
	var store := _store(piece.slot)
	if store.get(piece.key) == piece:
		store.erase(piece.key)

func all_pieces() -> Array:
	return edges.values() + slabs.values() + furniture.values()

## Whether a piece at slot/key would be held up. `live` limits which existing pieces count
## (used to find pieces left floating after a scrap); empty means every registered piece counts.
func has_support(slot: String, key, live: Dictionary = {}) -> bool:
	var counts := func(piece) -> bool: return piece != null and (live.is_empty() or live.has(piece))
	match slot:
		"edge":
			var k: Vector4i = key
			if k.w >= 2:
				var under = edges.get(below(k))
				return under != null and under.def.get("stacks", false) and counts.call(under)
			if k.z == 0:
				return true
			for c: Vector2i in edge_cells(k):
				if counts.call(slabs.get(Vector3i(c.x, c.y, k.z))):
					return true
			return false
		"cell":
			var s: Vector3i = key
			if s.z == 0:
				return true
			for offset in SIDE_OFFSETS:
				var end := Vector3i(s.x+offset.x,s.y+offset.y,s.z-1)
				if counts.call(stairs.get(end)): return true
			for side: Vector4i in cell_sides(s.x, s.y, s.z - 1):
				var wall = edges.get(side)
				if counts.call(wall) and wall.def.get("supports", false):
					return true
			for offset: Vector2i in SIDE_OFFSETS:
				if counts.call(slabs.get(Vector3i(s.x + offset.x, s.y + offset.y, s.z))):
					return true
			return false
		"furniture":
			var f: Vector3i = key
			return f.z == 0 or counts.call(slabs.get(f))
	return true

## Pieces with no chain of support down to the ground (e.g. after scrapping a wall).
func unsupported_pieces() -> Array:
	var pieces := all_pieces()
	var grounded := {}
	var changed := true
	while changed:
		changed = false
		for piece in pieces:
			if grounded.has(piece):
				continue
			# A level-0 piece is grounded; others need a grounded neighbour.
			if (piece.level == 0 and not is_upper(piece.slot, piece.key)) or (not grounded.is_empty() and has_support(piece.slot, piece.key, grounded)):
				grounded[piece] = true
				changed = true
	return pieces.filter(func(piece): return not grounded.has(piece))

func is_wall(edge_key: Vector4i) -> bool:
	var piece = edges.get(edge_key)
	return piece != null and piece.def.get("wall", false) and (not piece.track_damage or piece.efficiency()>0.)

func recompute_shelter() -> void:
	sheltered.clear()
	homes.clear()
	room_count = 0
	_roofed.clear()
	for s: Vector3i in slabs:
		if s.z >= 1 and (not slabs[s].track_damage or slabs[s].efficiency()>0.):
			_roofed[Vector3i(s.x, s.y, s.z - 1)] = true
	var visited := {}
	for start: Vector3i in _roofed:
		if visited.has(start):
			continue
		visited[start] = true
		var room: Array = []
		var queue: Array = [start]
		var perimeter := 0
		var walled := 0
		var door := false
		while not queue.is_empty():
			var c: Vector3i = queue.pop_back()
			room.append(c)
			var sides := cell_sides(c.x, c.y, c.z)
			for n in 4:
				var offset: Vector2i = SIDE_OFFSETS[n]
				var neighbour := Vector3i(c.x + offset.x, c.y + offset.y, c.z)
				var wall := is_wall(sides[n])
				if _roofed.has(neighbour) and not wall:
					if not visited.has(neighbour):
						visited[neighbour] = true
						queue.append(neighbour)
				else:
					perimeter += 1
					if wall:
						walled += 1
						if edges[sides[n]].def.get("shape","") == "doorway": door = true
		if perimeter == 0 or float(walled) / perimeter >= SHELTER_RATIO:
			room_count += 1
			for c in room:
				sheltered[c] = true
				if door and walled == perimeter and slabs.has(c) and furniture.has(c) and furniture[c].def.get("bed",false) and furniture[c].player_built and (not furniture[c].track_damage or (furniture[c].efficiency()>0. and slabs[c].efficiency()>0.)):
					homes.append(furniture[c].global_position)
	for piece in furniture.values():
		if piece.def.shape=="cottage":
			var places=floori(3.*piece.efficiency()) if piece.track_damage else 3
			if places<=0: continue
			room_count+=1
			for side in [-.65,.65].slice(0,places):
				homes.append(piece.global_transform*Vector3(side,0,3.6))
	if overlay_visible:
		_rebuild_overlay()
	shelter_changed.emit()

func stats() -> Dictionary:
	var beds := 0
	var covered := 0
	for f: Vector3i in furniture:
		if furniture[f].def.shape=="cottage":
			beds+=2
			covered+=2
		if furniture[f].def.get("bed", false):
			beds += 1
			if sheltered.has(f):
				covered += 1
	return {"rooms": room_count, "sheltered_cells": sheltered.size(), "beds": beds, "beds_sheltered": covered}

func set_overlay_visible(on: bool) -> void:
	overlay_visible = on
	_rebuild_overlay()

## Green = sheltered floor space, orange = roofed but not enough walls.
func _rebuild_overlay() -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	if not overlay_visible:
		return
	_overlay = Node3D.new()
	_overlay.name = "ShelterOverlay"
	add_child(_overlay)
	var plane := PlaneMesh.new()
	plane.size = Vector2(CELL * 0.92, CELL * 0.92)
	var good := _overlay_material(Color(0.3, 1.0, 0.45, 0.45))
	var bad := _overlay_material(Color(1.0, 0.55, 0.15, 0.45))
	for c: Vector3i in _roofed:
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = good if sheltered.has(c) else bad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lift := 0.25 if slabs.has(c) else 0.05
		mi.position = Vector3((c.x + 0.5) * CELL, base_y + c.z * STORY + lift, (c.y + 0.5) * CELL)
		_overlay.add_child(mi)

func _overlay_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = color
	return mat
