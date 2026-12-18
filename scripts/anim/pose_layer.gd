extends SkeletonModifier3D
## Code-built animation layered over a Mixamo-style rig's walk and run clips:
## standing still, aiming (arms and spine follow the camera), strafing and backpedaling,
## crouching, sliding, jumping, recoil, reloading and climbing.
## Directions are in skeleton space, where the character faces +Z, up is +Y and its
## right side is -X. rig_body.gd fills `state` every frame.

var state := {
	"idle": 0.0,        # 1 when standing still
	"aim": 0.0,         # 1 = gun up at the crosshair
	"aim_dir": Vector3(0, 0, 1),
	"pitch": 0.0,       # radians, + looks up
	"leg_yaw": 0.0,     # radians the hips turn toward the movement direction
	"crouch": 0.0,
	"slide": 0.0,
	"air": 0.0,
	"recoil": 0.0,
	"reload": -1.0,     # 0..1 while reloading
	"mantle": 0.0,
	"aim_point": Vector3(0, 1.4, 50),  # where the crosshair lands, skeleton space
	"sprint": 0.0,      # extra forward lean
	"land": 0.0,        # knee dip after landing
	"rise": 0.0,        # -1 falling .. 1 rising, shapes the jump pose
	"roll": 0.0,        # lean into turns and strafes
	"time": 0.0,        # for breathing
}
var bones := {}
var _sk: Skeleton3D
## The held gun, placed here after every pose so it follows the final hand position.
var gun: Node3D
## A long gun: the left hand holds the fore-end instead of cupping the grip.
var two_handed := false
var gun_aim_world := Vector3.FORWARD

const NAMES := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]

## Finds the rig's bones (works with or without a "mixamorig:" style prefix).
func bind(skeleton: Skeleton3D) -> bool:
	_sk = skeleton
	for n in NAMES:
		var found := -1
		for i in range(skeleton.get_bone_count()):
			var bone_name := skeleton.get_bone_name(i)
			if bone_name == n or bone_name.ends_with(":" + n) or bone_name.ends_with("_" + n):
				found = i
				break
		if found < 0:
			push_warning("Rig is missing bone %s" % n)
			return false
		bones[n] = found
	return true

