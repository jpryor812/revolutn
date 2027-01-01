extends CanvasLayer
## A card on the screen: people talking, the crew's jobs, the workbench, the cart, the
## ledger. Time stops while it's open. Give open() a function that returns what to show;
## it's asked again after every choice, so prices and jobs stay right. It returns
## {title, who, text, items, close, footer}, or {} to close the card.
##
## An item is one of:
##   {text, note, do, off}             a choice. `off`: why not, shown instead of the note.
##   {row, note, tag, buttons: [{text, do, on, off}]}   a line with small buttons (the jobs).
##   {line, value, color}              a line of the ledger.
##   {say}                             a paragraph.   {rule: true} a divider.
##
## {screen: Control, keys: Callable(event) -> bool} shows that control instead of the paper, and
## offers it every key first. The card still looks after pausing, the mouse and closing.
##
## Keys 1-9 pick a choice, arrows or D-pad move, Enter or Cross press, E, Esc or Circle close.

const Pad = preload("res://scripts/core/gamepad.gd")
const Paper = preload("res://scripts/ui/paper.gd")
const INK := Color("3a2417")
const SOFT := Color("7a5a3c")
const PAPER := Color("fbf0d2")
const EDGE := Color("c9862b")
const LEAF := Color("2f7d4f")
const SUN := Color("ffd84a")
const RED := Color("b23a2a")

var player: Node
var pause_on_close := Callable()
var is_open := false
var spec := {}
var _provider := Callable()
var _after := Callable()
var _root: Control
var _frame: PanelContainer
var _box: VBoxContainer
var _scroll: ScrollContainer
var _shade: Control
var _centre: Control
var _screen: Control              # a whole screen shown in place of the paper card (the workbench)
var _choices: Array = []          # buttons the number keys press
var _opened_ms := 0
var _tip: PanelContainer
var _tip_text: Label

func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.08, 0.05, 0.02, 0.42)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	_shade = shade
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	_centre = centre
	_frame = PanelContainer.new()
	centre.add_child(_frame)
	_frame.resized.connect(func(): _frame.pivot_offset = _frame.size * 0.5)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_frame.add_child(_scroll)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 7)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_box)
	_tip = PanelContainer.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.top_level = true
	var note := Paper.sheet(Color("fbf3c4"), Color(0, 0, 0, 0), 0, 14)
	note.shadow_color = Color(0, 0, 0, 0.35)
	note.shadow_offset = Vector2(5, 6)
	note.shadow_size = 1
	_tip.add_theme_stylebox_override("panel", note)
	_tip_text = Paper.label("", 19, Paper.PENCIL, Paper.pencil(), true)
	_tip_text.custom_minimum_size.x = 260
	_tip.add_child(_tip_text)
	_tip.rotation_degrees = 1.2
	_tip.hide()
	_root.add_child(_tip)
	_root.hide()

## Paper colour for this card: "ledger" (default), "form" (the cable office) or "kraft".
func _paper() -> Color:
	match String(spec.get("paper", "ledger")):
		"newsprint": return Color("f6f6f4")
		"form": return Paper.FORM
		"kraft": return Paper.KRAFT
	return Paper.LEDGER

func _dress_frame() -> void:
	var style := Paper.sheet(_paper(), Paper.INK, 2, 30)
	style.content_margin_top = 0
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_bottom = 20
	style.shadow_color = Color(0.05, 0.02, 0.0, 0.5)
	style.shadow_offset = Vector2(9, 11)
	style.shadow_size = 1
	_frame.add_theme_stylebox_override("panel", style)
	_frame.rotation_degrees = float(spec.get("tilt", -0.4))

