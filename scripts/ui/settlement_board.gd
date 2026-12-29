extends VBoxContainer
## The Settlement tab, after the notebook sketch. Citizens: a strip of faces (name, job and level),
## unemployed first then the most skilled, with arrows to slide along and hover for details.
## Every other need (Food, Water, Defense, Happiness, Beds): its total against what the village
## needs, then "Have" (what already counts, as pictures with their +N) and "Build" (what could add
## more, hover for cost and yield, click to place it).
const Paper = preload("res://scripts/ui/paper.gd")
const Catalog = preload("res://scripts/build/piece_catalog.gd")
const Portrait = preload("res://scripts/town/recruit_portrait.gd")
const Stats = preload("res://scripts/core/settlement_stats.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const Road = preload("res://scripts/world/north_road.gd")

## What can raise each need. [piece id, points each]. Defense points come from the piece's own data.
const SOURCES := {
	"Food": [["coop", 4], ["dairy", 6], ["butcher", 8], ["peeler", 2]],
	"Water": [["well_house", 6], ["water_pump", 6], ["purifier", 12]],
	"Defense": [["guard_tower", 0], ["hand_peel", 0], ["auto_peel", 0], ["barricade", 0], ["stone_wall", 0]],
	"Happiness": [["park", 5], ["pitch", 10]],
	"Beds": [["cottage", 2], ["bed", 1]]}
## What the village has before you build anything.
const BASE := {"Food": ["Village gardens", 4, "Plants"], "Water": ["Village well", 6, "Water"], "Happiness": ["Church", 8, "Happiness"], "Beds": ["Village huts", 8, "Shelter"]}
const FACES_SHOWN := 5
const TILE := 82

## "+6 water": what one of these adds. For anything else, the start of its description.
static var extra := 0   # one more from every building with the Leader skill (community.gd `extra`)
static func gain(def: Dictionary) -> String:
	var id := String(def.get("base_id", def.get("id", "")))
	for key in SOURCES:
		for row in SOURCES[key]:
			if row[0] != id: continue
			var n: int = int(row[1]) if key != "Defense" else int(def.get("defense", 0))
			if n > 0: return "+%d %s" % [n + (extra if id != "bed" else 0), String(key).to_lower()]
	return String(def.get("benefit", "")).get_slice(". ", 0)

var g: Node            # the campaign
var act: Callable
var filter_key:=""
var _face_page := 0
var _faces: HBoxContainer
var _people: Array = []

func _init() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _ready() -> void:
	var levels: Dictionary = {}
	for r in g.community.levels(): levels[r[0]] = r
	if filter_key!="":
		_need(filter_key,levels[filter_key])
		return
	_citizens(levels["Citizens"])
	for key in ["Food", "Water", "Defense", "Happiness", "Beds"]:
		_need(key, levels[key])

# ------------------------------------------------------------------ headings

func _heading(title: String, value: int, need: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var short := need > 0 and value < need
	var color := Paper.LABEL_RED if short else Paper.LABEL_GREEN
	var name_label := Paper.label(title, 17, color, Paper.typed_bold())
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(Paper.label(("%d / %d" % [value, need]) if need > 0 else str(value), 17, color, Paper.typed_bold()))
	if short: row.add_child(Paper.label("SHORT", 12, Paper.LABEL_RED, Paper.stencil()))
	var gutter := Control.new()   # clear of the page's scrollbar
	gutter.custom_minimum_size.x = 16
	row.add_child(gutter)
	add_child(row)

func _rule() -> void:
	var line := ColorRect.new()
	line.color = Color(Paper.RULE, 0.6)
	line.custom_minimum_size = Vector2(0, 1)
	add_child(line)

# ------------------------------------------------------------------ citizens

func _citizens(row: Array) -> void:
	var t: RefCounted = g.town
	_people = t.present().duplicate()
	# Unemployed first, then the most skilled.
	_people.sort_custom(func(a, b):
		var a_free: bool = not a.hired or a.job == "idle"
		var b_free: bool = not b.hired or b.job == "idle"
		if a_free != b_free: return a_free
		return _level(a) > _level(b))
	_heading("Citizens", int(row[1]), 0)
	add_child(Paper.label(String(row[3]), 13, Paper.PENCIL, Paper.typed()))
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	add_child(strip)
	strip.add_child(_arrow("‹", -1))
	_faces = HBoxContainer.new()
	_faces.add_theme_constant_override("separation", 8)
	_faces.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(_faces)
	strip.add_child(_arrow("›", 1))
	_draw_faces()
	_rule()

func _level(p: Dictionary) -> int:
	return int(g.town.level(p, p.job)) if p.hired and p.job != "idle" else 0

func _arrow(words: String, step: int) -> Button:
	var b := Button.new()
	b.text = words
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28, TILE + 30)
	b.add_theme_font_size_override("font_size", 22)
	b.tooltip_text = "More citizens"
	b.pressed.connect(func():
		var pages := maxi(1, ceili(float(_people.size()) / FACES_SHOWN))
		_face_page = posmod(_face_page + step, pages)
		_draw_faces())
	return b

func _draw_faces() -> void:
	for child in _faces.get_children(): child.queue_free()
	var t: RefCounted = g.town
	for p in _people.slice(_face_page * FACES_SHOWN, (_face_page + 1) * FACES_SHOWN):
		var free: bool = not p.hired or p.job == "idle"
		var job: String = "Unemployed" if free else String(t.JOB_NAMES.get(p.job, p.job))
		var tile := VBoxContainer.new()
		tile.add_theme_constant_override("separation", 1)
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		tile.tooltip_text = "%s\n%s%s\nNow: %s%s" % [p.name, job, "" if free else ", level %d" % _level(p),
			String(p.get("state", "idle")), "\nHire or assign in L → Hiring" if free else ""]
		var frame := PanelContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_PASS
		frame.add_theme_stylebox_override("panel", Paper.sheet(Color("fff7df"), Paper.LABEL_RED if free else Paper.INK, 2, 2))
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(TILE - 4, TILE - 4)
		holder.clip_contents = true
		holder.mouse_filter = Control.MOUSE_FILTER_PASS
		var face := Portrait.new()
		face.person = {"name": String(p.name), "role": String(t.JOB_NAMES.get(p.job, ""))}
		face.scale = Vector2.ONE * (float(TILE - 4) / 144.0)
		face.mouse_filter = Control.MOUSE_FILTER_PASS
		holder.add_child(face)
		frame.add_child(holder)
		tile.add_child(frame)
		var first: String = String(p.name).split(" ")[0]
		tile.add_child(_small(first, Paper.INK, true))
		tile.add_child(_small(job if free else "%s %d" % [job, _level(p)], Paper.LABEL_RED if free else Paper.PENCIL))
		_faces.add_child(tile)

func _small(words: String, color: Color, bold := false) -> Label:
	var l := Paper.label(words, 11, color, Paper.typed_bold() if bold else Paper.typed())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = TILE
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l

# ------------------------------------------------------------------ needs

func _need(key: String, row: Array) -> void:
	_heading(key, int(row[1]), int(row[2]))
	var have := _line("Have")
	var build := _line("Build")
	var c: Node = g.community
	if BASE.has(key):
		var b: Array = BASE[key]
		var amount: int = int(b[1]) if key != "Beds" else 2 * VL.HUTS.size()
		have.add_child(_tile(null, b[0], "+%d" % amount, "%s\nAlready here: +%d %s" % [b[0], amount, key.to_lower()], b[2]))
	if key == "Defense":
		var guards: Array = g.town.with_job("guard")
		if not guards.is_empty():
			have.add_child(_tile(null, "Guards ×%d" % guards.size(), "+%d" % Stats.guard_points(g.town), "Each guard with a gun adds 1, and 1 more at levels 3, 5, 7 and 9.\n%s" % ", ".join(guards.map(func(p): return "%s (%s)" % [p.name, "no gun" if g.town.gun_of(p) == "" else "level %d" % g.town.level(p, "guard")])), "Defense"))
	if key=="Food" and g.town.perk("fish"): have.add_child(_tile(null,"Fish","+6","Fishing village","Food"))
	if key == "Happiness":
		have.add_child(_tile(null,"Productivity","+%d%%"%g.town.productivity(),"Every 10 spare happiness adds 5% to grove growth, mining, wood, lab and radio speed. Maximum 20%.","Happiness"))
		if g.town.perk("festival"): have.add_child(_tile(null,"Festival","+5","Partner village","Happiness"))
		if int(g.town.civic.get("bonus_until", 0)) >= g.town.day: have.add_child(_tile(null, "Bonus", "+4", "A bonus paid this week cheers everyone up: +4", "Happiness"))
		if g.town.owed > 0: have.add_child(_tile(null, "Unpaid wages", "−4", "Owed wages cost 4 happiness until paid.", "Happiness"))
	for s in SOURCES[key]:
		var id: String = s[0]
		var def: Dictionary = Catalog.get_def(id)
		if def.is_empty(): continue
		var each: int = int(s[1]) if key != "Defense" else int(def.get("defense", 0))
		if each <= 0: continue   # walls without defense points don't belong here
		if id != "bed": each += extra
		var built: int = _built(id)
		var working: int = c.count(id) if id in c.POWERED else built
		if built > 0:
			var tip := "%s ×%d\n+%d %s each" % [def.name, built, each, key.to_lower()]
			if working < built: tip += "\n%d without power: wire to a generator" % (built - working)
			have.add_child(_tile(def, "%s ×%d" % [def.name, built], "+%d" % (each * working), tip))
		build.add_child(_build_tile(def, key, each))
	if have.get_child_count() == 1: have.add_child(_small("Nothing yet", Paper.PENCIL))
	if key == "Beds": add_child(Paper.label("Beds count only inside a sheltered room (3 walls and a roof).", 12, Paper.PENCIL, Paper.typed()))
	_rule()

func _line(title: String) -> HFlowContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Paper.label(title + ":", 14, Paper.PENCIL, Paper.typed_bold())
	l.custom_minimum_size = Vector2(52, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 6)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flow)
	add_child(row)
	var spacer := Control.new()   # keeps the flow's first child the label stand-in for the empty check
	flow.add_child(spacer)
	return flow

