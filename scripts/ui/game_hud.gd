extends CanvasLayer
## In-game HUD. Compass along the top (compass.gd), mini map bottom left (minimap.gd), health and
## focus bottom middle (vitals.gd), guns bottom right (gun_bar.gd). Nothing about the settlement
## shows until the build menu opens (settlement_bar.gd, plus the stockpile and the pieces).

## Four-tick reticle whose gap grows with weapon spread. The center dot means "exact", so it
## only shows when aiming down sights.
class Reticle extends Control:
	var gap := 8.0
	var target_gap := 8.0
	var dot := false
	func _process(delta: float) -> void:
		gap = lerpf(gap, target_gap, 1.0 - exp(-20.0 * delta))
		queue_redraw()
	func _draw() -> void:
		var c := Color(1, 1, 1, 0.9)
		var shadow := Color(0, 0, 0, 0.5)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a: Vector2 = d * gap
			var b: Vector2 = d * (gap + 7.0)
			draw_line(a + Vector2.ONE, b + Vector2.ONE, shadow, 2.0)
			draw_line(a, b, c, 2.0)
		if dot:
			draw_circle(Vector2.ONE, 2.6, shadow)
			draw_circle(Vector2.ZERO, 2.2, c)

const P = preload("res://scripts/ui/palette.gd")
const Catalog = preload("res://scripts/build/piece_catalog.gd")
const TEXT := P.GREEN
const ACCENT := P.BRIGHT
const WARN := P.WARN
const GOLD := Color("ffd84a")

var compass: Control
var minimap: Control
var vitals: Control
var gun_icons: Node
var gun_bar: HBoxContainer
## Build menu: settlement numbers along the top, the stockpile in big colored numbers below.
var settlement_bar: PanelContainer
var stats_bar: HBoxContainer  # the numbers inside it
var stock: Node
var resource_bar: HBoxContainer
var _selected_cost := {}
var _selected_def := {}
var _build_pieces: Array = []
var hover_label: Label
var status_label: Label
var toast_label: Label
var hint_label: Label
var crosshair: Label
var reticle: Control
var hitmark: Label
var damage_arrows: Control
var focus_overlay: Control  # slow motion bar and marks
var prompt_label: Label
var prompt_bar: ColorRect
var prompt_fill: ColorRect
var ammo_label: Label
var damage_vignette: ColorRect
var death_label: Label
var _hurt := 0.0
var _hit_time := 0.0
var _building := false
var build_bar: HBoxContainer
var build_note: Label             ## the chosen piece in a sentence: row, what it gives, what it costs
const Board = preload("res://scripts/ui/settlement_board.gd")
const CARD := 124
var slots: Array = []
var _toast_time := 0.0
## Top left: the cash box, what's in the storehouse, and the one thing to do next.
var purse_panel: PanelContainer
var purse: Label
var gain: Label                  # "+$24" beside it, for a moment
var _gained := 0
var _source := ""
var _recorded := false

func income(amount:int, reason:String) -> void:
	var title:=reason.get_slice(" • ",0)
	if Time.get_ticks_msec()>=_gain_until or _source!=title: _gained=0
	_source=title
	_gained+=amount
	_recorded=true
	_gain_until=Time.get_ticks_msec()+2600
	toast("+$%d   •   %s"%[amount,reason])

var _gain_until := 0
var stock_label: Label
var task_label: Label
var hold_label: Label
var pitch_button: Button          ## "you can still pitch today", while anyone is choosing
var _task := ""
var _cash := -1
var _flash: Tween

