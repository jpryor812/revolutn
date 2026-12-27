extends RefCounted
## Settlement save files: JSON in user://saves/ (on macOS: ~/Library/Application Support/Godot/app_userdata/Banana Company/saves).
##
## Holds what can't be rebuilt from the scene: placed pieces, the stockpile, which world
## objects were scrapped, and where the player stands. Bump VERSION when the format changes
## and migrate old data in read().

const VERSION := 2
const DEFAULT_PATH := "user://saves/banana_company.json"

static func capture(grid, inventory: Dictionary, player_position: Vector3) -> Dictionary:
	var pieces: Array = []
	for piece in grid.all_pieces():
		var row := {
			"id": String(piece.def.get("id", "")),
			"slot": piece.slot,
			"key": key_to_array(piece.key),
			"rot": int(piece.rotation_steps),
			"receipt":piece.get_meta("receipt",{}),
			"offset":piece.get_meta("offset",[0,0]),
			"hits_left":piece.health,
		}
		if piece.has_method("is_turret") and piece.is_turret():
			row["rounds"] = piece.rounds
			row["hits_left"] = piece.health
		pieces.append(row)
	pieces.sort_custom(func(a, b): return str(a.key) + a.slot < str(b.key) + b.slot)
	var scrapped: Array = grid.scrapped_world.keys()
	scrapped.sort()
	return {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"inventory": inventory.duplicate(),
		"pieces": pieces,
		"scrapped_world": scrapped,
		"player": {"position": [player_position.x, player_position.y, player_position.z]},
	}

## Writes to a temp file first so a crash mid-save can't corrupt the existing save.
static func write(data: Dictionary, path: String = DEFAULT_PATH) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return DirAccess.rename_absolute(temp, path)

static func exists(path: String = DEFAULT_PATH) -> bool:
	return FileAccess.file_exists(path)

## Returns {} when there is no save or it can't be read.
static func read(path: String = DEFAULT_PATH) -> Dictionary:
	if not exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Save file is not valid JSON: %s" % path)
		return {}
	var version := int(parsed.get("version", 0))
	if version < 1 or version > VERSION:
		push_error("Unsupported save version %d in %s" % [version, path])
		return {}
	return parsed

static func key_to_array(key) -> Array:
	if key is Vector4i:
		return [key.x, key.y, key.z, key.w]
	return [key.x, key.y, key.z]

static func key_from_array(slot: String, values: Array):
	if slot == "edge" and values.size() == 4:
		return Vector4i(int(values[0]), int(values[1]), int(values[2]), int(values[3]))
	if slot != "edge" and values.size() == 3:
		return Vector3i(int(values[0]), int(values[1]), int(values[2]))
	return null

## Removes every placed piece from the grid (nodes in the tree are queued for deletion).
static func clear(grid) -> void:
	for piece in grid.all_pieces():
		grid.unregister(piece)
		if piece.is_inside_tree():
			piece.queue_free()
		else:
			piece.free()
	grid.scrapped_world.clear()

## Rebuilds pieces through spawn(def_id, slot, key, rotation_steps), which returns the piece or null.
## Returns warnings for entries that couldn't be restored.
static func restore(data: Dictionary, grid, spawn: Callable) -> Array:
	var warnings: Array = []
	for entry in data.get("pieces", []):
		var slot := String(entry.get("slot", ""))
		var key = key_from_array(slot, entry.get("key", []))
		if key == null or grid.is_occupied(slot, key):
			warnings.append("Skipped bad or duplicate piece: %s" % [entry])
			continue
		var made = spawn.call(String(entry.get("id", "")), slot, key, int(entry.get("rot", 0)))
		if made == null:
			warnings.append("Unknown piece id: %s" % entry.get("id", ""))
		else:
			if entry.has("receipt"): made.set_meta("receipt",entry.receipt)
			made.health=clampf(entry.get("hits_left",made.max_health),0,made.max_health)
			var offset=entry.get("offset",[0,0])
			made.set_meta("offset",offset)
			made.position+=Vector3(offset[0],0,offset[1])
		if made and entry.has("rounds"):
			made.rounds = int(entry.rounds)
			made.health = float(entry.get("hits_left", made.max_health))
			made.show_turret()
	for id in data.get("scrapped_world", []):
		grid.scrapped_world[String(id)] = true
	grid.recompute_shelter()
	return warnings

static func inventory_from(data: Dictionary) -> Dictionary:
	var out := {}
	var raw = data.get("inventory", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for id in raw:
			out[String(id)] = int(raw[id])
	return out

static func player_position_from(data: Dictionary):
	var p = data.get("player", {}).get("position", [])
	if typeof(p) == TYPE_ARRAY and p.size() == 3:
		return Vector3(float(p[0]), float(p[1]), float(p[2]))
	return null
