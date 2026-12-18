extends RefCounted
## Shared HUD colors: green text, and one color per resource so you can spot it at a glance.

const GREEN := Color("7dff8e")
const BRIGHT := Color("d2ffd6")
const DIM := Color("4fae5e")
const WARN := Color("ffb454")
const BAD := Color("ff6b57")
const OUTLINE := Color(0.0, 0.07, 0.02, 0.85)
const PANEL := Color(0.02, 0.09, 0.05, 0.82)
const PANEL_SOLID := Color(0.015, 0.06, 0.035, 0.95)

const RESOURCES := {
	"scrap_metal": Color("8fd0ff"), "wood": Color("e6a45c"), "stone": Color("d8d2c4"), "cloth": Color("fff0a8"),
	"leather": Color("d9805a"), "gears": Color("ffd02e"), "copper_wire": Color("ff8a4a"), "gunpowder": Color("b9b4d6"),
	"chemicals": Color("4fe6d4"), "kerosene": Color("6c9dff"), "uranium": Color("b8ff2e"), "alien_metal": Color("c88bff"),
	"alien_tissue": Color("ff7ccb"),
}

static func resource(id: String) -> Color:
	return RESOURCES.get(id, GREEN)

## A build cost as BBCode, each resource in its own color.
static func cost_bbcode(cost: Dictionary, names: Callable) -> String:
	var parts: PackedStringArray = []
	for id in cost:
		if int(cost[id]) > 0:
			parts.append("[color=#%s]%d %s[/color]" % [resource(id).to_html(false), int(cost[id]), names.call(id)])
	return "free" if parts.is_empty() else "\n".join(parts)

static func box(bg: Color, border := Color.TRANSPARENT, width := 0, pad := 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = pad * 0.6
	style.content_margin_bottom = pad * 0.6
	return style

static func label(text: String, size: int, color := GREEN) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
