extends Node3D
## Gray-box of the whole map, built from data/map_layout.json and the baked heightmap
## (tools/map/generate_map.py). Gameplay layout only: plain shapes and flat colors.
## Astra's ranch terrain covers the area around the ranch; this fills in everything
## else and blends into it at the edge. Map (x, y) -> Godot (x, height, -y).

const LAYOUT_PATH := "res://data/map_layout.json"
const CHUNK_CELLS := 32
const BLEND_M := 40.0
const RL := preload("res://scripts/world/ranch_layout.gd")

var ranch_terrain: Node3D  # Astra's ranch terrain, optional
var layout: Dictionary = {}
var heights := PackedFloat32Array()
var origin := Vector2.ZERO
var cell := 8.0
var cols := 0
var rows := 0
var ranch_rect := Rect2()  # Godot x/z
var has_ranch := false
var plasma_wall: StaticBody3D
var _mats: Dictionary = {}


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	if not _load():
		return
	_build_ground()
	_build_water()
	_build_crossings_and_rail()
	_build_sites()
	_build_trees()
	_build_hive()
	print("MAP_GRAYBOX ready in %d ms | %dx%d cells | %d sites" % [Time.get_ticks_msec() - t0, cols, rows, layout.get("locations", []).size()])


func _load() -> bool:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("terrain"):
		push_error("Map gray-box needs map_layout.json with a baked terrain; run tools/map/generate_map.py")
		return false
	layout = parsed
	var t: Dictionary = layout["terrain"]
	origin = Vector2(t["origin"][0], t["origin"][1])
	cell = float(t["cell_m"])
	cols = int(t["cols"])
	rows = int(t["rows"])
	heights = FileAccess.get_file_as_bytes(t["heightmap"]).to_float32_array()
	if heights.size() != cols * rows:
		push_error("Heightmap size %d does not match %dx%d" % [heights.size(), cols, rows])
		return false
	if ranch_terrain and ranch_terrain.has_method("ground_height"):
		var consts: Dictionary = ranch_terrain.get_script().get_script_constant_map()
		if consts.has("REGION"):
			ranch_rect = consts["REGION"]
			has_ranch = true
	return true


# ------------------------------------------------------------------ heights

func _grid(i: int, j: int) -> float:
	return heights[clampi(j, 0, rows - 1) * cols + clampi(i, 0, cols - 1)]


## Baked height at map coordinates (bilinear).
func map_height(mx: float, my: float) -> float:
	var fx := (mx - origin.x) / cell
	var fy := (my - origin.y) / cell
	var i := floori(fx)
	var j := floori(fy)
	var tx := fx - i
	var ty := fy - j
	return lerpf(lerpf(_grid(i, j), _grid(i + 1, j), tx), lerpf(_grid(i, j + 1), _grid(i + 1, j + 1), tx), ty)


## Final ground height at Godot x/z, matching Astra's terrain around the ranch.
func height_at(x: float, z: float) -> float:
	var mine := map_height(x, -z)
	if z > 60.0:   # the sea, south of the village's headlands
		var out := RL.inland(x, z)
		mine = lerpf(minf(RL.SEA - 6.0, mine), mine, smoothstep(0.0, 60.0, out))
	if not has_ranch:
		return mine
	var outside := _outside_ranch(x, z)
	if outside >= BLEND_M:
		return mine
	var theirs: float = ranch_terrain.ground_height(x, z)
	if outside <= 0.0:
		return theirs - 0.08  # tuck just under Astra's ground so the two never flicker
	return lerpf(theirs - 0.08, mine, smoothstep(0.0, BLEND_M, outside))


func _outside_ranch(x: float, z: float) -> float:
	var dx := maxf(maxf(ranch_rect.position.x - x, x - ranch_rect.end.x), 0.0)
	var dz := maxf(maxf(ranch_rect.position.y - z, z - ranch_rect.end.y), 0.0)
	return Vector2(dx, dz).length() if (dx > 0.0 or dz > 0.0) else -1.0


func _g(map_point) -> Vector3:
	var mx := float(map_point[0])
	var my := float(map_point[1])
	return Vector3(mx, height_at(mx, -my), -my)


# ------------------------------------------------------------------ materials

