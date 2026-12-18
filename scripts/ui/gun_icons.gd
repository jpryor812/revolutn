extends Node
## Pictures of guns for the quick selector and the inventory: each model is photographed
## once from the side in its own little viewport. Guns without a model show no picture.

const WeaponModels = preload("res://scripts/combat/weapon_models.gd")
const SIZE := Vector2i(384, 224)
var _made := {}

## Only weapons whose real look exists; the rest would all be photographed as a revolver.
const MODELLED := ["38_revolver", "hunting_rifle"]

func icon(id: String) -> Texture2D:
	if not id in MODELLED:
		return null
	if not _made.has(id):
		_made[id] = _photograph(id)
	return _made[id]

func _photograph(id: String) -> Texture2D:
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var gun := WeaponModels.make(id)
	view.add_child(gun)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (gun.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e8ffe8")
	env.ambient_light_energy = 1.3
	var camera := Camera3D.new()
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# Seen from +X, the barrel (-Z) points right.
	camera.size = maxf(box.size.y, box.size.z * float(SIZE.y) / SIZE.x) * 1.03
	camera.near = 0.01
	view.add_child(camera)
	var centre := box.get_center()
	camera.look_at_from_position(centre + Vector3.RIGHT * 3.0, centre, Vector3.UP)
	var light := DirectionalLight3D.new()
	light.light_energy = 2.2
	view.add_child(light)
	light.look_at_from_position(Vector3(2, 3, -1), Vector3.ZERO, Vector3.UP)
	camera.current = true
	return view.get_texture()
