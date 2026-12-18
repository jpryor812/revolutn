extends RefCounted
## One-shot visual effects: muzzle flash and impacts (the bananas themselves: banana_fx.gd).
## Everything here frees itself; nothing keeps running once it has played.

static var _tex_glow: Texture2D
static var _mats: Dictionary = {}

## What a bullet hit, for picking the puff and the sound.
static func surface_of(collider: Object) -> String:
	if collider == null:
		return "dirt"
	if collider is Node and (collider as Node).is_in_group("aliens"):
		return "alien"
	if collider is Node and (collider as Node).is_in_group("humans"):
		return "flesh"
	if collider.has_meta("impact_surface"):
		return String(collider.get_meta("impact_surface"))
	var d = collider.get("def")
	if d is Dictionary and not (d as Dictionary).is_empty():
		var id := String(d.get("id", "")) + " " + String(d.get("name", ""))
		id = id.to_lower()
		if "stone" in id or "brick" in id or "rock pile" in id or "well" in id:
			return "stone"
		if "scrap" in id or "metal" in id or "roof" in id or "steel" in id:
			return "metal"
		return "wood"
	return "dirt"

static func _scene_root(from: Node) -> Node:
	if from == null or not from.is_inside_tree():
		return null
	var tree := from.get_tree()
	return tree.current_scene if tree.current_scene else tree.root

static func _free_after(node: Node, seconds: float) -> void:
	node.get_tree().create_timer(seconds, false).timeout.connect(node.queue_free)

static func _glow() -> Texture2D:
	if _tex_glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_tex_glow = t
	return _tex_glow

## A particle material: camera-facing soft dots, tinted per particle.
static func _dot_mat(glow: bool) -> StandardMaterial3D:
	var key := "glow" if glow else "dust"
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _glow()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		if glow:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_receive_shadows = true
		_mats[key] = m
	return _mats[key]

static func _burst(at: Vector3, normal: Vector3, root: Node, opts: Dictionary) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(opts.get("amount", 10))
	p.lifetime = float(opts.get("life", 0.5))
	p.local_coords = false
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * float(opts.get("size", 0.08))
	quad.material = _dot_mat(bool(opts.get("glow", false)))
	p.mesh = quad
	p.direction = Vector3(0, 0, 1)
	p.spread = float(opts.get("spread", 35.0))
	p.initial_velocity_min = float(opts.get("speed_min", 1.5))
	p.initial_velocity_max = float(opts.get("speed_max", 4.0))
	p.gravity = Vector3(0, -float(opts.get("gravity", 9.8)), 0)
	p.damping_min = float(opts.get("damping", 0.0))
	p.damping_max = float(opts.get("damping", 0.0))
	p.scale_amount_min = 0.6
	p.scale_amount_max = float(opts.get("grow", 1.4))
	var ramp := Gradient.new()
	var c: Color = opts.get("color", Color.WHITE)
	ramp.set_color(0, c)
	ramp.set_color(1, Color(c.r, c.g, c.b, 0.0))
	p.color_ramp = ramp
	if opts.has("scale_curve"):
		p.scale_amount_curve = opts.scale_curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	var n := normal.normalized() if normal.length() > 0.1 else Vector3.UP
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	p.global_transform = Transform3D(Basis.looking_at(-n, up), at + n * 0.02)
	p.emitting = true
	_free_after(p, p.lifetime + 0.3)

static func _grow_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.4))
	c.add_point(Vector2(1, 1.0))
	return c

## Gun flash at the barrel: a quick light, a bright star and a little smoke.
static func muzzle_flash(from: Node, at: Vector3, dir: Vector3, color: Color = Color(1.0, 0.75, 0.4)) -> void:
	var root := _scene_root(from)
	if root == null:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.5
	light.omni_range = 5.0
	light.shadow_enabled = false
	root.add_child(light)
	light.global_position = at + dir * 0.1
	_free_after(light, 0.05)
	_burst(at + dir * 0.05, dir, root, {"amount": 3, "life": 0.06, "size": 0.32, "glow": true, "spread": 8.0,
		"speed_min": 0.5, "speed_max": 1.5, "gravity": 0.0, "color": Color(color.r, color.g, color.b, 0.9)})
	_burst(at + dir * 0.1, dir, root, {"amount": 5, "life": 0.7, "size": 0.18, "spread": 20.0, "speed_min": 0.4,
		"speed_max": 1.2, "gravity": -0.4, "damping": 1.5, "grow": 2.6, "color": Color(0.75, 0.72, 0.68, 0.35),
		"scale_curve": _grow_curve()})

const EFFECTS := {
	"muzzle_revolver": preload("res://assets/fx/muzzle_revolver.tscn"),
	"muzzle_rifle": preload("res://assets/fx/muzzle_rifle.tscn"),
	"scout_discharge": preload("res://assets/fx/scout_discharge.tscn"),
	"tracer": preload("res://assets/fx/tracer.tscn"),
	"impact_wood": preload("res://assets/fx/impact_wood.tscn"),
	"impact_stone": preload("res://assets/fx/impact_stone.tscn"),
	"impact_metal": preload("res://assets/fx/impact_metal.tscn"),
	"impact_dirt": preload("res://assets/fx/impact_dirt.tscn"),
	"alien_hit": preload("res://assets/fx/alien_hit.tscn"),
	"alien_death": preload("res://assets/fx/alien_death.tscn")
}

static func burst(from: Node, key: String, at: Vector3, direction: Vector3, distance_m := 0.) -> void:
	var root := _scene_root(from)
	if not root:
		return
	var node: Node3D = EFFECTS[key].instantiate()
	var n := direction.normalized() if direction.length_squared() > .001 else Vector3.UP
	node.top_level = true
	node.transform = Transform3D(Basis.looking_at(n,Vector3.RIGHT if absf(n.y) > .95 else Vector3.UP),at)
	node.set("distance_m", distance_m)
	root.add_child(node)

static func impact(from: Node, at: Vector3, normal: Vector3, surface: String) -> void:
	var root := _scene_root(from)
	if not root:
		return
	# Every shot is a banana: pulp and peel, never blood, never a hole.
	load("res://scripts/fx/banana_fx.gd").splat(from, at, normal, surface in ["alien", "flesh"])
