extends Node3D
## The village of Platanera: land, sea, jungle, buildings and light. Map coordinates are
## never re-scaled: Godot (x, height, -map_y). The rest of the map is still a gray-box,
## hidden from here by village_backdrop.gd.
const LAYOUT_PATH := "res://data/map_layout.json"
const TERRAIN_SCRIPT := "res://scripts/world/ranch_terrain.gd"
const RANCH_MODEL := "res://assets/models/ranch/ranch_buildings.glb"
const RL := preload("res://scripts/world/ranch_layout.gd")

var layout: Dictionary = {}
var ranch_location: Dictionary = {}
var ranch_origin := Vector3.ZERO
var spawn_position := Vector3.ZERO
var ranch_buildings: Node3D
var terrain: Node3D
var dressing:=preload("res://scripts/world/ranch_dressing.gd").new()
var evening:=preload("res://scripts/world/ranch_evening.gd").new()
var glazing: ShaderMaterial = preload("res://assets/models/village/glass.tres")
var porch_lights: Array[OmniLight3D]=[]
var backdrop: Node3D
var village: Node3D

func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Ranch world could not read map_layout.json")
		return
	layout = parsed
	for location in layout.get("locations", []):
		if location.get("id", "") == "ranch":
			ranch_location = location
			break
	var map_position: Array = ranch_location.get("pos", [0, 0])
	ranch_origin = Vector3(float(map_position[0]), 0, -float(map_position[1]))
	ranch_origin = Vector3(RL.CENTER.x, 0, RL.CENTER.y)
	var spawn_at := RL.to_world(RL.SPAWN)
	spawn_position = Vector3(spawn_at.x, RL.HILL + 0.3, spawn_at.y)
	if ResourceLoader.exists(TERRAIN_SCRIPT):
		terrain = load(TERRAIN_SCRIPT).new()
		terrain.name = "RanchTerrain"
		add_child(terrain)
	if ResourceLoader.exists(RANCH_MODEL):
		ranch_buildings = load(RANCH_MODEL).instantiate()
		ranch_buildings.name = "RanchBuildings"
		ranch_buildings.position = ranch_origin + Vector3.UP * RL.HILL
		add_child(ranch_buildings)
		_texture_ranch_buildings()
		_arrange_ranch()
	else:
		ranch_buildings = Node3D.new()
		ranch_buildings.name = "RanchBuildings"
		add_child(ranch_buildings)
		push_warning("Ranch model has not been exported yet")
	if terrain:
		village = preload("res://scripts/world/village.gd").new()
		add_child(village)
		village.build(terrain)
	var marker := Marker3D.new()
	marker.name = "RanchSpawn"
	marker.position = spawn_position
	add_child(marker)
	set_meta("layout_source", LAYOUT_PATH)
	set_meta("ranch_claim_m", ranch_location.get("size_m", [200,200]))
	set_meta("scope", "Ranch and immediate terrain only")
	print("RANCH_WORLD_READY origin=", ranch_origin, " claim=", ranch_location.get("size_m"))
	if "--art-view" in OS.get_cmdline_user_args():
		_set_art_review_camera()
	if "--art-profile" in OS.get_cmdline_user_args():
		_profile_world_art()

