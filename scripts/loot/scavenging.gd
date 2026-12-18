extends Node
## Scavenging: containers at every site, a weight-limited pack, and unloading at the ranch.
##
## - Each site's containers appear when you get near it (like its aliens). What's inside is
##   rolled from data/loot.json with a seed per container, so it's the same every run.
## - Hold E (Triangle) next to one to search it. Finds go into your pack; bananas go
##   straight to your gun's reserve. What doesn't fit stays inside for later.
## - Walking into the village unloads the pack into the stockpile (canned food goes to
##   the settlement's stored food).
## - If you're knocked out, your pack drops where you fell as a container you can come back for.
## Day 1 in the village has no containers of its own; this is for the rest of the map.

signal pack_changed

const LootContainer = preload("res://scripts/loot/loot_container.gd")
const Pad = preload("res://scripts/core/gamepad.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const DATA_PATH := "res://data/loot.json"
const REACH := 2.4               # how close you must be to search
const SPAWN_EXTRA := 250.0       # containers appear this far outside a site's footprint
const CHECK_EVERY := 1.0
const PICKUP_RADIUS := 1.6
const TISSUE_LIFETIME := 300.0
const RL = preload("res://scripts/world/ranch_layout.gd")
const CAN_ITEMS := ["cans"]
## Ammo goes straight to your guns: item -> [caliber, name].
const AMMO_ITEMS := {"ammo_38": ["bananas", "bananas"], "ammo_30": ["bananas", "bananas"]}
const Content = preload("res://scripts/core/content.gd")

var data: Dictionary = {}
var layout: Dictionary = {}
var player: Node3D
var height_at: Callable          # (x, z) -> ground height, for placing containers
var settlement                   # Settlement (for canned food); may be null
var hud: Node
var ranch_centre := Vector3(0, 0, -20)

var pack: Dictionary = {}
var containers: Dictionary = {}  # id -> container node
## Containers placed by hand (the guns in the ranch house): id -> [kind, items, pos, yaw].
var fixed: Dictionary = {}
var saved_containers: Dictionary = {}   # id -> remaining contents, for ones opened before
var _spawned_sites: Dictionary = {}
var _check := 0.0
var _target: Node = null
var _progress := 0.0
var _search_from := Vector3.ZERO
var _pickups: Array = []         # [node, item, amount, time_left]
var _satchels := 0
var rng := RandomNumberGenerator.new()
## Set while scripts/town/interactions.gd has something in reach: one E, one meaning.
var quiet := false

func setup(map_layout: Dictionary, who: Node3D, ground: Callable, the_settlement, the_hud: Node, centre: Vector3) -> void:
	add_to_group("scavenging")
	layout = map_layout
	player = who
	height_at = ground
	settlement = the_settlement
	hud = the_hud
	ranch_centre = centre
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	data = parsed if parsed is Dictionary else {}
	if player and player.has_signal("died_signal"):
		player.died_signal.connect(_on_player_died)
	_pack_touched()

# ---------------------------------------------------------------- data

func site_loot(id: String) -> Dictionary:
	return data.get("sites", {}).get(id, {})

func capacity() -> float:
	return float(data.get("pack", {}).get("capacity", 40))

func weight_of(item: String) -> float:
	var w: Dictionary = data.get("pack", {}).get("weight", {})
	return float(w.get(item, data.get("pack", {}).get("default_weight", 1)))

func pack_weight() -> float:
	var total := 0.0
	for item in pack:
		total += weight_of(item) * int(pack[item])
	return total

func item_name(item: String) -> String:
	if AMMO_ITEMS.has(item):
		return AMMO_ITEMS[item][1]
	if item.begins_with("weapon_"):
		return String(Content.weapon(item.trim_prefix("weapon_")).get("name", item))
	if item == "cans":
		return "Canned food"
	var inv = get_node_or_null("/root/Inventory")
	return inv.display_name(item) if inv and inv.MATERIALS.has(item) else item.capitalize()

## Rolls what a container holds. Same id -> same contents.
func roll_contents(site_id: String, container_id: String) -> Dictionary:
	var cfg := site_loot(site_id)
	var table: Dictionary = cfg.get("table", {})
	var r := RandomNumberGenerator.new()
	r.seed = hash(container_id)
	var out := {}
	if table.is_empty():
		return out
	var total := 0.0
	for item in table:
		total += float(table[item][0])
	var rolls: Array = cfg.get("rolls", [1, 2])
	for i in r.randi_range(int(rolls[0]), int(rolls[1])):
		var pick := r.randf() * total
		for item in table:
			pick -= float(table[item][0])
			if pick <= 0.0:
				out[item] = int(out.get(item, 0)) + r.randi_range(int(table[item][1]), int(table[item][2]))
				break
	return out

# ---------------------------------------------------------------- containers

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_EVERY
		_spawn_near()
		_unload_at_ranch()
	_update_pickups(delta)
	_update_search(delta)

func _spawn_near() -> void:
	for site in layout.get("locations", []):
		var id := String(site.get("id", ""))
		if _spawned_sites.has(id) or site_loot(id).is_empty():
			continue
		var size: Array = site.get("size_m", [60, 60])
		var centre := Vector3(float(site.pos[0]), 0, -float(site.pos[1]))
		var reach := maxf(float(size[0]), float(size[1])) * 0.5 + SPAWN_EXTRA
		if Vector2(player.global_position.x - centre.x, player.global_position.z - centre.z).length() <= reach:
			spawn_site(id)

## Places a site's containers on open ground inside its footprint.
func spawn_site(id: String) -> Array:
	_spawned_sites[id] = true
	var site: Dictionary = {}
	for s in layout.get("locations", []):
		if String(s.get("id", "")) == id:
			site = s
	var cfg := site_loot(id)
	if site.is_empty() or cfg.is_empty():
		return []
	var size: Array = site.get("size_m", [60, 60])
	var centre := Vector3(float(site.pos[0]), 0, -float(site.pos[1]))
	var r := RandomNumberGenerator.new()
	r.seed = hash("loot_" + id)
	var kinds: Array = cfg.get("kinds", ["crate"])
	var made: Array = []
	var placed: Array = []
	var space := get_viewport().get_world_3d().direct_space_state if is_inside_tree() else null
	for i in int(cfg.get("containers", 4)):
		var cid := "%s_%02d" % [id, i]
		var spot := Vector3.ZERO
		var ok := false
		for attempt in 30:
			var x := centre.x + r.randf_range(-0.42, 0.42) * float(size[0])
			var z := centre.z + r.randf_range(-0.42, 0.42) * float(size[1])
			var y := float(height_at.call(x, z)) if height_at.is_valid() else 0.0
			if placed.any(func(p: Vector3): return Vector2(p.x - x, p.z - z).length() < 3.0):
				continue
			# Skip spots inside or on top of a building: the first thing below must be the ground.
			if space:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y + 40.0, z), Vector3(x, y - 3.0, z), 1))
				if not hit.is_empty() and hit.position.y > y + 0.6:
					continue
			spot = Vector3(x, y, z)
			ok = true
			break
		if not ok:
			continue
		placed.append(spot)
		var items: Dictionary = saved_containers.get(cid, roll_contents(id, cid))
		var c := _make_container(cid, String(kinds[r.randi() % kinds.size()]), items, spot, r.randf() * TAU)
		if saved_containers.has(cid):
			c.mark_searched()
		made.append(c)
	return made

