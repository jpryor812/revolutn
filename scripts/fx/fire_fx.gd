extends Node3D
## Fire for the General's torch men and the boom of a banana rocket. Built from the same soft
## particle dots as scripts/fx/fx.gd, with a flickering light. blaze() burns for a while in one
## spot; boom() is one bang with smoke and flying pulp. torch() is a lit stick to hold.

const Fx = preload("res://scripts/fx/fx.gd")

var left := 0.0
var light: OmniLight3D
var _puff := 0.0
var _t := 0.0

static func blaze(owner: Node, at: Vector3, seconds := 10.0, size := 1.0) -> Node3D:
	var root := Fx._scene_root(owner)
	if root == null:
		return null
	var f: Node3D = load("res://scripts/fx/fire_fx.gd").new()
	f.left = seconds
	f.scale = Vector3.ONE * size
	f.top_level = true
	root.add_child(f)
	f.global_position = at
	f.light = OmniLight3D.new()
	f.light.light_color = Color(1.0, 0.55, 0.2)
	f.light.omni_range = 7.0 * size
	f.light.light_energy = 2.2
	f.light.position = Vector3.UP * 0.8
	f.add_child(f.light)
	return f

static func boom(owner: Node, at: Vector3, size := 1.0) -> void:
	var root := Fx._scene_root(owner)
	if root == null:
		return
	Fx._burst(at, Vector3.UP, root, {"amount": 26, "life": 0.45, "size": 0.9 * size, "spread": 80.0, "speed_min": 3.0, "speed_max": 9.0,
		"gravity": 2.0, "damping": 6.0, "glow": true, "grow": 2.2, "color": Color(1.0, 0.7, 0.25, 0.9)})
	Fx._burst(at, Vector3.UP, root, {"amount": 18, "life": 2.4, "size": 1.3 * size, "spread": 60.0, "speed_min": 1.0, "speed_max": 3.5,
		"gravity": -0.6, "damping": 1.2, "grow": 3.0, "color": Color(0.45, 0.4, 0.34, 0.55), "scale_curve": Fx._grow_curve()})
	Fx._burst(at, Vector3.UP, root, {"amount": 22, "life": 1.1, "size": 0.16, "spread": 75.0, "speed_min": 4.0, "speed_max": 10.0,
		"gravity": 14.0, "color": Color(0.98, 0.88, 0.35, 1.0)})
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.4)
	flash.omni_range = 14.0 * size
	flash.light_energy = 6.0
	flash.top_level = true
	root.add_child(flash)
	flash.global_position = at + Vector3.UP
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.5)
	tw.tween_callback(flash.queue_free)

## A lit torch for a soldier's hand: a stick with a little fire that never goes out.
static func torch() -> Node3D:
	var t := Node3D.new()
	var stick := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.035
	c.bottom_radius = 0.03
	c.height = 0.7
	stick.mesh = c
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.22, 0.12)
	stick.material_override = m
	t.add_child(stick)
	var flame: Node3D = load("res://scripts/fx/fire_fx.gd").new()
	flame.left = INF
	flame.scale = Vector3.ONE * 0.35
	flame.position = Vector3.UP * 0.4
	t.add_child(flame)
	return t

func _process(dt: float) -> void:
	_t += dt
	left -= dt
	if light:
		light.light_energy = (2.0 + 0.7 * sin(_t * 23.0) + 0.4 * sin(_t * 37.0)) * clampf(left / 1.5, 0.0, 1.0)
	_puff -= dt
	if _puff <= 0.0 and left > 0.0 and is_inside_tree():
		_puff = 0.09
		var s := scale.x
		var root := get_parent() if top_level else self
		var at := global_position
		Fx._burst(at + Vector3(randf_range(-0.3, 0.3) * s, 0.1, randf_range(-0.3, 0.3) * s), Vector3.UP, get_tree().current_scene if get_tree().current_scene else root,
			{"amount": 4, "life": 0.6, "size": 0.45 * s, "spread": 14.0, "speed_min": 1.2 * s, "speed_max": 2.4 * s, "gravity": -1.5, "glow": true,
			"grow": 1.1, "color": Color(1.0, 0.5 + randf() * 0.25, 0.12, 0.85)})
		if randf() < 0.3:
			Fx._burst(at + Vector3.UP * 0.9 * s, Vector3.UP, get_tree().current_scene if get_tree().current_scene else root,
				{"amount": 2, "life": 2.0, "size": 0.7 * s, "spread": 10.0, "speed_min": 0.8, "speed_max": 1.6, "gravity": -0.3, "damping": 0.4,
				"grow": 2.6, "color": Color(0.3, 0.28, 0.26, 0.35), "scale_curve": Fx._grow_curve()})
	if left <= 0.0 and left != -INF:
		queue_free()
