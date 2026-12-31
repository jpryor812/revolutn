extends Node3D
## Everything built by hand in the village that isn't salvage: huts, plaza, pier, ship,
## gate, signs, soil rows. Positions are hilltop-local (see village_layout.gd).
const RL := preload("res://scripts/world/ranch_layout.gd")
const Works := preload("res://scripts/world/village_works.gd")
const Life := preload("res://scripts/world/village_life.gd")
const VL := preload("res://scripts/world/village_layout.gd")
const ART := "res://assets/models/village/"
const PASTELS := ["f2a07f", "a5dcbc", "9fd0e6", "f5b5c4", "f8d77f"]
## Deck height, and where the pier leaves the road.
const DECK := 0.80
const PIER_START := 113.5
const PIER_X := 1.0

var land
var starter_parts:Array=[]
var lamps: Array[OmniLight3D] = []
var lamp_glass := StandardMaterial3D.new()
var _kit: Dictionary = {}
var works: RefCounted
var life: RefCounted
var glow_material := ShaderMaterial.new()
var _glow: Array = []        # [Transform3D, kind, colour]: see village_glow.gdshader
var _smokes: Array = []
var _time := 0.0

func build(terrain: Node3D) -> void:
	land = terrain
	name = "Village"
	add_to_group("village")
	for kit in ["plaza_kit", "landmark_kit", "works_kit", "things_kit", "office_kit"]:
		_load_kit(kit)
	lamp_glass.albedo_color = Color("ffe9bd")
	lamp_glass.emission_enabled = true
	lamp_glass.emission = Color("ffb04e")
	lamp_glass.emission_energy_multiplier = 0.0
	_huts()
	_plaza()
	_dock()
	_gate_and_signs()
	for size in range(4,49,2): _field(size)
	works = Works.new()
	works.build(self)
	field_size(16)
	life = Life.new()
	life.build(self)
	_night_lights()
	_sunbeams()
	# Snapshot membership before any campaign markers or construction are added.
	# A visiting company shares mesh resources but owns its own transforms and solids.
	for part in get_children():
		if part.visible or part==glow_node:starter_parts.append(part)

func _process(delta: float) -> void:
	_time += delta
	works.tick(_time)
	life.tick(_time)
	_clear_the_view()

## Tells every leaf where the player is, so foliage in front of the camera dissolves and
## grass bends from their feet (village_foliage.gdshader).
func _clear_the_view() -> void:
	var cam := get_viewport().get_camera_3d()
	var main := get_parent().get_parent() if get_parent() else null
	var hero: Node3D = main.get("survivor") if main else null
	if cam and main and main.get("sun"):
		# From above the whole forest should have a dark side, not just the near trees.
		var high := cam.global_position.y - RL.HILL
		var reach := snappedf(lerpf(120.0, 330.0, smoothstep(8.0, 64.0, high)), 15.0)
		reach *= main.shadow_range_scale
		if main.sun.directional_shadow_max_distance != reach:
			main.sun.directional_shadow_max_distance = reach
	if hero == null or cam == null:
		return
	var mine := hero.is_ancestor_of(cam) or cam.global_position.distance_to(hero.global_position) < 12.0
	for m: ShaderMaterial in [land.foliage_material, land.grass_material]:
		m.set_shader_parameter("hero", hero.global_position + Vector3(0, 1.1, 0))
		m.set_shader_parameter("clear_view", float(mine))

func _load_kit(file: String) -> void:
	var scene: Node = load(ART + file + ".glb").instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_kit[String(mi.name)] = mi.mesh
	scene.free()

static func mesh_of(file: String) -> Mesh:
	if file in ["boat_liner","boat_freighter"]: return preload("res://scripts/world/industrial_ships.gd").model(file.trim_prefix("boat_"))
	var scene: Node = load(ART + file + ".glb").instantiate()
	var found: Array = scene.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = found[0].mesh if not found.is_empty() else (scene as MeshInstance3D).mesh
	scene.free()
	# The GLB stores the livery in linear vertex colors. Extracting the mesh
	# alone can lose the imported scene's material override.
	if file in ["boat_schooner","boat_coaster"]:
		var paint:=StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo=true
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		paint.roughness=.8
		mesh.surface_set_material(0,paint)
	return mesh

# ---------------------------------------------------------------- helpers

func _ground(p: Vector2) -> Vector3:
	var w := RL.to_world(p)
	return Vector3(w.x, land.ground_height(w.x, w.y), w.y)

