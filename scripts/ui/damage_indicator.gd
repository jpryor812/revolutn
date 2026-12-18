extends Control
## Red arcs around the crosshair pointing toward whoever just shot you.
## Angle 0 = in front of you (top of the ring), positive = to your right.

const RADIUS := 120.0
const WIDTH := 10.0
const SPAN := deg_to_rad(34.0)
const LIFE := 1.6

var _marks: Array = []   # [angle, time_left]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func add(angle: float) -> void:
	# Another hit from about the same direction refreshes that mark.
	for m in _marks:
		if absf(angle_difference(m[0], angle)) < 0.35:
			m[0] = angle
			m[1] = LIFE
			queue_redraw()
			return
	_marks.append([angle, LIFE])
	if _marks.size() > 6:
		_marks.pop_front()
	queue_redraw()

func _process(delta: float) -> void:
	if _marks.is_empty():
		return
	for m in _marks:
		m[1] -= delta
	_marks = _marks.filter(func(m): return m[1] > 0.0)
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	for m in _marks:
		var a: float = m[0] - PI / 2.0   # screen up is -90°
		var alpha := clampf(m[1] / 0.6, 0.0, 1.0) * 0.85
		draw_arc(c, RADIUS, a - SPAN / 2.0, a + SPAN / 2.0, 24, Color(0.9, 0.12, 0.08, alpha), WIDTH, true)
		# A small arrowhead on the outside of the arc.
		var tip := c + Vector2(cos(a), sin(a)) * (RADIUS + 16.0)
		var l := c + Vector2(cos(a - 0.07), sin(a - 0.07)) * (RADIUS + 5.0)
		var r := c + Vector2(cos(a + 0.07), sin(a + 0.07)) * (RADIUS + 5.0)
		draw_colored_polygon(PackedVector2Array([tip, l, r]), Color(0.9, 0.12, 0.08, alpha))