func _ready() -> void:
	layer = 5
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	crosshair = _centered(root, 22, 0)
	crosshair.text = "+"
	reticle = Reticle.new()
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(reticle)
	hitmark = _centered(root, 26, 0)
	hitmark.text = "✕"
	hitmark.add_theme_color_override("font_color", Color("ff6a4d"))
	hitmark.modulate.a = 0.0
	ammo_label = _label(18)
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.offset_left = -360
	ammo_label.offset_right = -28
	ammo_label.offset_top = -190
	ammo_label.offset_bottom = -134
	root.add_child(ammo_label)
	gun_icons = preload("res://scripts/ui/gun_icons.gd").new()
	gun_icons.name = "GunIcons"
	add_child(gun_icons)
	gun_bar = preload("res://scripts/ui/gun_bar.gd").new()
	gun_bar.icons = gun_icons
	gun_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	gun_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	gun_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	gun_bar.offset_right = -28
	gun_bar.offset_bottom = -56
	root.add_child(gun_bar)
	settlement_bar = preload("res://scripts/ui/settlement_bar.gd").new()
	settlement_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)   # left, clear of the level badge
	settlement_bar.offset_left = 20
	settlement_bar.offset_top = 12
	root.add_child(settlement_bar)
	stats_bar = settlement_bar.row
	compass = preload("res://scripts/ui/compass.gd").new()
	compass.name = "Compass"
	root.add_child(compass)
	minimap = preload("res://scripts/ui/minimap.gd").new()
	minimap.name = "MiniMap"
	root.add_child(minimap)

	_build_purse(root)

	damage_vignette = ColorRect.new()
	damage_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_vignette.color = Color(0.75, 0.05, 0.02, 0.0)
	damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(damage_vignette)
	root.move_child(damage_vignette, 0)
	prompt_label = _centered(root, 15, 64)
	prompt_label.text = ""
	prompt_bar = ColorRect.new()
	prompt_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt_bar.offset_left = -70
	prompt_bar.offset_right = 70
	prompt_bar.offset_top = 84
	prompt_bar.offset_bottom = 90
	prompt_bar.color = Color(0, 0, 0, 0.45)
	prompt_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_bar.visible = false
	root.add_child(prompt_bar)
	prompt_fill = ColorRect.new()
	prompt_fill.color = Color("f2d27a")
	prompt_fill.size = Vector2(0, 6)
	prompt_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_bar.add_child(prompt_fill)
	focus_overlay = preload("res://scripts/ui/focus_overlay.gd").new()
	focus_overlay.name = "FocusOverlay"
	root.add_child(focus_overlay)
	damage_arrows = Control.new()
	damage_arrows.set_script(load("res://scripts/ui/damage_indicator.gd"))
	damage_arrows.name = "DamageArrows"
	root.add_child(damage_arrows)
	death_label = _centered(root, 30, -60)
	death_label.text = "BONKED!\n\nGive it a moment.  (Enter to get up now)"
	death_label.add_theme_color_override("font_color", Color("ffb08a"))
	death_label.visible = false
	hover_label = _centered(root, 15, 34)
	status_label = _centered(root, 13, 58)
	toast_label = _centered(root, 17, 130 if get_parent().get("standalone") else -200)
	toast_label.add_theme_color_override("font_color", ACCENT)

	toast_label.offset_left = -520
	toast_label.offset_right = 520
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -22
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 8)
	root.add_child(bottom)
	resource_bar = HBoxContainer.new()
	resource_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	resource_bar.add_theme_constant_override("separation", 5)
	bottom.add_child(resource_bar)
	build_note = _label(15, ACCENT)
	build_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(build_note)
	build_bar = HBoxContainer.new()
	build_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	build_bar.add_theme_constant_override("separation", 6)
	bottom.add_child(build_bar)
	vitals = preload("res://scripts/ui/vitals.gd").new()
	vitals.name = "Vitals"
	bottom.add_child(vitals)
	hint_label = _label(13, Color("fff4ce"))
	var ribbon := StyleBoxFlat.new()
	ribbon.bg_color = Color("0f332cdb")
	ribbon.set_corner_radius_all(6)
	ribbon.set_content_margin_all(6)
	hint_label.add_theme_stylebox_override("normal",ribbon)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(hint_label)

	Inventory.changed.connect(_refresh_resource_bar)
	set_build_mode(false, [], 0)