func _place(id: String, at: Vector3, yaw := 0.0, reach := 0.0, size := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = id.to_pascal_case()
	mi.mesh = _kit[id]
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at)
	if reach > 0.0:
		mi.visibility_range_end = reach
		mi.visibility_range_end_margin = 6.0
	add_child(mi, true)
	return mi

## A solid box in the space of `host`.
func _solid(host: Node3D, at: Vector3, size: Vector3, surface := "wood", pitch := 0.0) -> void:
	var body := host.get_node_or_null("Solid") as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "Solid"
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("impact_surface", surface)
		host.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = Transform3D(Basis(Vector3.RIGHT, pitch), at)
	body.add_child(cs)

func _solid_hull(host: Node3D, points: PackedVector3Array) -> void:
	var cs := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	cs.shape = hull
	host.get_node("Solid").add_child(cs)

func _many(id: String, at: Array, reach := 0.0, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _kit[id]
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = id.to_pascal_case() + "s"
	mmi.multimesh = mm
	if reach > 0.0:
		mmi.visibility_range_end = reach
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi, true)
	return mmi

func _light(at: Vector3, reach := 9.0) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = reach
	l.omni_attenuation = 1.1
	l.light_color = Color("ffbe73")
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	l.distance_fade_length = 20.0
	add_child(l)
	lamps.append(l)
	var glow := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(.19, .24, .19)
	glow.mesh = box
	glow.material_override = lamp_glass
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = 90.0
	glow.position = at
	add_child(glow)
	halo(at, 1.5)
	pool(at - Vector3(0, 2.6, 0), 4.2)

## Light you can see from any height: a soft disc facing the camera.
func halo(at: Vector3, size: float, colour := Color("ffb45a")) -> void:
	_glow.append([Transform3D(Basis().scaled(Vector3.ONE * size), at), 1.0, colour])

## Warm light lying on the ground.
func pool(at: Vector3, size: float, colour := Color("ff9a3c")) -> void:
	_glow.append([Transform3D(Basis(Vector3.RIGHT, -PI * .5).scaled_local(Vector3(size, size, 1)), at + Vector3(0, .07, 0)), 2.0, colour])

## A lit window pane on a wall of `host`, facing `yaw` in its space.
func pane(host: Node3D, at: Vector3, yaw: float, size: Vector2, colour := Color("ffc066")) -> void:
	_glow.append([host.transform * Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(size.x, size.y, 1)), at), 0.0, colour])

## f is main's daylight, 1 noon .. 0 night.
func set_daylight(f: float) -> void:
	var glow := smoothstep(.72, .25, f)
	lamp_glass.emission_energy_multiplier = 3.2 * glow
	glow_material.set_shader_parameter("level", glow)
	if glow_node:
		glow_node.visible = glow > .01
	for m in _smokes:
		m.albedo_color = Color("3a3f58").lerp(Color("cfcacb"), smoothstep(.1, .8, f))
	for l in lamps:
		l.visible = glow > .02
		l.light_energy = 2.1 * glow

# ---------------------------------------------------------------- huts

