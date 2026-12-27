extends RefCounted
## What things in the village look like: the real art if its file is there (paths in
## docs/BRIEF.md), otherwise a plain stand-in built here. Origin at ground centre, metres,
## facing +Z, so either one drops into the same spot.

const VILLAGE := "res://assets/models/village/"
const CAST := "res://assets/models/characters/"
const PROPS := "res://assets/models/props/"
const Bananas = preload("res://scripts/fx/banana_fx.gd")

static var _mats := {}

static func has(path: String) -> bool:
	return ResourceLoader.exists(path)

static func mat(color: String, roughness := 0.85) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color)
		m.roughness = roughness
		_mats[color] = m
	return _mats[color]

static func first_of(paths: Array) -> String:
	for p in paths:
		if has(p):
			return p
	return ""

## A scene to add, from `path` or made by `stand_in`.
static func scene(path: String, stand_in: Callable) -> Node3D:
	if has(path):
		var res = load(path)
		if res is PackedScene:
			return res.instantiate()
		if res is Mesh:
			var m := MeshInstance3D.new()
			m.mesh = res
			return m
	return stand_in.call()

## The same, flattened to [mesh, transform, material override] for a MultiMesh.
static func parts(path: String, stand_in: Callable) -> Array:
	var root := scene(path, stand_in)
	var out: Array = []
	var list: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		list.push_front(root)
	for m: MeshInstance3D in list:
		var xf := Transform3D.IDENTITY
		var n: Node = m
		while n is Node3D:
			xf = (n as Node3D).transform * xf
			if n == root:
				break
			n = n.get_parent()
		out.append([m.mesh, xf, m.material_override])
	root.free()
	return out

