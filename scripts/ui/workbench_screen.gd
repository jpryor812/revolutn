extends Control
## The workbench: you stand at it with the gun floating in front of you and the real house,
## out of focus, behind. Panels below say how it shoots, which guns there are and what one
## more takes. The card (ui/card.gd) shows this in place of its paper, so pausing, the mouse
## and Esc work as on every other menu.

const VL = preload("res://scripts/world/village_layout.gd")
const P = preload("res://scripts/ui/paper.gd")
const Pad = preload("res://scripts/core/gamepad.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const Models = preload("res://scripts/combat/weapon_models.gd")
const CREAM := Color("f6efd9")
const PANEL := Color("103e35e6")
const FAINT := Color("9db5a6")
const ENOUGH := Color("a9e08c")
const SHORT := Color("ff9a80")
const PAGE := Vector2(1280, 800)     # everything is laid out on this and scaled to the window
const ROWS := 6
const LOOT := [["watch", "gear", "Watch", "Gears"], ["necklace", "crystal", "Necklace", "Crystals"]]
## Guns without a recipe yet are only names on the list.
const GUNS := [
	{"id": "38_revolver", "name": "Banana Revolver", "line": "“Kicks like a fruit bat.”"},
	{"id": "hunting_rifle", "name": "Banana Repeater", "line": "“One banana at a time, but it arrives.”"},
	{"id": "bolt_action", "name": "Banana Bolt-Action", "line": "“One shot. One very surprised soldier.”"},
	{"id": "tommy_banana", "name": "Tommy Banana", "line": "“Thirty bananas, no manners.”"},
	{"id": "banana_cannon", "name": "Banana Cannon", "line": "“Stand well back. Further than that.”"},
	{"id": "mega_blaster", "name": "Banana Mega Blaster 2000", "line": "“The first 1,999 exploded.”"}]

var story: Node
var page: Control
var mode := "guns"                   # guns, give (who gets it), loot (take things apart)
var gun := 0
var pick := 0
var note := ""
var _note_for := 0.0
var _at := Vector3.INF
var _camera: Camera3D
var _before: Camera3D
var _model: Node3D
var _hold: Node3D                    # turns the model about its middle
var _shown := ""
var _hidden: Array = []
var _time := 0.0
var _opened := 0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	page = Control.new()
	page.size = PAGE
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	resized.connect(_fit)
	tree_exiting.connect(_leave)     # however the card was closed

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_camera): _camera.queue_free()

func open(at := Vector3.INF) -> void:
	if story.card.is_open: story.card.close()
	_at = at
	mode = "guns"
	note = ""
	pick = 0
	_opened = Time.get_ticks_msec()
	var held: Dictionary = story.player.weapon
	for i in GUNS.size():
		if GUNS[i].id == held.get("id", ""): gun = i
	story.card.open(_spec)

func _spec() -> Dictionary:
	_enter()
	draw_page()
	return {"title": "The workbench", "screen": self, "keys": key, "close": "Leave"}

# ---------------------------------------------------------------- standing at the bench

func _enter() -> void:
	if is_instance_valid(_camera): return
	var main: Node = story.main
	_place_camera(main, story.player.global_position)
	# You, anyone between you and the bench, and the rest of the screen's furniture step aside.
	_put_away(story.player.visual)
	for body in story.world.bodies.values():
		if is_instance_valid(body) and body.global_position.distance_to(_camera.global_position + Vector3.DOWN * 1.6) < 2.4: _put_away(body)
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer != story.card and layer.layer < story.card.layer: _put_away(layer)

func _place_camera(main: Node, standing: Vector3) -> void:
	var view: Viewport = main.get_viewport()
	_before = view.get_camera_3d()
	_camera = Camera3D.new()
	_camera.fov = 50
	_camera.near = 0.05
	main.add_child(_camera)
	if _at.is_finite():              # one you built: from where you're standing
		var back: Vector3 = standing - _at
		back.y = 0.0
		back = back.normalized() if back.length() > 0.1 else Vector3.BACK
		_camera.global_position = _at + back * 1.55 + Vector3.UP * 1.62
		_camera.rotation = Vector3(deg_to_rad(-9), atan2(back.x, back.z), 0)
	else:
		var spot: Vector3 = VL.at(VL.WORKBENCH)
		_camera.global_position = spot + Vector3(0, 1.655, -0.12)
		_camera.rotation = Vector3(deg_to_rad(-9), 0, 0)
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = 1.3
	lens.dof_blur_far_transition = 0.9
	lens.dof_blur_amount = 0.09
	_camera.attributes = lens
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.5, 0.65, -0.35)
	lamp.light_energy = 1.1
	lamp.omni_range = 2.4
	lamp.light_color = Color("ffe9c0")
	_camera.add_child(lamp)
	_hold = Node3D.new()
	_hold.position = Vector3(0, 0.15, -0.98)
	_camera.add_child(_hold)
	_shown = ""
	_camera.make_current()