## What the compass and mini map look at.
func bind_world(survivor: Node3D, director: Node, graybox: Node3D, terrain: Node3D, grid: Node3D) -> void:
	compass.player = survivor
	compass.director = director
	minimap.setup(survivor, director, graybox, terrain, grid)

func _label(size: int, color: Color = TEXT) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_color_override("font_outline_color", P.OUTLINE)  # readable against a pale sky
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _centered(root: Control, size: int, y: float) -> Label:
	var label := _label(size)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.offset_left = -400
	label.offset_right = 400
	label.offset_top = y - 14
	label.offset_bottom = y + 14
	root.add_child(label)
	return label

## Big colored counts over the build bar: what you have, and what the chosen piece takes.
## Only materials you own or that some piece needs, so it fits on one row.
func _refresh_resource_bar() -> void:
	if resource_bar == null:
		return
	for child in resource_bar.get_children():
		resource_bar.remove_child(child)
		child.queue_free()
	resource_bar.visible = _building
	if not _building:
		return
	var used := {}
	for def in _build_pieces:
		used.merge(def.cost)
	for id in Inventory.MATERIALS:
		var have: int = stock.count(id) if stock else Inventory.count(id)
		if have <= 0 and not used.has(id):
			continue
		var need := int(_selected_cost.get(id, 0))
		var color: Color = P.resource(id)
		var panel := PanelContainer.new()
		var edge := Color.TRANSPARENT if need == 0 else (color if have >= need else P.BAD)
		panel.add_theme_stylebox_override("panel", P.box(P.PANEL, edge, 2, 12))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", -4)
		panel.add_child(column)
		var count: Label = P.label("%d" % have if need == 0 else "%d / %d" % [have, need], 28, color if have >= need else P.BAD)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(count)
		var title: Label = P.label(Inventory.display_name(id), 13, color)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
		resource_bar.add_child(panel)

## Settlement numbers from scripts/core/settlement_stats.gd, shown while the build menu is open.
func set_settlement_stats(stats: Array) -> void:
	settlement_bar.show_stats(stats, _selected_def)

## The three favorites, bottom right (see gun_bar.gd).
func set_guns(favorites: Array, in_hand: String, rounds: Callable) -> void:
	if gun_bar:
		gun_bar.show_guns(favorites, in_hand, rounds)
		gun_bar.visible = not _building and favorites.any(func(id): return id != "")

## "E  Search crate" under the crosshair; progress 0..1 shows the bar, -1 hides it.
func set_prompt(text: String, progress: float = -1.0) -> void:
	if prompt_label == null:
		return
	prompt_label.text = text
	prompt_bar.visible = progress >= 0.0 and text != ""
	prompt_fill.size.x = 140.0 * clampf(progress, 0.0, 1.0)