func _mat(key: String, color: Color, alpha := 1.0, unshaded := false) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.roughness = 0.95
	if key=="trunk":
		m.albedo_texture=load("res://assets/textures/pieces/weathered_brown_planks_diff_1k.jpg")
		m.normal_enabled=true
		m.normal_texture=load("res://assets/textures/pieces/weathered_brown_planks_nor_gl_1k.jpg")
		m.uv1_triplanar=true
		m.uv1_scale=Vector3(1.5,.35,1.5)
	if key.begins_with("crown_"):
		var noise:=FastNoiseLite.new()
		noise.frequency=.065
		var texture:=NoiseTexture2D.new()
		texture.width=128
		texture.height=128
		texture.noise=noise
		m.albedo_texture=texture
		m.uv1_triplanar=true
		m.uv1_scale=Vector3.ONE*1.2
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m


# ------------------------------------------------------------------ ground

func _build_ground() -> void:
	var ground := Node3D.new()
	ground.name = "Ground"
	add_child(ground)
	var mat: Material = load("res://assets/textures/terrain/village_ground.tres")
	var skip := ranch_rect.grow(-6.0)
	for cj in range(0, rows - 1, CHUNK_CELLS):
		for ci in range(0, cols - 1, CHUNK_CELLS):
			_build_chunk(ground, ci, cj, mini(ci + CHUNK_CELLS, cols - 1), mini(cj + CHUNK_CELLS, rows - 1), skip, mat)


func _build_chunk(parent: Node3D, i0: int, j0: int, i1: int, j1: int, skip: Rect2, mat: Material) -> void:
	var w := i1 - i0 + 1
	var pts := PackedVector3Array()
	pts.resize(w * (j1 - j0 + 1))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := origin.x + i * cell
			var z := -(origin.y + j * cell)
			pts[(j - j0) * w + (i - i0)] = Vector3(x, height_at(x, z), z)
	var verts:=pts
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var faces:=PackedVector3Array()
	var indices:=PackedInt32Array()
	# Shared vertices preserve the exact baked heights with fewer draw calls and transforms.
	for v in verts:
		var dx:=height_at(v.x-2.0,v.z)-height_at(v.x+2.0,v.z)
		var dz:=height_at(v.x,v.z-2.0)-height_at(v.x,v.z+2.0)
		var normal:=Vector3(dx,4.0,dz).normalized()
		normals.append(normal)
		colors.append(_ground_color(v,normal))
	for j in range(j1-j0):
		for i in range(i1-i0):
			var a:=j*w+i
			var b:=a+1
			var c:=(j+1)*w+i
			var d:=c+1
			var centre:=(pts[a]+pts[d])*.5
			if has_ranch and skip.has_point(Vector2(centre.x,centre.z)):
				continue
			for index in [a,c,b,b,c,d]:
				indices.append(index)
				faces.append(pts[index])
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var body := StaticBody3D.new()
	body.name = "Chunk_%d_%d" % [i0, j0]
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


func _ground_color(p: Vector3, n: Vector3) -> Color:
	var far := clampf(-p.z / 1600.0, 0.0, 1.0)
	var col := Color8(196, 186, 140).lerp(Color8(190, 150, 112), far)  # plains -> red badlands
	if p.y < -4.0:
		col = Color8(168, 104, 78)  # canyon floor
	if p.y > 55.0:
		col = col.lerp(Color8(128, 112, 100), clampf((p.y - 55.0) / 30.0, 0.0, 1.0))
	if n.y < 0.8:
		col = col.lerp(Color8(132, 98, 78), clampf((0.8 - n.y) * 3.0, 0.0, 1.0))  # cliffs and slopes
	return col


# ------------------------------------------------------------------ water, rail, crossings

