extends RefCounted
## Bananas in flight and where they land: every shot in the game is fruit. The hit itself is
## decided the instant the trigger is pulled (player.gd, alien.gd); this is the picture of it.

const Fx = preload("res://scripts/fx/fx.gd")
const SHOT_ART := "res://assets/models/weapons/banana_shot.glb"
const PEEL_ART := "res://assets/models/weapons/banana_peel.glb"
const SPEED := 130.0              # metres a second: quick, but you see it go
const MAX_SPLATS := 40
const MAX_PEELS := 14

static var _banana: Mesh
static var _peel: Mesh
static var _streak: Material
static var _splat_tex: Texture2D
static var _splats: Array = []
static var _peels: Array = []

class Flight extends Node3D:
	var from: Vector3
	var to: Vector3
	var t := 0.0
	var time := 0.1
	var spin: Node3D
	var tail: MeshInstance3D
	var land := Callable()
	func _process(dt: float) -> void:
		t += dt / time
		if t >= 1.0:
			if land.is_valid():
				land.call()
			queue_free()
			return
		global_position = from.lerp(to, t) + Vector3.UP * 0.12 * sin(t * PI) * minf(from.distance_to(to) / 20.0, 1.0)
		spin.rotation.x += dt * 26.0
		var gone := from.distance_to(global_position)
		var length := minf(gone, 2.6)
		tail.scale = Vector3(1, 1, maxf(length, 0.01))
		tail.position = Vector3(0, 0, length * 0.5)

## A banana from `from` to `to`, then `land` (if given) when it gets there.
static func shot(owner: Node, from: Vector3, to: Vector3, land := Callable(), size := 1.0, visible_muzzle := Vector3.INF) -> void:
	var root := Fx._scene_root(owner)
	var d := from.distance_to(to)
	if root == null or d < 0.3:
		if land.is_valid():
			land.call()
		return
	# Preserve flight time from the actual trace even on a long launcher.
	var f := Flight.new()
	f.time = d / SPEED
	if visible_muzzle.is_finite() and from.distance_to(visible_muzzle)<d-.3:
		from=visible_muzzle
		d=from.distance_to(to)
	f.from = from
	f.to = to
	f.land = land
	f.top_level = true
	root.add_child(f)
	var dir := (to - from) / d
	f.global_transform = Transform3D(Basis.looking_at(dir, Vector3.RIGHT if absf(dir.y) > 0.95 else Vector3.UP), from)
	f.spin = Node3D.new()
	f.add_child(f.spin)
	var fruit := MeshInstance3D.new()
	fruit.mesh = banana()
	fruit.scale = Vector3.ONE * 1.5 * size
	fruit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.spin.add_child(fruit)
	f.tail = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.022, 0.022, 1.0)
	f.tail.mesh = box
	f.tail.material_override = _streak_mat()
	f.tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(f.tail)

## Pulp on whatever it hit. `who` true = a person: more mush, a peel, and stars.
static func splat(owner: Node, at: Vector3, normal: Vector3, who := false) -> void:
	var root := Fx._scene_root(owner)
	if root == null:
		return
	var n := normal.normalized() if normal.length() > 0.1 else Vector3.UP
	Fx._burst(at, n, root, {"amount": 14 if who else 9, "life": 0.5, "size": 0.085, "spread": 62.0, "speed_min": 1.2, "speed_max": 4.2, "color": Color("fff0a6")})
	Fx._burst(at, n, root, {"amount": 5, "life": 0.6, "size": 0.12, "spread": 70.0, "speed_min": 0.8, "speed_max": 2.6, "color": Color("f3c52c")})
	if who:
		if randf() < 0.5:
			_drop_peel(root, at, n)
		return
	_mark(root, at, n)
	if randf() < 0.3:
		_drop_peel(root, at, n)

static func _mark(root: Node, at: Vector3, n: Vector3) -> void:
	var decal := Decal.new()
	decal.texture_albedo = _splat()
	decal.size = Vector3.ONE * randf_range(0.34, 0.5)
	decal.cull_mask = 1
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 35.0
	decal.distance_fade_length = 10.0
	root.add_child(decal)
	var side := Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := side.cross(n).normalized()
	decal.global_transform = Transform3D(Basis(x, n, x.cross(n)).rotated(n, randf() * TAU), at)
	_keep(_splats, decal, MAX_SPLATS)

