extends Node
## Focus: slow motion you spend to mark spots on aliens, then empty the gun into them.
## Q (R3) slows the world and drains the bar. E (R1) puts an X where the crosshair is on an
## alien's body; the fire button shoots every X in order. Q again calls it off.
## One mark per loaded round. Marks ride on the alien's bones, so they follow it as it moves.
## A marked shot never misses its spot, but it's a real bullet: anything solid in the way stops it.

const Sfx = preload("res://scripts/fx/sfx.gd")

const MAX := 100.0
const START_MIN := 15.0          # can't start with less than this
const SLOW := 0.22               # world speed while marking
const VOLLEY_SLOW := 0.3         # and while the shots go off
const DRAIN := 14.0              # per real second: about 7 seconds from full
const REGEN := 2.5               # per real second
const KILL_GAIN := 10.0
const SHOT_GAP := 0.15           # real seconds between marked shots
const STALL_LIMIT := 2.5
const SOUND_SPEED := 0.72

## Body parts you can mark: [bone, next bone (-1 = straight up), radius, head].
const PARTS := [[2, -1, 0.15, true], [0, 1, 0.2, false], [1, 2, 0.22, false],
	[6, 7, 0.1, false], [7, 8, 0.09, false], [13, 14, 0.1, false], [14, 15, 0.09, false],
	[3, 4, 0.13, false], [4, 5, 0.11, false], [10, 11, 0.13, false], [11, 12, 0.11, false]]
const HEAD_LENGTH := 0.2

var player: CharacterBody3D
var energy := MAX
var active := false
var firing := false
## [{"alien": Node, "bone": int, "at": Vector3 (in the bone's space), "head": bool}], in firing order.
var marks: Array = []
var _scale := 1.0
var _gun := ""
var _shot_in := 0.0
var _aim_time := 0.0
var _stall := 0.0


func setup(who: CharacterBody3D) -> void:
	player = who
	player.hit_target.connect(_on_hit)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		stop()

func can_start() -> bool:
	return not player.dead and not player.mounted and not player.weapon.is_empty() and not player._building() \
		and not player.climbing and energy >= START_MIN and is_equal_approx(Engine.time_scale, 1.0)

func start() -> bool:
	if active or not can_start():
		if not active and energy < START_MIN and player.active and player.hud:
			player.hud.toast("Split Second needs to recharge")
		return false
	active = true
	firing = false
	marks.clear()
	_gun = String(player.weapon.id)
	player.sprinting = false
	_set_speed(SLOW)
	return true

## Back to normal speed, dropping any marks left.
func stop() -> void:
	if not active:
		return
	active = false
	firing = false
	marks.clear()
	# Leave it alone if something else (waiting for the horde) has taken over the clock.
	if is_equal_approx(Engine.time_scale, _scale):
		Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0

func _set_speed(scale: float) -> void:
	_scale = scale
	Engine.time_scale = scale
	AudioServer.playback_speed_scale = SOUND_SPEED