func _put_away(what: Node) -> void:
	if what == null or not what.visible: return
	what.hide()
	_hidden.append(what)

func _leave() -> void:
	for what in _hidden:
		if is_instance_valid(what): what.show()
	_hidden.clear()
	if not is_instance_valid(_camera): return
	var was_mine := _camera.current
	_camera.clear_current(false)
	_camera.queue_free()
	_camera = null
	_model = null
	if was_mine and is_instance_valid(_before) and _before.is_inside_tree(): _before.make_current()

func _recipe(id: String) -> Dictionary:
	return story.Town.recipe(id)

func _show_gun(id: String) -> void:
	if id == _shown: return
	_shown = id
	if is_instance_valid(_model): _model.queue_free()
	_model = null
	if _recipe(id).is_empty(): return
	_model = Models.make(id)
	_hold.add_child(_model)
	_model.transform = Transform3D.IDENTITY
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (_model.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var big := minf(0.86 / maxf(box.size.z, 0.01), 0.285 / maxf(box.size.y, 0.01))
	_model.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * big), -box.get_center() * big)

func _process(dt: float) -> void:
	if not is_inside_tree(): return
	_time += dt
	if is_instance_valid(_hold):     # turns a little, so you can see it's solid
		_hold.rotation = Vector3(deg_to_rad(5.0), deg_to_rad(76.0 + 11.0 * sin(_time * 0.6)), 0)
		_hold.position.y = 0.15 + 0.004 * sin(_time * 1.3)
	if _note_for > 0.0:
		_note_for -= dt
		if _note_for <= 0.0:
			note = ""
			draw_page()

# ---------------------------------------------------------------- what the page says

func _tell(words: String, good := false) -> void:
	note = words
	_note_for = 4.0
	Sfx.play_ui(story, "reload" if good else "empty", -8.0)

func _town() -> RefCounted:
	return story.town

func _crew() -> Array:
	var list: Array = _town().hired()
	list.sort_custom(func(a, b): return (a.job == "guard") and b.job != "guard")
	return list

func _loot_left() -> int:
	return int(_town().civic.get("watch", 0)) + int(_town().civic.get("necklace", 0))

## The yellow button: what it says, why not ("" = go ahead) and what it does.
func primary() -> Dictionary:
	var t := _town()
	var g: Dictionary = GUNS[gun]
	if mode == "loot":
		var row: Array = LOOT[pick]
		return {"text": "Take one apart", "off": "" if int(t.civic.get(row[0], 0)) > 0 else "None left. Soldiers drop them.", "do": _take_apart}
	if mode == "give":
		var crew := _crew()
		if crew.is_empty(): return {"text": "Hand it over", "off": "Hire somebody first."}
		var p: Dictionary = crew[pick]
		if String(p.get("gun", "")) == g.id: return {"text": "Take it back", "off": "", "do": _hand.bind(p, "")}
		return {"text": "Hand it over" if String(p.get("gun", "")) == "" else "Swap guns", "off": "" if t.spares(g.id) > 0 else "No spare %s. Craft one first." % g.name, "do": _hand.bind(p, g.id)}
	if story.Town.recipe(g.id).is_empty(): return {"text": "Craft one", "off": "Captain Hale doesn’t sell this one yet."}
	if not t.crafted.has(g.id):
		if g.id == "38_revolver" or (g.id=="hunting_rifle" and t.learned(6)): return {"text": "Make yours", "off": t.craft_problem(g.id), "do": func(): story.craft(g.id)}
		return {"text": "Buy the first", "off": "Buy the first from Captain Hale at the dock for $%d." % t.REPEATER_PRICE}
	if not story.player.has_weapon(g.id):
		var spare:bool = t.spares(g.id)>0
		return {"text": "Take spare" if spare else "Rebuild yours", "off": "" if spare else t.craft_problem(g.id), "do": _craft}
	return {"text": "Craft one", "off": t.craft_problem(g.id) + ("." if t.craft_problem(g.id) != "" else ""), "do": _craft}

