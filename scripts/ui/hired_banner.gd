extends Control
## A specialist has signed with you: their name and stars across the screen, confetti, and a button
## straight to the hiring chart. Shown by the card (card.gd's `screen`).
const Paper = preload("res://scripts/ui/paper.gd")
const Face = preload("res://scripts/town/recruit_portrait.gd")
const BAND := 330.0
const COLORS := ["f7c623", "c9352b", "2f8f6b", "3b7fc4", "fff3d0", "e77f2d"]

var person: Dictionary = {}
var stars := 1
var job := ""
var on_assign := Callable()
var on_close := Callable()
var bits: Array = []             # [position, velocity, size, color, spin, angle]
var age := 0.0
var _opened := Time.get_ticks_msec()

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func setup(who: Dictionary, rating: int, wanted: String, assign: Callable, close: Callable) -> Control:
	person = who
	stars = rating
	job = wanted
	on_assign = assign
	on_close = close
	var face := Face.new()
	face.person = who
	face.clip_contents = true
	face.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	face.offset_left = -480
	face.offset_right = -300
	face.offset_top = -90
	face.offset_bottom = 90
	add_child(face)
	face.visible=not who.get("seed",false)
	_button("Assign to job" if face.visible else "Mark office on map", Paper.BANANA, -150, 260, on_assign)
	_button("Later", Paper.KRAFT, 126, 110, on_close)
	return self

func _button(words: String, tint: Color, left: float, width: float, action: Callable) -> void:
	var b := Button.new()
	b.text = words
	b.add_theme_font_override("font", Paper.typed_bold())
	b.add_theme_font_size_override("font_size", 22)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(state, Paper.INK)
	b.add_theme_stylebox_override("normal", Paper.sheet(tint, Paper.INK, 2, 14))
	b.add_theme_stylebox_override("hover", Paper.sheet(tint.lightened(0.35), Paper.INK, 3, 14))
	b.add_theme_stylebox_override("pressed", Paper.sheet(tint.darkened(0.1), Paper.INK, 3, 14))
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	b.offset_left = left
	b.offset_right = left + width
	b.offset_top = BAND * 0.5 + 26
	b.offset_bottom = BAND * 0.5 + 80
	b.pressed.connect(func(): action.call())
	add_child(b)

func _ready() -> void:
	preload("res://scripts/fx/sfx.gd").play_ui(self, "cash", -4.0)
	for i in 170:
		var side := 1.0 if i % 2 else -1.0
		bits.append([Vector2(0.5 - side * 0.52, 0.72), Vector2(side * randf_range(0.12, 0.95), randf_range(-1.5, -0.65)),
			Vector2(randf_range(7, 13), randf_range(11, 20)), Color(COLORS[i % COLORS.size()]), randf_range(-7, 7), randf() * TAU])

func _process(dt: float) -> void:
	age += dt
	for b in bits:
		b[1].y += 1.05 * dt
		b[1] = Vector2(b[1].x * (1.0 - 0.7 * dt), minf(b[1].y, 0.3))
		b[0] += b[1] * dt
		b[5] += b[4] * dt
		if b[0].y > 1.05:   # and a light rain of it for as long as you look
			b[0] = Vector2(randf(), -0.04)
			b[1] = Vector2(randf_range(-0.04, 0.04), randf_range(0.1, 0.26))
	queue_redraw()

## Enter takes you to the jobs, Escape puts it off.
func key(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo() or Time.get_ticks_msec() - _opened < 600: return event is InputEventKey
	if event is InputEventKey and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_E] or event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A: on_assign.call()
	elif event is InputEventKey and event.physical_keycode == KEY_ESCAPE or event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B: on_close.call()
	return event is InputEventKey or event is InputEventJoypadButton

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.03, 0.6))
	var mid := size.y * 0.5
	var open := 1.0 - pow(1.0 - minf(age / 0.35, 1.0), 3.0)
	var half := BAND * 0.5 * open
	draw_rect(Rect2(0, mid - half, size.x, half * 2.0), Paper.LABEL_GREEN)
	for side in [-1.0, 1.0]:
		draw_rect(Rect2(0, mid + side * half - 5.0, size.x, 10), Paper.BANANA)
		draw_rect(Rect2(0, mid + side * (half - 14.0) - 2.0, size.x, 4), Paper.LABEL_RED)
	if open > 0.9:
		var left := size.x * 0.5 - 262.0
		draw_rect(Rect2(size.x * 0.5 - 486, mid - 96, 192, 192), Paper.BANANA)
		draw_string(Paper.typed_bold(), Vector2(left, mid - 74), "NEW VARIETY" if person.get("seed",false) else "NEW SPECIALIST", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Paper.FORM)
		var wide: float = Paper.stencil().get_string_size(String(person.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 76).x
		draw_string(Paper.stencil(), Vector2(left, mid + 6), String(person.name), HORIZONTAL_ALIGNMENT_LEFT, -1, int(76.0 * minf(1.0, 720.0 / wide)), Paper.BANANA)
		if person.get("seed",false):
			var center=Vector2(left-128,mid-18)
			for i in 3:
				var origin=center+Vector2(-14+i*12,i*14)
				draw_arc(origin,62,-.2,2.55,32,Paper.INK,21,true)
				draw_arc(origin,62,-.14,2.49,32,Paper.FORM,15,true)
			draw_string(Paper.typed_bold(),Vector2(left,mid+58),"Press E at the office desk to collect your free seeds.",HORIZONTAL_ALIGNMENT_LEFT,-1,21,Paper.FORM)
		elif person.has("final_scores"):
			var pts=person.final_scores
			draw_string(Paper.typed(),Vector2(left+300,mid+58),"You %.1f  •  IF %.1f  •  ED %.1f  •  PP %.1f"%pts,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Paper.FORM)
		for i in (0 if person.get("seed",false) else 5):
			var pop := clampf((age - 0.45 - i * 0.14) / 0.18, 0.0, 1.0)
			var lit := i < stars
			_star(Vector2(left + 26 + i * 58, mid + 50), 25.0 * (1.0 + 0.5 * (1.0 - pop)) if lit else 22.0, Paper.BANANA if lit and pop > 0.0 else Color(0, 0, 0, 0.28))
		draw_string(Paper.typed(), Vector2(left, mid + 118), "Plant on an open mound. Replant the harvest or buy crates from Hale." if person.get("seed",false) else "%s   •   wants to work as a %s" % [person.role, job.to_lower()], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Paper.FORM)
	for b in bits:
		draw_set_transform(b[0] * size, b[5], Vector2(1.0, 0.35 + 0.65 * absf(cos(b[5] * 1.7))))
		draw_rect(Rect2(-b[2] * 0.5, b[2]), b[3])
	draw_set_transform(Vector2.ZERO)

func _star(at: Vector2, r: float, ink: Color) -> void:
	var points := PackedVector2Array()
	for i in 10: points.append(at + Vector2.UP.rotated(i * TAU / 10.0) * (r if i % 2 == 0 else r * 0.44))
	draw_colored_polygon(points, ink)