static func _drop_peel(root: Node, at: Vector3, n: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = peel()
	m.visibility_range_end = 45.0
	root.add_child(m)
	var out := Vector3(n.x, 0, n.z).normalized() * randf_range(0.3, 0.9) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
	var ground := root.get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + out + Vector3.UP * 0.2, at + out + Vector3.DOWN * 6.0, 1))
	var rest: Vector3 = ground.position if not ground.is_empty() else at + out
	m.global_position = at
	m.rotation = Vector3(randf(), randf() * TAU, randf())
	var tw := m.create_tween()
	tw.tween_property(m, "global_position", at + out * 0.5 + Vector3.UP * 0.35, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "global_position", rest + Vector3.UP * 0.02, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(m, "rotation", Vector3(0, randf() * TAU, 0), 0.3)
	_keep(_peels, m, MAX_PEELS)

static func _keep(list: Array, node: Node, most: int) -> void:
	list.append(node)
	while list.size() > most:
		var old = list.pop_front()
		if is_instance_valid(old):
			old.queue_free()

static func _streak_mat() -> Material:
	if _streak == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.9, 0.35, 0.4)
		_streak = m
	return _streak

static func _art(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is Mesh:
		return res
	if res is PackedScene:
		var s: Node = res.instantiate()
		var found: Array = s.find_children("*", "MeshInstance3D", true, false)
		if s is MeshInstance3D:
			found.push_front(s)
		var mesh: Mesh = found[0].mesh if not found.is_empty() else null
		s.free()
		return mesh
	return null

## About 18 cm long, lying along Z, curving up at the ends.
static func banana() -> Mesh:
	if _banana == null:
		_banana = _art(SHOT_ART)
	if _banana == null:
		_banana = curved(0.2, 0.026, Color("ffd52e"))
	return _banana

static func peel() -> Mesh:
	if _peel == null:
		_peel = _art(PEEL_ART)
	if _peel == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 4:
			var a := TAU * i / 4.0 + 0.3
			var d := Vector3(cos(a), 0, sin(a))
			var s := Vector3(-d.z, 0, d.x) * 0.035
			var pts := [Vector3(0, 0.07, 0), d * 0.07 + Vector3.UP * 0.055, d * 0.16 + Vector3.UP * 0.006, d * 0.2 + Vector3.UP * 0.012]
			for k in 3:
				var w0 := s * (0.5 if k == 0 else 1.0)
				var w1 := s * (0.15 if k == 2 else 1.0)
				for v in [pts[k] - w0, pts[k + 1] - w1, pts[k + 1] + w1, pts[k] - w0, pts[k + 1] + w1, pts[k] + w0]:
					st.set_color(Color("f0c020"))
					st.add_vertex(v)
		st.generate_normals()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.7
		st.set_material(m)
		_peel = st.commit()
	return _peel

static func curved(length: float, radius: float, color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var sides := 6
	for i in rings + 1:
		var t := float(i) / rings * 2.0 - 1.0
		var r := radius * sqrt(maxf(1.0 - pow(absf(t), 3.2), 0.05))
		var c := Vector3(0, length * 0.2 * t * t, t * length * 0.5)
		for k in sides:
			var a := TAU * k / sides
			st.set_smooth_group(0)
			st.set_color(color if absf(t) < 0.86 else Color("6b5a1c"))
			st.add_vertex(c + Vector3(cos(a), sin(a), 0) * r)
	for i in rings:
		for k in sides:
			var a := i * sides + k
			var b := i * sides + (k + 1) % sides
			for v in [a, b, a + sides, b, b + sides, a + sides]:
				st.add_index(v)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.55
	st.set_material(m)
	return st.commit()

static func _splat() -> Texture2D:
	if _splat_tex == null:
		var size := 64
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var blobs: Array = [[Vector2(32, 32), 13.0]]
		for i in 11:
			var a := rng.randf() * TAU
			blobs.append([Vector2(32, 32) + Vector2.from_angle(a) * rng.randf_range(9.0, 25.0), rng.randf_range(2.0, 5.5)])
		for x in size:
			for y in size:
				var f := 0.0
				for b in blobs:
					f += (b[1] * b[1]) / maxf(Vector2(x, y).distance_squared_to(b[0]), 1.0)
				var a := smoothstep(0.85, 1.15, f)
				var c := Color("ffe98a").lerp(Color("fff7cf"), clampf(f * 0.25, 0.0, 1.0))
				img.set_pixel(x, y, Color(c.r, c.g, c.b, a * 0.95))
		img.generate_mipmaps()
		_splat_tex = ImageTexture.create_from_image(img)
	return _splat_tex