func _ribbon(name_: String, points: Array, width: float, lift: float, mat: Material) -> void:
	if points.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for k in range(points.size() - 1):
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var side := Vector3(-dir.z, 0, dir.x) * width * 0.5
		var la := a + side + Vector3.UP * lift
		var ra := a - side + Vector3.UP * lift
		var lb := b + side + Vector3.UP * lift
		var rb := b - side + Vector3.UP * lift
		st.add_vertex(la); st.add_vertex(ra); st.add_vertex(lb)
		st.add_vertex(lb); st.add_vertex(ra); st.add_vertex(rb)
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_water() -> void:
	var depth := {"river": 2.6, "creek": 1.3}
	for w in layout.get("water", []):
		if not depth.has(w["kind"]):
			continue
		var pts := []
		for p in w["line"]:
			var g := _g(p)
			if has_ranch and _outside_ranch(g.x, g.z) < 0.0:
				if w["id"] == "spring_creek":
					continue  # Astra's terrain already has Spring Creek
				pts.append(g + Vector3.UP * 0.12)
			else:
				pts.append(g + Vector3.UP * depth[w["kind"]] * 0.6)
		_ribbon("Water_" + w["id"], pts, float(w["width_m"]) + 2.0, 0.0, _mat("water", Color8(70, 120, 165), 0.85))


func _build_crossings_and_rail() -> void:
	var rail_pts := []
	for p in layout.get("rail", []):
		rail_pts.append(_g(p))
	var decks := []
	for c in layout.get("crossings", []):
		var at := _g(c["pos"])
		if c["kind"] == "ford":
			var ford := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 7.0
			disc.bottom_radius = 7.0
			disc.height = 0.4
			ford.mesh = disc
			ford.material_override = _mat("ford", Color8(150, 140, 120))
			ford.position = at + Vector3.UP * 0.6
			add_child(ford)
			_label(c["label"], at + Vector3.UP * 6.0, 0.6)
			continue
		var dir := Vector3.FORWARD
		var length := 34.0
		if c["kind"] == "trestle":
			dir = _nearest_dir(rail_pts, at)
			length = 110.0
		else:
			var river: Array = []
			for w in layout["water"]:
				if w["id"] == "redwater_river":
					for p in w["line"]:
						river.append(_g(p))
			var flow := _nearest_dir(river, at)
			dir = Vector3(-flow.z, 0, flow.x)
		var e1 := at + dir * length * 0.5
		var e2 := at - dir * length * 0.5
		var top := maxf(height_at(e1.x, e1.z), height_at(e2.x, e2.z)) + 0.3
		decks.append([at, length * 0.5, top])
		var body := StaticBody3D.new()
		body.name = "Bridge_" + c["id"]
		var box := BoxMesh.new()
		box.size = Vector3(6.0, 0.6, length)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = _mat("deck", Color8(110, 82, 58))
		body.add_child(mi)
		var shape := BoxShape3D.new()
		shape.size = box.size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		body.position = Vector3(at.x, top - 0.3, at.z)
		body.look_at_from_position(body.position, body.position + dir, Vector3.UP)
		add_child(body)
		_label(c["label"], Vector3(at.x, top + 6.0, at.z), 0.6)
	for k in range(rail_pts.size()):
		var p: Vector3 = rail_pts[k]
		for d in decks:
			if Vector2(p.x - d[0].x, p.z - d[0].z).length() < d[1]:
				p.y = maxf(p.y, d[2])
		rail_pts[k] = p
	_ribbon("Rail", rail_pts, 2.4, 0.25, _mat("rail", Color8(60, 56, 52)))


func _nearest_dir(points: Array, at: Vector3) -> Vector3:
	var best := 1e9
	var dir := Vector3.FORWARD
	for k in range(points.size() - 1):
		var a: Vector3 = points[k]
		var d := Vector2(a.x - at.x, a.z - at.z).length()
		if d < best:
			best = d
			var b: Vector3 = points[k + 1]
			dir = Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	return dir


# ------------------------------------------------------------------ sites

