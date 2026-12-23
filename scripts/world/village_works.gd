extends RefCounted
## The village's landmarks and the belongings of the people who live in it: chapel,
## fountain, bandstand, causeway, northern gateway, guard posts, gardens, workplaces.
## Called by village.gd (`v`), whose helpers place and make things solid.
const RL := preload("res://scripts/world/ranch_layout.gd")
const VL := preload("res://scripts/world/village_layout.gd")
const Pass := preload("res://scripts/world/ranch_pass.gd")

var v
var bell: Node3D
var water: ShaderMaterial

func build(village: Node3D) -> void:
	v = village
	_chapel()
	_fountain()
	_plaza_room()
	_causeway()
	_north_gate()
	_homes()
	_gardens()
	_field_edge()
	_beach_and_pier()
	_office_and_store()

func at(x: float, z: float) -> Vector3:
	return v._ground(Vector2(x, z))

## A yaw that turns a model's front (+z) from `from` toward `to` (both local x/z).
func facing(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(d.x, d.y)

# ---------------------------------------------------------------- chapel and plaza

func _chapel() -> void:
	var c: MeshInstance3D = v._place("chapel", at(VL.CHAPEL.x, VL.CHAPEL.y), PI * .5)
	v._solid(c, Vector3(0, 2.1, 0), Vector3(5.8, 4.6, 8.7), "stone")
	v._solid(c, Vector3(3.95, 10.2, 3.1), Vector3(3.0, 20.4, 3.0), "stone")
	v._solid(c, Vector3(0, .0, 4.85), Vector3(3.4, .5, .9), "stone")
	v._solid_hull(c, PackedVector3Array([Vector3(-3, 4.2, 4.2), Vector3(3, 4.2, 4.2), Vector3(0, 6.1, 4.2), Vector3(-3, 4.2, -4.3), Vector3(3, 4.2, -4.3), Vector3(0, 6.1, -4.3)]))
	bell = v._place("bell", c.transform * Vector3(3.95, 15.65, 3.1), PI * .5)

func _fountain() -> void:
	var f: MeshInstance3D = v._place("fountain", at(VL.FOUNTAIN.x, VL.FOUNTAIN.y), facing(VL.FOUNTAIN, Vector2(0, 46)))
	# Two round steps you can stand on, a basin you can't.
	for q in [[2.75, .12, -.1], [2.45, .3, 0.0], [2.1, .9, 0.0], [.9, 3.0, 0.0]]:
		v._solid(f, Vector3(0, q[1] * .5 + q[2], 0), Vector3(q[0] * 1.72, q[1], q[0] * 1.72), "stone")
	var body: Node = f.get_node("Solid")
	for q in [[2.75, .12], [2.45, .3], [2.1, .9]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(q[0] * 1.72, q[1], q[0] * 1.72)
		cs.shape = box
		cs.transform = Transform3D(Basis(Vector3.UP, PI * .25), Vector3(0, q[1] * .5, 0))
		body.add_child(cs)
	water = ShaderMaterial.new()
	water.shader = load("res://assets/shaders/village_fountain.gdshader")
	var w: MeshInstance3D = v._place("fountain_water", f.position, f.rotation.y, 110.0)
	w.material_override = water
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A low seat wall with planting round the paving, open wherever a path comes in.
func _plaza_room() -> void:
	var walls: Array = []
	var ends: Array = []
	var r := 8.6
	for k in 21:
		var a := TAU * (k + .5) / 21.0
		var dir := Vector2(sin(a), cos(a))
		var p: Vector2 = VL.PLAZA + dir * r
		var mid := RL.to_world(p)
		# Gaps for every path, the stalls, the ELDER's corner and the bandstand.
		if v.land._track_distance(RL.to_world(VL.PLAZA + dir * (r + 3.2))) < 2.6 or p.distance_to(VL.BANDSTAND) < 4.6 or p.distance_to(Vector2(7.9, 31.6)) < 2.2:
			continue
		walls.append(Transform3D(Basis(Vector3.UP, a), Vector3(mid.x, RL.HILL, mid.y)))
		ends.append(a)
	v._many("plaza_wall", walls, 190.0)
	var solid := Node3D.new()
	solid.name = "PlazaWalls"
	v.add_child(solid)
	for t: Transform3D in walls:
		var host := Node3D.new()
		host.transform = t
		solid.add_child(host)
		v._solid(host, Vector3(0, .2, .18), Vector3(2.5, .75, 1.0), "stone")
	var b: MeshInstance3D = v._place("bandstand", at(VL.BANDSTAND.x, VL.BANDSTAND.y), facing(VL.BANDSTAND, VL.PLAZA) + PI, 260.0)
	v._solid(b, Vector3(0, .22, 0), Vector3(3.9, .56, 3.9), "stone")
	v._solid(b, Vector3(0, .12, -2.5), Vector3(1.8, .36, .7), "stone")
	for i in 8:
		var a := TAU * (i + .5) / 8.0
		v._solid(b, Vector3(sin(a) * 2.05, 1.7, cos(a) * 2.05), Vector3(.18, 2.5, .18))
		if i != 4 and i != 3:
			var m := TAU * (i + 1.0) / 8.0
			_rail(b, Vector3(sin(m) * 1.9, .95, cos(m) * 1.9), m, 1.5)
	var urns: Array = []
	for q: Vector2 in [Vector2(-18.6, 34.0), Vector2(-18.6, 40.0), Vector2(-2.0, 24.2), Vector2(1.8, 23.8), Vector2(-5.6, 40.6)]:
		urns.append(Transform3D(Basis(Vector3.UP, q.x), at(q.x, q.y)))
		v._solid(solid, at(q.x, q.y) + Vector3(0, .5, 0), Vector3(.6, 1.0, .6), "stone")
	v._many("urn", urns, 130.0)

func _rail(host: Node3D, pos: Vector3, yaw: float, width: float) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, .95, .12)
	cs.shape = box
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	host.get_node("Solid").add_child(cs)

# ---------------------------------------------------------------- the north

func _causeway() -> void:
	var mid := -RL.HALF.y - RL.MOAT_D - .4
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("0b1512")
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var w := RL.to_world(Vector2(0, mid))
	var top: float = Pass.deck_height(RL.edge_distance(w.x, w.y))
	# Sheared, not tilted: the courses follow the slope and the joints stay upright.
	var shear := Basis(Vector3.RIGHT, Vector3.UP, Vector3(0, Pass.DECK_SLOPE, 1))
	var paving: MeshInstance3D = v._place("causeway_paving", Vector3.ZERO, 0.0, 170.0)
	paving.transform = Transform3D(shear, Vector3(w.x, top + .015, w.y))
	paving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [1.0, -1.0]:
		var t := Transform3D(shear * Basis(Vector3.UP, 0.0 if side > 0 else PI), Vector3(w.x + side * 6.32, top, w.y))
		if side < 0:
			t.basis = Basis(Vector3.LEFT, Vector3.UP, Vector3(0, -Pass.DECK_SLOPE, -1))
		var wall: MeshInstance3D = v._place("causeway" if side > 0 else "causeway_west", Vector3.ZERO)
		wall.transform = t
		for a in [-1.75, 1.75]:
			var q := MeshInstance3D.new()
			var plane := QuadMesh.new()
			plane.size = Vector2(2.3, 2.4)
			plane.orientation = PlaneMesh.FACE_X
			q.mesh = plane
			q.material_override = dark
			q.position = Vector3(-.52, -1.7, a)
			q.visibility_range_end = 260.0
			wall.add_child(q)
		# Colliders don't shear, so they are tilted boxes on their own host.
		var host := Node3D.new()
		host.name = "CausewaySolid"
		host.transform = Transform3D(Basis(Vector3.RIGHT, -atan(Pass.DECK_SLOPE)), Vector3(w.x + side * 6.32, top, w.y))
		v.add_child(host)
		v._solid(host, Vector3(-side * .27, -1.42, 0), Vector3(.52, 2.8, 18.2), "stone")
		# The road leaves the causeway on its north-west corner, so that parapet is open.
		for part in ([[0.0, 18.2]] if side > 0 else [[5.0, 8.2], [-8.4, 1.4]]):
			v._solid(host, Vector3(-side * .27, .4, part[0]), Vector3(.52, .82, part[1]), "stone")
		v._solid(host, Vector3(-side * .85, -.3, 0), Vector3(1.2, .6, 18.2), "stone")

func _north_gate() -> void:
	# The gateway stands square across the road where it meets the far bank.
	var y := -126.5
	var z := RL.to_world(Vector2(0, y)).y
	var x := Pass.x_at(z)
	var along := Vector2(Pass.x_at(z - .5) - Pass.x_at(z + .5), -1.0).normalized()
	var right := Vector2(-along.y, along.x)
	var yaw := atan2(along.x, along.y)
	for q in [["gatepost_l", -6.4], ["gatepost_r", 6.4]]:
		var p: Vector2 = Vector2(x, y) + right * q[1]
		# The banner's writing faces whoever comes from the north.
		var post: MeshInstance3D = v._place(q[0] if q[1] < 0 else "gatepost_r", at(p.x, p.y), yaw, 260.0)
		v._solid(post, Vector3(0, 1.8, 0), Vector3(2.1, 4.4, 1.8), "stone")
	var s: Vector2 = Vector2(x, y) - along * 3.4 - right * 6.6
	var box: MeshInstance3D = v._place("sentry_box", at(s.x, s.y), yaw + .3, 200.0)
	v._solid(box, Vector3(0, 1.2, 0), Vector3(1.2, 2.5, 1.2))
	var bar: Vector2 = Vector2(x, y) - along * 1.2 - right * 5.2
	var pole: MeshInstance3D = v._place("barrier", at(bar.x, bar.y) + Vector3(0, .9, 0), 0.0, 170.0)
	pole.basis = Basis(Vector3.UP, atan2(-right.y, right.x)) * Basis(Vector3.BACK, 1.12)
	var plate: MeshInstance3D = v._place("sign_north_back", at(-4.6, -93.0), 0.0, 130.0)
	plate.name = "SignNorthBack"

func _guard_posts() -> void:
	for i in VL.GUARD_POSTS.size():
		var p: Vector2 = VL.GUARD_POSTS[i]
		var ground := at(p.x, p.y)
		var b: MeshInstance3D = v._place("bulwark", Vector3(ground.x, RL.HILL + VL.GUARD_RISE[i], ground.z), facing(p, Vector2(-2 if i < 2 else -3, -112)), 260.0)
		for k in 6:
			var a := -1.25 + k * .5
			v._solid(b, Vector3.ZERO, Vector3(.02, .02, .02))
			_rail(b, Vector3(sin(a) * 1.98, .30, cos(a) * 1.98), a, 1.1)
	var l := Vector2(-12.8, -47.2)   # west of the line from the north road to the bell tower
	var ruin: MeshInstance3D = v._place("lookout", at(l.x, l.y), .9, 260.0)
	for i in 14:
		var a := TAU * i / 14.0
		if absf(wrapf(a - .3, -PI, PI)) < .4:
			continue
		var high: float = 1.0 + 3.6 * pow(maxf(0.0, cos(a - 2.6)), 1.3)
		v._solid(ruin, Vector3(0, -5, 0), Vector3(.02, .02, .02), "stone")
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.2, high + .5, .55)
		cs.shape = box
		cs.transform = Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * 2.6, high * .5 - .25, cos(a) * 2.6))
		ruin.get_node("Solid").add_child(cs)