func _huts() -> void:
	_kit["hut_a"] = mesh_of("hut_a")
	_kit["hut_b"] = mesh_of("hut_b")
	for i in VL.HUTS.size():
		var plain := i % 2 == 0
		# All look east, toward the lane and the field.
		var hut := _place("hut_a" if plain else "hut_b", _ground(VL.HUTS[i]), PI * .5 + [.05, -.06, -.04, .07, .03][i])
		hut.name = "Hut%d" % i
		hut.set_instance_shader_parameter("tint", Color(PASTELS[i]))
		var dye := Color(["1a9087","cf5038","336e99","bc3c57"][i])
		preload("res://scripts/world/island_details.gd").new().porch(hut,plain,dye,i)
		if plain:
			_solid(hut, Vector3(0, 1.4, -.55), Vector3(5.0, 2.9, 4.0), "stone")
			_solid(hut, Vector3(0, -.1, .55), Vector3(5.2, .8, 5.9))
			_solid(hut, Vector3(-.55, -.02, 3.2), Vector3(1.3, .32, .5))
			for x in [-2.4, .8, 2.4]:
				_solid(hut, Vector3(x, 1.4, 2.8), Vector3(.16, 2.4, .16))
			pane(hut, Vector3(1.25, 1.73, 1.50), 0, Vector2(.85, 1.0)); pane(hut, Vector3(-.55, 1.3, 1.49), 0, Vector2(.9, 1.9), Color("e08030"))
			pane(hut, Vector3(2.53, 1.73, -.55), PI * .5, Vector2(.9, 1.0)); pane(hut, Vector3(-2.53, 1.73, -.75), -PI * .5, Vector2(.9, 1.0))
			pane(hut, Vector3(0, 1.73, -2.58), PI, Vector2(1.0, 1.0))
			_solid(hut, Vector3(1.65, .75, 2.8), Vector3(1.4, .9, .12))
			_solid_hull(hut, PackedVector3Array([Vector3(-2.9, 2.75, 1.8), Vector3(2.9, 2.75, 1.8), Vector3(-2.9, 2.75, -2.9), Vector3(2.9, 2.75, -2.9), Vector3(-2.9, 4.25, -.55), Vector3(2.9, 4.25, -.55)]))
		else:
			_solid(hut, Vector3(0, 1.9, -.6), Vector3(4.3, 2.4, 3.6))
			_solid(hut, Vector3(0, .32, -.0), Vector3(4.5, .8, 4.9))
			# Steps as a ramp, easy on a running player.
			_solid(hut, Vector3(.65, .24, 2.95), Vector3(1.2, .12, 1.45), "wood", .52)
			for x in [-2.05, .05, 2.05]:
				_solid(hut, Vector3(x, 1.7, 2.43), Vector3(.16, 2.2, .16))
			pane(hut, Vector3(-.95, 2.05, 1.25), 0, Vector2(.85, .95)); pane(hut, Vector3(.65, 1.7, 1.25), 0, Vector2(.85, 1.8), Color("e08030"))
			pane(hut, Vector3(2.2, 2.05, -.6), PI * .5, Vector2(.85, .95)); pane(hut, Vector3(-2.2, 2.05, -.6), -PI * .5, Vector2(.85, .95))
			_solid_hull(hut, PackedVector3Array([Vector3(-2.7, 2.9, 2.7), Vector3(2.7, 2.9, 2.7), Vector3(-2.7, 2.9, -2.8), Vector3(2.7, 2.9, -2.8), Vector3(-.8, 4.8, -.6), Vector3(.8, 4.8, -.6)]))

		# A lantern under every porch.
		var porch := hut.transform * (Vector3(.4, 2.2, 2.4) if plain else Vector3(-.4, 2.55, 2.1))
		halo(porch, 2.4)
		pool(hut.transform * Vector3(0, .3 if plain else .74, 2.0), 2.4)
		pool(hut.transform * Vector3(.2, .02, 4.6), 6.5)
		pool(hut.transform * Vector3(-3.6, .02, -.6), 4.0)
		pool(hut.transform * Vector3(3.6, .02, -.6), 4.0)
		var glass := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = .11
		ball.height = .26
		ball.radial_segments = 8
		ball.rings = 4
		glass.mesh = ball
		glass.material_override = lamp_glass
		glass.position = porch
		add_child(glass)

# ---------------------------------------------------------------- plaza

const LAMPS := [Vector2(7.4, 38.4), Vector2(3.6, 23.6), Vector2(-9.2, 27.8), Vector2(-2.9, 41.4), Vector2(-3.2, 55.0), Vector2(5.2, 70.0), Vector2(-17.6, 14.2), Vector2(-19.2, 43.4)]
const RIM := [Vector2(10.2, 27.6), Vector2(9.4, 36.6), Vector2(3.6, 42.0), Vector2(-7.9, 38.2), Vector2(-9.6, 30.2), Vector2(-2.7, 22.6)]