func set_build_mode(on: bool, pieces: Array, selected: int, live_rows:=false) -> void:
	build_bar.get_parent().visible=not live_rows
	compass.visible=not live_rows
	minimap.visible=not live_rows
	purse_panel.visible=not live_rows
	for child in build_bar.get_children():
		build_bar.remove_child(child)
		child.queue_free()
	slots.clear()
	build_bar.visible = on
	build_note.visible = on
	_building = on
	if purse_panel: purse_panel.position.y = 60 if on else 16
	crosshair.visible = on
	reticle.visible = not on
	ammo_label.visible = not on
	gun_bar.visible = not on
	settlement_bar.visible = on
	stats_bar.visible = on
	compass.offset_top = 62 if on else 12
	minimap.place(on)
	_build_pieces = pieces
	if not on:
		_selected_cost = {}
		_selected_def = {}
		_refresh_resource_bar()
	hover_label.text = ""
	status_label.text = ""
	if live_rows:
		set_selected(selected)
		return
	if on:
		for i in pieces.size():
			var def: Dictionary = pieces[i]
			var panel := PanelContainer.new()
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 0)
			panel.add_child(card)
			var shot := TextureRect.new()
			shot.texture = Board.Thumbs.of(def, self)
			shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			shot.custom_minimum_size = Vector2(CARD, 62)
			shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(shot)
			var gain: String = Board.gain(def)
			for line in [["%s%s" % ["%d  " % (i + 1) if i < 9 else "", def.name], 13, TEXT], [gain if gain != "" else " ", 13, P.BRIGHT]]:
				var l := _label(line[1], line[2])
				l.text = line[0]
				l.custom_minimum_size.x = CARD
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				l.clip_text = true
				card.add_child(l)
			var text := RichTextLabel.new()
			text.bbcode_enabled = true
			text.fit_content = true
			text.scroll_active = false
			text.custom_minimum_size.x = CARD
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.mouse_filter = Control.MOUSE_FILTER_IGNORE
			text.add_theme_font_size_override("normal_font_size", 13)
			text.add_theme_color_override("default_color", TEXT)
			text.text = "[center]%s[/center]" % ("%s%s%s" % ["$%d  " % int(def.price) if int(def.get("price", 0)) > 0 else "", Inventory.parts_text(def.parts) + "  " if not def.get("parts", {}).is_empty() else "", P.cost_bbcode(def.cost, Inventory.display_name)])
			card.add_child(text)
			build_bar.add_child(panel)
			slots.append(panel)
		set_selected(selected)
		hint_label.text = "← → piece   ·   ↑ ↓ / Wheel row   ·   M material   ·   Q/E rotate · R scrap · V move · C copy · Z undo · G snap · J roofs · Pg↑↓ floor · F6/7 design"
	else:
		if get_parent().get("standalone"):
			hint_label.text = "Tab   Council / return home   ·   E   Use   ·   B   Build   ·   H   Eat" if get_parent().estate.visits.active() else "B build   ·   F1–3 ledgers   ·   E use   ·   K specialists   ·   I villages   ·   M scouts   ·   L journal   ·   T next task   ·   Tab survey   ·   Esc menu"
			return
		hint_label.text = "Tab manage   ·   E use   ·   K specialists   ·   M map   ·   Y home   ·   G donkey   ·   L journal   ·   H eat   ·   Z sleep   ·   B build   ·   P inventory   ·   T simulate   ·   Esc menu"

func set_selected(index: int) -> void:
	for i in slots.size():
		slots[i].visible = index >= 0 and index < _build_pieces.size() and int(_build_pieces[i].get("row", 0)) == int(_build_pieces[index].get("row", 0))
		slots[i].add_theme_stylebox_override("panel", P.box(Color(0.06, 0.26, 0.12, 0.95) if i == index else P.PANEL,
			P.BRIGHT if i == index else P.DIM, 2 if i == index else 1, 9))
	_selected_def = _build_pieces[index] if index >= 0 and index < _build_pieces.size() else {}
	_selected_cost = _selected_def.get("cost", {})
	if not _selected_def.is_empty():
		var what := String(_selected_def.get("benefit", ""))
		if what == "": what = Board.gain(_selected_def)
		build_note.text = "%s   •   %s%s   •   Costs %s" % [Catalog.ROWS[int(_selected_def.get("row", 0))].to_upper(), _selected_def.name, "   •   " + what if what != "" else "", Inventory.price_text(_selected_def)]
	_refresh_resource_bar()

func set_hover(hover_text: String, status: String) -> void:
	hover_label.text = hover_text
	status_label.text = status
	var blocked := status != "" and not status.begins_with("LMB")
	status_label.add_theme_color_override("font_color", WARN if blocked else ACCENT)

# Keep long announcements inside the clear space between pinned ledgers.
func pin_ledgers(active:bool) -> void:
	toast_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART if active else TextServer.AUTOWRAP_OFF
	toast_label.offset_left=-245 if active else -520
	toast_label.offset_right=245 if active else 520
	toast_label.offset_bottom=182 if active else 144
	toast_label.add_theme_font_size_override("font_size",15 if active else 17)