# ---------------------------------------------------------------- who lives where

func _thing(id: String, p: Vector2, yaw: float, box := Vector3.ZERO, reach := 150.0, size := 1.0) -> MeshInstance3D:
	var mi: MeshInstance3D = v._place(id, at(p.x, p.y), yaw, reach, size)
	if box != Vector3.ZERO:
		v._solid(mi, Vector3(0, box.y * .5, 0), box)
	return mi

func _homes() -> void:
	var E := PI * .5   # everything looks east, like the huts
	# Fisherman (-25, 24)
	_thing("boat_upturned", Vector2(-27.0, 29.6), 1.35, Vector3(1.0, 1.1, 4.0))
	_thing("net_rack", Vector2(-20.2, 28.6), .5, Vector3(3.2, 1.8, .3))
	_thing("net_pile", Vector2(-21.4, 20.6), 1.0)
	# Seamstress (-25, 10)
	_thing("sewing_table", Vector2(-21.4, 5.2), E, Vector3(1.6, .8, .9))
	_thing("line_posts", Vector2(-25.4, 17.0), .08)
	# Cook (-25, -4)
	_thing("clay_oven", Vector2(-23.4, -9.6), E, Vector3(1.7, 1.6, 1.5))
	_thing("firewood", Vector2(-27.2, -9.2), .1, Vector3(2.1, 1.1, .8))
	_thing("hen_house", Vector2(-25.6, -13.6), .9, Vector3(1.2, 1.3, .9))
	# Musician (-14, 16)
	_thing("music_corner", Vector2(-13.2, 20.6), .5, Vector3(.5, .5, .5))
	_thing("firewood", Vector2(-18.0, 13.0), E + .1, Vector3(2.1, 1.1, .8))
	# Gardener (-14, 2): beds below
	_thing("firewood", Vector2(22.0, 69.6), 0.0, Vector3(2.1, 1.1, .8))
	# The donkey, retired
	_thing("donkey_shade", VL.DONKEY, facing(VL.DONKEY, Vector2(-12, 43)))
	var shade: Node3D = v.get_child(v.get_child_count() - 1)
	for x in [-1.5, 1.5]:
		for z in [-1.2, 1.2]:
			v._solid(shade, Vector3(x, 1.1, z), Vector3(.18, 2.2, .18))
	v._solid(shade, Vector3(-.6, .3, -.95), Vector3(1.6, .6, .5))
	var s: MeshInstance3D = v._place("shrine", v._ground(VL.SHRINE), -PI * .5, 160.0)
	v._solid(s, Vector3(0, 1.2, -.05), Vector3(1.5, 2.6, 1.2), "stone")

