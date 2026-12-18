extends Control
## Bottom-middle bars: armor (if you wear any), health with its number, focus, and a thin
## stamina line that only shows while you're short of breath.

const P := preload("res://scripts/ui/palette.gd")
const WIDTH := 360.0
const HEALTH := Color("5fd068")
const LOW := Color("f0503f")
const ARMOR := Color("5aaef0")
const GOLD := Color("ffc94a")
const LEFT := 24.0             # room for the icons

var hp := 100.0
var max_hp := 100.0
var armor := 0.0
var max_armor := 0.0
var stamina := 1.0
var winded := false
var focus := 1.0
var focus_ready := true

func _ready() -> void:
	custom_minimum_size = Vector2(LEFT + WIDTH, 58)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _bar(y: float, height: float, fraction: float, color: Color) -> void:
	var r := Rect2(LEFT, y, WIDTH, height)
	draw_rect(r.grow(2), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(r.position, Vector2(WIDTH * clampf(fraction, 0.0, 1.0), height)), color)

func _number(y: float, value: float, most: float) -> void:
	var font := get_theme_default_font()
	var text := "%d" % ceili(value)
	var at := Vector2(LEFT + 8, y)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0, 0, 0, 0.7))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	var x := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string_outline(font, at + Vector2(x + 5, 0), "| %d" % ceili(most), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.5))
	draw_string(font, at + Vector2(x + 5, 0), "| %d" % ceili(most), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.7))

func _draw() -> void:
	if stamina < 0.999 or winded:
		draw_rect(Rect2(LEFT, 1, WIDTH * clampf(stamina, 0.0, 1.0), 3), Color("ffb08a") if winded else Color("e7f3a7"))
	if max_armor > 0.0:
		_bar(9, 11, armor / max_armor, ARMOR)
		_number(19, armor, max_armor)
		var s := Vector2(9, 14)
		draw_colored_polygon(PackedVector2Array([s + Vector2(-6, -6), s + Vector2(6, -6), s + Vector2(6, 1), s + Vector2(0, 7), s + Vector2(-6, 1)]), ARMOR)
	var fraction := hp / maxf(max_hp, 1.0)
	_bar(25, 16, fraction, LOW if fraction < 0.3 else HEALTH)
	_number(38, hp, max_hp)
	for r in [Rect2(2, 31, 14, 4), Rect2(7, 26, 4, 14)]:
		draw_rect(r.grow(1.5), Color(0, 0, 0, 0.6))
	for r in [Rect2(2, 31, 14, 4), Rect2(7, 26, 4, 14)]:
		draw_rect(r, Color.WHITE)
	var gold := GOLD if focus_ready else Color(GOLD, 0.4)
	_bar(47, 7, focus, gold)
	# Focus: an eye.
	var eye := Vector2(9, 50.5)
	draw_colored_polygon(PackedVector2Array([eye + Vector2(-9, 0), eye + Vector2(-4, -4.5), eye + Vector2(4, -4.5), eye + Vector2(9, 0), eye + Vector2(4, 4.5), eye + Vector2(-4, 4.5)]), gold)
	draw_circle(eye, 2.6, Color(0.1, 0.08, 0.02))