func _plaza() -> void:
	var pots: Array = []
	var posts: Array = []
	for p: Vector2 in LAMPS:
		var yaw := atan2(-(VL.PLAZA - p).y, (VL.PLAZA - p).x)
		posts.append(Transform3D(Basis(Vector3.UP, yaw), _ground(p)))
		_light(_ground(p) + Vector3(0, 2.77, 0))
	_many("lamp", posts, 160.0)
	for p: Vector2 in [Vector2(-4.2, 51.4), Vector2(-20.2, 51.3), Vector2(8.9, 50.8), Vector2(19.2, 50.8), Vector2(3.0, 41.0), Vector2(-4.6, 23.0)]:
		pots.append(Transform3D(Basis(Vector3.UP, p.x).scaled(Vector3.ONE * (1.0 + .2 * sin(p.y))), _ground(p)))
	_many("pot", pots, 120.0)
	var solid := Node3D.new()
	solid.name = "PlazaSolids"
	add_child(solid)
	for p: Vector2 in LAMPS:
		_solid(solid, _ground(p) + Vector3(0, 1.4, 0), Vector3(.24, 2.8, .24))
	for t: Transform3D in pots:
		_solid(solid, t.origin + Vector3(0, .35, 0), Vector3(.6, .7, .6))
	var stall_a := _place("stall_a", _ground(Vector2(7.9, 31.6)), -PI * .5 - .05, 170.0)
	var stall_b := _place("stall_b", _ground(Vector2(-5.6, 25.0)), .62, 170.0)
	for s in [stall_a, stall_b]:
		_solid(s, Vector3(0, .45, .35), Vector3(2.7, .9, .95))
		_solid(s, Vector3(0, 2.4, .1), Vector3(3.1, .12, 2.2), "wood", .24)
	for q in [[Vector2(4.9, 37.2), PI + .5], [Vector2(-5.6, 35.2), PI * .5 + .4]]:
		var bench := _place("bench", _ground(q[0]), q[1], 120.0)
		_solid(bench, Vector3(0, .24, 0), Vector3(1.7, .48, .5))
	var cart := _place("cart", _ground(Vector2(11.4, 33.8)), 2.6, 150.0)
	_solid(cart, Vector3(0, .55, 0), Vector3(1.9, 1.1, 1.2))
	# Bunting from mast to mast round the plaza, up to the bell tower and over to the bandstand.
	var masts: Array = []
	var swags: Array = []
	var tops: Array = []
	for p: Vector2 in RIM:
		var at := _ground(p)
		masts.append(Transform3D(Basis(), at))
		tops.append(at + Vector3(0, 4.35, 0))
		_solid(solid, at + Vector3(0, 2.0, 0), Vector3(.16, 4.0, .16))
	for i in tops.size():
		_swag(swags, tops[i], tops[(i + 1) % tops.size()], 2 if i != 1 else 2)
	_swag(swags, _ground(VL.BANDSTAND) + Vector3(0, 5.0, 0), tops[0], 1)
	_swag(swags, _ground(VL.BANDSTAND) + Vector3(0, 5.0, 0), tops[5], 2)
	# More along the house porch.
	for x in [[-18.4, -13.3], [-8.7, -5.6]]:   # either side of the office's sign
		_swag(swags, Vector3(x[0], 8.95, 33.9), Vector3(x[1], 8.95, 33.9), 1)
	_many("mast", masts, 200.0)
	var flags := _many("bunting", swags, 170.0, false)
	flags.set_instance_shader_parameter("flutter", 1.0)
	# Paper lanterns hang where the strings dip.
	for t: Transform3D in swags:
		if t.origin.z > 30.0:
			continue
		for u in [-1.3, 0.0, 1.3]:
			lantern(t * Vector3(u, -.42 * (1.0 - pow(u * .5, 2.0)) - .16, 0))
	_many("paper_lantern", _lanterns, 140.0, false)

var _lanterns: Array = []
const LANTERN_TONES := ["ff6a3a", "ffb83a", "ff5a7a", "ffe08a"]

func lantern(at: Vector3) -> void:
	_lanterns.append(Transform3D(Basis(Vector3.UP, at.x * 3.0).scaled(Vector3.ONE * .72), at))
	halo(at, .75, Color(LANTERN_TONES[_lanterns.size() % 4]))

func _swag(list: Array, a: Vector3, b: Vector3, pieces: int) -> void:
	for i in pieces:
		var p := a.lerp(b, float(i) / pieces)
		var q := a.lerp(b, float(i + 1) / pieces)
		var d := q - p
		var x := d / 4.0
		var z := x.cross(Vector3.UP).normalized()
		list.append(Transform3D(Basis(x, Vector3.UP, z), (p + q) * .5))

# ---------------------------------------------------------------- the dock

