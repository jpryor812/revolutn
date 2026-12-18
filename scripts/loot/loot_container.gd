extends StaticBody3D
## Something you can search: a crate, barrel, cabinet, ore cart, alien fragment, or the
## satchel a dead character dropped. Holds its contents until you take them; whatever
## doesn't fit in your pack stays inside for next time.

const PLANKS := "res://assets/textures/pieces/weathered_brown_planks_diff_1k.jpg"
const METAL := "res://assets/textures/pieces/rusty_metal_sheet_diff_1k.jpg"

const NAMES := {"crate": "Crate", "barrel": "Barrel", "cabinet": "Cabinet", "cart": "Ore cart",
	"fragment": "Alien fragment", "satchel": "Dropped pack", "guns": "Your guns"}
const WeaponModels = preload("res://scripts/combat/weapon_models.gd")
## Art drop-in: a GLB at MODEL_DIR/<kind>.glb replaces the placeholder shapes. Origin at
## the bottom centre, about the size in BOUNDS (it's scaled to fit). The collider stays a box.
const MODEL_DIR := "res://assets/models/loot/"
const BOUNDS := {"crate": Vector3(0.9, 0.7, 0.7), "barrel": Vector3(0.6, 0.9, 0.6),
	"cabinet": Vector3(0.9, 1.5, 0.45), "cart": Vector3(1.2, 1.0, 0.9),
	"fragment": Vector3(1.1, 1.2, 0.9), "satchel": Vector3(0.5, 0.24, 0.32)}
const SEARCH_TIME := {"crate": 1.4, "barrel": 1.0, "cabinet": 1.8, "cart": 1.6, "fragment": 2.2, "satchel": 0.8, "guns": 0.6}

var container_id := ""
var kind := "crate"
var contents: Dictionary = {}
## True once it's been opened (contents rolled); empty + searched = nothing left.
var searched := false

static var _mats: Dictionary = {}
var _meshes: Array = []
var _model_meshes: Array = []

func setup(id: String, container_kind: String, items: Dictionary) -> void:
	container_id = id
	kind = container_kind
	contents = items.duplicate()
	name = "Loot_" + id
	collision_layer = 1
	collision_mask = 0
	add_to_group("loot")
	_build()

func display_name() -> String:
	return NAMES.get(kind, "Container")

func search_time() -> float:
	return float(SEARCH_TIME.get(kind, 1.4))

func is_empty() -> bool:
	for k in contents:
		if int(contents[k]) > 0:
			return false
	return true

## Marks it opened. Empty containers darken so you can tell at a glance.
func mark_searched() -> void:
	searched = true
	_refresh()

func _refresh() -> void:
	var done := searched and is_empty()
	for mi: MeshInstance3D in _meshes:
		if is_instance_valid(mi):
			var base = mi.get_meta("base", null)
			if base is Material:
				mi.material_override = _dimmed(base) if done else base
	for mi: MeshInstance3D in _model_meshes:
		if is_instance_valid(mi):
			mi.material_overlay = _dim_overlay() if done else null
	if kind == "guns" and done:
		for child in get_children():
			if child.name.begins_with("Gun_"):
				child.queue_free()
	if kind == "satchel" and done:
		queue_free()

# ---------------------------------------------------------------- looks