func _label(text: String, at: Vector3, scale_ := 1.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 72
	l.outline_size = 18
	l.pixel_size = 0.04 * scale_
	l.modulate = Color(1, 0.97, 0.9)
	l.outline_modulate = Color(0.15, 0.1, 0.08)
	l.position = at
	add_child(l)


func _build_sites() -> void:
	var colors := {"town": Color8(150, 150, 155), "outpost": Color8(140, 138, 132), "start": Color8(150, 160, 140),
		"objective": Color8(130, 88, 80), "alien": Color8(132, 92, 140), "landmark": Color8(120, 120, 120)}
	for L in layout.get("locations", []):
		var id: String = L["id"]
		if id == "ranch" or id == "hive":
			continue
		var centre := _g(L["pos"])
		var size := Vector2(float(L["size_m"][0]), float(L["size_m"][1]))
		var squad = L.get("squad")
		var info := "Zone %d" % int(L["zone"])
		if squad:
			info += " · %d aliens" % int(squad["count"])
		_label("%s\n%s" % [L["name"], info], centre + Vector3.UP * 18.0)
		var site := Node3D.new()
		site.name = "Site_" + id
		site.set_meta("location_id", id)
		site.position = centre
		add_child(site)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		var mat := _mat("site_" + L["kind"], colors.get(L["kind"], Color.GRAY))
		var count := clampi(int(size.x * size.y / 700.0), 1, 14)
		var placed: Array[Rect2] = []
		for attempt in range(count * 12):
			if placed.size() >= count:
				break
			var bw := rng.randf_range(6.0, 12.0)
			var bd := rng.randf_range(6.0, 10.0)
			if count == 1:
				bw = minf(size.x * 0.6, 12.0)
				bd = minf(size.y * 0.6, 10.0)
			var px := rng.randf_range(-size.x * 0.5 + bw * 0.5, size.x * 0.5 - bw * 0.5) if count > 1 else 0.0
			var pz := rng.randf_range(-size.y * 0.5 + bd * 0.5, size.y * 0.5 - bd * 0.5) if count > 1 else 0.0
			var r := Rect2(px - bw * 0.5, pz - bd * 0.5, bw, bd)
			var clear := true
			for other in placed:
				if other.grow(4.0).intersects(r):
					clear = false
					break
			if not clear:
				continue
			placed.append(r)
			var bh := rng.randf_range(4.0, 8.0) if L["kind"] != "landmark" else 14.0
			var body := StaticBody3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(bw, bh, bd)
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = mat
			body.add_child(mi)
			var shape := BoxShape3D.new()
			shape.size = box.size
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
			body.position = Vector3(px, bh * 0.5 - 0.3, -pz)
			site.add_child(body)


# ------------------------------------------------------------------ trees

func _tree_mesh(kind: String) -> ArrayMesh:
	var spec := {
		"cottonwood": [3.0, 0.35, 4.2, false, Color8(58, 132, 52)],
		"mesquite": [1.2, 0.18, 1.9, false, Color8(82, 150, 56)],
		"juniper": [0.8, 0.2, 1.8, true, Color8(40, 112, 52)],
		"pine_oak": [2.0, 0.3, 2.6, true, Color8(34, 98, 46)],
	}
	var s: Array = spec.get(kind, spec["mesquite"])
	var trunk := CylinderMesh.new()
	trunk.top_radius = s[1] * 0.7
	trunk.bottom_radius = s[1]
	trunk.height = s[0]
	trunk.radial_segments = 6
	var crown: PrimitiveMesh
	if s[3]:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = s[2]
		cone.height = s[2] * 3.0
		cone.radial_segments = 7
		crown = cone
	else:
		var ball := SphereMesh.new()
		ball.radius = s[2]
		ball.height = s[2] * 1.6
		ball.radial_segments = 8
		ball.rings = 5
		crown = ball
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0, s[0] * 0.5, 0)))
	st.commit(mesh)
	mesh.surface_set_material(0, _mat("trunk", Color8(96, 76, 58)))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown_y: float = s[0] + (s[2] * 1.5 if s[3] else s[2] * 0.6)
	st.append_from(crown, 0, Transform3D(Basis(), Vector3(0, crown_y, 0)))
	st.commit(mesh)
	mesh.surface_set_material(1, _mat("crown_" + kind, s[4]))
	return mesh


func _build_trees() -> void:
	var by_kind := {}
	for t in layout.get("trees", []):
		var g := _g(t["pos"])
		if has_ranch and _outside_ranch(g.x, g.z) < 0.0:
			continue  # Astra's terrain plants its own trees here
		if not by_kind.has(t["kind"]):
			by_kind[t["kind"]] = []
		by_kind[t["kind"]].append(g)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for kind in by_kind:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tree_mesh(kind)
		var spots: Array = by_kind[kind]
		mm.instance_count = spots.size()
		for k in range(spots.size()):
			var s := rng.randf_range(0.8, 1.25)
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), spots[k] - Vector3.UP * 0.2))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Trees_" + kind
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


# ------------------------------------------------------------------ hive and plasma wall