func _fence(id: String, from: Vector2, to: Vector2, list: Array, solid: Node3D, gate := -1.0, layer: Array = []) -> void:
	var n := maxi(1, roundi(from.distance_to(to) / 2.0))
	var d := (to - from) / n
	var yaw := atan2(-d.y, d.x)
	for i in n:
		var p := from + d * (i + .5)
		if gate >= 0.0 and absf((i + .5) / n - gate) < .51 / n:
			if id in ["wattle", "stake_rope"]:
				var entry=v._place("picket_gate", at(p.x, p.y), yaw, 120.0)
				if id=="stake_rope": layer.append(entry)
			continue
		list.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(d.length() / 2.0, 1, 1)), at(p.x, p.y)))
		if solid:
			var host := Node3D.new()
			host.transform = Transform3D(Basis(Vector3.UP, yaw), at(p.x, p.y))
			solid.add_child(host)
			v._solid(host, Vector3(0, .4, 0), Vector3(d.length(), .9, .14))

func _round(id: String, r: Rect2, list: Array, solid: Node3D, gate_side: int, gate := .5) -> void:
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for k in 4:
		_fence(id, c[k], c[(k + 1) % 4], list, solid, gate if k == gate_side else -1.0)

func _gardens() -> void:
	var solid := Node3D.new()
	solid.name = "Fences"
	v.add_child(solid)
	var wattle: Array = []
	var a := Rect2(-18.0, 6.5, 7.6, 5.2)
	var b := Rect2(-18.0, -10.2, 7.6, 7.0)
	_round("wattle", a, wattle, solid, 1)
	_round("wattle", b, wattle, solid, 1)
	_round("wattle", VL.ORCHARD, wattle, solid, 3)
	var beds := {"bed_beans": [], "bed_greens": [], "bed_squash": [], "bed_maize": []}
	for q in [["bed_beans", -16.2, 7.6], ["bed_greens", -13.2, 7.6], ["bed_greens", -16.2, 9.1], ["bed_squash", -13.2, 10.6], ["bed_beans", -16.2, 10.6],
			["bed_maize", -16.2, -9.0], ["bed_maize", -13.2, -9.0], ["bed_maize", -16.2, -7.5], ["bed_squash", -16.2, -5.6], ["bed_squash", -13.2, -4.4], ["bed_greens", -16.2, -4.2], ["bed_beans", -13.2, -7.5],
			["bed_greens", -27.6, 1.6], ["bed_squash", 25.2, 31.0], ["bed_maize", 22.0, 31.2]]:
		beds[q[0]].append(Transform3D(Basis(Vector3.UP, .03 * q[1]), at(q[1], q[2])))
	for id in beds:
		v._many(id, beds[id], 150.0)
	v._many("wattle", wattle, 150.0)
	var bags: Array = []
	for p: Vector2 in [Vector2(18.6, 31.4), Vector2(28.6, 26.2)]:
		bags.append(Transform3D(Basis(), at(p.x, p.y)))
	v._many("net_pile", bags, 60.0)