func _build() -> void:
	if _build_model():
		return
	match kind:
		"barrel":
			_cyl(Vector3(0, 0.45, 0), 0.3, 0.9, _mat("wood_dark", Color("6b4a2e"), PLANKS))
			for y in [0.15, 0.75]:
				_cyl(Vector3(0, y, 0), 0.31, 0.05, _mat("iron", Color("4a4642"), METAL))
			_collider(Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.6))
		"cabinet":
			_box(Vector3(0, 0.75, 0), Vector3(0.9, 1.5, 0.45), _mat("wood", Color("8a6a4a"), PLANKS))
			_box(Vector3(0, 0.75, 0.23), Vector3(0.8, 1.35, 0.02), _mat("wood_dark", Color("6b4a2e"), PLANKS))
			_box(Vector3(0.3, 0.8, 0.25), Vector3(0.04, 0.12, 0.03), _mat("iron", Color("4a4642"), METAL))
			_collider(Vector3(0, 0.75, 0), Vector3(0.9, 1.5, 0.45))
		"cart":
			_box(Vector3(0, 0.55, 0), Vector3(1.2, 0.6, 0.8), _mat("iron", Color("4a4642"), METAL))
			_box(Vector3(0, 0.78, 0), Vector3(1.05, 0.18, 0.65), _mat("ore", Color("2f2a26"), ""))
			for x in [-0.4, 0.4]:
				for z in [-0.42, 0.42]:
					var w := _cyl(Vector3(x, 0.18, z), 0.18, 0.06, _mat("iron", Color("4a4642"), METAL))
					w.rotation.x = PI / 2
			_collider(Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 0.9))
		"fragment":
			var glow := _mat("shard", Color("7a5cff"), "", true)
			var rock := _mat("shard_rock", Color("2c2a33"), "")
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(container_id)
			_box(Vector3(0, 0.15, 0), Vector3(1.1, 0.3, 0.9), rock).rotation.y = rng.randf() * TAU
			for i in 4:
				var p := PrismMesh.new()
				p.size = Vector3(0.22, rng.randf_range(0.5, 1.1), 0.22)
				var mi := MeshInstance3D.new()
				mi.mesh = p
				mi.material_override = glow
				mi.set_meta("base", glow)
				mi.position = Vector3(rng.randf_range(-0.35, 0.35), 0.3 + p.size.y * 0.5, rng.randf_range(-0.3, 0.3))
				mi.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))
				add_child(mi)
				_meshes.append(mi)
			var light := OmniLight3D.new()
			light.light_color = Color("8f75ff")
			light.light_energy = 0.8
			light.omni_range = 4.0
			light.position = Vector3(0, 0.8, 0)
			add_child(light)
			_collider(Vector3(0, 0.4, 0), Vector3(1.1, 0.8, 0.9))
		"guns":
			# The rifle and revolver laid out on the table, with a box of shells.
			var rifle := WeaponModels.make("hunting_rifle")
			rifle.name = "Gun_rifle"
			rifle.rotation = Vector3(0, PI / 2, PI / 2)
			rifle.position = Vector3(0, 0.03, -0.08)
			add_child(rifle)
			var pistol := WeaponModels.make("38_revolver")
			pistol.name = "Gun_revolver"
			pistol.rotation = Vector3(0, -PI / 2 + 0.3, PI / 2)
			pistol.position = Vector3(-0.2, 0.02, 0.14)
			add_child(pistol)
			var shells := _box(Vector3(0.28, 0.04, 0.14), Vector3(0.14, 0.08, 0.09), _mat("ammo_box", Color("8a3b2a"), ""))
			shells.name = "Gun_shells"
			_collider(Vector3(0, 0.05, 0), Vector3(1.0, 0.1, 0.45))
		"satchel":
			_box(Vector3(0, 0.12, 0), Vector3(0.5, 0.24, 0.32), _mat("leather", Color("5a3a22"), ""))
			_box(Vector3(0, 0.25, -0.02), Vector3(0.48, 0.04, 0.3), _mat("leather_dark", Color("3e2817"), ""))
			_collider(Vector3(0, 0.12, 0), Vector3(0.5, 0.24, 0.32))
		_:
			_box(Vector3(0, 0.35, 0), Vector3(0.9, 0.7, 0.7), _mat("wood", Color("8a6a4a"), PLANKS))
			for x in [-0.42, 0.42]:
				_box(Vector3(x, 0.35, 0), Vector3(0.07, 0.72, 0.72), _mat("wood_dark", Color("6b4a2e"), PLANKS))
			_collider(Vector3(0, 0.35, 0), Vector3(0.9, 0.7, 0.7))

## Uses Astra's model for this kind if there is one. Returns false to fall back to shapes.
func _build_model() -> bool:
	var path := MODEL_DIR + kind + ".glb"
	if not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	var inst := scene.instantiate() as Node3D
	var want: Vector3 = BOUNDS.get(kind, BOUNDS["crate"])
	var box := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var b := _local_xform(m, inst) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
		_model_meshes.append(m)
	if first:
		inst.free()
		return false
	var k := minf(minf(want.x / maxf(box.size.x, 0.01), want.y / maxf(box.size.y, 0.01)), want.z / maxf(box.size.z, 0.01))
	inst.scale = Vector3.ONE * k
	inst.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * k
	add_child(inst)
	if kind == "fragment":
		var light := OmniLight3D.new()
		light.light_color = Color("8f75ff")
		light.light_energy = 0.8
		light.omni_range = 4.0
		light.position = Vector3(0, 0.8, 0)
		add_child(light)
	_collider(Vector3(0, want.y * 0.5, 0), want)
	return true

static func _local_xform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

static func _dim_overlay() -> Material:
	if not _mats.has("dim_overlay"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0, 0, 0, 0.45)
		_mats["dim_overlay"] = m
	return _mats["dim_overlay"]

func _box(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(m, at, mat)

func _cyl(at: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 14
	return _add(m, at, mat)

func _add(mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	mi.set_meta("base", mat)
	add_child(mi)
	_meshes.append(mi)
	return mi

func _collider(at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	add_child(c)

static func _mat(key: String, color: Color, texture: String, glow := false) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		if texture != "" and ResourceLoader.exists(texture):
			m.albedo_texture = load(texture)
			m.albedo_color = color.lerp(Color.WHITE, 0.35)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 1.4
		if glow:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 1.6
			m.roughness = 0.3
		_mats[key] = m
	return _mats[key]

static func _dimmed(base: Material) -> Material:
	var key := "dim_%d" % base.get_instance_id()
	if not _mats.has(key):
		var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_color = m.albedo_color.darkened(0.45)
		m.emission_enabled = false
		_mats[key] = m
	return _mats[key]
