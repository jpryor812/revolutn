extends Control
## The Lab screen, after the notebook sketch: a tree of banana varieties from Gros Michel at the top
## to the legendary Golden Emperor at the bottom. Click an open variety to research toward it; click
## a bred one to grow it in new harvests. Hover any variety for what it does.
const Paper = preload("res://scripts/ui/paper.gd")
const Lab = preload("res://scripts/town/lab_tree.gd")
var s: Dictionary          ## the league save (holds s.tree and s.strain)
var points := 0            ## research points per morning
var on_target: Callable    ## (name) research toward this
var on_grow: Callable      ## (name) grow this in new harvests
var _hover := ""

const R := 30.0
const TIER_INK := {"Start": Color("6b5a32"), "Common": Color("2f6b45"), "Rare": Color("2a5d8c"), "Very rare": Color("7b3f9a"), "Legendary": Color("b8860b")}

func _ready() -> void:
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(520, 470)

func _at(name: String) -> Vector2:
	var v: Dictionary = Lab.VARIETIES[name]
	var top := 46.0
	var step := (size.y - top - 70.0) / 4.0
	return Vector2(size.x * (0.18 + 0.32 * float(v.col)), top + step * float(v.row))

func _nearest(p: Vector2) -> String:
	for name in Lab.VARIETIES:
		if p.distance_to(_at(name)) <= R + 6.0: return name
	return ""

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _nearest(e.position)
		if h != _hover:
			_hover = h
			tooltip_text = _tip(h) if h != "" else ""
			queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var n := _nearest(e.position)
		if n == "": return
		if Lab.open(s, n) and on_target.is_valid(): on_target.call(n)
		elif Lab.known(s, n) and on_grow.is_valid(): on_grow.call(n)
		accept_event()

func _tip(name: String) -> String:
	var v: Dictionary = Lab.VARIETIES[name]
	var lines := ["%s   •   %s" % [name, v.tier], String(v.note)]
	lines.append("Variety orders • up to $%d per crate%s • Shelf life %+d h" % [preload("res://scripts/town/markets.gd").band(name)[1], " • 500 maximum" if v.row>=3 else "",v.shelf])
	if not v.needs.is_empty(): lines.append("Needs: " + ", ".join(v.needs))
	if Lab.known(s, name): lines.append("Bred. Plant its seed or a matching crate.")
	elif Lab.open(s, name): lines.append("%d / %d research. Click to research toward it." % [Lab.progress(s, name), int(v.cost)])
	else: lines.append("%d research once its parents are bred." % int(v.cost))
	return "\n".join(lines)

const Fruit=preload("res://scripts/ui/fruit_plate.gd")

func _branch(a:Vector2,b:Vector2,lit:bool):
	# Swing out from the sides so stems miss the names below the fruit.
	var turn=Vector2((b.x-a.x)*.79,0)
	var points=PackedVector2Array()
	for j in 25:
		points.append(a.bezier_interpolate(a+turn,b-Vector2(0,36),b,j/24.))
	draw_polyline(points,Color("5e7f4f") if lit else Color("bcae8c"),2.5 if lit else 1.65,true)

func _draw() -> void:
	var font: Font = Paper.plate()
	var growing: String = String(s.get("strain", "")) if String(s.get("strain", "")) != "" else "Gros Michel"
	var target: String = Lab.state(s).target
	for name in Lab.VARIETIES:   # branches first
		for parent in Lab.VARIETIES[name].needs:
			var lit: bool = Lab.known(s, parent)
			_branch(_at(parent),_at(name),lit)
	for name in Lab.VARIETIES:
		var v: Dictionary = Lab.VARIETIES[name]
		var c := _at(name)
		var known := Lab.known(s, name)
		var open := Lab.open(s, name)
		var fill := Color("dfe9cf") if known else (Color("fff3d0") if open else Color("e6dfcd"))
		var ink: Color = TIER_INK[v.tier] if (known or open) else Color("746b55")
		var r := R * (1.15 if v.tier == "Legendary" else 1.0)
		draw_circle(c, r, fill,true,-1,true)
		draw_arc(c, r, 0, TAU, 36, ink, 3.0 if (name == target or name == _hover) else 1.6, true)
		if name == target: draw_arc(c, r + 5, 0, TAU, 36, Color("e0a420"), 2.5, true)
		if name == growing: draw_arc(c, r + 5, 0, TAU, 36, Paper.LABEL_GREEN, 2.5, true)
		Fruit.paint(self,name,c+Vector2(0,1),r*.88,known or open)
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, c + Vector2(-w * 0.5, r + 17), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
		var sub := _subtitle(name,v,known,open,growing)
		var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, c + Vector2(-sw * 0.5, r + 31), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Paper.LABEL_GREEN if name == growing else Color(ink, 0.85))
		if name == target:   # progress bar under the target
			var bar := Rect2(c + Vector2(-34, r + 36), Vector2(68, 7))
			draw_rect(bar, Color("d7caaa"))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(Lab.progress(s, name)) / float(v.cost), bar.size.y)), Color("e0a420"))

func _subtitle(name:String,v:Dictionary,known:bool,open:bool,growing:String) -> String:
	return "Selected" if name == growing else ("Bred" if known else ("%d/%d" % [Lab.progress(s, name), int(v.cost)] if open else String(v.tier)))