## Presentation only. Main keeps all player, construction, save and input ownership.
func configure_presentation(game: Node3D) -> void:
	dressing.attach(game, terrain)
	var environment: Environment = game.world_environment.environment
	# Keep the mutable procedural sky; spread its lighting updates across frames.
	environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_128
	# TAA resolves fine leaf shimmer better than multisample-only edges.
	game.get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	game.get_viewport().use_taa = true
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = .78
	environment.fog_enabled = true
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 35.0, 80.0)
	environment.ssao_enabled = true
	environment.ssao_radius = 1.2
	environment.ssao_intensity = 1.1
	environment.glow_enabled = false # The 60 fps target takes priority over bloom.
	game.sun.directional_shadow_max_distance = 110
	# village.gd lengthens this as the camera climbs.
	game.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	game.sun.directional_shadow_split_1 = .09
	game.sun.directional_shadow_split_2 = .24
	game.sun.directional_shadow_split_3 = .50
	game.sun.light_angular_distance = 0.0
	# A low sun rakes the ground: enough bias to keep stripes off the plaza and the pier.
	game.sun.shadow_bias = .07
	game.sun.shadow_normal_bias = 2.4
	evening.setup(game)
	evening.show_hour(16.3)   # the title screen always shows a warm afternoon
	backdrop = preload("res://scripts/world/village_backdrop.gd").new()
	add_child(backdrop)
	backdrop.build(terrain)
	backdrop.graybox = game.graybox
	var camera: Camera3D = game.overview
	camera.far = 2600
	camera.fov = 52
	camera.position = ranch_origin + Vector3(40, 21, 182)   # from the sea: ship, pier, road, village
	camera.look_at(ranch_origin + Vector3(-9, 4.5, 70))
	var args := OS.get_cmdline_user_args()
	if "--ranch-top" in args or "--map" in args:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 240
		camera.position = ranch_origin + Vector3(0, 250, 0.01)
		camera.rotation_degrees = Vector3(-90, 0, 0)
		_draw_claim_outline()
	# Replace retired title copy without changing the existing interface's logic.
	for label in game.interface.find_children("*", "Label", true, false):
		match label.text:
			"AFTER THE FALL  /  A NEW BEGINNING": label.text = "REPUBLIC OF PLATANERA  /  1910"
			"SUNBREAK": label.text = "BANANA COMPANY"
			"A place worth saving.": label.text = "One hundred dollars. One enormous moustache."
			"01    /    SUNBREAK OUTPOST": label.text = "THE VILLAGE  /  DAY ONE"
			"Shelter. Salvage. Start again.": label.text = "Buy low. Grow high. Duck often."
	for button in game.interface.find_children("*", "Button", true, false):
		if button.text.begins_with("ENTER SETTLEMENT"):
			button.text = "STEP OFF THE SHIP     ↗"
	if "--clean" in args:
		game.interface.hide()
		if game.hud:
			game.hud.hide()

func _draw_claim_outline() -> void:
	# Dashes along the real hilltop edge (it narrows to a funnel at the front).
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("f3d294")
	var line := RL.contour(0.0, 3.0)
	for i in range(0, line.size() - 1, 2):
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var mid := (a + b) * 0.5
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(a.distance_to(b), 0.15, 0.35)
		node.mesh = mesh
		node.material_override = material
		var y := RL.HILL + 0.3
		if terrain and terrain.has_method("ground_height"):
			y = terrain.ground_height(mid.x, mid.y) + 0.3
		node.transform = Transform3D(Basis(Vector3.UP, -(b - a).angle()), Vector3(mid.x, y, mid.y))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