func _field_edge() -> void:
	for i in v.soil_sets.size():
		var list:Array=[]
		var edge:=VL.boundary(8+4*i,.7)
		for j in range(1,edge.size()):
			_fence("stake_rope",edge[j-1],edge[j],list,null,.22 if j==edge.size()-1 else -1.,v.soil_sets[i])
		v.soil_sets[i].append(v._many("stake_rope",list,120.0))
	_thing("tool_shed", VL.SHED, facing(VL.SHED, Vector2(20, 26)), Vector3(2.0, 2.1, 1.7))
	_thing("scarecrow", Vector2(16.0, 20.6), -.4)
	_thing("scarecrow", Vector2(28.9, -8.0), -PI * .5)
	# Kerb stones where paths meet lawn, here and there, as if somebody meant to finish.
	var kerb: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for line in v.land.TRACKS:
		for i in range(1, line.size() - 1):
			var p: Vector2 = line[i]
			var q: Vector2 = line[i + 1]
			var d := (q - p).normalized()
			for k in int(p.distance_to(q) / 2.0):
				if r.randf() < .72:
					continue
				var at_: Vector2 = p + d * (k * 2.0 + 1.0) + Vector2(-d.y, d.x) * (line[0] + .25) * (1.0 if r.randf() < .5 else -1.0)
				var w := RL.to_world(at_)
				if absf(v.land._track_distance(w) - 1.95) > .35 or v.land._in_building_footprint(w, .3) or at_.distance_to(VL.PLAZA) < 10.0:
					continue
				kerb.append(Transform3D(Basis(Vector3.UP, atan2(-d.y, d.x) + r.randf_range(-.12, .12)), at(at_.x, at_.y)))
	v._many("kerb", kerb, 75.0, false)