func _dock() -> void:
	_kit["pier"] = mesh_of("pier")
	_kit["steamship"] = mesh_of("steamship")
	var start := RL.to_world(Vector2(PIER_X, PIER_START))
	var pier := _place("pier", Vector3(start.x, DECK, start.y))
	_solid(pier, Vector3(0, -.2, 8.7), Vector3(5.4, .4, 17.8))
	_solid(pier, Vector3(.5, -.2, 21.3), Vector3(15.2, .4, 7.5))
	# A sloped lip so feet and cart wheels roll on from the road.
	_solid(pier, Vector3(0, -.17, -.55), Vector3(5.4, .3, 1.4), "wood", -.09)
	_solid(pier, Vector3(-5.6, 1.4, 22.4), Vector3(.8, 2.8, .8))
	_solid(pier, Vector3(6.3, .45, 19.25), Vector3(2.5, .95, .8))
	_solid(pier, Vector3(-4.9, .42, 18.8), Vector3(1.3, .85, .7))
	for x in [-2.55, 2.55]:
		for z in [4.2, 10.6, 17.0]:
			_solid(pier, Vector3(x, -.2, z), Vector3(.34, 1.9, .34))
	for p: Vector3 in [Vector3(2.3, 2.36, 1.21), Vector3(-2.3, 2.36, 16.91), Vector3(7.3, 2.36, 18.91)]:
		_light(pier.position + p, 8.0)
	# Timber extensions at the head and a separate landing alongside Hale's launch.
	for wing in [[Vector3(15,0,21.3),13.8,7.5],[Vector3(11,0,26.9),21.8,3.7],[Vector3(-4.3,0,9),3.2,8.]]:
		var center:Vector3=wing[0]
		var span:=Vector3(wing[1],.4,wing[2])
		_solid(pier,center-Vector3.UP*.2,span)
		var art=preload("res://scripts/town/town_art.gd")
		preload("res://scripts/world/pier_timber.gd").deck(pier,center-Vector3.UP*.19,Vector3(span.x,.38,span.z),ceili(span.z/.31))
		var timbers=Node3D.new()
		for side in [-1.,1.]:
			for k in range(ceili(span.x/5.)+1):
				var x=span.x*.45*(2.*k/ceili(span.x/5.)-1.)
				var at=center+Vector3(x,0,side*span.z*.44)
				var bollard=side>0 and (k==0 or k==ceili(span.x/5.))
				art._tube(timbers,.19,.17,3.1,"624535",at-Vector3.UP*(1.25 if bollard else 1.78))
				if bollard:art._tube(timbers,.20,.20,.09,"cf974c",at+Vector3.UP*.21)
				art._tube(timbers,.24,.22,.77,"394542",at-Vector3.UP*1.04)
			art._box(timbers,Vector3(span.x,.2,.19),"58382c",center+Vector3(0,-.4,side*(span.z*.5-.18)))
		var beams=MeshInstance3D.new()
		beams.mesh=preload("res://scripts/build/component_mesh.gd").bake(timbers.get_children())
		timbers.free()
		pier.add_child(beams)
		beams.visibility_range_end=145.
	var berth := RL.to_world(Vector2(-7,123))
	var ship := _place("steamship", Vector3(berth.x, RL.SEA, berth.y), 0.,0.,.44)
	ship.name = "Steamship"
	ship.add_to_group("hale_launch")
	_solid(ship, Vector3(0, .6, 0), Vector3(6.6, 3.6, 21.0), "metal")
	_solid(ship, Vector3(0, .6, -12.8), Vector3(5.0, 3.8, 5.4), "metal")
	_solid(ship, Vector3(0, .8, 12.4), Vector3(3.8, 4.6, 4.6), "metal")
	_solid(ship, Vector3(0, 3.0, -.9), Vector3(4.4, 2.6, 8.8), "metal")
	_solid(ship, Vector3(0, 5.4, 1.7), Vector3(3.6, 2.3, 2.7), "metal")
	_solid(ship, Vector3(0, 6.2, -2.2), Vector3(1.6, 4.4, 1.6), "metal")
	var home:=RL.to_world(VL.SHIP)
	_kit["boat_schooner"]=mesh_of("boat_schooner")
	var cargo:=_place("boat_schooner",Vector3(home.x,RL.SEA,home.y),-PI*.5)
	cargo.add_to_group("steamship")
	_solid(cargo,Vector3(0,.55,0),Vector3(4.9,2.6,17.))
	var bridge=Vector3(12,.27,29.36)
	preload("res://scripts/town/town_art.gd")._box(pier,Vector3(1.6,.16,1.6),"af8158",bridge,Vector3(-.37,0,0))
	_solid(pier,bridge,Vector3(1.6,.16,1.6),"wood",-.37)
	_smoke(ship, Vector3(0, 8.6, -2.5), .5, 12)