func _craft() -> void:
	var g: Dictionary = GUNS[gun]
	if not story.player.has_weapon(g.id):
		if story.replace_weapon(g.id): _tell("%s equipped." % g.name,true)
		return
	if _town().craft_spare(g.id): _tell("One spare %s, ready to hand out." % g.name, true)

func _hand(p: Dictionary, id: String) -> void:
	var had := String(p.get("gun", ""))
	if not _town().give_gun(p.id, id): return
	var who := String(p.name)
	if id == "": _tell("%s hands it back." % who, true)
	elif p.job == "guard": _tell("%s has it now%s." % [who, "" if had == "" else " and hands the old one back"], true)
	else: _tell("%s has it, for when they’re on guard." % who, true)

func _take_apart() -> void:
	var row: Array = LOOT[pick]
	if _town().salvage(row[0]): _tell("One %s taken apart: +1 %s." % [String(row[2]).to_lower(), row[1]], true)

func open_crate() -> void:
	var item: Dictionary = story._ammo_item()
	if item.off != "":
		_tell(item.off + ".")
	else:
		story.take_ammo()
		_tell("One crate opened: +%d bananas." % _town().shots_per_crate(), true)
	draw_page()

func press() -> void:
	var what := primary()
	if what.off != "": _tell(what.off)
	else: what.do.call()
	if story.card.is_open: draw_page()

func turn_to(to: String) -> void:
	mode = "guns" if mode == to else to
	if mode == "give" and story.Town.recipe(GUNS[gun].id).is_empty(): mode = "guns"
	pick = 0
	if mode == "give" and _crew().is_empty():
		mode = "guns"
		_tell("Nobody works for you yet. L → Hiring.")
	draw_page()

func move(by: int) -> void:
	if mode == "guns": gun = posmod(gun + by, GUNS.size())
	else: pick = posmod(pick + by, maxi(1, LOOT.size() if mode == "loot" else _crew().size()))
	note = ""
	draw_page()

func _choose_row(i: int) -> void:
	if mode == "guns": gun = i
	else: pick = i
	note = ""
	draw_page()

# ---------------------------------------------------------------- drawing it

func _fit() -> void:
	var k := minf(size.x / PAGE.x, size.y / PAGE.y)
	page.scale = Vector2.ONE * k
	page.position = Vector2((size.x - PAGE.x * k) * 0.5, size.y - PAGE.y * k)

