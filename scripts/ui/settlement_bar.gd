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
	const Print=preload("res://scripts/ui/engraving.gd")
	func _draw() -> void:
		if Print.SYMBOLS.has(kind):
			Print.mark(self,Print.SYMBOLS[kind],Rect2(Vector2.ZERO,Vector2(20,20)),color)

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
