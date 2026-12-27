extends Node3D
## What you see past the jungle hills: more hills, mountains and a sleepy volcano, as one
## light mesh without collision. While the camera is in the village's region it stands in
## for the gray-box map, which is hidden; walk out of the region and they swap back.
const RL := preload("res://scripts/world/ranch_layout.gd")

var land: Node3D
var graybox: Node3D
var _noise := FastNoiseLite.new()
const VOLCANO := Vector2(-1580.0, -930.0)

func build(terrain: Node3D) -> void:
	land = terrain
	name = "Backdrop"
	_noise.seed = 4
	_noise.frequency = 1.0 / 340.0
	_noise.fractal_octaves = 4
	var area: Rect2 = land.REGION
	area = Rect2(area.position, Vector2(ceilf(area.size.x / 64.0), ceilf(area.size.y / 64.0)) * 64.0)
	# Walk the region's edge, then step outward in ever larger strides.
	var rim: Array[Vector2] = []
	var per := (area.size.x + area.size.y) * 2.0
	var count := int(per / 16.0)
	for i in count:
		var d := per * i / count
		if d < area.size.x: rim.append(area.position + Vector2(d, 0))
		elif d < area.size.x + area.size.y: rim.append(Vector2(area.end.x, area.position.y + d - area.size.x))
		elif d < area.size.x * 2.0 + area.size.y: rim.append(Vector2(area.end.x - (d - area.size.x - area.size.y), area.end.y))
		else: rim.append(Vector2(area.position.x, area.end.y - (d - area.size.x * 2.0 - area.size.y)))
	var centre := area.get_center()
	# Resolve the volcano rim and the intermediate ridges before widening
	# the spacing in the haze. The crater is only 92 metres across.
	var reach := [0.0, 14.0, 32.0, 56.0, 86.0, 122.0, 166.0, 220.0, 290.0,
		340.0, 366.0, 392.0, 418.0, 446.0, 480.0, 534.0, 600.0, 685.0,
		785.0, 910.0, 1060.0, 1250.0, 1500.0]
	var verts := PackedVector3Array()
	var ids := PackedInt32Array()
	for j in reach.size():
		for i in count:
			var p: Vector2 = rim[i] + (rim[i] - centre).normalized() * (reach[j] - (10.0 if j == 0 else 0.0))
			# The first ring starts inside the region, tucked under its ground.
			verts.append(Vector3(p.x, _height(p, reach[j]) - (5.0 if j == 0 else 0.0), p.y))
	for j in reach.size() - 1:
		for i in count:
			var a := j * count + i
			var b := j * count + (i + 1) % count
			ids.append_array(PackedInt32Array([a, a + count, b, b, a + count, b + count]))
	var st := SurfaceTool.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = ids
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	st.create_from(raw, 0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "FarHills"
	mi.mesh = st.commit()
	mi.material_override = load("res://assets/textures/terrain/village_ground.tres")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_jungle(verts, count, reach)

## Rounded treetops on the nearer slopes, thinning out into the haze.
func _jungle(verts: PackedVector3Array, count: int, reach: Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var groups := {}
	for j in range(1, reach.size() - 1):
		if reach[j] >= 366.0:
			break
		for i in count:
			var a := verts[j * count + i]
			var b := verts[j * count + (i + 1) % count]
			var c := verts[(j + 1) * count + i]
			var d := verts[(j + 1) * count + (i + 1) % count]
			for k in clampi(int(b.distance_to(a) * c.distance_to(a) / 210.0), 1, 4):
				# Follow both triangles of each quad so trees sit on steep slopes.
				var u := r.randf()
				var v := r.randf()
				var at := a + (b - a) * u + (c - a) * v
				if u + v > 1.0:
					at = d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
				if at.y < 3.0 or (at.z < 0.0 and absf(at.x) < 14.0):
					continue
				# Ragged groves leave glimpses of the foothills between crowns.
				var grove := smoothstep(-.38,.38,_noise.get_noise_2d(at.x * 3.3,at.z * 3.3))
				if r.randf() > (.15 + .75 * grove) * (1.0 - .55 * smoothstep(95.,380.,reach[j])):
					continue
				var size := r.randf_range(.82, 1.42) * (.84 + .32 * grove) * (1.0 + float(reach[j]) / 920.0)
				var key := Vector2i(floori(at.x / 220.0), floori(at.z / 220.0))
				if not groups.has(key):
					groups[key] = []
				groups[key].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * size), at - Vector3.UP * 1.6 * size))
	var crowns: Mesh = load("res://assets/models/nature/plants/clump_0.res")
	for key in groups:
		var mm: MultiMeshInstance3D = land._make_multimesh("FarJungle_%d_%d" % [key.x, key.y], crowns, land.foliage_material, groups[key])
		mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mm.get_parent() != null:
			mm.get_parent().remove_child(mm)
		add_child(mm)