func _process_modification_with_delta(_delta: float) -> void:
	if bones.is_empty():
		return
	_sk = get_skeleton()
	var s := state
	var yaw: float = s.leg_yaw
	var turn := Quaternion(Vector3.UP, yaw)

	# Hips: drop for crouch and slide, turn toward where the legs are going.
	var hips: int = bones.Hips
	var drop: float = 0.33 * s.crouch * (1.0 - s.slide) + 0.6 * s.slide + 0.16 * s.land * (1.0 - s.air)
	var sway: Vector3 = Vector3(sin(s.time * 0.55) * 0.012, sin(s.time * 1.6) * 0.004, 0) * s.idle
	_sk.set_bone_pose_position(hips, _sk.get_bone_pose_position(hips) + Vector3(0, -drop, 0) + sway)
	_rotate(hips, turn, 1.0)
	_rotate(hips, Quaternion(Vector3(0, 0, 1), s.roll), 1.0)

	# Spine: undo the hips' turn so the chest faces the crosshair, then look up/down.
	var breathe: float = sin(s.time * 1.6) * 0.018 * s.idle
	var lean: float = 0.22 * s.crouch - 0.45 * s.slide + 0.2 * s.sprint * (1.0 - s.aim) + 0.25 * s.land + breathe
	var pitch: float = s.pitch * s.aim - lean
	for n in ["Spine", "Spine1", "Spine2"]:
		_rotate(bones[n], Quaternion(Vector3.UP, -yaw / 3.0), 1.0)
		_rotate(bones[n], Quaternion(Vector3(1, 0, 0), -pitch / 3.0), 1.0)

	# Legs.
	_leg_pose("Left", Vector3(0.08, -1, 0.02), Vector3(0, -1, -0.02), turn, s.idle * (1.0 - s.crouch) * (1.0 - s.air))
	_leg_pose("Right", Vector3(-0.08, -1, 0.02), Vector3(0, -1, -0.02), turn, s.idle * (1.0 - s.crouch) * (1.0 - s.air))
	var crouch_w: float = maxf(s.crouch * (1.0 - s.slide) * (0.95 if s.idle > 0.5 else 0.7), s.land * 0.6 * (1.0 - s.air))
	_leg_pose("Left", Vector3(0.14, -0.5, 0.86), Vector3(0, -1, -0.32), turn, crouch_w)
	_leg_pose("Right", Vector3(-0.14, -0.5, 0.86), Vector3(0, -1, -0.32), turn, crouch_w)
	_leg_pose("Right", Vector3(-0.1, -0.32, 0.95), Vector3(0, -0.22, 0.98), turn, s.slide)
	_leg_pose("Left", Vector3(0.14, -0.55, 0.83), Vector3(0, -0.5, -0.87), turn, s.slide)
	var air_w: float = s.air * (1.0 - s.slide)
	var tuck := clampf(0.5 + s.rise * 0.5, 0.0, 1.0)   # 1 = rising (knees up), 0 = falling (legs reach down)
	_leg_pose("Left", Vector3(0.1, -0.72, 0.69).lerp(Vector3(0.1, -0.95, 0.25), 1.0 - tuck), Vector3(0, -0.84, -0.55).lerp(Vector3(0, -0.97, -0.2), 1.0 - tuck), turn, air_w)
	_leg_pose("Right", Vector3(-0.1, -0.82, 0.5).lerp(Vector3(-0.1, -0.98, 0.05), 1.0 - tuck), Vector3(0, -0.9, -0.42).lerp(Vector3(0, -0.99, -0.12), 1.0 - tuck), turn, air_w)
	# Arms come out a little for balance in the air.
	var balance: float = air_w * (1.0 - s.aim)
	_arm_pose("Left", Vector3(0.6, -0.7, 0.2), Vector3(0.4, -0.6, 0.5), balance * 0.6)
	_arm_pose("Right", Vector3(-0.6, -0.7, 0.2), Vector3(-0.4, -0.6, 0.5), balance * 0.6)

	# Arms hanging when standing still (the walk and run clips swing them otherwise).
	var hang: float = s.idle * (1.0 - s.aim)
	_arm_pose("Left", Vector3(0.14, -1, 0.05), Vector3(0.05, -1, 0.2), hang)
	_arm_pose("Right", Vector3(-0.14, -1, 0.05), Vector3(-0.05, -1, 0.2), hang)

	# Aiming: right arm out along the crosshair, left hand meets it on the grip.
	if s.aim > 0.001:
		# Converge on the point under the crosshair, not just parallel to the camera.
		var dir: Vector3 = ((s.aim_point as Vector3) - _g(bones.RightArm).origin).normalized()
		if dir.length() < 0.5:
			dir = (s.aim_dir as Vector3).normalized()
		_arm_pose("Right", (dir + Vector3(0.2, -0.06, 0)).normalized(), dir, s.aim)
		var grip := _g(bones.RightHand).origin + Vector3(0.02, -0.05, -0.04)
		if two_handed:
			grip = _g(bones.RightHand).origin + dir * 0.36 + Vector3(0.0, -0.03, 0.0)
		var shoulder := _g(bones.LeftArm).origin
		var upper := ((grip - shoulder).normalized() + Vector3(0, -0.5, 0)).normalized()
		_point(bones.LeftArm, bones.LeftForeArm, upper, s.aim)
		_point(bones.LeftForeArm, bones.LeftHand, (grip - _g(bones.LeftForeArm).origin).normalized(), s.aim)

	# Recoil kicks the gun hand up.
	if s.recoil > 0.001:
		_rotate(bones.RightArm, Quaternion(Vector3(1, 0, 0), -0.12 * s.recoil), 1.0)
		_rotate(bones.RightForeArm, Quaternion(Vector3(1, 0, 0), -0.35 * s.recoil), 1.0)

	# Reload: both hands come to the chest and back.
	if s.reload >= 0.0:
		var w := sin(PI * clampf(s.reload, 0.0, 1.0))
		_arm_pose("Right", Vector3(-0.3, -0.75, 0.55), Vector3(0.6, 0.35, 0.7), w)
		_arm_pose("Left", Vector3(0.25, -0.8, 0.5), Vector3(-0.55, 0.3, 0.75), w)

	# Climbing a ledge: arms reach up.
	if s.mantle > 0.001:
		_arm_pose("Left", Vector3(0.2, 0.9, 0.4), Vector3(0.05, 0.9, 0.4), s.mantle)
		_arm_pose("Right", Vector3(-0.2, 0.9, 0.4), Vector3(-0.05, 0.9, 0.4), s.mantle)
	# Head follows where you look (when not aiming, the spine doesn't).
	var look: Vector3 = (s.aim_dir as Vector3).normalized()
	var head_w: float = (1.0 - s.aim) * (1.0 - s.mantle)
	if head_w > 0.001:
		var head_yaw := clampf(atan2(look.x, look.z), -1.0, 1.0)
		var head_pitch := clampf(asin(clampf(look.y, -1.0, 1.0)), -0.6, 0.5)
		for n in ["Neck", "Head"]:
			_rotate(bones[n], Quaternion(Vector3.UP, head_yaw * 0.5), head_w)
			_rotate(bones[n], Quaternion(Vector3(1, 0, 0), -head_pitch * 0.5), head_w)
	_place_gun(s.aim)

