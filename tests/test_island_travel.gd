extends SceneTree
## Cross the actual heightfields and bridge bodies using player movement input.
## Run with Godot --headless --path . -s res://tests/test_island_travel.gd
const Terrain = preload("res://scripts/world/ranch_terrain.gd")
const Road = preload("res://scripts/world/north_road.gd")
const Island = preload("res://scripts/world/island.gd")
const Player = preload("res://scripts/player.gd")

var land = Terrain.new()
var player = Player.new()
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.add_child(land)
	player.use_device_input = false
	root.add_child(player)
	await _wade()
	for z in Road.BRIDGES:
		for riding in [false, true]:
			for direction in [-1, 1]:
				await _cross(z, direction, riding)
	print("ISLAND TRAVEL: %d failures" % failures)
	quit(int(failures > 0))

func _wade() -> void:
	# Control case downstream, clear of the bridge and its railings.
	var z := float(Road.BRIDGES[0]) + 12.
	var x := Island.river_x(z)
	player.global_position = Vector3(x, land.ground_height(x, z) + .15, z)
	for i in 18:
		await physics_frame
	if not player.is_on_floor() or player._wade_factor() != Terrain.RL.WADE_SPEED:
		print("FAIL riverbed should slow movement at ", player.global_position)
		failures += 1

func _cross(z: float, direction: int, riding: bool) -> void:
	var center := Island.river_x(z)
	var x := center - direction * 22.
	player.global_position = Vector3(x, land.ground_height(x, z) + .08, z)
	player.velocity = Vector3.ZERO
	player.orbit.rotation = Vector3.ZERO
	player.riding = riding
	player.intent.move = Vector2.ZERO
	for i in 12:
		await physics_frame
	player.intent.move = Vector2(direction, 0)
	var speed := 12. if riding else Player.JOG_SPEED
	var slowest := INF
	var deck_error := 0.
	var progress := -22.
	for i in ceili(50. / speed * Engine.physics_ticks_per_second):
		await physics_frame
		progress = (player.global_position.x - center) * direction
		if absf(progress) < 10.:
			slowest = minf(slowest, direction * player.velocity.x)
			deck_error = maxf(deck_error, absf(player.global_position.y - Island.river_y(z) - 1.03))
		if progress >= 22.:
			break
	var passed := progress >= 22. and deck_error < .05 and is_finite(slowest) and slowest >= speed * .95
	if not passed:
		failures += 1
	print("%s z=%d direction=%d riding=%s progress=%.2f deck error=%.3f min speed=%.2f" % [
		"PASS" if passed else "FAIL", z, direction, riding, progress, deck_error, slowest])
