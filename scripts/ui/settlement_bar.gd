extends PanelContainer
## The settlement's numbers in one strip along the top of the build menu. Red means short.
## They update as you build, and the piece you've picked shows what it would add.

const P := preload("res://scripts/ui/palette.gd")

class Icon extends Control:
	var kind := ""
	var color := Color.WHITE
	func _ready() -> void:
		texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(20, 20)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _shape(points: Array) -> void:
		draw_colored_polygon(PackedVector2Array(points), color)
	const Print=preload("res://scripts/ui/engraving.gd")
	func _draw() -> void:
		if Print.SYMBOLS.has(kind):
			Print.mark(self,Print.SYMBOLS[kind],Rect2(Vector2.ZERO,Vector2(20,20)),color)
			return
		match kind:
			"Water":
				_shape([Vector2(10,1),Vector2(4,12),Vector2(16,12)])
				draw_circle(Vector2(10,12),6,color)
			"Happiness":
				draw_arc(Vector2(10,10),9,0,TAU,24,color,2.)
				for x in [7,13]: draw_circle(Vector2(x,7),1.3,color)
				draw_arc(Vector2(10,10),5,.2,PI-.2,14,color,1.7)
			"Crew":
				draw_circle(Vector2(10, 5.5), 4, color)
				_shape([Vector2(3, 19), Vector2(4, 13), Vector2(8, 11), Vector2(12, 11), Vector2(16, 13), Vector2(17, 19)])
			"Money":
				draw_arc(Vector2(10, 10), 7.5, 0, TAU, 24, color, 2.2)
				draw_line(Vector2(10, 4.5), Vector2(10, 15.5), color, 2.4)
			"Plants":
				draw_line(Vector2(10, 19), Vector2(10, 9), color, 2.6)
				for side in [-1.0, 1.0]:
					_shape([Vector2(10, 10), Vector2(10 + side * 4, 3), Vector2(10 + side * 9, 5), Vector2(10 + side * 8, 9)])
			"Crates":
				for y in [4, 9, 14]:
					draw_rect(Rect2(2, y, 16, 3.6), color)
			"Defense":
				_shape([Vector2(3, 3), Vector2(10, 1), Vector2(17, 3), Vector2(16, 12), Vector2(10, 19), Vector2(4, 12)])
			"Shelter":
				_shape([Vector2(1, 10), Vector2(10, 2), Vector2(19, 10)])
				draw_rect(Rect2(4, 10, 12, 8), color)

var row: HBoxContainer
var _shown := ""
var _values := {}

func _ready() -> void:
	add_theme_stylebox_override("panel", P.box(Color(0.03, 0.16, 0.07, 0.72), P.DIM, 1, 6))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

## stats: from scripts/core/settlement_stats.gd. def: the piece picked in the build menu.
func show_stats(stats: Array, def: Dictionary) -> void:
	var adds := {"Defense": int(def.get("defense", 0)) + (preload("res://scripts/ui/settlement_board.gd").extra if int(def.get("defense", 0)) > 0 else 0)}
	var now := str(stats, adds)
	if now == _shown:
		return
	_shown = now
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	for s in stats:
		_item(s, int(adds.get(s.name, 0)))

func _item(s: Dictionary, add: int) -> void:
	var value := int(s.value)
	var need := int(s.need)
	var color := Color("ffd84a") if value < need else P.GREEN   # yellow when short
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 9)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 7)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(item)
	var icon := Icon.new()
	icon.kind = {"Citizens": "Crew", "Food": "Plants", "Beds": "Shelter"}.get(s.name, s.name)
	icon.color = color
	item.add_child(icon)
	item.add_child(P.label(String(s.name).to_upper(), 14, color))
	var number := P.label(str(value), 19, color)
	item.add_child(number)
	if need > 0:
		item.add_child(P.label("/ %d" % need, 15, Color(color, 0.75)))
	if add > 0:
		item.add_child(P.label("+%d" % add, 16, P.BRIGHT))
	row.add_child(margin)
	# A number that just changed flashes white.
	if _values.has(s.name) and _values[s.name] != value:
		item.modulate = Color(2.2, 2.2, 2.2)
		item.create_tween().tween_property(item, "modulate", Color.WHITE, 0.7)
	_values[s.name] = value
