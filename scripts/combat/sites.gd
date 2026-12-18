extends Node
## Alien squads at map sites, and the bands that hunt you away from home
## (docs/map-design.md, docs/run-structure.md). A site's squad spawns when you come
## near; kill every alien there and the site is cleared for good.

signal site_cleared(site: Dictionary)
signal band_spawned(count: int)

const ACTIVATE_EXTRA := 220.0     # spawn a squad when this far outside the site's footprint
const BAND_SPAWN_DISTANCE := 150.0
const BAND_DESPAWN_DISTANCE := 320.0
const BAND_RETARGET := 8.0
const MAX_BANDS := 2
## Per zone: band size range and average real minutes between bands (zone 1: none).
const BANDS := {
	2: {"size": [2, 3], "minutes": 5.0},
	3: {"size": [3, 5], "minutes": 3.0},
	4: {"size": [5, 8], "minutes": 2.0},
}

var layout: Dictionary = {}
var director: Node
var player: Node3D
## id -> {"site": Dictionary, "state": "occupied"/"cleared", "aliens": Array, "spawned": bool}
var sites: Dictionary = {}
var bands: Array = []            # Arrays of aliens
var bands_enabled := true
var rng := RandomNumberGenerator.new()
var _retarget := 0.0

func setup(map_layout: Dictionary, combat_director: Node, who: Node3D) -> void:
	layout = map_layout
	director = combat_director
	player = who
	rng.randomize()
	for site in layout.get("locations", []):
		var squad = site.get("squad")
		if squad is Dictionary and int(squad.get("count", 0)) > 0:
			sites[site["id"]] = {"site": site, "state": "occupied", "aliens": [], "spawned": false}

static func to_godot(p: Array, y := 0.0) -> Vector3:
	return Vector3(float(p[0]), y, -float(p[1]))

static func map_y(at: Vector3) -> float:
	return -at.z

func zone_at(at: Vector3) -> int:
	var y := map_y(at)
	for z in layout.get("zones", []):
		if y >= float(z["from_m"]) and y < float(z["to_m"]):
			return int(z["zone"])
	return 1 if y < 0.0 else 4

func state_of(id: String) -> String:
	return sites[id]["state"] if sites.has(id) else "safe"

func _process(delta: float) -> void:
	if player == null or director == null or not player.is_alive():
		return
	_activate_sites()
	_update_bands(delta)

func _activate_sites() -> void:
	for id in sites:
		var s: Dictionary = sites[id]
		if s.spawned:
			continue
		var site: Dictionary = s.site
		var size: Array = site.get("size_m", [60, 60])
		var reach := maxf(float(size[0]), float(size[1])) * 0.5 + ACTIVATE_EXTRA
		var centre := to_godot(site["pos"], player.global_position.y)
		if Vector2(centre.x - player.global_position.x, centre.z - player.global_position.z).length() < reach:
			spawn_site(id)

## Puts a site's squad in place. Aliens guard the spot they spawn on.
func spawn_site(id: String) -> Array:
	var s: Dictionary = sites[id]
	s.spawned = true
	var site: Dictionary = s.site
	var size: Array = site.get("size_m", [60, 60])
	var centre := to_godot(site["pos"], 0.0)
	var count := int(site["squad"]["count"])
	var spread := minf(float(size[0]), float(size[1])) * 0.45
	var made: Array = director.spawn_squad("assault", count, centre, centre, spread)
	for alien in made:
		alien.goal = alien.global_position if alien.is_inside_tree() else alien.position
		alien.died.connect(_on_site_alien_died.bind(id))
	s.aliens = made
	return made

func _on_site_alien_died(_alien: Node, id: String) -> void:
	var s: Dictionary = sites[id]
	if s.state == "cleared":
		return
	for a in s.aliens:
		if is_instance_valid(a) and a.is_alive():
			return
	s.state = "cleared"
	site_cleared.emit(s.site)

# ---------------------------------------------------------------- bands

func _update_bands(delta: float) -> void:
	# Drop bands that are gone or far behind.
	for band in bands.duplicate():
		var live: Array = band.filter(func(a): return is_instance_valid(a) and a.is_alive())
		if live.is_empty():
			bands.erase(band)
			continue
		var far := true
		for a in live:
			if a.global_position.distance_to(player.global_position) < BAND_DESPAWN_DISTANCE:
				far = false
		if far and zone_at(player.global_position) == 1:
			for a in live:
				director.despawn(a)
			bands.erase(band)
	_retarget -= delta
	if _retarget <= 0.0:
		_retarget = BAND_RETARGET
		for band in bands:
			for a in band:
				if is_instance_valid(a) and a.is_alive():
					# They track roughly where you are, not exactly.
					a.goal = player.global_position + Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(-25, 25))
	var zone := zone_at(player.global_position)
	if not bands_enabled or not BANDS.has(zone) or bands.size() >= MAX_BANDS:
		return
	var rate := delta / (float(BANDS[zone]["minutes"]) * 60.0)
	if rng.randf() < rate:
		spawn_band(zone)

func spawn_band(zone: int) -> Array:
	var spec: Dictionary = BANDS[zone]
	var count := rng.randi_range(int(spec["size"][0]), int(spec["size"][1]))
	# Start out of sight: off to one side or behind, never straight ahead.
	var facing := -player.global_transform.basis.z
	var cam := player.get_viewport().get_camera_3d() if player.is_inside_tree() else null
	if cam:
		facing = -cam.global_transform.basis.z
	facing.y = 0.0
	facing = facing.normalized() if facing.length() > 0.01 else Vector3.FORWARD
	var angle := rng.randf_range(deg_to_rad(100), deg_to_rad(260))
	var at := player.global_position + facing.rotated(Vector3.UP, angle) * BAND_SPAWN_DISTANCE
	var made: Array = director.spawn_squad("assault", count, at, player.global_position, 8.0)
	bands.append(made)
	band_spawned.emit(count)
	return made