static func _part(parent: Node3D, mesh: Mesh, color: String, at: Vector3, turn := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat(color)
	m.position = at
	m.rotation = turn
	m.scale = size
	parent.add_child(m)
	return m

static func _box(parent: Node3D, size: Vector3, color: String, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _part(parent, b, color, at, turn)

static func _tube(parent: Node3D, bottom: float, top: float, height: float, color: String, at: Vector3, turn := Vector3.ZERO, sides := 10) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return _part(parent, c, color, at, turn)

# ---------------------------------------------------------------- plants and crates

static func plant_parts(stage: int) -> Array:
	var path := first_of(["%sbanana_plant_%d.glb" % [VILLAGE, stage], "%sbanana_plant_%d.res" % [VILLAGE, stage]])
	var result:=parts(path, _plant.bind(stage))
	# Freshly planted suckers keep their nursery stake until established.
	# Mature plants have the original painted leaf mesh and sway shader.
	if stage<2:
		var Batch=preload("res://scripts/build/component_mesh.gd")
		var id="nursery%d"%stage
		if not Batch.cache.has(id):
			var nursery:=Node3D.new()
			var height:float=[.44,.77][stage]
			_box(nursery,Vector3(.033,height,.034),"b28148",Vector3(.22,height*.5,.09))
			_box(nursery,Vector3(.154,.105,.019),"f8e2a9",Vector3(.22,height-.067,.11),Vector3(0,0,-.12))
			_box(nursery,Vector3(.074,.028,.015),"397b43",Vector3(.22,height-.069,.125),Vector3(0,0,.26))
			Batch.store(id,nursery)
		result.append([Batch.cache[id].Housing,Transform3D.IDENTITY,null])
	return result

static func _leaf(length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 5
	var rows: Array = []
	for i in n + 1:
		var t := float(i) / n
		var mid := Vector3(0, length * (0.55 * t - 0.75 * t * t), length * t * 0.85)
		var w := width * sin(PI * clampf(t * 0.9 + 0.08, 0.0, 1.0))
		rows.append([mid + Vector3(-w, w * 0.35, 0), mid, mid + Vector3(w, w * 0.35, 0)])
	for i in n:
		for k in 2:
			for v in [rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k], rows[i + 1][k + 1], rows[i][k + 1]]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()

static func _plant(stage: int) -> Node3D:
	var root := Node3D.new()
	var h: float = [0.45, 1.3, 1.9, 2.0][stage]
	_tube(root, 0.05 + 0.04 * h, 0.04 + 0.02 * h, h, "7f9a45", Vector3(0, h * 0.5, 0), Vector3.ZERO, 7)
	var leaf := _leaf([0.7, 1.4, 1.9, 2.0][stage], [0.12, 0.24, 0.32, 0.33][stage])
	var count: int = [3, 6, 8, 8][stage]
	for i in count:
		var m := _part(root, leaf, "3f9b3a" if i % 2 == 0 else "58b043", Vector3(0, h * 0.97, 0), Vector3(-0.25 - 0.2 * (i % 2), TAU * i / count, 0))
		(m.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	if stage == 2:
		_tube(root, 0.02, 0.1, 0.3, "8c2f55", Vector3(0.25, h * 0.72, 0.2), Vector3(0.3, 0, PI + 0.3), 6)
	if stage == 3:
		for row in 4:
			for i in 7:
				var a := TAU * i / 7.0 + row * 0.4
				var r := 0.13 - 0.018 * row
				_part(root, Bananas.banana(), "ffd52e", Vector3(0.34 + cos(a) * r, h * 0.83 - row * 0.12, 0.28 + sin(a) * r), Vector3(-PI * 0.5 - 0.3, -a + PI * 0.5, 0), Vector3.ONE * 0.95)
	return root

static func crate_parts() -> Array:
	return parts(VILLAGE + "banana_crate.glb", _crate)

static func _crate() -> Node3D:
	var root := Node3D.new()
	for y in [0.07, 0.2, 0.33]:
		_box(root, Vector3(0.7, 0.1, 0.03), "b98a4e", Vector3(0, y, 0.23))
		_box(root, Vector3(0.7, 0.1, 0.03), "b98a4e", Vector3(0, y, -0.23))
		_box(root, Vector3(0.03, 0.1, 0.46), "a87a42", Vector3(0.34, y, 0))
		_box(root, Vector3(0.03, 0.1, 0.46), "a87a42", Vector3(-0.34, y, 0))
	_box(root, Vector3(0.66, 0.03, 0.44), "8a6233", Vector3(0, 0.03, 0))
	for i in 12:
		_part(root, Bananas.banana(), "ffd52e", Vector3(-0.25 + 0.1 * (i % 6), 0.36 + 0.035 * (i % 3), -0.1 + 0.2 * (i / 6)), Vector3(0.2, 0.2 * (i % 4) - 0.3, 0), Vector3.ONE * 1.1)
	return root

static func mound_parts() -> Array:
	var Batch=preload("res://scripts/build/component_mesh.gd")
	if not Batch.cache.has("mulch"):
		var root:=Node3D.new()
		_tube(root,.486,.34,.118,"74492f",Vector3.UP*.031)
		_tube(root,.249,.202,.026,"492b1e",Vector3.UP*.093)
		for j in 15:
			var a=j*TAU/15.
			var at=Vector3(.343*sin(a),.091+.017*sin(2.*a),.343*cos(a))
			_box(root,Vector3(.138,.028,.041),["ad7845","cb9758","82512d"][j%3],at,Vector3(.2,a+.21,.075))
		Batch.store("mulch",root)
	return [[Batch.cache.mulch.Housing,Transform3D.IDENTITY,null]]

# ---------------------------------------------------------------- cart and horse

static func cart() -> Node3D:
	return scene(PROPS + "horse_cart.glb", _cart)

static func _cart() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(1.5, 0.1, 2.3), "9a6b3a", Vector3(0, 0.78, -0.1))
	for x in [-0.75, 0.75]:
		_box(root, Vector3(0.07, 0.36, 2.3), "b5803f", Vector3(x, 0.98, -0.1))
		_box(root, Vector3(0.07, 0.07, 2.4), "7a5128", Vector3(x * 0.62, 0.8, 2.1))
		var wheel := Node3D.new()
		wheel.name = "wheel_%s" % ("l" if x < 0 else "r")
		wheel.position = Vector3(x * 1.2, 0.56, -0.2)
		root.add_child(wheel)
		var rim := TorusMesh.new()
		rim.inner_radius = 0.48
		rim.outer_radius = 0.56
		rim.rings = 18
		rim.ring_segments = 5
		_part(wheel, rim, "c23b2e", Vector3.ZERO, Vector3(0, 0, PI * 0.5))
		for i in 4:
			_box(wheel, Vector3(0.04, 1.0, 0.05), "e0b04a", Vector3.ZERO, Vector3(PI * i / 4.0, 0, 0))
	_box(root, Vector3(1.5, 0.36, 0.07), "b5803f", Vector3(0, 0.98, -1.22))
	_box(root, Vector3(1.3, 0.08, 0.36), "7a5128", Vector3(0, 1.28, 0.95))
	return root

static func horse() -> Node3D:
	return scene(PROPS + "horse.glb", _horse)

static func _horse() -> Node3D:
	var root := Node3D.new()
	var coat := "8a5a34"
	var dark := "3a2517"
	var body := CapsuleMesh.new()
	body.radius = 0.3
	body.height = 1.45
	_part(root, body, coat, Vector3(0, 1.16, 0), Vector3(PI * 0.5, 0, 0))
	_tube(root, 0.2, 0.13, 0.8, coat, Vector3(0, 1.6, 0.72), Vector3(0.62, 0, 0))
	_box(root, Vector3(0.2, 0.24, 0.52), coat, Vector3(0, 1.93, 1.08), Vector3(0.4, 0, 0))
	_box(root, Vector3(0.06, 0.6, 0.14), dark, Vector3(0, 1.72, 0.6), Vector3(0.62, 0, 0))
	_tube(root, 0.08, 0.03, 0.7, dark, Vector3(0, 1.0, -0.82), Vector3(-0.25, 0, 0), 6)
	for i in 4:
		var leg := Node3D.new()
		leg.name = "leg_%d" % i
		leg.position = Vector3(-0.17 if i % 2 == 0 else 0.17, 0.95, 0.48 if i < 2 else -0.48)
		root.add_child(leg)
		_tube(leg, 0.055, 0.1, 0.95, coat, Vector3(0, -0.46, 0), Vector3.ZERO, 7)
		_tube(leg, 0.075, 0.065, 0.1, dark, Vector3(0, -0.9, 0), Vector3.ZERO, 7)
	for x in [-0.07, 0.07]:
		_tube(root, 0.04, 0.005, 0.14, coat, Vector3(x, 2.12, 0.94), Vector3.ZERO, 5)
	# A straw hat, with holes for the ears. She insisted.
	_tube(root, 0.24, 0.24, 0.03, "e6c877", Vector3(0, 2.08, 1.0), Vector3(0.3, 0, 0), 12)
	_tube(root, 0.13, 0.1, 0.12, "e6c877", Vector3(0, 2.14, 1.02), Vector3(0.3, 0, 0), 12)
	return root

# ---------------------------------------------------------------- people

## Keep all townspeople in the Platanera cast, even if a costume is unavailable.
static func person(art: String, _tint: String) -> Skeleton3D:
	var path := CAST + art + ".scn"
	if not has(path):
		push_warning("Missing village costume " + art)
		path = CAST + "villager_a.scn"
	return load(path).instantiate() as Skeleton3D

# ---------------------------------------------------------------- the pier

## A plain plank pier and a little steamer, for when the world has neither.
static func pier(length: float) -> Node3D:
	var root := Node3D.new()
	var body := StaticBody3D.new()
	body.set_meta("impact_surface", "wood")
	root.add_child(body)
	_box(root, Vector3(4.0, 0.16, length), "a98457", Vector3(0, -0.08, length * 0.5))
	for i in int(length / 3.0) + 1:
		for x in [-1.9, 1.9]:
			_tube(root, 0.13, 0.13, 3.4, "6f5232", Vector3(x, -1.1, i * 3.0), Vector3.ZERO, 7)
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 0.3, length)
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = Vector3(0, -0.15, length * 0.5)
	body.add_child(c)
	return root

static func ship() -> Node3D:
	return scene(VILLAGE + "steamship.glb", _ship)

static func _ship() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(6, 3.2, 22), "2d3b4a", Vector3(0, 0.6, 0))
	_box(root, Vector3(6.1, 0.4, 22.1), "c23b2e", Vector3(0, -0.7, 0))
	_box(root, Vector3(4.4, 2.2, 9), "f4ead2", Vector3(0, 3.2, -1))
	_tube(root, 0.9, 0.9, 4.4, "c23b2e", Vector3(0, 6.0, -1.5), Vector3.ZERO, 14)
	_tube(root, 0.95, 0.95, 0.7, "1f1f22", Vector3(0, 8.2, -1.5), Vector3.ZERO, 14)
	return root
