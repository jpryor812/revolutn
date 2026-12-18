extends RefCounted
## Short-lived bullet line, shared by everyone who shoots.

static var _mats: Dictionary = {}

static func spawn(parent: Node, from: Vector3, to: Vector3, color: Color = Color(1.0, 0.85, 0.5), life: float = 0.06) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var line := MeshInstance3D.new()
	line.mesh = mesh
	var key := color.to_html()
	if not _mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		_mats[key] = mat
	line.material_override = _mats[key]
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.top_level = true
	parent.get_tree().current_scene.add_child(line) if parent.get_tree().current_scene else parent.add_child(line)
	parent.get_tree().create_timer(life).timeout.connect(line.queue_free)