## Puts the hacienda's plaster and clay tiles and the storehouse's yellow boards and tin
## roof on the old modular pieces. Only the mesh inside each piece changes: names, tags,
## positions and sizes stay, because salvage, colliders and repairs depend on them.
func _skin_buildings() -> void:
	var kit: Dictionary = {}
	var scene: Node = load("res://assets/models/village/building_kit.glb").instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		kit[String(mi.name)] = mi.mesh
	scene.free()
	var plaza: Node = load("res://assets/models/village/plaza_kit.glb").instantiate()
	kit["well"] = (plaza.find_child("well", true, false) as MeshInstance3D).mesh
	plaza.free()
	var office: Node = load("res://assets/models/village/office_kit.glb").instantiate()
	kit["coffee_sacks"] = (office.find_child("coffee_sacks", true, false) as MeshInstance3D).mesh
	office.free()
	for node in ranch_buildings.get_children():
		var n := String(node.name)
		var mi := node.get_child(0) as MeshInstance3D if node.get_child_count() > 0 else null
		if mi == null:
			continue
		var tags: Dictionary = node.get_meta("extras", {})
		var piece := String(tags.get("piece_id", ""))
		var part := ""
		var turn := false
		if n in HOUSE_TORN or n in BARN_WEST_TORN:
			part = "b_tin_sheet"
		elif n.begins_with("House_Roof"):
			# House_Roof_<side>_<column>_<row>, row 0 at the ridge.
			part = ["h_tiles_ridge", "h_tiles", "h_tiles_eave"][clampi(int(n.get_slice("_", 4)), 0, 2)]
			turn = n.get_slice("_", 2) == "1"
		elif n.begins_with("Barn_Roof"):
			# Barn_Roof_<side>_<upper 0, lower 1>_<column>_<row>
			part = "b_tin_lower" if n.get_slice("_", 3) == "1" else ("b_tin_ridge" if n.get_slice("_", 5) == "0" else "b_tin_upper")
			turn = n.get_slice("_", 2) == "-1"
		elif n.begins_with("Porch_Roof"): part = "h_tiles_porch"
		elif n.begins_with("Porch_Post"): part = "h_post"
		elif n.begins_with("Porch_Railing"): part = "h_railing"
		elif n.begins_with("Porch_Floor"): part = "h_floor"
		elif n.begins_with("House_Gable"): part = "h_gable"
		elif n.begins_with("Homestead_Chimney"): part = "h_chimney"
		elif n.begins_with("Barn_Gambrel"):
			turn = n.ends_with("_1")
			part = "b_gambrel_back" if turn else "b_gambrel_front"
		elif n.begins_with("Barn_Door_Sliding"): part = "b_door"
		elif n.begins_with("Well_Limestone"): part = "well"
		elif n.begins_with("Barn_HayBale"):
			part = "coffee_sacks"
			tags["display_name"] = "Sacks of coffee"
		elif n.begins_with("Barn_Side_1") and n.ends_with("_1") or n.begins_with("Barn_Side_1") and n.ends_with("_4") or n.begins_with("Barn_Side_1") and n.ends_with("_6"): part = "b_vent"
		elif piece == "wood_floor": part = "h_boards"
		elif piece in ["wood_wall", "wood_window", "wood_doorway"]:
			part = ("b_" if n.begins_with("Barn") else "h_") + {"wood_wall": "wall", "wood_window": "window", "wood_doorway": "door"}[piece]
		if part == "" or not kit.has(part):
			continue
		mi.mesh = kit[part]
		if turn:
			mi.rotation.y = PI

# Re-skin owned ranch art without replacing its tagged pieces or their transforms.
func _texture_ranch_buildings() -> void:
	_skin_buildings()
	var cache: Dictionary={}
	for node in ranch_buildings.find_children("*","MeshInstance3D",true,false):
		var mi: MeshInstance3D=node
		for i in range(mi.mesh.get_surface_count()):
			var old:=mi.get_active_material(i)
			if not old is StandardMaterial3D:
				continue
			var key: String=old.resource_name.to_lower()
			if key.contains("dusty blue window"):
				mi.set_surface_override_material(i,glazing)
				continue
			var wood:=key.contains("timber") or key.contains("wood") or key.contains("grain") or key.contains("limewash") or key.contains("paint")
			var metal:=key.contains("roof") or key.contains("galvanized") or key.contains("rust")
			if not wood and not metal:
				continue
			if not cache.has(key):
				var m: StandardMaterial3D=old.duplicate()
				var asset:="weathered_brown_planks" if wood else "rusty_metal_sheet"
				m.albedo_texture=load("res://assets/textures/pieces/"+asset+"_diff_1k.jpg")
				m.normal_enabled=true
				m.normal_texture=load("res://assets/textures/pieces/"+asset+"_nor_gl_1k.jpg")
				m.normal_scale=.55
				m.roughness_texture=load("res://assets/textures/pieces/"+asset+"_rough_1k.jpg")
				m.roughness=.92
				m.uv1_triplanar=true
				m.uv1_triplanar_sharpness=5
				m.uv1_scale=Vector3(.48,.48,.48)
				# Texture supplies the wood colour; retain paint as a restrained tint.
				m.albedo_color=Color("a77d68") if key.contains("paint") else Color("ddd1b8")
				if key.contains("limewash"):
					m.albedo_texture=null
					m.albedo_color=Color("b6ad91")
				elif key.contains("paint"):
					m.albedo_color=Color("c6593e")
				cache[key]=m
			mi.set_surface_override_material(i,cache[key])