## Lazy puffs from the funnel, and from the cook's oven.
func _smoke(ship: Node3D, from: Vector3, size: float, amount: int) -> void:
	var p := GPUParticles3D.new()
	p.name = "FunnelSmoke"
	p.amount = amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.position = from
	p.visibility_aabb = AABB(Vector3(-30, -2, -30), Vector3(60, 30, 60))
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(.2, 1, -.3)
	m.spread = 7.0
	m.initial_velocity_min = lerpf(.6, 1.3, size)
	m.initial_velocity_max = lerpf(.8, 1.9, size)
	m.gravity = Vector3(-.10, .03, -.16)
	m.scale_min = .8
	m.scale_max = 1.3
	var grow := CurveTexture.new()
	var c := Curve.new()
	c.add_point(Vector2(0, .22)); c.add_point(Vector2(.25, .55)); c.add_point(Vector2(1, 1))
	grow.curve = c
	m.scale_curve = grow
	var fade := GradientTexture1D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, .8), Color(1, 1, 1, .45), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0, .08, .5, 1])
	fade.gradient = g
	m.color_ramp = fade
	p.process_material = m
	var puff := QuadMesh.new()
	puff.size = Vector2(3.4, 3.4) * size
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color("d9d3d6")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smokes.append(mat)
	mat.disable_receive_shadows = true
	var blob := GradientTexture2D.new()
	blob.width = 64
	blob.height = 64
	blob.fill = GradientTexture2D.FILL_RADIAL
	blob.fill_from = Vector2(.5, .5)
	blob.fill_to = Vector2(.5, .02)
	var bg := Gradient.new()
	bg.colors = PackedColorArray([Color(1, 1, 1, .85), Color(1, 1, 1, .5), Color(1, 1, 1, 0)])
	bg.offsets = PackedFloat32Array([0, .55, 1])
	blob.gradient = bg
	mat.albedo_texture = blob
	puff.material = mat
	p.draw_pass_1 = puff
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship.add_child(p)

# ---------------------------------------------------------------- night