func _beach_and_pier() -> void:
	_thing("dugout_a", Vector2(-11.4, 107.6), .55, Vector3(.9, .5, 4.6))
	_thing("dugout_b", Vector2(-14.6, 106.4), .9, Vector3(.9, .5, 4.6))
	_thing("fish_rack", Vector2(-21.0, 99.8), .4, Vector3(3.0, 1.7, .8))
	_thing("fish_rack", Vector2(-24.6, 98.2), .7, Vector3(3.0, 1.7, .8))
	_thing("net_rack", Vector2(14.6, 102.2), -.4, Vector3(3.2, 1.8, .3))
	var start := RL.to_world(Vector2(v.PIER_X, v.PIER_START))
	var deck := Vector3(start.x, v.DECK, start.y)
	var t: MeshInstance3D = v._place("trolley", deck + Vector3(1.75, 0, 15.1), .12, 120.0)
	v._solid(t, Vector3(0, .6, 0), Vector3(1.2, 1.2, 2.0))
	var ropes: Array = []
	for q in [[-2.1, 20.2], [5.9, 22.6], [-4.0, 23.6], [2.2, 7.4], [-6.0, 19.4]]:
		ropes.append(Transform3D(Basis(Vector3.UP, q[0]), deck + Vector3(q[0], 0, q[1])))
	v._many("rope_coil", ropes, 90.0)
	var nets: MeshInstance3D = v._place("net_pile", deck + Vector3(6.6, 0, 21.2), .6, 90.0)
	v._solid(nets, Vector3(0, .2, 0), Vector3(1.1, .4, .9))
	var pole: MeshInstance3D = v._place("flagpole", deck + Vector3(-6.2, 0, 19.2), 0.0, 320.0)
	v._solid(pole, Vector3(0, 1.8, 0), Vector3(.4, 3.6, .4))
	var gate := at(6.4, 82.4)
	v._place("flagpole", gate, 0.0, 320.0)

