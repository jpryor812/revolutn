extends Control
## Army orders: a page torn off a lined pad, written in pen. Shown by the card (card.gd's `screen`).
const Paper = preload("res://scripts/ui/paper.gd")
const INK := Color("1c2b66")
const RULE := Color("8fb3cf")
const MARGIN := Color("d4777a")
const PAGE := Vector2(720, 560)
const LINE := 44.0               # between the rules
const TOP := 92.0                # the first rule
const LEFT := 104.0
const TILT := -0.022

var lines: Array = []            # what's written: [words, indent, size]
var note := ""                   # printed under the page: what it means for you
var on_close := Callable()
var _opened := Time.get_ticks_msec()

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func setup(body: Array, signature: String, under: String, close: Callable) -> Control:
	note = under
	on_close = close
	for part in body: _wrap(String(part))
	lines.append([signature, 250.0, 40])
	var b := Button.new()
	b.text = "Get ready"
	b.add_theme_font_override("font", Paper.typed_bold())
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", Paper.INK)
	b.add_theme_color_override("font_hover_color", Paper.INK)
	b.add_theme_stylebox_override("normal", Paper.sheet(Paper.KRAFT, Paper.INK, 1, 14))
	b.add_theme_stylebox_override("hover", Paper.sheet(Paper.BANANA, Paper.INK, 2, 14))
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(170, 44)
	b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	b.offset_left = -85
	b.offset_right = 85
	b.offset_top = -70
	b.offset_bottom = -26
	b.pressed.connect(func(): on_close.call())
	add_child(b)
	return self

func _wrap(words: String) -> void:
	var font := Paper.pencil()
	var row := ""
	for word in words.split(" "):
		var longer := word if row == "" else row + " " + word
		if font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x > PAGE.x - LEFT - 44.0:
			lines.append([row, 0.0, 32])
			row = word
		else: row = longer
	lines.append([row, 0.0, 32])

## Any of the usual keys puts the letter away.
func key(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo() or Time.get_ticks_msec() - _opened < 250: return event is InputEventKey
	if event is InputEventKey and event.physical_keycode in [KEY_E, KEY_ESCAPE, KEY_ENTER, KEY_SPACE, KEY_1] or event is InputEventJoypadButton:
		on_close.call()
		return true
	return event is InputEventKey

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.03, 0.62))
	var fit := minf(1.0, minf((size.x - 40.0) / PAGE.x, (size.y - 190.0) / PAGE.y))
	var origin := Vector2(size.x * 0.5, (size.y - 110.0) * 0.5)
	draw_set_transform(origin, TILT, Vector2.ONE * fit)
	var at := -PAGE * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(lines[0][0]) + String(lines[-2][0]))
	# The page, torn along the top, with its shadow.
	var edge := PackedVector2Array()
	for i in 37: edge.append(at + Vector2(PAGE.x * i / 36.0, rng.randf_range(0, 7) if i % 2 else 0.0))
	edge.append(at + PAGE)
	edge.append(at + Vector2(0, PAGE.y))
	var under := PackedVector2Array()
	for p in edge: under.append(p + Vector2(9, 12))
	draw_colored_polygon(under, Color(0, 0, 0, 0.38))
	draw_colored_polygon(edge, Color("f6f0dc"))
	# Pale blue rules, the red margin and the punched holes.
	var y := TOP
	while y < PAGE.y - 14.0:
		draw_line(at + Vector2(0, y), at + Vector2(PAGE.x, y), RULE, 1.4, true)
		y += LINE
	for x in [LEFT - 20.0, LEFT - 16.0]: draw_line(at + Vector2(x, 8), at + Vector2(x, PAGE.y), MARGIN, 1.2, true)
	for k in 3: draw_circle(at + Vector2(38, 92 + k * 186), 10, Color("4b4036"))
	# Folded twice to fit a breast pocket.
	for f in [0.34, 0.68]:
		draw_line(at + Vector2(0, PAGE.y * f), at + Vector2(PAGE.x, PAGE.y * f + 2), Color(0.45, 0.38, 0.25, 0.22), 3.0, true)
		draw_line(at + Vector2(0, PAGE.y * f + 3), at + Vector2(PAGE.x, PAGE.y * f + 5), Color(1, 1, 1, 0.5), 2.0, true)
	# Pen on paper: every word sits a little differently on its line.
	var font := Paper.pencil()
	for i in lines.size():
		var row: Array = lines[i]
		var x: float = LEFT + float(row[1]) + rng.randf_range(0, 5)
		var base: float = TOP + LINE * i - 5.0
		for word in String(row[0]).split(" ", false):
			var spot := at + Vector2(x, base + rng.randf_range(-2.0, 1.5))
			draw_string(font, spot, word, HORIZONTAL_ALIGNMENT_LEFT, -1, int(row[2]), Color(INK, rng.randf_range(0.86, 1.0)))
			x += font.get_string_size(word + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, int(row[2])).x + rng.randf_range(-1.0, 2.0)
	# The flourish under the signature, and a blot where the pen rested.
	var sign_y := TOP + LINE * (lines.size() - 1) + 12.0
	var stroke := PackedVector2Array()
	for i in 25:
		var f := i / 24.0
		stroke.append(at + Vector2(LEFT + 246.0 + 300.0 * f, sign_y + sin(f * 9.0) * 7.0 * (1.0 - f) - 10.0 * f))
	draw_polyline(stroke, Color(INK, 0.9), 2.4, true)
	draw_circle(at + Vector2(LEFT + 552, sign_y - 8), 3.6, INK)
	draw_circle(at + Vector2(LEFT + 560, sign_y - 2), 1.6, INK)
	draw_set_transform(Vector2.ZERO)
	draw_string(Paper.typed_bold(), Vector2(0, size.y - 88), note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color("ffe9b0"))