## The gun sits in the palm; its barrel follows the crosshair when aiming, else the forearm.
func _place_gun(aim: float) -> void:
	if gun == null:
		return
	var to_world := _sk.global_transform
	var hand := to_world * _g(bones.RightHand)
	var fore := to_world * _g(bones.RightForeArm)
	var along := (hand.origin - fore.origin).normalized()
	if along.length() < 0.5:
		along = gun_aim_world
	var dir := along.slerp(gun_aim_world.normalized(), clampf(aim, 0.0, 1.0)).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	gun.global_transform = Transform3D(Basis.looking_at(dir, up), hand.origin + along * 0.07)

# ---------------------------------------------------------------- helpers

func _g(i: int) -> Transform3D:
	return _sk.get_bone_global_pose(i)

## Adds a rotation, given in skeleton space, to bone i (blended by w).
func _rotate(i: int, q: Quaternion, w: float) -> void:
	if w <= 0.001:
		return
	var parent := _sk.get_bone_parent(i)
	var pg := _g(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var target := Basis(q) * _g(i).basis.orthonormalized()
	var local := (pg.inverse() * target).get_rotation_quaternion()
	var cur := _sk.get_bone_pose_rotation(i)
	_sk.set_bone_pose_rotation(i, cur.slerp(local, clampf(w, 0.0, 1.0)))

## Turns bone i so it points (toward its child bone) along `dir`.
func _point(i: int, child: int, dir: Vector3, w: float) -> void:
	if w <= 0.001 or dir.length() < 0.01:
		return
	var from := _g(child).origin - _g(i).origin
	if from.length() < 0.001:
		return
	_rotate(i, Quaternion(from.normalized(), dir.normalized()), w)

func _leg_pose(side: String, thigh: Vector3, shin: Vector3, turn: Quaternion, w: float) -> void:
	if w <= 0.001:
		return
	_point(bones[side + "UpLeg"], bones[side + "Leg"], turn * thigh.normalized(), w)
	_point(bones[side + "Leg"], bones[side + "Foot"], turn * shin.normalized(), w)

func _arm_pose(side: String, upper: Vector3, fore: Vector3, w: float) -> void:
	if w <= 0.001:
		return
	_point(bones[side + "Arm"], bones[side + "ForeArm"], upper.normalized(), w)
	_point(bones[side + "ForeArm"], bones[side + "Hand"], fore.normalized(), w)