func toast(message: String) -> void:
	toast_label.text = message
	toast_label.modulate.a = 1.0
	_toast_time = 2.5

func _build_purse(root: Control) -> void:
	var box := VBoxContainer.new()
	var panel := PanelContainer.new()
	purse_panel = panel
	panel.position = Vector2(20, 16)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("103e35db")
	style.set_content_margin_all(10)
	style.content_margin_left = 16
	style.set_corner_radius_all(6)
	style.border_color = Color("ffda65")
	style.border_width_left = 4
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	purse = _label(30, GOLD)
	top.add_child(purse)
	gain = _label(16, Color("7dff8c"))
	gain.hide()
	top.add_child(gain)
	stock_label = _label(15, Color("fff3cf"))
	stock_label.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(stock_label)
	task_label = _label(17, Color("fff3cf"))
	task_label.custom_minimum_size.x = 400
	task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(task_label)
	hold_label = _label(14, GOLD)
	hold_label.custom_minimum_size.x = 400
	hold_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hold_label)
	pitch_button = reminder()
	pitch_button.hide()
	var gap := MarginContainer.new()
	gap.add_theme_constant_override("margin_top", 6)
	gap.add_child(pitch_button)
	pitch_button.visibility_changed.connect(func(): gap.visible = pitch_button.visible)
	gap.hide()
	box.add_child(gap)

## The gold "K" button. The overhead map has one too (desk.gd).
static func reminder() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", 15)
	b.tooltip_text = "Open the specialists"
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("ffda65") if state == "normal" else Color("ffeaa0")
		style.set_corner_radius_all(5)
		style.set_content_margin_all(5)
		style.content_margin_left = 11
		style.content_margin_right = 11
		b.add_theme_stylebox_override(state, style)
		b.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, Color("173e38"))
	return b

## `races`: [[person, pitches left today], ...] from competition.gd.
func set_pitches(races: Array, open: Callable) -> void:
	dress_reminder(pitch_button, races, open)

static func dress_reminder(b: Button, races: Array, open: Callable) -> void:
	b.visible = not races.is_empty()
	if races.is_empty(): return
	var n := 0
	for r in races: n += int(r[1])
	b.text = "K   •   %d pitch%s left today: %s" % [n, "" if n == 1 else "es", String(races[0][0].name) if races.size() == 1 else "%d specialists choosing" % races.size()]
	if not b.pressed.is_connected(open): b.pressed.connect(open)

## The cash box flashes when money moves.
func set_purse(money: int, stock: String) -> void:
	stock_label.text = stock
	if money == _cash:
		return
	var up := money > _cash
	if _cash >= 0:
		if _flash:
			_flash.kill()
		_flash = create_tween()
		if up:
			if not _recorded:
				_source=""
				_gained=money-_cash
			_gain_until = Time.get_ticks_msec() + 2600
			gain.text = gain_text()
			gain.modulate = Color.WHITE
			gain.show()
			for i in 3:
				_flash.tween_property(purse, "modulate", Color(0.55, 1.9, 0.6), 0.12)
				_flash.tween_property(purse, "modulate", Color.WHITE, 0.28)
			_flash.tween_interval(0.8)
			_flash.tween_property(gain, "modulate:a", 0.0, 0.6)
			_flash.tween_callback(gain.hide)
		else:
			gain.hide()
			_gain_until = 0
			purse.modulate = Color(2.2, 1.0, 0.8)
			_flash.tween_property(purse, "modulate", Color.WHITE, 0.7)
	_recorded=false
	_cash = money
	purse.text = "$%d" % money

## What just came in, while it's still news ("" otherwise): the overhead map shows it too.
func gain_text() -> String:
	return ("+$%d "%_gained+_source.left(18)).strip_edges() if Time.get_ticks_msec() < _gain_until else ""