func _build_hive() -> void:
	var hive := _g(layout["hive"])
	var radius := float(layout.get("plasma_wall_radius_m", 220))
	var egg := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 35.0
	shape.height = 132.0
	egg.mesh = shape
	var hive_mat:=ShaderMaterial.new()
	hive_mat.shader=load("res://assets/shaders/hive_surface.gdshader")
	egg.material_override = hive_mat
	egg.position = hive + Vector3.UP * 58.0
	egg.name = "Hive"
	add_child(egg)
	_build_hive_roots(hive,hive_mat)
	# Ribbed organic satellites share the landmark centre; gameplay stays unchanged.
	for i in range(9):
		var a:=i*TAU/9.0
		var spine:=MeshInstance3D.new()
		var spire:=SphereMesh.new()
		spire.radius=9.0+float(i%3)*3.0
		spire.height=68.0+float(i%4)*13.0
		spire.radial_segments=16
		spire.rings=10
		spine.mesh=spire
		spine.material_override=hive_mat
		spine.position=hive+Vector3(cos(a)*26,spire.height*.38,sin(a)*26)
		spine.rotation.z=cos(a)*.19
		spine.rotation.x=sin(a)*.19
		add_child(spine)
	_label("THE HIVE", hive + Vector3.UP * 100.0, 2.0)

	plasma_wall = StaticBody3D.new()
	plasma_wall.name = "PlasmaWall"
	var dome := SphereMesh.new()
	dome.radius = radius
	dome.height = radius * 2.0
	dome.radial_segments = 48
	dome.rings = 24
	var mi := MeshInstance3D.new()
	mi.mesh = dome
	var plasma_mat:=ShaderMaterial.new()
	plasma_mat.shader=load("res://assets/shaders/plasma_boundary.gdshader")
	mi.material_override = plasma_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plasma_wall.add_child(mi)
	var faces := dome.get_faces()
	var wall_shape := ConcavePolygonShape3D.new()
	wall_shape.set_faces(faces)
	wall_shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = wall_shape
	plasma_wall.add_child(cs)
	plasma_wall.position = hive
	add_child(plasma_wall)


## For the final event: drop or raise the wall.
func set_plasma_wall_up(up: bool) -> void:
	if plasma_wall == null:
		return
	plasma_wall.visible = up
	plasma_wall.process_mode = Node.PROCESS_MODE_INHERIT if up else Node.PROCESS_MODE_DISABLED
	plasma_wall.collision_layer = 1 if up else 0


## Debug view of the whole map from above the ranch, looking toward the Hive.
func frame_overview(camera: Camera3D) -> void:
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 60
	camera.far = 4000
	camera.position = Vector3(0, 520, 420)
	camera.look_at(Vector3(0, 0, -900))

# One inexpensive mesh for the organic buttresses, rooted at the unchanged Hive site.
func _build_hive_roots(centre: Vector3, material: Material) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for root_index in range(7):
		var angle:=root_index*TAU/7.0
		var outward:=Vector3(cos(angle),0,sin(angle))
		var side:=Vector3(-sin(angle),0,cos(angle))
		for step in range(10):
			var t0:=float(step)/10.0
			var t1:=float(step+1)/10.0
			var a:=centre+outward*(12.0+t0*61.0)+Vector3.UP*(35.0*pow(1.0-t0,1.7))
			var b:=centre+outward*(12.0+t1*61.0)+Vector3.UP*(35.0*pow(1.0-t1,1.7))
			var axis:=(b-a).normalized()
			var up:=axis.cross(side).normalized()
			for face in range(8):
				var p:=face*TAU/8.0
				var q:=(face+1)*TAU/8.0
				var ra:=lerpf(5.8,.9,t0)
				var rb:=lerpf(5.8,.9,t1)
				var v0:=a+(side*cos(p)+up*sin(p))*ra
				var v1:=a+(side*cos(q)+up*sin(q))*ra
				var v2:=b+(side*cos(q)+up*sin(q))*rb
				var v3:=b+(side*cos(p)+up*sin(p))*rb
				for v in [v0,v1,v2,v0,v2,v3]:st.add_vertex(v)
	st.generate_normals()
	st.index()
	var mesh:=MeshInstance3D.new()
	mesh.name="HiveRootButtresses"
	mesh.mesh=st.commit()
	mesh.material_override=material
	add_child(mesh)