## A container that's always at the same spot (not rolled from a site's loot table).
func add_fixed(cid: String, kind: String, items: Dictionary, at: Vector3, yaw: float) -> Node3D:
	fixed[cid] = [kind, items.duplicate(), at, yaw]
	var c := _make_container(cid, kind, saved_containers.get(cid, items), at, yaw)
	if saved_containers.has(cid):
		c.mark_searched()
	return c

func _make_container(cid: String, kind: String, items: Dictionary, at: Vector3, yaw: float) -> Node3D:
	var c := StaticBody3D.new()
	c.set_script(LootContainer)
	add_child(c)
	c.setup(cid, kind, items)
	c.global_position = at
	c.rotation.y = yaw
	containers[cid] = c
	return c

# ---------------------------------------------------------------- searching

func _search_held() -> bool:
	if quiet or not player.get("active") or player.get("dead"):
		return false
	if player.has_method("_building") and player._building():
		return false
	if player.get("focus") and player.focus.active:
		return false  # E marks targets in slow motion
	var key := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_physical_key_pressed(KEY_E)
	return key or Pad.held(Pad.device(), Pad.TRIANGLE)

## The container you'd search right now: close, and roughly where you're looking.
func nearest() -> Node:
	var best: Node = null
	var best_score := INF
	var look := Vector3.FORWARD
	var cam = player.get("player_camera")
	if cam:
		look = -(cam as Camera3D).global_transform.basis.z
	look.y = 0.0
	look = look.normalized()
	for id in containers:
		var c = containers[id]
		if not is_instance_valid(c) or (c.searched and c.is_empty()):
			continue
		var to: Vector3 = c.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d > REACH:
			continue
		var facing := look.dot(to / maxf(d, 0.01))
		if d > 1.3 and facing < 0.3:
			continue
		var score := d - facing
		if score < best_score:
			best_score = score
			best = c
	return best