## The next thing to do; `held`: why the clock is waiting, if it is.
func set_task(text: String, held: String) -> void:
	hold_label.text = held
	hold_label.visible = held != ""
	if text == _task:
		return
	# The same job with a new count just changes; a new job slides in.
	var fresh := text.left(12) != _task.left(12)
	_task = text
	task_label.text = text
	if fresh and text != "":
		task_label.modulate = Color(1.6, 1.5, 0.7, 0.0)
		create_tween().tween_property(task_label, "modulate", Color.WHITE, 0.6)

## A longer message for things that matter (the bugle, payday, a sale).
func announce(message: String, seconds: float = 4.0) -> void:
	toast(message)
	_toast_time = seconds

func set_clock(text: String) -> void:
	minimap.clock = text

## Where the current objective is (Vector3.INF = nowhere): a yellow diamond on the compass
## and the mini map. The words are announced when it changes and kept in the inventory.
func set_objective(at: Vector3) -> void:
	compass.objective = at
	minimap.objective = at

func set_stamina(fraction: float, exhausted: bool) -> void:
	vitals.stamina = fraction
	vitals.winded = exhausted

func set_weapon(weapon_name: String, in_mag: int, spare: int, reloading: bool) -> void:
	if in_mag < 0:
		ammo_label.text = "" if weapon_name.to_lower() == "unarmed" else weapon_name.to_upper()
		return
	ammo_label.text = "%s\n%s" % [weapon_name.to_upper(), "RELOADING" if reloading else "%d  /  %d" % [in_mag, spare]]

## Spread in degrees -> reticle gap in pixels.
func set_spread(degrees: float, aiming: bool) -> void:
	var fov := 52.0 if aiming else 70.0
	var viewport_h := float(get_viewport().get_visible_rect().size.y)
	var px := tan(deg_to_rad(degrees)) / tan(deg_to_rad(fov * 0.5)) * viewport_h * 0.5
	reticle.target_gap = clampf(px, 6.0, 90.0)
	reticle.dot = aiming

func set_health(hp: float, max_hp: float, armor: float, max_armor: float) -> void:
	vitals.hp = hp
	vitals.max_hp = max_hp
	vitals.armor = armor
	vitals.max_armor = max_armor

func damage_flash() -> void:
	_hurt = 1.0

## Knocked out: up again in a few seconds, or on Enter.
func show_death(on: bool) -> void:
	death_label.visible = on
	reticle.visible = not on and not _building

## kind: "hit" (orange), "head" (yellow, bigger), "kill" (red, biggest).
func hitmarker(kind: String = "hit") -> void:
	_hit_time = 0.3 if kind == "kill" else 0.18
	hitmark.modulate.a = 1.0
	var colors := {"hit": Color("ff6a4d"), "head": Color("ffd34d"), "kill": Color("ff2a1a")}
	hitmark.add_theme_color_override("font_color", colors.get(kind, colors.hit))
	hitmark.add_theme_font_size_override("font_size", 36 if kind == "kill" else (30 if kind == "head" else 26))

func damage_from(angle: float) -> void:
	if damage_arrows:
		damage_arrows.add(angle)

func _process(delta: float) -> void:
	vitals.focus = focus_overlay.energy
	vitals.focus_ready = focus_overlay.ready_to_use or focus_overlay.active
	vitals.queue_redraw()
	if _hurt > 0.0:
		_hurt = maxf(_hurt - delta * 2.5, 0.0)
		damage_vignette.color.a = 0.28 * _hurt
	if _hit_time > 0.0:
		_hit_time -= delta
		hitmark.modulate.a = clampf(_hit_time / 0.18, 0.0, 1.0)
	if _toast_time > 0.0:
		_toast_time -= delta
		toast_label.modulate.a = clampf(_toast_time / 0.6, 0.0, 1.0)