## Everything of this kind you built in the capital (edges like walls included).
func _built(id: String) -> int:
	if id == "cottage":
		return g.main.build_grid.furniture.values().filter(func(n): return n.def.base_id == "cottage" and not Road.north(n.global_position)).size()
	var n := 0
	for piece in g.main.build_grid.all_pieces():
		if piece.player_built and String(piece.def.base_id) == id and not Road.north(piece.global_position): n += 1
	return n

func _build_tile(def: Dictionary, key: String, each: int) -> Control:
	var rank: int = int(def.get("rank", 0))
	var locked: bool = Catalog.Services.has(String(def.get("shape", ""))) and g.community.rank("Builder") < rank
	var lines: PackedStringArray = [String(def.name), "+%d %s" % [each, key.to_lower()], "Costs " + Inventory.price_text(def)]
	if String(def.get("benefit", "")) != "": lines.append(String(def.benefit).replace("+%d " % (each - extra), "+%d " % each) if String(def.id) != "bed" else String(def.benefit))
	if String(def.id) in g.community.POWERED: lines.append("Needs a generator within %d m" % int(g.community.WIRE_RANGE))
	if locked: lines.append("Locked: Industrialist rank %d (L → Skills)" % rank)
	else: lines.append("Click to place it")
	var tile := _tile(def, String(def.name), "+%d" % each, "\n".join(lines))
	# The price under every piece: money first, then materials. Red when you can't pay it yet.
	var price := Paper.label(Inventory.price_text(def), 11, Paper.LABEL_GREEN if _affordable(def) else Paper.LABEL_RED, Paper.typed(), true)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.custom_minimum_size.x = TILE + 26
	price.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.add_child(price)
	if locked: tile.modulate = Color(1, 1, 1, 0.45)
	else:
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				g.map_action(String(def.id)))
	return tile