# Optional stationary performance check; normal gameplay pays no sampling cost.
func _profile_world_art() -> void:
	await get_tree().create_timer(8.0).timeout
	var samples: Array=[]
	for i in range(15):
		await get_tree().create_timer(1.0).timeout
		samples.append(Engine.get_frames_per_second())
	var report:={"scope":"stationary ranch view; not a combat or whole-map benchmark","resolution":[1280,800],"fps_samples":samples}
	var file:=FileAccess.open("user://performance_profile.json",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report,"  "))
	print("WORLD_ART_PROFILE ",JSON.stringify(report))
	get_tree().quit()

# Review-only camera makes captures reproducible despite mouse capture on launch.
# The gameplay camera/controller are not edited.
func _set_art_review_camera() -> void:
	await get_tree().create_timer(.25).timeout
	var current:=get_viewport().get_camera_3d()
	var actor: Node=current
	while actor and not actor is CharacterBody3D:
		actor=actor.get_parent()
	var at:=spawn_position
	if actor is CharacterBody3D:
		at=actor.global_position
	var camera:=Camera3D.new()
	camera.name="WorldArtReviewCamera"
	camera.fov=current.fov if current else 60.0
	camera.far=4000
	add_child(camera)
	camera.global_position=at+Vector3(.72,1.6,2.7)
	camera.look_at(at+Vector3(.72,1.52,-30))
	camera.make_current()
	print("ART_REVIEW_CAMERA ",camera.global_position," actor=",at)


# ---------------------------------------------------------------- the ranch on its hill

## Packs the ranch tight on the hilltop (see ranch_layout.gd): house and barn side by side
## at the back facing the yard, the well in front, and the wrecks to scavenge on day 1 —
## a windmill blown over (wood), a caved-in well (stone) and holes in the barn roof
## (sheet metal). The corral is gone. Positions here are relative to the hilltop centre.
func _arrange_ranch() -> void:
	var house_from := Vector2(-32, 12)
	var barn_from := Vector2(30, -20)
	for node in ranch_buildings.get_children():
		var n := String(node.name)
		if n.begins_with("Corral"):
			node.free()
		elif n.begins_with("Homestead") or n.begins_with("House") or n.begins_with("Porch") or n.begins_with("Ranch_") or n == "Barrel_Wood_0" or n == "Barrel_Wood_1":
			_move(node, house_from, RL.HOUSE, PI)
		elif n.begins_with("Barn") or n.begins_with("Hayloft") or n == "Barrel_Wood_2" or n == "Barrel_Wood_3":
			_move(node, barn_from, RL.BARN, PI)
		elif n.begins_with("Trough"):
			node.transform = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(RL.TROUGH.x, 0, RL.TROUGH.y))
	# The rail stands clear of the office door, where the donkey is tied.
	var rail := ranch_buildings.get_node_or_null("Ranch_HitchingRail") as Node3D
	if rail:
		rail.position = Vector3(-17.4, rail.position.y, 47.9)
	var well := ranch_buildings.find_child("Well_Limestone*", false, false) as Node3D
	if well:
		_break_well(well)
	var windmill := ranch_buildings.find_child("Windmill_Prairie*", false, false) as Node3D
	if windmill:
		windmill.free()
	_storm_damage()
	_add_lanterns()
	_add_interior_lights()

## Moves an imported node from a building's old spot to its new one, turning it by `yaw`.
func _move(node: Node3D, from: Vector2, to: Vector2, yaw: float) -> void:
	var t := Transform3D(Basis(), Vector3(to.x, 0, to.y)) * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * Transform3D(Basis(), -Vector3(from.x, 0, from.y))
	node.transform = t * node.transform

static func _retag(node: Node, salvage: String, display: String) -> void:
	var extras: Dictionary = node.get_meta("extras", {}).duplicate() if node.get_meta("extras", null) is Dictionary else {}
	extras["salvage"] = salvage
	extras["display_name"] = display
	extras.erase("piece_id")  # debris now, not a working piece
	node.set_meta("extras", extras)