func _update_search(delta: float) -> void:
	var c := nearest()
	if c != _target:
		_target = c
		_progress = 0.0
	if c == null:
		_prompt("")
		return
	var held := _search_held()
	if held:
		if _progress == 0.0:
			_search_from = player.global_position
		if player.global_position.distance_to(_search_from) > 0.8:
			_progress = 0.0
			_search_from = player.global_position
		_progress += delta / c.search_time()
		if _progress >= 1.0:
			_progress = 0.0
			take_from(c)
			return
	else:
		_progress = 0.0
	var key := "E" if player.get("last_input") != "pad" else "△"
	var verb := "Search" if not c.searched else "Take the rest from"
	if c.kind == "guns":
		verb = "Take"
	_prompt("%s  %s %s" % [key, verb, c.display_name().to_lower()], _progress if held else -1.0)

## Moves what fits into the pack (ammo straight into the gun). Returns what was taken.
func take_from(c: Node) -> Dictionary:
	var taken := {}
	var left := {}
	var room := capacity() - pack_weight()
	for item in c.contents:
		var n := int(c.contents[item])
		if n <= 0:
			continue
		if AMMO_ITEMS.has(item):
			if player.has_method("add_ammo"):
				player.add_ammo(AMMO_ITEMS[item][0], n)
			elif player.get("reserve") != null:
				player.reserve += n
				if player.has_method("_push_hud"):
					player._push_hud()
			taken[item] = n
			continue
		if item.begins_with("weapon_"):
			if player.has_method("give_weapon"):
				player.give_weapon(item.trim_prefix("weapon_"))
			taken[item] = n
			continue
		var fit := mini(n, int(floor(room / maxf(weight_of(item), 0.01) + 0.0001)))
		if fit > 0:
			pack[item] = int(pack.get(item, 0)) + fit
			room -= fit * weight_of(item)
			taken[item] = fit
		if n - fit > 0:
			left[item] = n - fit
	c.contents = left
	c.mark_searched()
	if player.is_inside_tree():
		Sfx.play(self, "empty", c.global_position + Vector3.UP * 0.5, -10.0, 0.2, 20.0)
	var msg := "Found " + _list(taken) if not taken.is_empty() else "Nothing useful"
	if not left.is_empty():
		msg += "   ·   pack full, left " + _list(left)
	_toast(msg)
	_pack_touched()
	return taken