func _words(to: Control, text: String, px: int, color: Color, font: Font, at: Vector2, wide := 0.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := P.label(text, px, color, font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to.add_child(l)
	l.position = at
	if wide > 0.0:
		l.size.x = wide
		l.clip_text = true
	l.horizontal_alignment = side
	return l

func _box(rect: Rect2, title: String) -> Panel:
	var b := Panel.new()
	page.add_child(b)
	b.position = rect.position
	b.size = rect.size
	b.add_theme_stylebox_override("panel", P.sheet(PANEL, P.BANANA, 2, 0, 4))
	_words(b, title, 19, P.BANANA, P.plate(), Vector2(16, 9), rect.size.x - 32)
	return b

func _line(b: Control, y: float, left: String, right: String, color: Color, right_wide := 160.0) -> void:
	_words(b, left, 17, color, P.typed(), Vector2(18, y), b.size.x - right_wide - 40)
	_words(b, right, 17, color, P.typed_bold(), Vector2(b.size.x - right_wide - 18, y), right_wide, HORIZONTAL_ALIGNMENT_RIGHT)

func _row_button(b: Control, y: float, i: int, on: bool, words: String) -> void:
	var hit := Button.new()
	hit.focus_mode = Control.FOCUS_NONE
	hit.set_meta("words", words)
	for state in ["normal", "hover", "pressed"]:
		hit.add_theme_stylebox_override(state, P.sheet(P.BANANA if on else (Color(1, 1, 1, 0.1) if state == "hover" else Color.TRANSPARENT), Color.TRANSPARENT, 0, 0))
	b.add_child(hit)
	hit.position = Vector2(8, y - 3)
	hit.size = Vector2(b.size.x - 16, 27)
	hit.pressed.connect(_choose_row.bind(i))

func draw_page() -> void:
	if not is_instance_valid(_camera): return
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	var g: Dictionary = GUNS[gun]
	var recipe: Dictionary = _recipe(g.id)
	_show_gun(g.id)
	var strip := ColorRect.new()
	strip.color = Color("103e35cc")
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(strip)
	strip.position = Vector2(330, 24)
	strip.size = Vector2(620, 88)
	_words(page, g.name, 38, CREAM, P.plate(), Vector2(330, 28), 620, HORIZONTAL_ALIGNMENT_CENTER)
	_words(page, note if note != "" else g.line, 18, P.BANANA if note != "" else CREAM, P.typed(), Vector2(330, 78), 620, HORIZONTAL_ALIGNMENT_CENTER)
	if recipe.is_empty():
		_words(page, "?", 190, Color("103e35b0"), P.stencil(), Vector2(330, 165), 620, HORIZONTAL_ALIGNMENT_CENTER)
	_stats(g, recipe)
	match mode:
		"give": _people()
		"loot": _loot()
		_: _guns()
	_needs(g, recipe)
	_bar()

func _stats(g: Dictionary, recipe: Dictionary) -> void:
	var b := _box(Rect2(84, 530, 268, 166), "How it shoots")
	var s: Dictionary = {} if recipe.is_empty() else story.player.weapon_stats(g.id)
	var rows := [["Damage", "%d" % s.damage], ["Shots a second", "%.1f" % s.rate], ["Reach", "%d m" % s.range], ["Bananas held", "%d" % s.magazine]] if not s.is_empty() \
		else [["Damage", "—"], ["Shots a second", "—"], ["Reach", "—"], ["Bananas held", "—"]]
	for i in rows.size(): _line(b, 42 + i * 29, rows[i][0], rows[i][1], CREAM if not s.is_empty() else FAINT, 90.0)

func _guns() -> void:
	var t := _town()
	var b := _box(Rect2(364, 478, 440, 218), "Guns   •   %d owned" % t.guns_owned())
	for i in GUNS.size():
		var on := i == gun
		var mine: bool = t.crafted.has(GUNS[i].id)
		var words: String = "%d spare" % t.spares(GUNS[i].id) if mine else ("Not made yet" if GUNS[i].id == "38_revolver" else "Locked")
		if mine and not story.player.has_weapon(GUNS[i].id): words = "Lost • %d spare" % t.spares(GUNS[i].id)
		_row_button(b, 40 + i * 28, i, on, GUNS[i].name)
		_line(b, 40 + i * 28, GUNS[i].name, words, P.INK if on else (CREAM if mine else FAINT), 130.0)

func _people() -> void:
	var crew := _crew()
	pick = clampi(pick, 0, maxi(0, crew.size() - 1))
	var top := clampi(pick - ROWS + 2, 0, maxi(0, crew.size() - ROWS))
	var b := _box(Rect2(364, 478, 440, 218), "Who gets one?" if crew.size() <= ROWS else "Who gets one?   •   %d of %d" % [pick + 1, crew.size()])
	for k in mini(ROWS, crew.size()):
		var p: Dictionary = crew[top + k]
		var on := top + k == pick
		var has := String(p.get("gun", ""))
		var color := P.INK if on else (SHORT if p.job == "guard" and has == "" else CREAM)
		_row_button(b, 40 + k * 28, top + k, on, p.name)
		_line(b, 40 + k * 28, p.name, "%s  •  %s" % [story.Town.JOB_NAMES[p.job], "no gun" if has == "" else String(story.GUNS[has]).trim_prefix("Banana ")], color, 215.0)

func _loot() -> void:
	var b := _box(Rect2(364, 478, 440, 218), "Take apart")
	for i in LOOT.size():
		var n := int(_town().civic.get(LOOT[i][0], 0))
		_row_button(b, 40 + i * 28, i, i == pick, LOOT[i][2])
		_line(b, 40 + i * 28, "%s  →  1 %s" % [LOOT[i][2], LOOT[i][1]], "You have %d" % n, P.INK if i == pick else (CREAM if n > 0 else FAINT), 130.0)
	_words(b, "Gears and crystals go into generators.", 15, FAINT, P.typed(), Vector2(18, 184), 400)

func _needs(g: Dictionary, recipe: Dictionary) -> void:
	var t := _town()
	if mode == "loot":
		var parts := _box(Rect2(816, 530, 380, 166), "Parts you have")
		for i in LOOT.size(): _line(parts, 42 + i * 29, LOOT[i][3], "%d" % int(t.civic.get(LOOT[i][1], 0)), CREAM)
		return
	var b := _box(Rect2(816, 530, 380, 166), "Needed to craft one")
	if recipe.is_empty():
		_line(b, 42, "No drawing for this one yet", "", FAINT, 20.0)
	elif g.id == "38_revolver" and not t.crafted.has(g.id) and t.civic.has("bundle"):
		_line(b, 42, "Remedios’s kit", "Ready", ENOUGH)
	else:
		var cost: Dictionary = story.Town.int_cost(recipe.cost)
		var i := 0
		for id in cost:
			var have: int = Inventory.count(id)
			_line(b, 42 + i * 29, "Metal" if id == "scrap_metal" else String(id).capitalize(), "%d of %d" % [have, cost[id]], ENOUGH if have >= cost[id] else SHORT)
			i += 1
	_words(b, "Mods   •   coming later", 15, FAINT, P.typed(), Vector2(18, 132), 340)

func _bar() -> void:
	var pad: bool = story.player.last_input == "pad"
	var main := primary()
	var rows := [["E", "Cross", main.text, press, true, main.off == ""]]
	if mode == "guns":
		rows.append(["G", "Triangle", "Give to a citizen", turn_to.bind("give"), false, not story.Town.recipe(GUNS[gun].id).is_empty() and not _crew().is_empty()])
		rows.append(["B", "R1", "Open a crate", open_crate, false, story._ammo_item().off == ""])
		rows.append(["X", "Square", "Take apart loot", turn_to.bind("loot"), false, _loot_left() > 0])
		rows.append(["Esc", "Circle", "Leave", func(): story.card.close(), false, true])
	else:
		rows.append(["Esc", "Circle", "Back", turn_to.bind("guns"), false, true])
	_buttons(rows, pad)

func _buttons(rows: Array, pad: bool) -> void:
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	page.add_child(bar)
	bar.position = Vector2(0, 714)
	bar.size = Vector2(PAGE.x, 44)
	for r in rows:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = "%s   %s" % [r[1] if pad else r[0], r[2]]
		b.set_meta("words", r[2])
		b.add_theme_font_override("font", P.typed_bold())
		b.add_theme_font_size_override("font_size", 17)
		var ink: Color = (P.INK if r[4] else CREAM) if r[5] else (Color("5f5434") if r[4] else FAINT)
		for c in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(c, ink)
		for state in ["normal", "hover", "pressed"]:
			var fill: Color = (P.BANANA if r[5] else Color("b39b55")) if r[4] else PANEL
			b.add_theme_stylebox_override(state, P.sheet(fill.lightened(0.12) if state == "hover" else fill, P.BANANA, 2, 14, 4))
		b.pressed.connect(r[3])
		bar.add_child(b)

# ---------------------------------------------------------------- keys

## The card offers every event here first. True = used.
func key(event: InputEvent) -> bool:
	if event is InputEventKey:
		if not event.pressed: return true
		var k: int = event.physical_keycode
		if k in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
			move(-1 if k in [KEY_UP, KEY_W] else 1)
			return true
		# The press that opened the bench mustn't also craft something.
		if event.echo or Time.get_ticks_msec() - _opened < 300: return true
		match k:
			KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: press()
			KEY_G: if mode != "loot": turn_to("give")
			KEY_X: if mode != "give": turn_to("loot")
			KEY_B: if mode == "guns": open_crate()
			KEY_ESCAPE: _back()
		return true
	if event is InputEventJoypadButton:
		if not event.pressed: return true
		match event.button_index:
			Pad.DPAD_UP: move(-1)
			JOY_BUTTON_DPAD_DOWN: move(1)
			_:
				if Time.get_ticks_msec() - _opened < 300: return true
				match event.button_index:
					Pad.CROSS: press()
					Pad.TRIANGLE: if mode != "loot": turn_to("give")
					Pad.SQUARE: if mode != "give": turn_to("loot")
					Pad.R1: if mode == "guns": open_crate()
					Pad.CIRCLE: _back()
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		move(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		return true
	return false

func _back() -> void:
	if mode == "guns": story.card.close()
	else: turn_to(mode)