static func _flat(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var s := Paper.sheet(bg, border, width, 14, mini(radius, 3))
	return s

static func _label(text: String, size: int, color: Color, wrap := false) -> Label:
	return Paper.label(text, size, color, Paper.typed(), wrap)

## Shows a pencilled note beside the card while the mouse is over `c`.
func _hint(c: Control, text: String) -> void:
	if text == "":
		return
	c.mouse_entered.connect(func():
		_tip_text.text = text
		_tip.reset_size()
		var r := c.get_global_rect()
		var at := Vector2(_frame.get_global_rect().end.x + 18.0, r.position.y - 6.0)
		if at.x + 300.0 > _root.size.x:
			at.x = _frame.get_global_rect().position.x - 318.0
		_tip.global_position = Vector2(maxf(8.0, at.x), clampf(at.y, 8.0, _root.size.y - 160.0))
		_tip.show())
	c.mouse_exited.connect(func(): _tip.hide())

## `after` runs once the card is closed, however that happened.
func open(provider: Callable, after := Callable()) -> void:
	_provider = provider
	_after = after
	if not is_open:
		is_open = true
		_opened_ms = Time.get_ticks_msec()
		_root.show()
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_swap_screen(null)
	_root.hide()
	_provider = Callable()
	get_tree().paused = pause_on_close.is_valid() and pause_on_close.call()
	if player and player.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var then := _after
	_after = Callable()
	if then.is_valid():
		then.call()

func refresh() -> void:
	if not is_open:
		return
	var kept := _provider
	var previous=spec.get("who","")
	spec = _provider.call()
	if previous!=spec.get("who",""): _scroll.scroll_vertical=0
	if not is_open or _provider != kept:
		return
	if spec.is_empty():
		close()
		return
	_show()

## Picks choice `i` (0 = the first), as a click would. False if it can't be picked.
func pick(i: int) -> bool:
	if not is_open or i < 0 or i >= _choices.size() or _choices[i].disabled:
		return false
	_choices[i].pressed.emit()
	return true

## Picks the first choice or row button whose words contain `words` (tests use it).
func choose(words: String) -> bool:
	for b: Button in _root.find_children("*", "Button", true, false):
		if not b.disabled and words.to_lower() in String(b.get_meta("words", b.text)).to_lower():
			b.pressed.emit()
			return true
	return false

func _act(action) -> void:
	if action is Callable and action.is_valid():
		action.call()
	refresh()

func _swap_screen(to: Control) -> void:
	if _screen != to and is_instance_valid(_screen):
		_root.remove_child(_screen)
		if _screen.get_meta("dispose_after_close",false): _screen.queue_free()
	_shade.visible = to == null
	_centre.visible = to == null
	if to and to != _screen: _root.add_child(to)
	_screen = to

func _show() -> void:
	_swap_screen(spec.get("screen"))
	if _screen:
		_choices.clear()
		_tip.hide()
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_choices.clear()
	_tip.hide()
	_dress_frame()
	var width: float = spec.get("width", 640.0)
	_box.custom_minimum_size.x = width + 60.0
	if not spec.get("plain",false): _box.add_child(_band())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 30)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_child(body)
	_box.add_child(pad)
	var outer := _box
	_box = body
	if spec.get("text", "") != "":
		_box.add_child(_label(String(spec.text), 19, INK, true))
	_gap(4)
	for item in spec.get("items", []):
		var before := _box.get_child_count()
		if item.has("custom"):
			var made = item.custom.call(_act)
			if made is Control:
				_box.add_child(made)
		elif item.has("buttons"):
			_row(item)
		elif item.has("line"):
			_line(item)
		elif item.has("say"):
			_box.add_child(Paper.label(String(item.say), int(item.get("size", 18)), item.get("color", SOFT), Paper.pencil() if item.get("pencil", false) else Paper.typed(), true))
		elif item.has("rule"):
			_box.add_child(_double_rule())
		else:
			_choice(item)
		if item.get("tip", "") != "" and _box.get_child_count() > before:
			_hint(_box.get_child(_box.get_child_count() - 1), String(item.tip))
	if spec.get("close", "") != "":
		_choice({"text": spec.close, "do": close, "quiet": true})
	if spec.get("footer", "") != "":
		_gap(2)
		var f := Paper.label(String(spec.footer), 17, Paper.PENCIL, Paper.pencil(), true)
		f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_box.add_child(f)
	_box = outer
	_fit.call_deferred()
	if not _choices.is_empty() and player and player.get("last_input") == "pad":
		_choices[0].grab_focus.call_deferred()

