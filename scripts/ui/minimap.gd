extends Control
## Round mini map, bottom left. It turns with the camera, so up is always the way you're
## looking, and the N on the rim shows north. Terrain is painted once in the background
## from the real ground heights; rivers, rail, buildings and what you've built go on top.

const North = preload("res://scripts/world/north_road.gd")
var _ground := Control.new()
var _survey := ShaderMaterial.new()
var _window := Rect2i()
var _revision := -1
var _pulse := 0.
var _origin := Vector2.ZERO
const RL := preload("res://scripts/world/ranch_layout.gd")
const RADIUS := 98.0
const REACH := 95.0            # metres from the middle to the rim
const RED := Color("ff3b2f")
const GOLD := Color("ffd23a")
const WATER := Color("2fa3ad")
const ROOF := Color("b5432c")
const LAND := Color("5c9a48")
const HIGH := Color("9cc06a")
const ROCK := Color("4f7a44")
const PATH := Color("cf7d4a")
const MAP_STEP := 4.0          # metres per pixel for the whole map
const Geo=preload("res://scripts/world/island.gd")
# Muted washes, so the survey and tactical markers stay legible.
const TINTS=[Color("d4be79"),Color("95ad4d"),Color("276846"),Color("978575"),Color("4d926c"),Color("b18b46"),Color("588075")]
const RANCH_STEP := 4.0        # and around the ranch

var player: Node3D
var director: Node
var objective := Vector3.INF
var clock := ""
var aliens := 0                # red dots drawn this frame
var _graybox: Node3D
var _terrain: Node3D
var _grid: Node3D
var _face: Control             # clips the map to a circle
var _land: Control
var _painted: Array = []       # [[ImageTexture, Rect2 in world x/z]], ranch last
var _images: Array = []
var _task := -1
var _lines: Array = []         # [PackedVector2Array, width, color]
var _blocks: Array = []        # [Transform2D, half size]
var _built: Array = []         # [from, to, width] or [centre, half size]
var _heading := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # click it (when the cursor is free) to open the map, like M
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Open the map (M)"
	_face = Control.new()
	_face.size = size
	_face.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.show_behind_parent = true
	_face.draw.connect(func(): _face.draw_circle(Vector2.ONE * RADIUS, RADIUS, LAND))
	add_child(_face)
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ground.draw.connect(_draw_ground)
	_face.add_child(_ground)
	_survey.shader = preload("res://scripts/ui/survey.gdshader")
	_land = Control.new()
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_land.draw.connect(_draw_land)
	_face.add_child(_land)
	place(false)

## Sits in the corner, or above the build menu while that's open.
func place(building: bool) -> void:
	offset_left = 28
	offset_right = 28 + RADIUS * 2.0
	offset_bottom = -232 if building else -28
	offset_top = offset_bottom - RADIUS * 2.0

func setup(survivor: Node3D, combat: Node, graybox: Node3D, terrain: Node3D, grid: Node3D) -> void:
	player = survivor
	director = combat
	_graybox = graybox
	_terrain = terrain
	_grid = grid
	if _graybox:
		_collect_map()
	if _terrain:
		for i in [0, 1]:  # the house and barn
			var r: Rect2 = _terrain.FOOTPRINTS[i]
			_blocks.append([Transform2D(0.0, RL.to_world(r.get_center())), r.size * 0.5])
		for creek in _terrain.creek_lines:
			_lines.append([creek.points, creek.width, WATER])
	if _grid:
		_grid.shelter_changed.connect(_collect_built)
		_collect_built()
	if _graybox or _terrain:
		_task = WorkerThreadPool.add_task(_paint, false, "Mini map")

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _collect_map() -> void:
	for w in _graybox.layout.get("water", []):
		if w.id != "spring_creek":  # the ranch's creek comes from the real terrain
			_lines.append([_flat(w.line), float(w.width_m), WATER])
	_lines.append([_flat(_graybox.layout.get("rail", [])), 3.0, Color("4a3b30")])
	for site in _graybox.find_children("Site_*", "Node3D", false, false):
		for shape: CollisionShape3D in site.find_children("*", "CollisionShape3D", true, false):
			if shape.shape is BoxShape3D:
				var xf := shape.global_transform
				_blocks.append([Transform2D(-xf.basis.get_euler().y, Vector2(xf.origin.x, xf.origin.z)),
					Vector2(shape.shape.size.x, shape.shape.size.z) * 0.5])