## The windmill lies where it fell, half-buried in the dirt. Scrap it for wood.
func _topple_windmill(node: Node3D) -> void:
	_retag(node, "wood:24, scrap_metal:4", "Fallen windmill")
	# Work out which way the tower runs in the model, then lay that axis flat on the
	# ground (pointing roughly east, rolled a little onto one side), centred on its spot.
	node.transform = Transform3D.IDENTITY
	var bounds := _bounds_in(node, node)
	var size := bounds.size
	var long := Vector3.UP
	if size.x > size.y and size.x > size.z:
		long = Vector3.RIGHT
	elif size.z > size.y:
		long = Vector3.BACK
	var lie := Vector3(cos(-0.35), 0.0, sin(-0.35))
	var tip := Basis(Quaternion(long, lie))
	# Head end nosed into the dirt, the frame twisted half onto one side.
	var across := lie.cross(Vector3.UP).normalized()
	var lay := Basis(across, deg_to_rad(5.0)) * Basis(lie, deg_to_rad(38.0)) * tip
	var centre := lay * bounds.get_center()
	# On the grass between the field and the storehouse.
	var spot := Vector3(RL.WINDMILL.x, 0, RL.WINDMILL.y)
	node.transform = Transform3D(lay, spot - Vector3(centre.x, 0, centre.z))
	# Rest it on the ground, partly buried where it hit.
	var low := _bounds_in(node, ranch_buildings)
	node.position.y -= low.position.y + 0.7
	print("RANCH_WINDMILL long axis %s, model %s, lying %.1f m long" % [long, size, size[long.abs().max_axis_index()]])

## The box round every mesh under `node`, in `space`'s coordinates.
func _bounds_in(node: Node3D, space: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf := _relative(mi, space)
		for surface in range(mi.mesh.get_surface_count()):
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size(), 5):
				var v := xf * verts[i]
				if first:
					out = AABB(v, Vector3.ZERO)
					first = false
				else:
					out = out.expand(v)
	return out

## The plaza's well: a bite out of its wall and a lean to it. It can't be scrapped: rebuilding
## it is the village's last request (quests.gd), which swaps in a whole one.
var broken_well: Node3D
var well_rubble: Array = []
## The well put right: stood straight and the fallen stones cleared away.
func mend_well(on: bool) -> void:
	if not is_instance_valid(broken_well):
		return
	broken_well.transform = Transform3D(Basis(), Vector3(RL.WELL.x, 0.0, RL.WELL.y)) if on \
		else Transform3D(Basis(Vector3(1, 0, 0.4).normalized(), deg_to_rad(2.5)), Vector3(RL.WELL.x, -0.06, RL.WELL.y))
	for rock in well_rubble:
		if is_instance_valid(rock): rock.visible = not on
func _break_well(node: Node3D) -> void:
	var extras: Dictionary = node.get_meta("extras", {}).duplicate() if node.get_meta("extras", null) is Dictionary else {}
	extras.erase("piece_id")
	extras.erase("salvage")
	node.set_meta("extras", extras)
	broken_well = node
	node.transform = Transform3D(Basis(Vector3(1, 0, 0.4).normalized(), deg_to_rad(2.5)), Vector3(RL.WELL.x, -0.06, RL.WELL.y))
	var mat: Material = terrain.stone_material if terrain and terrain.get("stone_material") else null
	var rng := RandomNumberGenerator.new()
	rng.seed = 1900
	for i in range(5):
		var a := rng.randf_range(.2, 1.5)
		var r := rng.randf_range(1.5, 2.2)
		var rock := MeshInstance3D.new()
		var size := rng.randf_range(0.14, 0.26)
		rock.mesh = terrain.BOULDERS[i%3]
		rock.scale = Vector3(size, size*.69, size*.91)
		if mat:
			rock.material_override = mat
		# Children of the well, so scrapping the well takes the rubble too.
		rock.position = node.transform.affine_inverse() * Vector3(RL.WELL.x+cos(a)*r, size*.18, RL.WELL.y+sin(a)*r)
		rock.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		node.add_child(rock)
		well_rubble.append(rock)