## The crate-label band across the top: green field, banana stencil, a red stripe, a form number.
func _band() -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var band := PanelContainer.new()
	var green := Paper.sheet(Color(spec.get("band", Paper.LABEL_GREEN)), Color.TRANSPARENT, 0, 26)
	green.content_margin_top = 14
	green.content_margin_bottom = 12
	band.add_theme_stylebox_override("panel", green)
	wrap.add_child(band)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	band.add_child(head)
	var seal := PanelContainer.new()
	var disc := Paper.sheet(Paper.BANANA, Paper.FORM, 2, 0, 22)
	disc.content_margin_left = 9
	disc.content_margin_right = 9
	disc.content_margin_top = 3
	disc.content_margin_bottom = 3
	seal.add_theme_stylebox_override("panel", disc)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.add_child(Paper.label(String(spec.get("seal", "B&C")), 15, Paper.LABEL_GREEN, Paper.stencil()))
	head.add_child(seal)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(words)
	var title := Paper.label(String(spec.get("title", "")).to_upper(), 30, Paper.BANANA, Paper.stencil())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(title)
	if spec.get("who", "") != "":
		words.add_child(Paper.label(String(spec.who), 15, Paper.FORM, Paper.typed()))
	if spec.get("corner", "") != "":
		var money := Paper.label(String(spec.corner), 30, Paper.FORM, Paper.money())
		money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(money)
	var stripe := ColorRect.new()
	stripe.color = Paper.LABEL_RED
	stripe.custom_minimum_size.y = 6
	wrap.add_child(stripe)
	if spec.get("plain", false): return wrap
	var form := HBoxContainer.new()
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 30)
	m.add_theme_constant_override("margin_right", 30)
	m.add_theme_constant_override("margin_top", 3)
	m.add_child(form)
	wrap.add_child(m)
	var left := Paper.label("COMPAÑÍA BANANERA DE PLATANERA", 11, Color(Paper.INK, 0.55), Paper.plate())
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(left)
	form.add_child(Paper.label(String(spec.get("form", "FORM %d-%s" % [String(spec.get("title", "")).length() % 9 + 1, "BCDEFGH"[String(spec.get("title", "x")).length() % 7]])), 11, Color(Paper.INK, 0.55), Paper.plate()))
	return wrap

func _double_rule() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	for h in [2, 1]:
		var r := ColorRect.new()
		r.color = Color(Paper.LABEL_RED, 0.75)
		r.custom_minimum_size.y = h
		v.add_child(r)
	return v

func _fit() -> void:
	var room: float = _root.size.y * 0.92
	_scroll.custom_minimum_size = Vector2(_box.get_combined_minimum_size().x, minf(_box.get_combined_minimum_size().y, room))
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if _box.get_combined_minimum_size().y > room else ScrollContainer.SCROLL_MODE_DISABLED

func _gap(h: float) -> void:
	var g := Control.new()
	g.custom_minimum_size.y = h
	_box.add_child(g)

