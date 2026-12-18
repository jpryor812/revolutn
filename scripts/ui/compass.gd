extends Control
## Direction strip at the top of the screen: which way you're looking, a red dot for each
## alien nearby, and a yellow diamond on the current objective. Aliens behind you light a
## red arrow at whichever end is the shorter turn.

const P := preload("res://scripts/ui/palette.gd")
const WIDTH := 620.0
const SPAN := 180.0            # degrees across the strip, so it covers everything in front
const ALIEN_RANGE := 200.0     # metres
const RED := Color("ff3b2f")
const GOLD := Color("ffd23a")
const NAMES := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

var player: Node3D
var director: Node
var objective := Vector3.INF
## What's drawn this frame, also read by tests: {offset (degrees, + = right), metres}.
var aliens: Array = []
var heading := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		refresh()

## Compass bearing of a world direction: 0 = north (-z), 90 = east.
static func bearing(dir: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)

func offset_to(at: Vector3) -> float:
	return wrapf(bearing(at - player.global_position) - heading, -180.0, 180.0)

func refresh() -> void:
	if not is_instance_valid(player) or player.player_camera == null:
		return
	heading = bearing(-player.player_camera.global_basis.z)
	aliens.clear()
	if is_instance_valid(director):
		for a in director.alive:
			if is_instance_valid(a) and a.is_alive():
				var metres: float = a.global_position.distance_to(player.global_position)
				if metres <= ALIEN_RANGE:
					aliens.append({"offset": offset_to(a.global_position), "metres": metres})
	queue_redraw()

func _x(degrees: float) -> float:
	return WIDTH * 0.5 + degrees * WIDTH / SPAN

## Fades out toward both ends.
func _fade(degrees: float) -> float:
	return clampf((SPAN * 0.5 - absf(degrees)) / 18.0, 0.0, 1.0)

func _text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	var pos := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5, 0)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.6 * color.a))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	if not is_instance_valid(player):
		return
	# A soft dark band so it reads against a bright sky.
	var clear := Color(0, 0, 0, 0)
	var dark := Color(0, 0, 0, 0.32)
	for half in [[0.0, WIDTH * 0.5, clear, dark], [WIDTH * 0.5, WIDTH, dark, clear]]:
		draw_polygon(PackedVector2Array([Vector2(half[0], 14), Vector2(half[1], 14), Vector2(half[1], 58), Vector2(half[0], 58)]),
			PackedColorArray([half[2], half[3], half[3], half[2]]))
	for d in range(0, 360, 5):
		var off := wrapf(float(d) - heading, -180.0, 180.0)
		var a := _fade(off)
		if a <= 0.0:
			continue
		var x := _x(off)
		if NAMES.has(d):
			var main_point := d % 90 == 0
			_text(NAMES[d], Vector2(x, 38), 23 if main_point else 16, Color(1, 1, 1, a))
		elif d % 15 == 0:
			_text(str(d), Vector2(x, 35), 11, Color(1, 1, 1, 0.75 * a))
		else:
			draw_line(Vector2(x, 26), Vector2(x, 31), Color(1, 1, 1, 0.45 * a), 1.0)
	# The heading itself, over a small pointer.
	_text(str(int(round(heading)) % 360), Vector2(WIDTH * 0.5, 11), 12, Color(1, 1, 1, 0.9))
	draw_colored_polygon(PackedVector2Array([Vector2(WIDTH * 0.5 - 5, 14), Vector2(WIDTH * 0.5 + 5, 14), Vector2(WIDTH * 0.5, 20)]), Color.WHITE)
	if objective.is_finite():
		var off := clampf(offset_to(objective), -SPAN * 0.5, SPAN * 0.5)
		var c := Vector2(_x(off), 49)
		for layer in [[8.5, Color(0, 0, 0, 0.7)], [6.0, GOLD]]:
			var r: float = layer[0]
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), layer[1])
	var behind := {-1.0: false, 1.0: false}
	for a in aliens:
		if absf(a.offset) > SPAN * 0.5:
			behind[-1.0 if a.offset < 0.0 else 1.0] = true
			continue
		# Nearer = bigger and brighter.
		var near := 1.0 - clampf(a.metres / ALIEN_RANGE, 0.0, 1.0)
		var at := Vector2(_x(a.offset), 49)
		var r := lerpf(3.0, 6.5, near)
		draw_circle(at, r + 1.8, Color(0, 0, 0, 0.6))
		draw_circle(at, r, Color(RED, lerpf(0.7, 1.0, near)))
	for side in behind:
		if behind[side]:
			var tip := Vector2(WIDTH * 0.5 + side * (WIDTH * 0.5 + 28.0), 49)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 13, -8), tip + Vector2(-side * 13, 8)]), RED)