## Runs every physics frame from the player, after input and before movement.
func tick(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	var toggle: bool = player.intent.get("focus", false)
	var tap: bool = player.intent.get("mark", false)
	player.intent.focus = false
	player.intent.mark = false
	if active and (player.dead or player._building() or player.climbing or not is_equal_approx(Engine.time_scale, _scale)):
		stop()
		return
	if toggle and not firing:
		if active:
			stop()
			return
		start()
	if not active:
		energy = minf(energy + REGEN * real, MAX)
		return
	marks = marks.filter(func(m): return is_instance_valid(m.alien) and m.alien.is_alive())
	if firing:
		_volley(real)
		return
	energy = maxf(energy - DRAIN * real, 0.0)
	if String(player.weapon.get("id", "")) != _gun:
		_gun = String(player.weapon.get("id", ""))
		marks.clear()
	if tap:
		add_mark()
	var pressed: bool = player._press_left > 0.0 or (player.intent.fire and not player._fire_held_last)
	if not marks.is_empty() and not player.reloading() and (pressed or energy <= 0.0):
		_begin_volley()
	elif energy <= 0.0:
		stop()


# ---------------------------------------------------------------- marking

## World position of a mark right now.
func mark_point(m: Dictionary) -> Vector3:
	var rig: Node3D = m.alien.rig
	return rig.sk.to_global(rig.pose[m.bone] * m.at)

## Puts an X on the body part under the crosshair.
func add_mark() -> bool:
	if marks.size() >= player.mag:
		_say("Every loaded round has a mark" if player.mag > 0 else "Reload first")
		return false
	var found := part_under_crosshair()
	if found.is_empty():
		return false
	marks.append(found)
	Sfx.play_ui(player, "hitmarker", -11.0, 0.04)
	return true

func _say(message: String) -> void:
	if player.active and player.hud:
		player.hud.toast(message)

## The nearest alien body part along the crosshair with a clear view of it, or {}.
func part_under_crosshair() -> Dictionary:
	var cam: Transform3D = player.player_camera.get_camera_transform()
	var forward := -cam.basis.z
	var reach: float = float(player.weapon.range) + player.spring.spring_length
	var space := player.get_world_3d().direct_space_state
	var best := {}
	var best_score := INF
	var estate := player.has_method("focus_targets")
	var targets: Array = player.focus_targets() if estate else player.get_tree().get_nodes_in_group("aliens")
	for alien in targets:
		if not alien.get("rig") or not alien.is_alive():
			continue
		var to: Vector3 = alien.global_position + Vector3.UP - cam.origin
		var along := to.dot(forward)
		if along < 0.5 or along > reach or to.slide(forward).length() > 2.5:
			continue
		var rig: Node3D = alien.rig
		for part in PARTS:
			var bone: Transform3D = rig.pose[part[0]]
			var end: Vector3 = rig.pose[part[1]].origin if part[1] >= 0 else bone * Vector3(0, HEAD_LENGTH, 0)
			var near := Geometry3D.get_closest_points_between_segments(cam.origin, cam.origin + forward * reach,
				rig.sk.to_global(bone.origin), rig.sk.to_global(end))
			# A little forgiving, more so far away where a limb is a few pixels wide.
			var off := maxf(near[0].distance_to(near[1]) - float(part[2]), 0.0)
			if off > 0.06 + along * 0.004:
				continue
			var score := off * 20.0 + cam.origin.distance_to(near[1]) * 0.05 + near[0].distance_to(near[1])
			if score >= best_score:
				continue
			var spot: Vector3 = near[1] + (near[0] - near[1]).limit_length(float(part[2]) * 0.8)
			if estate:
				if player.focus_blocked(cam.origin,spot):continue
			elif not space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.origin, spot, 1, [player.get_rid()])).is_empty():
				continue
			best_score = score
			best = {"alien": alien, "bone": part[0], "at": bone.affine_inverse() * rig.sk.to_local(spot), "head": part[3]}
	return best


# ---------------------------------------------------------------- the volley

func _begin_volley() -> void:
	firing = true
	_shot_in = 0.0
	_aim_time = 0.0
	_stall = 0.0
	player._press_left = 0.0
	if player.cover and player.cover.blocked:
		player._leave_cover()  # nowhere to lean out from here
	_set_speed(VOLLEY_SLOW)

func _volley(real: float) -> void:
	player.intent.aim = true
	player.intent.reload = false
	player.intent.sprint = false
	player.intent.swap = -1
	if marks.is_empty() or player.mag <= 0 or player.weapon.is_empty():
		stop()
		return
	var point := mark_point(marks[0])
	var lined_up := _turn_to(point, real)
	_shot_in -= real
	_aim_time += real
	if player.reloading() or player.mantling or (player.cover and not player._cover_ready()):
		_stall += real
		if _stall > STALL_LIMIT:
			stop()
		return
	_stall = 0.0
	if _shot_in > 0.0 or not (lined_up or _aim_time > 0.4):
		return
	var m: Dictionary = marks.pop_front()
	player._fire_cooldown = 0.0
	player.fire({"alien": m.alien, "point": point, "head": m.head})
	player._recoil = 0.0  # the view is already swinging to the next one
	_shot_in = SHOT_GAP
	_aim_time = 0.0
	if marks.is_empty():
		stop()

## Swings the view toward a point. True once the crosshair is on it.
func _turn_to(point: Vector3, real: float) -> bool:
	var cam: Transform3D = player.player_camera.get_camera_transform()
	var now := -cam.basis.z
	var want := (point - cam.origin).normalized()
	var k := 1.0 - exp(-32.0 * real)
	player.orbit.rotation.y += angle_difference(atan2(-now.x, -now.z), atan2(-want.x, -want.z)) * k
	player.orbit.rotation.x = clampf(player.orbit.rotation.x + (asin(want.y) - asin(now.y)) * k, -1.2, 0.55)
	return now.dot(want) > 0.9992

func _on_hit(target: Object, _damage: float) -> void:
	if target and target.has_method("hear_shot") and not target.is_alive():
		energy = minf(energy + KILL_GAIN, MAX)

func _process(_delta: float) -> void:
	if player and player.active and player.hud and player.hud.get("focus_overlay"):
		player.hud.focus_overlay.show_state(self)