func _height(p: Vector2, out: float) -> float:
	var edge: float = land.ground_height(p.x, p.y) if out < 1.0 else 0.0
	if out < 1.0:
		return edge
	# The mainland's coast bends away north on both sides, so the lagoon looks out to sea.
	var bend := 330.0 * smoothstep(280.0, 800.0, absf(p.x))
	var s := RL.inland(p.x, p.y + bend)
	# Broad summits carry the skyline. Fade the short ridges as the mesh
	# spacing grows so isolated vertices don't become distant spikes.
	var detail := _noise.get_noise_2d(p.x, p.y)
	var ridge := 1.0 - sqrt(detail * detail + .008) * 2.0
	var mass := _noise.get_noise_2d(p.x * .36 + 241., p.y * .42)
	var summit := .54 + .66 * mass
	var profile := lerpf(ridge, summit, .32 + .53 * smoothstep(240., 870., out))
	var h := 26.0 + out * .16 * (.35 + profile) + 60.0 * profile * profile * smoothstep(60.0, 420.0, out)
	if p.y < 0.0:
		h *= lerpf(smoothstep(8.0, 80.0, absf(p.x)), 1.0, smoothstep(90.0, 320.0, out))
	# Radial gullies split the flanks, dying away at the crater lip.
	var radial := p - VOLCANO
	var v := radial.length()
	if v > 46.0 and v < 540.0:
		var gully := radial.normalized() * 710.0 + radial * .4
		v *= 1.0 + .28 * _noise.get_noise_2d(gully.x,gully.y) * smoothstep(46.,140.,v) * smoothstep(540.,365.,v)
	var cone := 265.0 * exp(-v / 210.0)
	if v < 46.0:
		cone = 265.0 * exp(-46.0 / 210.0) - (46.0 - v) * .5
	h = maxf(h * (1.0 - .6 * smoothstep(420.0, 150.0, v)), 0.0) + cone
	h = lerpf(-12.0, h, smoothstep(-4.0, 70.0, s))
	# Continue the rim height into foothills, then gently roll up into
	# the range. Avoid sampling the playable world far outside its bounds.
	var foot: Vector2 = p - (p - land.REGION.get_center()).normalized() * maxf(0.0, out - 24.0)
	var join: float = land.ground_height(foot.x,foot.y) if out < 200.0 else h
	var height := lerpf(join,h,smoothstep(0.0,200.0,out))
	# Curve both sea passages outward beyond the piers. The headlands
	# descend over several rings instead of ending in a sheer wall.
	if p.y < land.REGION.position.y:
		var offshore: float = land.REGION.position.y - p.y
		var port: Vector2 = land.Sites.ORIGINS[2 if p.x < 0. else 3]
		var channel := absf(port.x) + .56 * offshore * smoothstep(110., 900., offshore)
		var width := 62. + .29 * minf(offshore, 550.)
		var slope := 45. + .27 * minf(offshore, 900.)
		var distance := absf(absf(p.x) - channel) + detail * slope * .31
		height = lerpf(-10., height, smoothstep(width, width + slope, distance))
	return height

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or graybox == null:
		return
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	var home: bool = land.REGION.grow(-4.0).has_point(at) and camera.global_position.y < 260.0
	if visible != home or graybox.visible == home:
		visible = home
		graybox.visible = not home
