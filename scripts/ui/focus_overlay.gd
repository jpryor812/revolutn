extends Control
## Slow motion on screen: an X on every marked spot and darkened edges while time is slow
## (scripts/combat/focus.gd). The energy bar itself is in vitals.gd.

const P := preload("res://scripts/ui/palette.gd")
const GOLD := Color("ffc94a")
const EDGES := "shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.12, 1.0);
	COLOR = vec4(0.01, 0.07, 0.06, smoothstep(0.3, 0.74, length(p)) * 0.72 * amount);
}"

var energy := 1.0
var active := false
var firing := false
var ready_to_use := true
var points: Array = []      # the marks in firing order: x, y on screen and arm length
var can_mark := false       # the crosshair is on a body part
var _edges: ShaderMaterial
var _edge_rect: ColorRect
var _amount := 0.0
var _hint: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_rect = ColorRect.new()
	_edge_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edges = ShaderMaterial.new()
	_edges.shader = Shader.new()
	_edges.shader.code = EDGES
	_edge_rect.material = _edges
	_edge_rect.hide()
	get_parent().add_child.call_deferred(_edge_rect)
	get_parent().move_child.call_deferred(_edge_rect, 0)  # under the rest of the HUD
	_hint = P.label("", 17, GOLD)
	_hint.add_theme_color_override("font_outline_color", P.OUTLINE)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.offset_left = -400
	_hint.offset_right = 400
	_hint.offset_top = 150
	_hint.offset_bottom = 180
	add_child(_hint)

func show_state(focus: Node) -> void:
	energy = focus.energy / focus.MAX
	active = focus.active
	firing = focus.firing
	ready_to_use = focus.energy >= focus.START_MIN
	points.clear()
	can_mark = false
	if active:
		var cam: Camera3D = focus.player.player_camera
		for m in focus.marks:
			if is_instance_valid(m.alien) and m.alien.is_alive():
				var at: Vector3 = focus.mark_point(m)
				if not cam.is_position_behind(at):
					var on_screen := cam.unproject_position(at)
					# About 9 cm on the body, so neighbouring marks stay apart at range.
					var arm := (cam.unproject_position(at + cam.global_basis.x * 0.09) - on_screen).length()
					points.append(Vector3(on_screen.x, on_screen.y, clampf(arm, 8.0, 15.0)))
		can_mark = not firing and not focus.part_under_crosshair().is_empty()
		var pad: bool = focus.player.last_input == "pad"
		if firing:
			_hint.text = ""
		elif focus.marks.is_empty():
			_hint.text = "R1  mark a spot   ·   R3  cancel" if pad else "E   Mark target with X   ·   Q   Cancel" if can_mark else "Aim at a soldier   ·   E   Mark   ·   Q   Cancel"
		else:
			_hint.text = "%d of %d marked   ·   %s" % [focus.marks.size(), focus.player.mag,
				"R1  mark   ·   R2  fire" if pad else "E   Add X   ·   CLICK   Fire at all marks"]
	else:
		_hint.text = ""
	# Fade in real time, not slowed time.
	_amount = move_toward(_amount, 1.0 if active else 0.0, get_process_delta_time() / maxf(Engine.time_scale, 0.01) * 5.0)
	_edges.set_shader_parameter("amount", _amount)
	_edge_rect.visible = _amount > 0.0
	queue_redraw()

func _draw() -> void:
	if can_mark:
		draw_arc(size * 0.5, 17.0, 0.0, TAU, 32, GOLD, 2.0, true)
	for i in points.size():
		var first := firing and i == 0
		_cross(Vector2(points[i].x, points[i].y), points[i].z * (1.35 if first else 1.0), GOLD if first else Color("ff5a3c"))

func _cross(at: Vector2, r: float, color: Color) -> void:
	for d in [Vector2(r, r), Vector2(r, -r)]:
		draw_line(at - d * 1.15, at + d * 1.15, Color(0, 0, 0, 0.75), r * 0.3 + 3.0, true)
		draw_line(at - d, at + d, color, r * 0.3, true)