func _style(b: Button, lit: bool, quiet := false) -> void:
	var page := _paper()
	var base := Paper.LABEL_RED if lit else (page.darkened(0.045) if not quiet else Color(page, 0.0))
	var normal := Paper.sheet(base, Paper.INK if not quiet else Color(Paper.INK, 0.35), 0 if quiet else 1, 14)
	normal.border_width_left = 0 if quiet else 5
	normal.border_color = Paper.LABEL_RED.darkened(0.25) if lit else (Color(Paper.INK, 0.7) if not quiet else Color(Paper.INK, 0.3))
	if quiet:
		normal.border_width_top = 1
		normal.border_width_bottom = 1
	b.add_theme_stylebox_override("normal", normal)
	var hover := Paper.sheet(Paper.BANANA.lightened(0.35), Paper.LABEL_RED, 1, 14)
	hover.border_width_left = 9
	b.add_theme_stylebox_override("hover", hover)
	var pressed := Paper.sheet(Paper.BANANA, Paper.LABEL_RED.darkened(0.2), 2, 14)
	pressed.border_width_left = 9
	b.add_theme_stylebox_override("pressed", pressed)
	var off := Paper.sheet(Color(page.darkened(0.02), 0.6), Color(Paper.INK, 0.18), 1, 14)
	off.border_width_left = 5
	b.add_theme_stylebox_override("disabled", off)
	var focus := Paper.sheet(Color(1, 1, 1, 0.0), Paper.NAVY, 2, 14)
	focus.border_width_left = 9
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_font_override("font", Paper.stencil())
	for state in ["font_color", "font_focus_color"]:
		b.add_theme_color_override(state, Paper.FORM if lit else INK)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, INK)
	b.add_theme_color_override("font_disabled_color", Color(SOFT, 0.65))

## The rubber-stamp number beside a choice.
func _stamp_number(n: int, faded: float) -> Control:
	var p := PanelContainer.new()
	var ring := Paper.sheet(Color(0, 0, 0, 0), Color(Paper.LABEL_RED, 0.8 * faded), 2, 0, 16)
	ring.content_margin_left = 8
	ring.content_margin_right = 8
	ring.content_margin_top = 1
	ring.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", ring)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(Paper.label(str(n), 15, Color(Paper.LABEL_RED, faded), Paper.stencil()))
	p.rotation_degrees = -8.0
	return p

func _choice(item: Dictionary) -> void:
	var b := Button.new()
	var off := String(item.get("off", ""))
	b.disabled = off != ""
	b.set_meta("words", item.text)
	if spec.get("paper")=="newsprint":
		b.text=String(item.text).to_upper()
		b.custom_minimum_size.y=36
		b.add_theme_font_override("font",Paper.plate())
		b.add_theme_font_size_override("font_size",16)
		for state in ["normal","hover","pressed","focus"]:
			var light=state=="normal"
			b.add_theme_stylebox_override(state,Paper.sheet(_paper() if light else Color.BLACK,Color.BLACK,1,3))
			b.add_theme_color_override("font_color" if light else "font_"+state+"_color",Color.BLACK if light else Color.WHITE)
		_choices.append(b)
		b.pressed.connect(_act.bind(item.get("do")))
		_box.add_child(b)
		return
	_style(b, false, item.get("quiet", false))
	_choices.append(b)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 14
	line.offset_right = -14
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(line)
	var faded := 0.55 if b.disabled else 1.0
	if _choices.size() <= 9:
		line.add_child(_stamp_number(_choices.size(), faded))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	words.add_child(Paper.label(String(item.text), 19, Color(INK, faded), Paper.typed_bold()))
	var note := off if off != "" else String(item.get("note", ""))
	if note != "":
		var n := Paper.label(note, 17 if off != "" else 15, Color(Paper.LABEL_RED if off != "" else SOFT, 0.95), Paper.pencil() if off != "" else Paper.typed(), true)
		n.custom_minimum_size.x = float(spec.get("width", 640.0)) - 90.0
		words.add_child(n)
	b.custom_minimum_size.y = maxf(44.0, words.get_combined_minimum_size().y + 16.0) if note != "" else 42.0
	b.pressed.connect(_act.bind(item.get("do")))
	_box.add_child(b)
	if note != "":   # wrapped notes only know their height once they have a width
		_size_choice.call_deferred(weakref(b), weakref(words))

func _size_choice(button: WeakRef, content: WeakRef) -> void:
	var b: Button = button.get_ref()
	var words: Control = content.get_ref()
	if b and words:
		b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, words.get_combined_minimum_size().y + 16.)
		_fit()