static func _flat(line: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		out.append(Vector2(p[0], -p[1]))  # map y runs north, world z runs south
	return out

## What you've built: walls as lines, everything else as squares.
func _collect_built() -> void:
	_built.clear()
	for piece in _grid.all_pieces():
		if not is_instance_valid(piece) or not piece.player_built:
			continue
		var at := Vector2(piece.global_position.x, piece.global_position.z)
		if piece.slot == "edge":
			var along := Vector2(piece.global_basis.x.x, piece.global_basis.x.z)
			_built.append([at - along, at + along])
		else:
			_built.append([at, 1.0])

# ---------------------------------------------------------------- painting the ground

func _paint() -> void:  # runs in the background
	if _graybox and _graybox.cols > 0:
		var g := _graybox
		var area := Rect2(g.origin.x, -(g.origin.y + (g.rows - 1) * g.cell), (g.cols - 1) * g.cell, (g.rows - 1) * g.cell)
		_images.append([_paint_area(area, MAP_STEP, func(x: float, z: float) -> float: return g.map_height(x, -z), false), area])
	if _terrain:
		var area: Rect2 = _terrain.REGION
		_images.append([_paint_area(area, RANCH_STEP, _terrain.ground_height, true), area])

func _paint_area(area: Rect2, step: float, height: Callable, ranch: bool) -> Image:
	var w := int(area.size.x / step)
	var h := int(area.size.y / step)
	var ground := PackedFloat32Array()
	ground.resize(w * h)
	for j in h:
		for i in w:
			ground[j * w + i] = height.call(area.position.x + (i + 0.5) * step, area.position.y + (j + 0.5) * step)
	var image := Image.create_empty(w, h, true, Image.FORMAT_RGB8)
	for j in h:
		for i in w:
			var k := j * w + i
			var dx := (ground[j * w + mini(i + 1, w - 1)] - ground[j * w + maxi(i - 1, 0)]) / (2.0 * step)
			var dz := (ground[mini(j + 1, h - 1) * w + i] - ground[maxi(j - 1, 0) * w + i]) / (2.0 * step)
			var color := LAND.lerp(HIGH, clampf(ground[k] / 30.0, 0.0, 1.0))
			color = color.lerp(ROCK, clampf((Vector2(dx, dz).length() - 0.3) * 1.2, 0.0, 0.8))
			if ranch:
				var x := area.position.x + (i + 0.5) * step
				var z := area.position.y + (j + 0.5) * step
				var at := Vector2(x,z)
				var wash:Color=TINTS[Geo.region(at)]
				color=color.lerp(wash,.48)
				var road := North.paths(at)<2.8 or (z< -174. and z> -545. and North.track(at)<2.8)
				if _terrain.Island.river_distance(at)<7.:color=WATER
				if road or (absf(x)<180 and z > -220 and _terrain._track_distance(at)<3.):
					color = PATH
				elif ground[k] < -0.3:   # the sea and the creek share one level
					color = WATER
			# Lit from the northwest, like a printed relief map.
			var light := clampf(1.0 + (dx + dz) * 0.9, 0.55, 1.3)
			image.set_pixel(i, j, Color(color.r * light, color.g * light, color.b * light))
	image.generate_mipmaps()
	return image

# ---------------------------------------------------------------- drawing

func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for made in _images:
			_painted.append([ImageTexture.create_from_image(made[0]), made[1]])
		_images.clear()
	if not is_visible_in_tree() or not is_instance_valid(player) or player.player_camera == null:
		return
	var f: Vector3 = -player.player_camera.global_basis.z
	_heading = atan2(f.x, -f.z)
	_pulse = maxf(0.,_pulse-_delta)
	_update_survey()
	_ground.queue_redraw()
	_land.queue_redraw()
	queue_redraw()

## World x/z -> this control, with the player in the middle and their view pointing up.
func view() -> Transform2D:
	var here := Vector2(player.global_position.x, player.global_position.z)
	return Transform2D(-_heading, Vector2.ONE * RADIUS) * Transform2D(0.0, Vector2.ONE * (RADIUS / REACH), 0.0, Vector2.ZERO) * Transform2D(0.0, -here)

# Only upload the 256 m square around the player, even on a long expedition.
func _update_survey() -> void:
	var main := get_tree().current_scene
	if not main or not main.get("management") or not _terrain: return
	var chart = main.management.chart
	var cell:Vector2i = chart.cell(player.global_position)
	if _window.get_center()==cell and _revision==chart.revision: return
	if _revision != chart.revision and _pulse <= 0. and chart.last==cell:
		_pulse=1.
		_origin=Vector2(player.global_position.x,player.global_position.z)
	_revision=chart.revision
	_window=Rect2i(cell-Vector2i(32,32),Vector2i(64,64))
	for key in ["explored","trail"]:
		var data:Image=(chart.chart if key=="explored" else chart.footsteps).get_region(_window)
		var tex:ImageTexture=_survey.get_shader_parameter(key)
		if tex: tex.update(data)
		else: _survey.set_shader_parameter(key,ImageTexture.create_from_image(data))
	var area:Rect2=_terrain.REGION
	_survey.set_shader_parameter("region",Vector4(area.position.x,area.position.y,area.size.x,area.size.y))
	_survey.set_shader_parameter("origin",Vector2(_window.position-Vector2i.ONE*(chart.SIZE/2))*chart.STEP)
	_survey.set_shader_parameter("extent",float(_window.size.x)*chart.STEP)
	_ground.material=_survey

func _draw_ground() -> void:
	if not is_instance_valid(player): return
	_ground.draw_set_transform_matrix(view())
	for p in _painted:
		if not _terrain or p[1]==_terrain.REGION:
			_ground.draw_texture_rect(p[0],p[1],false)

func _draw_land() -> void:
	if not is_instance_valid(player):
		return
	var v := view()
	_land.draw_set_transform_matrix(v)
	if _pulse > 0.:
		_land.draw_arc(_origin,lerpf(48.,3.,_pulse),0,TAU,48,Color(1.,.95,.65,.56*_pulse),1.4,true)
	for line in _lines:
		if line[0].size() > 1:
			_land.draw_polyline(line[0], line[2], line[1])
	var here := Vector2(player.global_position.x, player.global_position.z)
	for b in _blocks:
		if b[0].origin.distance_to(here) < REACH + 30.0:
			_land.draw_set_transform_matrix(v * b[0])
			_land.draw_rect(Rect2(-b[1], b[1] * 2.0), ROOF)
			_land.draw_rect(Rect2(-b[1], b[1] * 2.0), Color(0, 0, 0, 0.55), false, 0.8)
	_land.draw_set_transform_matrix(v)
	for b in _built:
		if b[1] is Vector2:
			_land.draw_line(b[0], b[1], Color("2c1d14"), 1.6)
		else:
			_land.draw_rect(Rect2(b[0] - Vector2.ONE, Vector2.ONE * 2.0), Color("7d5238"))

	# Where to search for a camp: a big yellow circle.
	for ring in _rings():
		_land.draw_circle(ring.at, ring.r, Color(1, .84, .1, .26))
		_land.draw_arc(ring.at, ring.r, 0, TAU, 64, Color("ffd21f"), 3.0)

func _rings() -> Array:
	var main: Node = get_tree().current_scene
	var ex = main.get("expedition") if main else null
	return ex.rings() if ex and ex.m and main.get("exploring") else []

## A world point on the map face, pulled in to the rim when it's off the edge.
func _spot(at: Vector3, v: Transform2D, rim: float) -> Vector2:
	var p := v * Vector2(at.x, at.z) - Vector2.ONE * RADIUS
	return Vector2.ONE * RADIUS + p.limit_length(rim)

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var middle := Vector2.ONE * RADIUS
	draw_arc(middle, RADIUS + 1.0, 0, TAU, 96, Color(0, 0, 0, 0.75), 6.0, true)
	draw_arc(middle, RADIUS - 1.0, 0, TAU, 96, Color(0.93, 0.9, 0.78, 0.85), 1.5, true)
	var v := view()
	var here := player.global_position
	aliens = 0
	if is_instance_valid(director):
		for a in director.alive:
			if is_instance_valid(a) and a.is_alive() and Vector2(a.global_position.x - here.x, a.global_position.z - here.z).length() < REACH * 0.96:
				var at := _spot(a.global_position, v, RADIUS)
				draw_circle(at, 5.2, Color(0, 0, 0, 0.7))
				draw_circle(at, 3.8, RED)
				aliens += 1
			elif is_instance_valid(a) and a.has_meta("last") and a.is_alive():   # the last few of a fight, off the edge
				var rim := _spot(a.global_position, v, RADIUS - 4.0)
				draw_circle(rim, 6.4, Color(0, 0, 0, 0.75))
				draw_circle(rim, 4.8, RED)
	for ring in _rings():   # off the edge: a yellow dot on the rim shows the way
		if ring.at.distance_to(Vector2(here.x, here.z)) > REACH + ring.r:
			var c := _spot(Vector3(ring.at.x, 0, ring.at.y), v, RADIUS - 3.0)
			draw_circle(c, 9.0, Color(0, 0, 0, 0.75))
			draw_circle(c, 7.0, Color("ffd21f"))
	var scene=get_tree().current_scene
	if scene and scene.get("expedition") and scene.expedition.t:
		var dest=scene.expedition.c.get("waypoint",[])
		if dest.size()==2:
			var marker=_spot(Vector3(dest[0],0,dest[1]),v,RADIUS-7.)
			draw_circle(marker,7,Color.BLACK)
			draw_circle(marker,5,Color.CYAN)
	if objective.is_finite():
		var c := _spot(objective, v, RADIUS - 2.0)
		for layer in [[8.5, Color(0, 0, 0, 0.75)], [6.0, GOLD]]:
			var r: float = layer[0]
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), layer[1])
	# You: an arrowhead pointing the way your body faces.
	var face := Vector2(0, -1).rotated(-player.visual.global_rotation.y - _heading)
	var side := face.orthogonal()
	for layer in [[1.35, Color(0, 0, 0, 0.8)], [1.0, Color.WHITE]]:
		var s: float = layer[0]
		draw_colored_polygon(PackedVector2Array([middle + face * 9 * s, middle + (side * 6 - face * 6) * s, middle - face * 2.5 * s, middle + (-side * 6 - face * 6) * s]), layer[1])
	var font := get_theme_default_font()
	var n := middle + Vector2(0, -RADIUS).rotated(-_heading)
	draw_circle(n, 10.0, Color(0.05, 0.05, 0.04, 0.95))
	draw_string(font, n + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("f3ead0"))
	# The time of day, over the map.
	var text_at := Vector2(0, -18)
	draw_string_outline(font, text_at, clock, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 14, 5, Color(0, 0, 0, 0.75))
	draw_string(font, text_at, clock, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 14, Color("f3ead0"))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var main: Node = get_tree().current_scene
		if main and main.has_method("_open_map"):
			accept_event()
			main._open_map()
