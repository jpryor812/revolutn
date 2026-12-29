extends Node3D
## Knocked out, the Platanera way: fall over, lie there with stars going round your head,
## then get up and shake it off. Used by soldiers and villagers alike; nobody dies here.
## This file is the timing and the sound. If the figure's rig can do its own knockout
## (rig.knock_out / get_up / is_down from scripts/anim/knockout.gd, the characters' work), it
## poses the body and the stars; otherwise the simple fall and get-up below stand in.

signal up

const Fall := preload("res://scripts/anim/frontier_fall.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const FALL_TIME := 0.92
const RISE_TIME := 1.15

var who: Node3D
var rig: Node3D
var _fall
var _t := 0.0
var _down_for := 4.0
var _lying: Array[Transform3D] = []
var _stars: Node3D
var _phase := "fall"
var quick_rise := false
var _own_pose := false              # the rig does the acting
static var _star_mesh: ArrayMesh
static var _star_mat: StandardMaterial3D

## `seconds` on the ground. Call rise() to end it early. `push` is the way they fall.
static func start(body: Node3D, body_rig: Node3D, push: Vector3, motion: Vector3, seconds: float, side := 0.3) -> Node3D:
	var k: Node3D = load("res://scripts/town/knockout.gd").new()
	k.who = body
	k.rig = body_rig
	k._down_for = seconds
	if push.length() < 0.1:
		push = Vector3.BACK
	k._own_pose = body_rig.has_method("knock_out") and body_rig.has_method("get_up") and body_rig.has_method("is_down")
	if k._own_pose:
		body_rig.knock_out(push, motion, Vector3.UP, true, 1.0 if side >= 0.0 else -1.0)
	else:
		k._fall = Fall.new(body_rig, push, motion, Vector3.UP, false, side)
	body.add_child(k)
	return k

func rise() -> void:
	if _phase == "down":
		_t = _down_for

## How long getting up takes, with a moment to dust off.
func rise_seconds() -> float:
	return 2.1 if _own_pose else RISE_TIME + 0.1

func lying() -> bool:
	return _phase != "rise"

func _head() -> Vector3:
	return rig.sk.to_global(rig.pose[2].origin)

func _physics_process(dt: float) -> void:
	advance(dt)

## The estate drives its own combat clock so pausing a journal also pauses a fall.
func advance(dt: float) -> void:
	_t += dt
	if _own_pose:
		_rig_does_it(dt)
		return
	match _phase:
		"fall":
			_fall.sample(minf(_t / FALL_TIME, 1.0), rig)
			if _t >= FALL_TIME:
				_phase = "down"
				_t = 0.0
				_lying = rig.pose.duplicate()
				_make_stars()
				Sfx.play(who, "dizzy", _head(), -9.0, 0.1, 25.0)
		"down":
			_stars.global_position = _head() + Vector3.UP * 0.34
			_stars.rotation.y += dt * 4.2
			if _t >= _down_for:
				_phase = "rise"
				_t = 0.0
		"rise":
			var t := clampf(_t / RISE_TIME, 0.0, 1.0)
			# Through a crouch on the way up, with a wobble for dignity.
			rig.update({"crouch": 1.0 - smoothstep(0.35, 1.0, t), "flinch": 0.12 * sin(t * 14.0) * (1.0 - t)}, dt)
			var k := smoothstep(0.0, 0.62, t)
			for i in _lying.size():
				rig.pose[i] = _lying[i].interpolate_with(rig.pose[i], k)
			rig.apply_pose()
			if rig.gun and k < 0.5:
				rig.gun.visible = false
			_stars.global_position = _head() + Vector3.UP * 0.38
			_stars.rotation.y += dt * 4.2
			_stars.scale = Vector3.ONE * (1.0 - t)
			if t >= 1.0:
				if rig.gun:
					rig.gun.visible = true
				up.emit()
				queue_free()

func _rig_does_it(dt: float) -> void:
	rig.update({}, dt * (2.0 if quick_rise and _phase == "rise" else 1.0))
	if _phase == "fall" and _t >= FALL_TIME:
		_phase = "down"
		_t = 0.0
		Sfx.play(who, "dizzy", _head(), -9.0, 0.1, 25.0)
	elif _phase == "down" and _t >= _down_for:
		_phase = "rise"
		_t = 0.0
		rig.get_up()
	elif _phase == "rise" and (not rig.is_down() or _t > 4.0):
		up.emit()
		queue_free()

func _make_stars() -> void:
	if _star_mesh == null:
		_star_mesh = _star()
		_star_mat = StandardMaterial3D.new()
		_star_mat.albedo_color = Color("ffd83d")
		_star_mat.emission_enabled = true
		_star_mat.emission = Color("ffb800")
		_star_mat.emission_energy_multiplier = 0.9
		_star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_stars = Node3D.new()
	_stars.top_level = true
	add_child(_stars)
	for i in 4:
		var m := MeshInstance3D.new()
		m.mesh = _star_mesh
		m.material_override = _star_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 70.0
		var a := TAU * i / 4.0
		m.position = Vector3(cos(a), 0.06 * sin(a * 2.0), sin(a)) * 0.36
		m.rotation = Vector3(0.3, -a + PI * 0.5, 0.25 * i)
		_stars.add_child(m)

static func _star() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [1.0, -1.0]:
		for i in 10:
			var pts: Array = []
			for k in [i, i + 1]:
				var r: float = 0.115 if k % 2 == 0 else 0.05
				var a: float = TAU * k / 10.0 + PI * 0.5
				pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
			st.set_normal(Vector3(0, 0, face))
			st.add_vertex(Vector3(0, 0, 0.03 * face))
			st.add_vertex(pts[0])
			st.add_vertex(pts[1])
	return st.commit()