func _affordable(def: Dictionary) -> bool:
	var civic: Dictionary = g.town.civic
	for id in def.get("parts", {}):
		if int(civic.get(id, 0)) < int(def.parts[id]): return false
	return g.town.money >= int(def.get("price", 0)) and Inventory.can_afford(def.get("cost", {}))

## A picture tile: a rendered model of the piece (or a drawn icon for things that aren't pieces),
## its name underneath and its points in the corner.
func _tile(def, title: String, points: String, tip: String, icon_kind := "") -> Control:
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 1)
	tile.tooltip_text = tip
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_theme_stylebox_override("panel", Paper.sheet(Color("e9f1e4"), Paper.LABEL_GREEN, 1, 1))
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(TILE, TILE - 14)
	pic.mouse_filter = Control.MOUSE_FILTER_PASS
	if def is Dictionary:
		var shot := TextureRect.new()
		shot.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		shot.texture = Thumbs.of(def, self)
		shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shot.mouse_filter = Control.MOUSE_FILTER_PASS
		pic.add_child(shot)
	else:
		var icon = preload("res://scripts/ui/settlement_bar.gd").Icon.new()
		icon.kind = icon_kind
		icon.color = Paper.LABEL_GREEN
		icon.position = Vector2(TILE * 0.5 - 12, (TILE - 14) * 0.5 - 12)
		icon.scale = Vector2.ONE * 1.2
		pic.add_child(icon)
	var badge := Paper.label(points, 13, Color.WHITE, Paper.typed_bold())
	badge.add_theme_stylebox_override("normal", Paper.sheet(Paper.LABEL_GREEN if not points.begins_with("−") else Paper.LABEL_RED, Color.TRANSPARENT, 0, 2))
	badge.position = Vector2(2, 2)
	pic.add_child(badge)
	frame.add_child(pic)
	tile.add_child(frame)
	tile.add_child(_small(title, Paper.INK))
	return tile