func _night_lights() -> void:
	# The oven, the ship's portholes and masthead, the church, the gate, the causeway.
	var oven: Vector3 = _ground(Vector2(-22.5, -9.6)) + Vector3(0, .8, 0)
	halo(oven, 1.8, Color("ff7a28"))
	pool(_ground(Vector2(-21.2, -9.6)), 4.5, Color("ff7a28"))
	var ship: Node3D = get_node("Steamship")
	for side in [-1.0, 1.0]:
		for i in 7:
			pane(ship, Vector3(side * 2.33, 3.2, -4.2 + i * 1.25), side * PI * .5, Vector2(.42, .42), Color("ffc877"))
			if i % 2 == 0:
				halo(ship.transform * Vector3(side * 2.7, 3.2, -4.2 + i * 1.25), 1.5)
	halo(ship.transform * Vector3(0, 9.8, 7.4), 2.6, Color("ffe0a0"))
	halo(ship.transform * Vector3(0, 8.6, -9.0), 2.2, Color("ffe0a0"))
	halo(ship.transform * Vector3(-3.2, 3.6, 13.0), 1.6, Color("ff4030"))
	_church_start=_glow.size()
	var church: Node3D = get_node("Chapel")
	for z in [-2.4, 0.0, 2.2]:
		for side in [-1.0, 1.0]:
			pane(church, Vector3(side * 2.79, 2.5, z), side * PI * .5, Vector2(.55, 1.6), Color("ffb050"))
	halo(church.transform * Vector3(3.95, 14.7, 3.1), 4.6, Color("ffc070"))
	halo(church.transform * Vector3(0, 3.4, 4.7), 1.6)
	for k in 4:   # the clock is lit from behind
		halo(church.transform * (Vector3(3.95, 11.2, 3.1) + Basis(Vector3.UP, k * PI * .5) * Vector3(0, 0, 1.75)), 2.3, Color("ffdc98"))
	pool(church.transform * Vector3(0, .0, 6.4), 5.0)
	_church_end=_glow.size()
	# Broad warm light where people gather: plaza, bandstand, office porch, fruit dock, yards.
	for p: Array in [[VL.PLAZA, 21.0], [VL.BANDSTAND, 9.0], [Vector2(-11.5, 52.4), 13.0], [Vector2(-18.8, 12.0), 15.0], [Vector2(-18.4, -2.0), 13.0]]:
		pool(_ground(p[0]), p[1], Color("ff9030"))
	halo(_ground(VL.BANDSTAND) + Vector3(0, 3.1, 0), 3.2)
	for x in [-3.1, 3.1]:
		halo(_ground(VL.GATE + Vector2(x, 0)) + Vector3(0, 3.5, 0), 2.0)
	pool(_ground(VL.GATE + Vector2(0, 1.5)), 6.0)
	halo(_ground(VL.SHRINE) + Vector3(-.4, 1.7, 0), 1.2)
	pool(_ground(VL.SHRINE + Vector2(-1.4, 0)), 2.6)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var line: Array = land.creek_lines.filter(func(l): return l["moat"])
	for k in 260:
		var pts: PackedVector2Array = line[k % line.size()]["points"]
		var p: Vector2 = pts[r.randi() % pts.size()] + Vector2(r.randfn(0, 3.5), r.randfn(0, 3.5))
		_glow.append([Transform3D(Basis().scaled(Vector3.ONE * .16), Vector3(p.x, maxf(land.ground_height(p.x, p.y), RL.SEA) + r.randf_range(.4, 2.4), p.y)), 3.0, Color("c8ff6a")])
	glow_material.shader = load("res://assets/shaders/village_glow.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = _glow.size()
	for i in _glow.size():
		var g: Array = _glow[i]
		var c: Color = g[2]
		mm.set_instance_transform(i, g[0])
		mm.set_instance_custom_data(i, Color(c.r, c.g, c.b, g[1]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "NightGlow"
	mmi.multimesh = mm
	mmi.material_override = glow_material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	glow_node = mmi

var glow_node: MultiMeshInstance3D
var _church_start:int
var _church_end:int

func show_church(on:bool) -> void:
	var chapel:=get_node("Chapel") as Node3D
	if chapel.visible==on: return
	chapel.visible=on
	works.bell.visible=on
	chapel.get_node("Solid").collision_layer=1 if on else 0
	for i in range(_church_start,_church_end):
		glow_node.multimesh.set_instance_transform(i,_glow[i][0] if on else Transform3D(Basis(),Vector3.DOWN*500.))

var beams := ShaderMaterial.new()

## Sun shafts between the trees beside the creek.
func _sunbeams() -> void:
	beams.shader = load("res://assets/shaders/village_beams.gdshader")
	var r := RandomNumberGenerator.new()
	r.seed = 12
	var line: Array = land.creek_lines.filter(func(l): return l["moat"])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = 150
	for k in mm.instance_count:
		var pts: PackedVector2Array = line[k % line.size()]["points"]
		var p: Vector2 = pts[r.randi() % pts.size()] + Vector2(r.randfn(0, 5.0), r.randfn(0, 5.0))
		mm.set_instance_transform(k, Transform3D(Basis(), Vector3(p.x, maxf(land.ground_height(p.x, p.y), RL.SEA) - .2, p.y)))
		mm.set_instance_custom_data(k, Color(r.randf_range(8.0, 13.0), r.randf_range(.7, 2.2), r.randf_range(.10, .24), r.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Sunbeams"
	mi.multimesh = mm
	mi.material_override = beams
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ---------------------------------------------------------------- gate and signs

func _gate_and_signs() -> void:
	var gate := _place("gate", _ground(VL.GATE), 0.0)
	for x in [-3.1, 3.1]:
		_solid(gate, Vector3(x, 1.5, 0), Vector3(.86, 3.6, .86), "stone")
		for z in [-.8, .8]:
			_solid(gate, Vector3(x, .3, z), Vector3(.55, .6, .5))
	for q in [["sign_north", Vector2(-4.6, -93.0), PI], ["sign_field", Vector2(3.0, 21.4), -.5], ["sign_dock", Vector2(-3.6, 108.6), .35]]:
		var sign := _place(q[0], _ground(q[1]), q[2], 130.0)
		_solid(sign, Vector3(0, .9, 0), Vector3(.2, 1.8, .2))

# ---------------------------------------------------------------- the field

## Eight low ridges of turned earth. Only for the eye: they are 9 cm high and not solid.
var soil_sets: Array=[]
func field_size(slots:int) -> void:
	for i in soil_sets.size():
		for node in soil_sets[i]: node.visible=slots==4+2*i
	# The tilled ground painted on the terrain follows the same size.
	var rect: Rect2 = VL.cultivated(slots).grow(.9)
	var a: Vector2 = RL.to_world(rect.position)
	var b: Vector2 = RL.to_world(rect.end)
	if land and land.ground_material:
		land.ground_material.set_shader_parameter("field_rect", Vector4(a.x, a.y, b.x, b.y))
		var partial:=Vector3.ZERO
		for col in [1,4,0,5]:
			if VL.depth(slots,col)==4:
				var start:=RL.to_world(Vector2(4.+4.*col,3.))
				partial=Vector3(start.x-.9,start.x+4.9,start.y-.9)
		land.ground_material.set_shader_parameter("partial_lane",partial)

func _field(slots:int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var soil := Color("7a4229").srgb_to_linear()
	var dark := Color("55301f").srgb_to_linear()
	var z1 := VL.FIELD.end.y - .6
	var steps := 84
	var across := [-.62, -.38, -.14, .14, .38, .62]
	var up := [-.03, .055, .095, .095, .055, -.03]
	for row in VL.FIELD_ROWS:
		var depth:=VL.depth(slots,VL.FIELD_ROWS.find(row))
		if depth==0: continue
		var z0:=VL.lane_start(depth)+.6
		var rows: Array = []
		for i in steps + 1:
			var z := lerpf(z0, z1, float(i) / steps)
			var ring: Array = []
			var fat := r.randf_range(.86, 1.12)
			for k in across.size():
				var edge := k == 0 or k == across.size() - 1
				var x: float = row + across[k] * fat + (0.0 if edge else r.randf_range(-.05, .05))
				var y: float = up[k] + (0.0 if edge else r.randf_range(-.025, .02))
				if i == 0 or i == steps:
					y = -.03
				var w := RL.to_world(Vector2(x, z))
				ring.append([Vector3(w.x, land.ground_height(w.x, w.y) + y, w.y), dark.lerp(soil, clampf(y * 9.0 + r.randf() * .35, 0, 1))])
			rows.append(ring)
		for i in steps:
			for k in across.size() - 1:
				for c in [[i, k], [i, k + 1], [i + 1, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
					var v: Array = rows[c[0]][c[1]]
					var col: Color = v[1]
					st.set_color(Color(col.r, col.g, col.b, .47))
					st.set_uv(Vector2(v[0].x, v[0].z))
					st.set_smooth_group(0)
					st.add_vertex(v[0])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "SoilRows"
	mi.mesh = st.commit()
	mi.material_override = load(ART + "art.tres")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	soil_sets.append([mi,_mulch(r,slots)])

## Dead leaves pulled off the plants and laid along the rows to keep the soil damp.
func _mulch(r: RandomNumberGenerator,slots:int) -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two curled halves share a pale spine. A partly torn edge catches
	# the light even when most of the leaf has sunk into the planting row.
	for side: float in [-1.,1.]:
		var previous: Array = []
		for i in 8:
			var t := i/7.
			var width := .103*sin(PI*(t*.94+.03))
			if side<0. and i==4: width *= .46
			var center := Vector3(.022*sin(4.*t),.052+.033*sin(PI*t),.73*t-.365)
			var edge := center+Vector3(side*width,-.044+.022*cos(11.*t+side),.04)
			var row := [center,center+Vector3(.009*side,-.006,0),edge]
			if i>0:
				for strip in 2:
					var quad := [previous[strip],row[strip],row[strip+1],previous[strip+1]]
					if side>0.: quad.reverse()
					var color := Color("bf8544") if strip==0 else Color("965724").darkened(.18*sin(i*2.+side))
					var paint := color.srgb_to_linear()
					paint.a = .60
					for j in [0,1,2,0,2,3]:
						var v: Vector3 = quad[j]
						st.set_normal(Vector3(side*.27,1.,.16*cos(t*PI)).normalized())
						st.set_color(paint)
						st.set_uv(Vector2(v.z,v.x)*3.)
						st.add_vertex(v)
			previous = row
	st.index()
	_kit["mulch"] = st.commit()
	_kit["mulch"].surface_set_material(0, load(ART + "art.tres"))
	var at: Array = []
	for row in VL.FIELD_ROWS:
		var depth:=VL.depth(slots,VL.FIELD_ROWS.find(row))
		if depth==0: continue
		for i in 6*depth:
			var p := Vector2(row + r.randfn(0.0, .55), r.randf_range(VL.lane_start(depth) + .8, VL.FIELD.end.y - .8))
			var up := .09 * clampf(1.0 - absf(p.x - row) / .62, 0.0, 1.0)
			at.append(Transform3D(Basis.from_euler(Vector3(r.randf_range(-.12, .12), r.randf() * TAU, 0)).scaled(Vector3.ONE * r.randf_range(.6, 1.15)), _ground(p) + Vector3(0, up, 0)))
	return _many("mulch", at, 60.0, false)
