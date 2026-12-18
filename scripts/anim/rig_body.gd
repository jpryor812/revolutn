extends Node3D
## Drives a rigged character model (Meshy/Mixamo skeleton with "Walking" and "Running"
## clips): blends the clips to the body's speed, plays them backward for backpedaling,
## layers code-built poses on top (pose_layer.gd), and holds a revolver in the right hand.

const PoseLayer = preload("res://scripts/anim/pose_layer.gd")
const WeaponModels = preload("res://scripts/combat/weapon_models.gd")
## Ground speed (m/s) each clip looks right at, measured from the feet (see tests).
const WALK_CLIP_SPEED := 1.52
const RUN_CLIP_SPEED := 4.22
const WALK_TOP := 3.0          # above this the run clip takes over
const RUN_FULL := 4.6
const BACKPEDAL_FROM := deg_to_rad(110.0)
const MAX_LEG_TURN := deg_to_rad(80.0)
## Past this the clip would look frantic; the extra speed shows as a forward lean instead.
const MAX_CLIP_SCALE := 1.45

var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var tree: AnimationTree
var layer: SkeletonModifier3D
var gun: Node3D
var muzzle: Node3D
var _leg_yaw := 0.0
var _smoothed := {}

func setup(model: Node3D) -> bool:
	var skels := model.find_children("*", "Skeleton3D", true, false)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if skels.is_empty() or players.is_empty():
		return false
	skeleton = skels[0]
	anim_player = players[0]
	for clip in ["Walking", "Running"]:
		if not anim_player.has_animation(clip):
			push_warning("Rig has no %s clip" % clip)
			return false
		anim_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_build_tree()
	layer = PoseLayer.new()
	layer.name = "PoseLayer"
	skeleton.add_child(layer)
	if not layer.bind(skeleton):
		return false
	set_gun("38_revolver")
	return true

func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var walk := AnimationNodeAnimation.new()
	walk.animation = "Walking"
	var run := AnimationNodeAnimation.new()
	run.animation = "Running"
	bt.add_node("walk", walk)
	bt.add_node("run", run)
	bt.add_node("walk_speed", AnimationNodeTimeScale.new())
	bt.add_node("run_speed", AnimationNodeTimeScale.new())
	var blend := AnimationNodeBlend2.new()
	blend.sync = true
	bt.add_node("blend", blend)
	bt.connect_node("walk_speed", 0, "walk")
	bt.connect_node("run_speed", 0, "run")
	bt.connect_node("blend", 0, "walk_speed")
	bt.connect_node("blend", 1, "run_speed")
	bt.connect_node("output", 0, "blend")
	tree = AnimationTree.new()
	tree.name = "LocomotionTree"
	anim_player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(anim_player)
	tree.tree_root = bt
	tree.active = true

## Puts a weapon in the right hand ("" = empty hands). Rifles take both hands.
func set_gun(weapon_id: String) -> void:
	if gun:
		gun.queue_free()
		gun = null
		muzzle = null
	layer.gun = null
	layer.two_handed = false
	if weapon_id == "":
		return
	gun = WeaponModels.make(weapon_id)
	gun.name = "HeldGun"
	skeleton.add_child(gun)
	gun.top_level = true
	muzzle = gun.find_child("muzzle", true, false)
	layer.gun = gun
	layer.two_handed = WeaponModels.kind_of(weapon_id) == "rifle"

## Called every frame by the player. `st` holds: velocity (world), facing (the body's
## world basis), aim_dir (world), aiming (0..1), crouch, slide, air, recoil, reload (0..1 or -1),
## mantle, dead.
func update(st: Dictionary, delta: float) -> void:
	if tree == null:
		return
	var to_skel: Basis = skeleton.global_transform.basis.orthonormalized().inverse()
	var vel: Vector3 = st.velocity
	vel.y = 0.0
	var speed := vel.length()
	# Which way are the legs going compared with where the body faces?
	var local := to_skel * vel
	var rel := atan2(local.x, local.z) if speed > 0.3 else 0.0
	var backward := absf(rel) > BACKPEDAL_FROM
	var want_yaw := 0.0
	if speed > 0.3:
		want_yaw = wrapf(rel - PI, -PI, PI) if backward else rel
		want_yaw = clampf(want_yaw, -MAX_LEG_TURN, MAX_LEG_TURN)
	if st.get("slide", 0.0) > 0.5:
		want_yaw = 0.0
	_leg_yaw = lerp_angle(_leg_yaw, want_yaw, 1.0 - exp(-10.0 * delta))
	var direction := -1.0 if backward else 1.0
	var run_amount := clampf((speed - WALK_TOP) / (RUN_FULL - WALK_TOP), 0.0, 1.0)
	var moving: bool = speed > 0.3 and st.get("air", 0.0) < 0.5 and st.get("slide", 0.0) < 0.5 and not st.get("dead", false)
	tree.set("parameters/blend/blend_amount", run_amount)
	tree.set("parameters/walk_speed/scale", minf(speed / WALK_CLIP_SPEED, MAX_CLIP_SCALE) * direction if moving else 0.0)
	tree.set("parameters/run_speed/scale", minf(speed / RUN_CLIP_SPEED, MAX_CLIP_SCALE) * direction if moving else 0.0)

	var aim_dir: Vector3 = to_skel * (st.aim_dir as Vector3)
	var s: Dictionary = layer.state
	s.idle = _smooth("idle", 0.0 if moving else 1.0, 8.0, delta)
	s.aim = _smooth("aim", st.get("aiming", 0.0), 14.0, delta)
	s.aim_dir = aim_dir.normalized()
	s.pitch = asin(clampf(aim_dir.normalized().y, -1.0, 1.0))
	s.leg_yaw = _leg_yaw
	s.crouch = st.get("crouch", 0.0)
	s.slide = _smooth("slide", st.get("slide", 0.0), 12.0, delta)
	s.air = _smooth("air", st.get("air", 0.0), 10.0, delta)
	s.recoil = st.get("recoil", 0.0)
	s.reload = st.get("reload", -1.0)
	s.mantle = _smooth("mantle", st.get("mantle", 0.0), 14.0, delta)
	var to_skel_xf := skeleton.global_transform.affine_inverse()
	s.aim_point = to_skel_xf * (st.get("aim_point", skeleton.global_position + st.aim_dir * 50.0) as Vector3)
	s.sprint = _smooth("sprint", 1.0 if st.get("sprint", false) and speed > 5.0 else 0.0, 6.0, delta)
	s.land = st.get("land", 0.0)
	s.rise = _smooth("rise", clampf(st.velocity.y / 6.0, -1.0, 1.0), 8.0, delta)
	# Lean into turns and strafes, a little.
	var side := clampf(local.x / 7.0, -1.0, 1.0) if not backward else -clampf(local.x / 7.0, -1.0, 1.0)
	var turn_lean := clampf(-float(st.get("yaw_rate", 0.0)) * speed * 0.004, -0.12, 0.12)
	s.roll = _smooth("roll", side * 0.1 + turn_lean, 6.0, delta)
	s.time += delta
	layer.gun_aim_world = (st.aim_dir as Vector3).normalized()

func _smooth(key: String, target: float, rate: float, delta: float) -> float:
	var v: float = _smoothed.get(key, target)
	v = lerpf(v, target, 1.0 - exp(-rate * delta))
	_smoothed[key] = v
	return v

func muzzle_position() -> Vector3:
	return muzzle.global_position if muzzle else global_position
