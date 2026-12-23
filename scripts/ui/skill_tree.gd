extends Control
## The Skills screen, drawn like the Lab: six branches under your portrait medal, three ranks each.
## A rank opens once the one above it is learned. Click an open rank to spend a skill point on it;
## hover any rank for what it does.
const Paper = preload("res://scripts/ui/paper.gd")

const BRANCHES := ["Builder", "Negotiation", "Recruiting", "Strength", "Gunsmith", "Leader"]
const RANKS := {
	"Builder": ["Manual turrets, banana stand (Lv 2), rum (Lv 4)", "Purifiers, slaughterhouses, soccer fields, canoes (Lv 6)", "Auto turrets, repeater sales (Lv 8)"],
	"Negotiation": ["+$1 a crate on new contracts", "+$2 a crate on new contracts", "+$3 a crate on new contracts"],
	"Recruiting": ["+3 points with every specialist", "+6 points with every specialist", "+9 points with every specialist"],
	"Strength": ["Take 8% less damage", "Take 16% less damage", "Take 24% less damage"],
	"Gunsmith": ["Banana bursts hit 15% harder", "Banana bursts hit 30% harder", "Banana bursts hit 45% harder"],
	"Leader": ["Soldiers take downed citizens after 60 seconds, not 30", "Every building you put up gives +1 (a chicken coop feeds 5, not 4)", "Everyone works one level higher, for the same pay"]}
const INK := {"Builder": Color("8a5a1c"), "Negotiation": Color("2f6b45"), "Recruiting": Color("2a5d8c"), "Strength": Color("a33a2a"), "Gunsmith": Color("6a4a8c"), "Leader": Color("a0660a")}

var community: Node
var on_pick: Callable          ## (skill) spend a point on its next rank
var _hover := Vector2i(-1, -1)

const R := 25.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(600, 400)

func _at(branch: int, rank: int) -> Vector2:
	var top := 118.0
	var step := (size.y - top - 46.0) / 2.0
	return Vector2(size.x * (float(branch) + 0.5) / float(BRANCHES.size()), top + step * float(rank))

func _root() -> Vector2:
	return Vector2(size.x * 0.5, 30.0)

func _nearest(p: Vector2) -> Vector2i:
	for b in BRANCHES.size():
		for r in 3:
			if p.distance_to(_at(b, r)) <= R + 6.0: return Vector2i(b, r)
	return Vector2i(-1, -1)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _nearest(e.position)
		if h != _hover:
			_hover = h
			tooltip_text = _tip(h) if h.x >= 0 else ""
			queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var n := _nearest(e.position)
		if n.x < 0: return
		var key: String = BRANCHES[n.x]
		if n.y == community.rank(key) and community.points() > 0 and on_pick.is_valid():
			on_pick.call(key)
		accept_event()

func _tip(at: Vector2i) -> String:
	var key: String = BRANCHES[at.x]
	var have: int = community.rank(key)
	var lines := ["%s   •   rank %d" % [key, at.y + 1], String(RANKS[key][at.y])]
	if at.y < have: lines.append("Learned.")
	elif at.y == have: lines.append("Click to learn (1 skill point)." if community.points() > 0 else "Needs a skill point: earn XP to level up.")
	else: lines.append("Learn rank %d first." % at.y)
	return "\n".join(lines)

## A small picture for each branch, drawn in its ink.
func _icon(key: String, c: Vector2, col: Color) -> void:
	match key:
		"Builder":     # hammer
			draw_line(c + Vector2(-7, 9), c + Vector2(5, -3), col, 3.0, true)
			draw_rect(Rect2(c + Vector2(0, -10), Vector2(12, 6)).abs(), col)
		"Negotiation": # coin
			draw_arc(c, 9.0, 0, TAU, 20, col, 2.5, true)
			draw_string(Paper.plate(), c + Vector2(-4, 5), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		"Recruiting":  # megaphone
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -3), c + Vector2(6, -9), c + Vector2(6, 9), c + Vector2(-8, 3)]), col)
			draw_line(c + Vector2(-4, 3), c + Vector2(-2, 9), col, 2.5, true)
		"Strength":    # shield
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -9), c + Vector2(8, -9), c + Vector2(8, 1), c + Vector2(0, 10), c + Vector2(-8, 1)]), col)
		"Gunsmith":    # a banana
			draw_arc(c + Vector2(0, -4), 10.0, deg_to_rad(25), deg_to_rad(155), 12, col, 4.0, true)
			draw_line(c + Vector2(-6, 6), c + Vector2(8, 6), col, 2.0, true)

		"Leader":      # flag
			draw_line(c + Vector2(-6, -10), c + Vector2(-6, 10), col, 2.5, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -10), c + Vector2(9, -5), c + Vector2(-5, 0)]), col)

func _draw() -> void:
	var font: Font = Paper.plate()
	var root := _root()
	for b in BRANCHES.size():     # branches first
		var key: String = BRANCHES[b]
		var have: int = community.rank(key)
		var from := root
		for r in 3:
			var lit: bool = r < have
			draw_line(from, _at(b, r), Color("5e7f4f") if lit else Color("bcae8c"), 3.0 if lit else 2.0, true)
			from = _at(b, r)
	draw_circle(root, 20.0, Color("fff3d0"))
	draw_arc(root, 20.0, 0, TAU, 32, Paper.LABEL_GREEN, 2.0, true)
	var lv := "Lv %d" % int(community.progress().level)
	var lw := font.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, root + Vector2(-lw * 0.5, 5), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Paper.LABEL_GREEN)
	var pts := "%d skill point%s to spend" % [community.points(), "" if community.points() == 1 else "s"]
	draw_string(font, Vector2(size.x - 4 - font.get_string_size(pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 22), pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("b8860b") if community.points() > 0 else Paper.PENCIL)
	for b in BRANCHES.size():
		var key: String = BRANCHES[b]
		var have: int = community.rank(key)
		for r in 3:
			var c := _at(b, r)
			var learned: bool = r < have
			var open: bool = r == have
			var ready: bool = open and community.points() > 0
			var ink: Color = INK[key] if (learned or open) else Color("a59a80")
			draw_circle(c, R, Color("dfe9cf") if learned else (Color("fff3d0") if open else Color("e6dfcd")))
			var hovered := _hover == Vector2i(b, r)
			draw_arc(c, R, 0, TAU, 36, ink, 3.0 if hovered else 1.6, true)
			if ready: draw_arc(c, R + 5, 0, TAU, 36, Color("e0a420"), 2.5, true)
			_icon(key, c, ink)
			var sub := "✓" if learned else ("Learn" if ready else "Rank %d" % (r + 1))
			var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, c + Vector2(-sw * 0.5, R + 14), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(ink, 0.9))
		var w := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var at := _at(b, 0) + Vector2(-w * 0.5, -R - 12)
		draw_rect(Rect2(at + Vector2(-5, -14), Vector2(w + 10, 19)), Color("f4ecd6"))   # a label on the branch
		draw_string(font, at, key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK[key])
