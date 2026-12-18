extends HBoxContainer
## Quick selector, bottom right: your three favorite guns with their rounds.
## The one in your hands is lifted and outlined. 0 = next, 9 = back.

const P = preload("res://scripts/ui/palette.gd")
const Content = preload("res://scripts/core/content.gd")
const TILE := Vector2(92, 68)

var icons: Node
var _shown := ""
var tiles: Array = []

func _ready() -> void:
	add_theme_constant_override("separation", 5)
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## favorites: three gun ids ("" = empty). rounds: id -> bullets left for it.
func show_guns(favorites: Array, in_hand: String, rounds: Callable) -> void:
	var counts: Array = favorites.map(func(id): return int(rounds.call(id)) if id != "" else 0)
	var now := str(favorites, in_hand, counts)
	if now == _shown:
		return
	_shown = now
	for child in get_children():
		remove_child(child)
		child.queue_free()
	tiles.clear()
	_key("9 ‹")
	for i in favorites.size():
		_tile(i, String(favorites[i]), favorites[i] != "" and favorites[i] == in_hand, counts[i])
	_key("› 0")

func _key(text: String) -> void:
	var l := P.label(text, 15, P.DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(l)

func _tile(i: int, id: String, held: bool, rounds: int) -> void:
	# The margin under the held gun's tile is what lifts it above the others.
	var lift := MarginContainer.new()
	lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lift.add_theme_constant_override("margin_top", 0 if held else 10)
	lift.add_theme_constant_override("margin_bottom", 10 if held else 0)
	add_child(lift)
	var panel := Panel.new()
	panel.custom_minimum_size = TILE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", P.box(Color(0.08, 0.3, 0.14, 0.92) if held else P.PANEL,
		P.BRIGHT if held else P.DIM, 3 if held else 1))
	lift.add_child(panel)
	tiles.append({"id": id, "held": held, "rounds": rounds})
	if id != "":
		var art: Texture2D = icons.icon(id) if icons else null
		if art:
			var pic := TextureRect.new()
			pic.texture = art
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			pic.offset_left = 5
			pic.offset_right = -5
			pic.offset_top = 4
			pic.offset_bottom = -14
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(pic)
		else:
			var title := P.label(String(Content.weapon(id).get("name", id)), 11)
			title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			title.offset_left = 18
			title.offset_right = -4
			title.offset_bottom = -16
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			panel.add_child(title)
		var count := P.label(str(rounds), 17, P.BAD if rounds == 0 else P.BRIGHT)
		count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		count.offset_right = -6
		count.offset_bottom = -1
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		panel.add_child(count)
	var number := P.label(str(i + 1), 12, P.GREEN if id != "" else P.DIM)
	number.position = Vector2(6, 2)
	panel.add_child(number)