## A storm tore sheets off the barn's east roof; they lie on the floor and in the dirt.
func _hole_in_barn_roof() -> void:
	var torn: Array = []
	for node in ranch_buildings.get_children():
		if not String(node.name).begins_with("Barn_Roof"):
			continue
		var p: Vector3 = (node as Node3D).position
		if p.x > RL.BARN.x + 1.0 and absf(p.z - (RL.BARN.y + 2.0)) < 3.5:
			torn.append(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = 74
	for i in range(torn.size()):
		var node: Node3D = torn[i]
		_retag(node, "scrap_metal:2, wood:1", "Torn roof sheet")
		var inside := i % 3 != 2
		# Inside, they fell under the hole along the east wall, clear of the walk in from the doors.
		var at := Vector2(RL.BARN.x + rng.randf_range(2.8, 4.4), RL.BARN.y + rng.randf_range(-3.0, 6.0)) if inside \
			else Vector2(RL.BARN.x + 8.0 + rng.randf_range(0.0, 2.5), RL.BARN.y + rng.randf_range(-6.0, 6.0))
		var tilt := Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)) * Basis(Vector3(1, 0, 0), rng.randf_range(0.05, 0.2))
		node.transform = Transform3D(tilt, Vector3(at.x, 0.35 if inside else 0.25, at.y))
	print("RANCH_WRECKS windmill, well, %d roof sheets torn off" % torn.size())

## Storm damage over the house's back room: a few sheets gone, lying on the floor and
## in the yard behind. Light comes through the gap.
const HOUSE_TORN := ["House_Roof_1_4_0", "House_Roof_1_4_1", "House_Roof_1_5_0", "House_Roof_1_5_1", "House_Roof_1_5_2", "House_Roof_-1_4_0"]
## A second, smaller hole on the barn's west slope (the side you see from the house).
const BARN_WEST_TORN := ["Barn_Roof_1_0_5_0", "Barn_Roof_1_0_5_1", "Barn_Roof_1_1_5_0", "Barn_Roof_1_0_6_1", "Barn_Roof_1_1_6_0"]

func _hole_in_house_roof() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 75
	var n := 0
	for name in HOUSE_TORN:
		var node := ranch_buildings.get_node_or_null(name) as Node3D
		if node == null:
			continue
		_retag(node, "scrap_metal:2, wood:1", "Torn roof sheet")
		var inside := n % 2 == 0
		var at := Vector2(RL.HOUSE.x + rng.randf_range(-4.0, 1.0), RL.HOUSE.y + rng.randf_range(0.5, 2.5)) if inside \
			else Vector2(RL.HOUSE.x + rng.randf_range(-4.0, 3.0), RL.HOUSE.y + 5.5 + rng.randf_range(0.0, 2.0))
		var tilt := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(1, 0, 0), rng.randf_range(0.08, 0.3))
		node.transform = Transform3D(tilt, Vector3(at.x, 0.3 if inside else 0.2, at.y))
		n += 1
	var barn_n := 0
	for name in BARN_WEST_TORN:
		var node := ranch_buildings.get_node_or_null(name) as Node3D
		if node == null:
			continue
		_retag(node, "scrap_metal:2, wood:1", "Torn roof sheet")
		var at := Vector2(RL.BARN.x - 9.0 - rng.randf_range(0.0, 2.5), RL.BARN.y + rng.randf_range(-3.0, 4.0))
		node.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(0, 0, 1), rng.randf_range(0.05, 0.25)), Vector3(at.x, 0.2, at.y))
		barn_n += 1
	print("RANCH_ROOFS house: %d sheets off, barn west: %d" % [n, barn_n])