func _list(items: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item in items:
		parts.append("%s %d" % [item_name(item), int(items[item])])
	return ", ".join(parts)

# ---------------------------------------------------------------- unloading, pickups, death

## Inside the creek ring round the ranch's hill.
func in_ranch(at: Vector3) -> bool:
	return absf(at.x - ranch_centre.x) <= RL.HALF.x + RL.MOAT_D and absf(at.z - ranch_centre.z) <= RL.HALF.y + RL.MOAT_D

func _unload_at_ranch() -> void:
	if pack.is_empty() or player.get("dead") or not in_ranch(player.global_position):
		return
	unload()

## Empties the pack into the stockpile. Returns what was unloaded.
func unload() -> Dictionary:
	var inv = get_node_or_null("/root/Inventory")
	var moved := pack.duplicate()
	for item in pack:
		var n := int(pack[item])
		if item in CAN_ITEMS:
			if settlement:
				settlement.food += n
		elif inv and inv.MATERIALS.has(item):
			inv.add(item, n)
	pack.clear()
	_toast("Unloaded in the village: " + _list(moved))
	_pack_touched()
	return moved

func on_alien_died(alien: Node3D) -> void:
	if rng.randf() >= float(data.get("alien_tissue_drop_chance", 0.35)):
		return
	drop_pickup("alien_tissue", 1, alien.global_position)

func drop_pickup(item: String, amount: int, at: Vector3) -> Node3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.14
	mesh.height = 0.2
	mesh.radial_segments = 8
	mesh.rings = 4
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("6fd14a")
	mat.emission_enabled = true
	mat.emission = Color("6fd14a")
	mat.emission_energy_multiplier = 1.2
	node.material_override = mat
	add_child(node)
	node.global_position = Vector3(at.x, (float(height_at.call(at.x, at.z)) if height_at.is_valid() else at.y) + 0.12, at.z)
	_pickups.append([node, item, amount, TISSUE_LIFETIME])
	return node

func _update_pickups(delta: float) -> void:
	if _pickups.is_empty():
		return
	var keep: Array = []
	for p in _pickups:
		var node: Node3D = p[0]
		p[3] -= delta
		if not is_instance_valid(node) or p[3] <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			continue
		node.position.y += sin(Time.get_ticks_msec() * 0.004) * 0.002
		if not player.get("dead") and node.global_position.distance_to(player.global_position + Vector3.UP * 0.3) < PICKUP_RADIUS:
			if pack_weight() + weight_of(p[1]) * int(p[2]) <= capacity():
				pack[p[1]] = int(pack.get(p[1], 0)) + int(p[2])
				_toast("Picked up %s %d" % [item_name(p[1]), int(p[2])])
				_pack_touched()
				node.queue_free()
				continue
		keep.append(p)
	_pickups = keep

func _on_player_died() -> void:
	if pack.is_empty():
		return
	drop_satchel(player.global_position, pack)
	pack.clear()
	_pack_touched()

func drop_satchel(at: Vector3, items: Dictionary) -> Node3D:
	_satchels += 1
	var y := float(height_at.call(at.x, at.z)) if height_at.is_valid() else at.y
	var c := _make_container("satchel_%d_%d" % [Time.get_ticks_msec(), _satchels], "satchel", items, Vector3(at.x, y, at.z), 0.0)
	c.searched = true
	return c

# ---------------------------------------------------------------- save / load

func save_state() -> Dictionary:
	var opened := saved_containers.duplicate()
	var satchels: Array = []
	for id in containers:
		var c = containers[id]
		if not is_instance_valid(c):
			continue
		if c.kind == "satchel":
			if not c.is_empty():
				satchels.append({"id": id, "pos": [c.global_position.x, c.global_position.y, c.global_position.z], "items": c.contents.duplicate()})
		elif c.searched:
			opened[id] = c.contents.duplicate()
	return {"pack": pack.duplicate(), "opened": opened, "satchels": satchels}

func load_state(state: Dictionary) -> void:
	for id in containers.keys():
		if is_instance_valid(containers[id]):
			containers[id].queue_free()
	containers.clear()
	_spawned_sites.clear()
	saved_containers = {}
	var opened: Dictionary = state.get("opened", {})
	for id in opened:
		saved_containers[id] = _int_dict(opened[id])
	pack = _int_dict(state.get("pack", {}))
	for s in state.get("satchels", []):
		var p: Array = s.get("pos", [0, 0, 0])
		var c := _make_container(String(s.get("id", "satchel")), "satchel", _int_dict(s.get("items", {})), Vector3(float(p[0]), float(p[1]), float(p[2])), 0.0)
		c.searched = true
	for id in fixed:
		var f: Array = fixed[id]
		add_fixed(id, f[0], f[1], f[2], f[3])
	_check = 0.0
	_pack_touched()

static func _int_dict(raw) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for k in raw:
			if int(raw[k]) > 0:
				out[String(k)] = int(raw[k])
	return out

# ---------------------------------------------------------------- HUD

func _prompt(text: String, progress: float = -1.0) -> void:
	if quiet:
		return
	if hud and hud.has_method("set_prompt"):
		hud.set_prompt(text, progress)

func _toast(msg: String) -> void:
	if hud and hud.has_method("toast"):
		hud.toast(msg)

func _pack_touched() -> void:
	pack_changed.emit()