func _row(item: Dictionary) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	_box.add_child(line)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	words.add_child(top)
	top.add_child(Paper.label(String(item.row), 19, INK, Paper.typed_bold()))
	if item.get("tag", "") != "":
		top.add_child(Paper.label(String(item.tag).to_upper(), 13, Paper.LABEL_RED, Paper.stencil()))
	if item.get("note", "") != "":
		words.add_child(Paper.label(String(item.note), 14, SOFT, Paper.typed(), true))
	for spot in item.buttons:
		var b := Button.new()
		b.text = String(spot.text)
		b.set_meta("words", "%s: %s" % [item.row, spot.text])
		b.disabled = bool(spot.get("off", false))
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(float(spot.get("width", 84.0)), 40)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style(b, bool(spot.get("on", false)))
		_tag(b, bool(spot.get("on", false)))
		b.pressed.connect(_act.bind(spot.get("do")))
		_hint(b, String(spot.get("tip", "")))
		line.add_child(b)

func _tag(b: Button, on: bool) -> void:
	preload("res://scripts/ui/journal_controls.gd").setup(b,true,on)

## A ledger line: words, a row of dots, the figure in banknote type.
func _line(item: Dictionary) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	_box.add_child(line)
	var size := int(item.get("size", 19))
	var color: Color = item.get("color", INK)
	line.add_child(Paper.label(String(item.line), size, color))
	var dots := Paper.label(" . ".repeat(80), size - 4, Color(Paper.RULE.darkened(0.2), 0.9))
	dots.clip_text = true
	dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots.custom_minimum_size.x = 20
	line.add_child(dots)
	line.add_child(Paper.label(String(item.value), size + 2, color, Paper.money()))

func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if spec.get("map_toggle",false) and event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode in [KEY_M,KEY_ESCAPE] or event.keycode in [KEY_M,KEY_ESCAPE]):
		get_viewport().set_input_as_handled()
		close()
		return
	if spec.has("keys") and spec.keys.call(event):
		get_viewport().set_input_as_handled()
		return
	# Pages with tabs (the K menu) flip with left/right or the shoulder buttons.
	if spec.has("flip") and event.is_pressed() and not event.is_echo():
		var d := 0
		if event is InputEventKey and event.physical_keycode in [KEY_LEFT, KEY_RIGHT]:
			d = -1 if event.physical_keycode == KEY_LEFT else 1
		elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			d = -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
		if d != 0:
			get_viewport().set_input_as_handled()
			var turn: Callable = spec.flip
			turn.call(d)
			refresh()
			return
	if event is InputEventKey:
		if event.physical_keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_SPACE, KEY_TAB]:
			if event.pressed and _root.get_viewport().gui_get_focus_owner() == null and not _choices.is_empty():
				_choices[0].grab_focus()
				get_viewport().set_input_as_handled()
			return
		get_viewport().set_input_as_handled()
		if not event.pressed or event.echo: return
		if spec.has("shortcut") and event.physical_keycode==spec.shortcut:
			var action:Callable=spec.shortcut_action
			close()
			action.call()
			return
		if Time.get_ticks_msec() - _opened_ms < 150: return
		var n: int = event.physical_keycode - KEY_1
		if n >= 0 and n < 9:
			pick(n)
		elif event.physical_keycode in [KEY_ESCAPE, KEY_E] and spec.get("close", "") != "":
			close()
	elif event is InputEventJoypadButton:
		if event.button_index in [Pad.CIRCLE, Pad.TRIANGLE]:
			get_viewport().set_input_as_handled()
			if event.pressed and spec.get("close", "") != "" and Time.get_ticks_msec() - _opened_ms > 150:
				close()
		elif event.button_index in [Pad.SQUARE, JOY_BUTTON_START, JOY_BUTTON_BACK]:
			get_viewport().set_input_as_handled()
