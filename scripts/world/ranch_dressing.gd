extends RefCounted
## Attach only after Main finishes adopting all imported salvage. This keeps the
## decorative meshes out of both collision generation and loot placement.
const RL = preload("res://scripts/world/ranch_layout.gd")
const ART := "res://assets/models/ranch/"
var finish := ShaderMaterial.new()

func _init() -> void:
	finish.shader=preload("res://assets/shaders/ranch_dressing.gdshader")
	finish.set_shader_parameter("grain",preload("res://assets/textures/pieces/weathered_brown_planks_diff_1k.jpg"))

func attach(game: Node, _terrain: Node3D) -> void:
	var mounts := {
		"supper":"Homestead_Floor_2_3", "crockery":"Homestead_Side_0_1_0",
		"kitchen_ribs":"House_Roof_1_3_0", "stable_ribs":"Barn_Roof_-1_0_3_0",

	}
	for item in mounts:
		var parent: Node3D=game.world_objects.get(mounts[item])
		if not parent:
			push_warning("Dressing mount missing: "+mounts[item])
			continue
		var mi:=_model(parent,item)
		mi.global_transform=Transform3D(Basis.IDENTITY, Vector3(0,RL.HILL,0))
		if item=="splinters":
			mi.global_position+=Vector3(RL.WINDMILL.x,0,RL.WINDMILL.y+RL.CENTER.y)
	_fittings(game)

## What makes the office an office and the storehouse a fruit warehouse. Each thing hangs on
## the salvage piece it belongs to, so scrapping that wall or floor takes it along.
## Part: [piece, hilltop x, height, hilltop z, yaw, how far it can be seen].
const FITTINGS := {
	"fogon": ["Homestead_Chimney", -15.9, .2, 61.2, 0.0, 70],
	"round_mat": ["Homestead_Floor_3_1", -11.9, .2, 59.2, 0.0, 60],
	"calendar": ["Homestead_Side_0_1_2", -17.87, 1.95, 60.35, PI * .5, 50],
	"wall_map": ["Homestead_Side_0_-1_2", -6.13, 2.0, 61.2, -PI * .5, 60],
	"portrait": ["House_Gable_1", -11.0, 2.1, 63.87, PI, 70],
	"store_loft": ["Hayloft_Floor_3_0", 14.0, 0.0, 60.0, 0.0, 90],
	"tally_board": ["Barn_Gambrel_1", 14.0, 1.75, 67.88, PI, 70],
	"store_awning": ["Barn_DoorRail", 14.0, 3.72, 51.72, PI, 0],
	"ridge_vent": ["Barn_Roof_-1_0_1_0", 14.0, 10.95, 55.6, 0.0, 0],
	"sign_oficina": ["Porch_Post_Timber_002", -11.0, 3.32, 53.62, PI, 0],
}
var fan: MeshInstance3D

func _fittings(game: Node) -> void:
	for id: String in FITTINGS:
		var f: Array = FITTINGS[id]
		var parent: Node3D = game.world_objects.get(f[0])
		if parent == null:
			push_warning("Fitting mount missing: " + f[0])
			continue
		_hang(game, parent, id, Vector3(f[1], f[2], f[3]), f[4], f[5])
	var ridge: Node3D = game.world_objects.get("House_Roof_1_3_0")
	if ridge:
		fan = _hang(game, ridge, "ceiling_fan", Vector3(-11.4, 3.75, 59.4), 0.0, 50)
		var rod := MeshInstance3D.new()
		var bar := CylinderMesh.new()
		bar.top_radius = .02
		bar.bottom_radius = .02
		bar.height = 1.75
		bar.radial_segments = 6
		rod.mesh = bar
		rod.material_override = fan.mesh.surface_get_material(0)
		ridge.add_child(rod)
		rod.global_transform = fan.global_transform.translated(Vector3(0, .9, 0))

func _hang(game: Node, parent: Node3D, id: String, at: Vector3, yaw: float, reach: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = id.to_pascal_case()
	mi.mesh = game.world.village._kit[id]
	if reach > 0.0:
		mi.visibility_range_end = reach
		mi.visibility_range_end_margin = 5.0
	parent.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, RL.HILL + at.y, at.z + RL.CENTER.y))
	return mi

func _model(parent: Node3D, item: String) -> MeshInstance3D:
	var mi:=MeshInstance3D.new()
	mi.name=item
	mi.mesh=load(ART+item+".res")
	mi.material_override=finish
	mi.visibility_range_end=80
	mi.visibility_range_end_margin=5
	parent.add_child(mi)
	return mi

func lantern(light: OmniLight3D, drop: float) -> void:
	_model(light,"hurricane")
	var glass:=MeshInstance3D.new()
	var chimney:=SphereMesh.new()
	chimney.radial_segments=12
	chimney.rings=6
	chimney.radius=.105
	chimney.height=.35
	glass.mesh=chimney
	var m:=StandardMaterial3D.new()
	m.emission_enabled=true
	m.emission=Color("ffac42")
	m.emission_energy_multiplier=3.8
	glass.material_override=m
	glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.add_child(glass)
	if drop>.38:
		var cord:=MeshInstance3D.new()
		var chain:=CylinderMesh.new()
		chain.radial_segments=5
		chain.top_radius=.011
		chain.bottom_radius=.011
		chain.height=drop-.37
		cord.mesh=chain
		cord.position.y=.37+chain.height*.5
		var iron:=StandardMaterial3D.new()
		iron.albedo_color=Color("30241c")
		cord.material_override=iron
		light.add_child(cord)