## Everything in here that moves by itself and isn't in village_life.gd.
# ---------------------------------------------------------------- office and fruit warehouse

## Free-standing things on the two floors (.2 m above the ground). What hangs on walls and
## roofs is in ranch_dressing.gd.
func _office_and_store() -> void:
	for f: Array in [
		["desk", -8.3, 58.1, -PI * .5, Vector3(1.7, .84, .84)], ["office_chair", -7.15, 58.1, -PI * .5 + .3, Vector3.ZERO],
		["safe", -6.75, 63.35, PI, Vector3(.86, 1.16, .74)], ["cabinet", -8.2, 63.55, PI, Vector3(.6, 1.33, .6)],
		["hat_stand", -9.3, 56.55, 0.0, Vector3.ZERO],
		["scales", 9.6, 55.0, PI * .5, Vector3(.9, .4, 1.2)], ["crate_stack_a", 18.5, 53.4, PI + .12, Vector3(1.95, 1.5, .7)],
		["crate_stack_b", 9.4, 58.0, PI * .5 - .06, Vector3(1.95, 1.0, .7)]]:
		var mi: MeshInstance3D = v._place(f[0], Vector3(f[1], RL.HILL + .2, f[2] + RL.CENTER.y), f[3], 70.0)
		if f[4] != Vector3.ZERO:
			v._solid(mi, Vector3(0, f[4].y * .5, 0), f[4])
	var deck: MeshInstance3D = v._place("loading_deck", Vector3(14, RL.HILL, 50.45 + RL.CENTER.y), PI, 150.0)
	v._solid(deck, Vector3(0, .05, 0), Vector3(8, .3, 2.6))
	_thing("crate_stack_a", Vector2(10.9, 50.9), PI - .1, Vector3(1.95, 1.5, .7), 130.0).position.y = RL.HILL + .2
	_thing("trolley", Vector2(17.4, 50.2), PI - .5, Vector3(.6, 1.1, .7), 90.0).position.y = RL.HILL + .2

func tick(time: float) -> void:
	bell.rotation.x = .34 * sin(time * 2.3) * (.35 + .65 * smoothstep(.2, .6, sin(time * .21)))
	var fan: Node3D = v.get_parent().dressing.fan
	if is_instance_valid(fan):
		fan.rotation.y = fposmod(time * 1.7, TAU)