## Small renders of each piece, made once and kept: an orthographic three-quarter view in its own
## little world with a key light, on a transparent background.
class Thumbs:
	static var _cache: Dictionary = {}

	static func of(def: Dictionary, near: Node, factory:=Callable()) -> Texture2D:
		var id: String = String(def.get("base_id", def.id))
		if _cache.has(id):return _cache[id]
		var studio: Node = near.get_tree().root.get_node_or_null("IconStudio")
		if studio == null:
			studio = Node.new()
			studio.name = "IconStudio"
			near.get_tree().root.add_child(studio)
		var vp := SubViewport.new()
		vp.size = Vector2i(288, 216)
		vp.msaa_3d = Viewport.MSAA_4X
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		studio.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("d6e4ef")
		env.environment.ambient_light_energy = 0.54
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-43, -26, 0)
		sun.light_color = Color("fff1d7")
		sun.light_energy = 1.05
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_blend_splits = false
		vp.add_child(sun)
		var model := Node3D.new()
		vp.add_child(model)
		if factory.is_valid():model.add_child(factory.call())
		else:Catalog.build_meshes(model, def, null)
		var box := AABB()
		var first := true
		for m in model.find_children("*", "VisualInstance3D", true, false):
			if not (m is MeshInstance3D or m is MultiMeshInstance3D) or not m.is_visible_in_tree():continue
			var b: AABB = m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		var centre: Vector3 = box.get_center()
		var reach: float = maxf(box.size.length(), 0.5)
		cam.far = reach * 4.
		sun.directional_shadow_max_distance = cam.far
		vp.add_child(cam)
		cam.look_at_from_position(centre + Vector3(1.0, 0.8, 1.25).normalized() * reach * 2.0, centre, Vector3.UP)
		# Fit the projected bounds, including slender buildings and wide fields.
		var half := Vector2.ZERO
		for i in 8:
			var point := cam.global_basis.inverse() * (box.get_endpoint(i) - centre)
			half = half.max(Vector2(point.x, point.y).abs())
		cam.size = maxf(0.1, maxf(half.y, half.x * vp.size.y / vp.size.x) * 2.08)
		# Bake once so opening all build categories doesn't retain a lit world
		# and shadow atlas per item. Every preview shares the same texture.
		var blank=Image.create(vp.size.x,vp.size.y,true,Image.FORMAT_RGBA8)
		var plate=ImageTexture.create_from_image(blank)
		_cache[id]=plate
		if DisplayServer.get_name()=="headless":
			vp.queue_free()
		else:
			_finish(vp,plate)
		return plate

	static func _finish(vp:SubViewport,plate:ImageTexture):
		await RenderingServer.frame_post_draw
		if not is_instance_valid(vp):return
		var image=vp.get_texture().get_image()
		if image and not image.is_empty():
			image.convert(Image.FORMAT_RGBA8)
			image.fix_alpha_edges()
			image.generate_mipmaps()
			plate.update(image)
		vp.queue_free()