# Deform a private copy of the consolidated model. Leave the imported GLB,
# salvage identity and source transforms alone. Only the bench loses geometry:
# remove the vise and hammer so the pickup height equals the actual tabletop.
func _storm_damage() -> void:
	for node in ranch_buildings.get_children():
		var item: String=node.get_meta("extras",{}).get("display_name","")
		var bench: bool=node.name=="Homestead_WorkTable"
		if not bench and item not in ["Torn roof sheet","Fallen windmill"]:
			continue
		var mi:=node.get_child(0) as MeshInstance3D
		if not mi:
			continue
		var copy:=ArrayMesh.new()
		for i in range(mi.mesh.get_surface_count()):
			var arr:=mi.mesh.surface_get_arrays(i)
			var pts: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			if bench:
				if mi.mesh.surface_get_material(i).resource_name.contains("forged iron"):
					continue
				var kept:=PackedInt32Array()
				var ids: PackedInt32Array=arr[Mesh.ARRAY_INDEX]
				for t in range(0,ids.size(),3):
					if maxf(pts[ids[t]].y,maxf(pts[ids[t+1]].y,pts[ids[t+2]].y))<=1.076:
						kept.append_array(ids.slice(t,t+3))
				if kept.is_empty():
					continue
				arr[Mesh.ARRAY_INDEX]=kept
			for j in range(pts.size()):
				var p:=pts[j]
				if bench:
					p.y=minf(p.y,1.075)
				elif item=="Torn roof sheet":
					p.y+=smoothstep(.31,1.0,p.x+.27*p.z)*(.19+.12*sin(p.z*3.1))
					p.z-=.085*smoothstep(.4,1.,p.x)
				else:
					p.z+=.49*smoothstep(5.,9.,p.y)-.48*smoothstep(9.,11.,p.y)
					p.x+=.4*sin(p.z*2.4)*smoothstep(10.2,12.2,p.y)
				pts[j]=p
			arr[Mesh.ARRAY_VERTEX]=pts
			copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
			copy.surface_set_material(copy.get_surface_count()-1,mi.get_active_material(i))
		for i in range(mi.mesh.get_surface_count()):
			mi.set_surface_override_material(i,null)
		mi.mesh=copy

var interior_lights: Array[OmniLight3D]=[]

func _lamp(at: Vector3, reach: float, drop: float, inside: bool) -> void:
	var lamp:=OmniLight3D.new()
	lamp.name="IndoorLamp" if inside else "Lantern"
	lamp.position=at
	lamp.omni_range=reach
	lamp.omni_attenuation=.78 if inside else 1.02
	lamp.light_specular=.48
	lamp.shadow_enabled=false
	lamp.light_color=Color("ffb468")
	lamp.light_energy=1.6
	# Sibling of RanchBuildings: no automatic mesh colliders on lanterns.
	lamp.position+=ranch_buildings.position
	add_child(lamp)
	dressing.lantern(lamp,drop)
	if inside:
		interior_lights.append(lamp)
	else:
		porch_lights.append(lamp)

func _add_interior_lights() -> void:
	_lamp(Vector3(-14.84,2.43,58.88),5.6,2.65,true)
	_lamp(Vector3(-9.65,2.66,61.74),7.4,2.14,true)
	_lamp(Vector3(14,3.65,56),9.5,7.41,true)
	_lamp(Vector3(14,2.56,64),8.7,.51,true)
	set_daylight(1.)

func _add_lanterns() -> void:
	_lamp(Vector3(-15.35,2.45,54.46),10.,.57,false)
	_lamp(Vector3(-9,2.45,54.46),10.,.57,false)
	_lamp(Vector3(14,3.84,51.59),12.,.55,false)

func set_daylight(f: float) -> void:
	if evening.clock:
		evening.apply()
	glazing.set_shader_parameter("dusk",1.-f)
	for lamp in interior_lights:
		lamp.light_color=Color("ffb570").lerp(Color("ffdfb6"),f)
		lamp.light_energy=lerpf(1.78,2.42,f)
	interior_lights[0].light_energy=3.42
	interior_lights[0].light_color=Color("ffca82")
	if village:
		village.set_daylight(f)
	for lamp in porch_lights:
		lamp.light_energy=lerpf(2.6,.74,f)

static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
