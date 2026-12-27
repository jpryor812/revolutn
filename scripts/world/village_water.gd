extends RefCounted
## The lagoon, the creek round the hill and the open sea, all one surface at RL.SEA, plus
## Spring Creek's two ribbons. Vertex colours carry bed depth for village_water.gdshader.
const RL := preload("res://scripts/world/ranch_layout.gd")
const CELL := 4.0

var land: Node3D
var material: ShaderMaterial

func build(terrain: Node3D) -> void:
	land = terrain
	material = ShaderMaterial.new()
	material.shader = load("res://assets/shaders/village_water.gdshader")
	for pair in [["ripples", "village_height_b"], ["broad", "village_height_b"]]:
		material.set_shader_parameter(pair[0], load("res://assets/textures/terrain/%s.jpg" % pair[1]))
	_lagoon()
	_open_sea()
	preload("res://scripts/world/river_crossings.gd").build(self)
	for line in land.creek_lines:
		if not line["moat"]:
			_ribbon(line["points"], float(line["width"]) + .8)
	_edge_of_world()

func _wet(x: float, z: float) -> bool:
	var i=land.Sites.site(x,z)
	if i:
		var q=land.Sites.home_point(i,x,z)
		if land.Sites.weight(q)>=1.:return _wet(q.x,q.y)
		return land.ground_height(x,z)<RL.SEA+.45
	if RL.inland(x, z) < 5.0:
		return true
	return RL.moat_amount(x, z) > 0.0 and absf(RL.edge_distance(x, z) - RL.MOAT_D) < RL.MOAT_HALF + 2.0

func _lagoon() -> void:
	var area: Rect2 = land.REGION
	var w := int(area.size.x / CELL)
	var h := int(area.size.y / CELL)
	var index := {}
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var ids := PackedInt32Array()
	var mouths: Array = []
	for line in land.creek_lines:
		if line["moat"]:
			var pts: PackedVector2Array = line["points"]
			mouths.append(pts[0] if RL.inland(pts[0].x, pts[0].y) < RL.inland(pts[-1].x, pts[-1].y) else pts[-1])
	var vert := func(i: int, j: int) -> int:
		var key := j * (w + 1) + i
		if not index.has(key):
			index[key] = verts.size()
			var x := area.position.x + i * CELL
			var z := area.position.y + j * CELL
			verts.append(Vector3(x, RL.SEA, z))
			var bed: float = RL.SEA - land.ground_height(x, z)
			var inland := RL.inland(x, z)
			var site=land.Sites.site(x,z)
			if site:
				var p=land.Sites.home_point(site,x,z)
				inland=RL.inland(p.x,p.y)
			var deep := clampf(bed / 9.0, 0.0, 1.0)
			# Run into the open sea's full depth over the last stretch, so no edge shows.
			if inland < -12.0:
				var rim := minf(minf(x - area.position.x, area.end.x - x), minf(z-area.position.y,area.end.y-z))
				deep = maxf(deep, smoothstep(110.0, 0.0, rim) * smoothstep(-12.0, -50.0, inland))
			# Creek water stays green-brown a little way out into the bay.
			var fresh := 1.0 - smoothstep(0.0, 14.0, 20.0 - inland)
			for m: Vector2 in mouths:
				fresh = maxf(fresh, .85 * (1.0 - smoothstep(3.0, 30.0, Vector2(x, z).distance_to(m))))
			colors.append(Color(deep, fresh, clampf(-inland / 120.0, 0.0, 1.0)))
		return index[key]
	for j in h:
		for i in w:
			var x := area.position.x + i * CELL
			var z := area.position.y + j * CELL
			if not (_wet(x, z) or _wet(x + CELL, z) or _wet(x, z + CELL) or _wet(x + CELL, z + CELL) or _wet(x + CELL * .5, z + CELL * .5)):
				continue
			var a: int = vert.call(i, j)
			var b: int = vert.call(i + 1, j)
			var c: int = vert.call(i, j + 1)
			var d: int = vert.call(i + 1, j + 1)
			ids.append_array(PackedInt32Array([a, b, c, b, d, c]))
	_mesh("Lagoon", verts, colors, ids)

func _open_sea() -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var ids := PackedInt32Array()
	var a: Rect2 = land.REGION
	for r: Rect2 in [Rect2(-3200,a.position.y-3000,6400,3000),Rect2(-3200, a.end.y, 6400, 3000), Rect2(-3200, 30, 3200 + a.position.x, a.end.y - 30), Rect2(a.end.x, 30, 3200 - a.end.x, a.end.y - 30)]:
		var n := 12
		var base := verts.size()
		for j in n + 1:
			for i in n + 1:
				var at := r.position + r.size * Vector2(float(i) / n, pow(float(j) / n, 1.6) if r.position.y > 100 else float(j) / n)
				verts.append(Vector3(at.x, RL.SEA, at.y))
				colors.append(Color(1, 0, 1))
		for j in n:
			for i in n:
				var k := base + j * (n + 1) + i
				ids.append_array(PackedInt32Array([k, k + 1, k + n + 1, k + 1, k + n + 2, k + n + 1]))
	_mesh("OpenSea", verts, colors, ids)

func _ribbon(line: PackedVector2Array, width: float) -> void:
	var pts := PackedVector2Array()
	for i in range(line.size() - 1):
		var steps := maxi(1, ceili(line[i].distance_to(line[i + 1]) / 2.0))
		for n in steps:
			pts.append(line[i].lerp(line[i + 1], float(n) / steps))
	pts.append(line[-1])
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var ids := PackedInt32Array()
	for i in pts.size():
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-dir.y, dir.x) * width * .5
		var y: float = land._creek_surface(pts[i]) - .015
		for s in [-1.0, 1.0]:
			verts.append(Vector3(pts[i].x + side.x * s, y, pts[i].y + side.y * s))
			colors.append(Color(.05, 1, 0))
		if i > 0:
			var k := i * 2
			ids.append_array(PackedInt32Array([k - 2, k - 1, k, k - 1, k + 1, k]))
	_mesh("SpringCreek", verts, colors, ids)

func _mesh(label: String, verts: PackedVector3Array, colors: PackedColorArray, ids: PackedInt32Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = ids
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("village_water")
	land.add_child(mi)

## An unseen wall on the seabed past the ship, so nobody walks off along it. It ends just
## above the water: out of reach of a jump, and out of the way of shots and cameras.
func _edge_of_world() -> void:
	var faces := PackedVector3Array()
	var last := Vector2.INF
	for i in range(-40, 41):
		var x := i * 5.0
		var z := maxf(RL.shore_z(x) + 33.0, 152.0 * (1.0 - smoothstep(44.0, 70.0, absf(x - 12.0))))
		var at := RL.to_world(Vector2(x, z))
		if last != Vector2.INF:
			var a := Vector3(last.x, -12, last.y)
			var b := Vector3(at.x, -12, at.y)
			var up := Vector3.UP * 13.0
			faces.append_array(PackedVector3Array([a, b, a + up, b, b + up, a + up]))
		last = at
	var body := StaticBody3D.new()
	body.name = "EdgeOfLagoon"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	land.add_child(body)
