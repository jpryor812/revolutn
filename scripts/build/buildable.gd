extends StaticBody3D
## Anything the player can select and scrap: placed pieces and tagged world objects.

const Catalog := preload("res://scripts/build/piece_catalog.gd")

var def: Dictionary = {}
## "edge", "cell", "furniture" for grid pieces; "free" for world objects not on the grid.
var slot := "free"
var key = null
var level := 0
## The standalone grid opts in after setup. Imported objects and exploration
## use the original behavior, including removal on destruction.
var track_damage:=false
var _damage_tier:=-1
var health := 100.0:
	set(value):
		health=value
		if track_damage and is_inside_tree():
			var tier=0 if health<=0 else (6 if health>=max_health else 1+roundi(4.*efficiency()))
			if tier!=_damage_tier or value<max_health:
				preload("res://scripts/build/battle_scars.gd").update(self,tier,_damage_tier)
				_damage_tier=tier
var max_health := 100.0
var player_built := true
var rotation_steps := 0
## Stable name of an imported world object, so saves remember it was scrapped.
var world_id := ""
var _meshes: Array = []
## Peel turrets only (scripts/town/peel_turrets.gd). Its health is simply how many hits it has left.
const TURRET_HITS := 15
var rounds := 0
var barrel := 1
var rotor:Node3D
var head: Node3D

func efficiency() -> float:
	if health<=0: return 0.
	if not track_damage or health>max_health*.75: return 1.
	if health>max_health*.5: return .75
	if health>max_health*.25: return .5
	return 0.

func repair_cost() -> Dictionary:
	var bill={}
	var paid:Dictionary=get_meta("receipt",{}).get("cost",def.cost)
	# Partial repairs replace half of the lost materials. At zero HP only
	# the foundation survives and rebuilding needs three quarters.
	var fraction=.75 if health<=0 else .5*damage_fraction()
	for id in ["wood","stone","scrap_metal"]:
		if paid.get(id,0)>0: bill[id]=ceili(int(paid[id])*fraction)
	if not bill: bill.wood=1
	return bill

func is_turret() -> bool:
	return String(def.get("base_id","")) in ["hand_peel","mortar","auto_peel"]

func repairable() -> bool:
	return player_built and slot!="free" or is_turret()

## Hangs its head when it's broken, and lifts it again once repaired.
func show_turret() -> void:
	if head: head.rotation = Vector3(-0.5, head.rotation.y, 0.22) if health <= 0.0 else Vector3(0, head.rotation.y, 0)

static var _highlight: StandardMaterial3D

## Imported buildings with no health tag get this much.
const WORLD_OBJECT_HEALTH := 300.0

## Called by anything that shoots or blasts it. At 0 health the piece is destroyed
## unless player-built, in which case it can be repaired in place.
func take_damage(amount: float, _point: Vector3 = Vector3.ZERO, _normal: Vector3 = Vector3.ZERO, info: Dictionary = {}) -> void:
	if health <= 0.0 or amount <= 0.0 or not visible:
		return
	if is_turret():   # every hit counts the same, rockets three times, and it breaks where it stands
		var by = info.get("source")
		if by is Node and is_instance_valid(by) and by.is_in_group("humans"): return
		health = maxf(health - (3.0 if by is String else 1.0), 0.0)
		if health <= 0.0:
			show_turret()
			get_tree().call_group("build_mode", "turret_broke", self)
		return
	var before=efficiency()
	health = maxf(health - amount, 0.0)
	# Bullets can hit walls directly, bypassing area damage. Refresh home
	# shelter and service values on a change in output or a new ruin.
	if track_damage and (before!=efficiency() or health<=0.):
		get_parent().call_deferred("recompute_shelter")
	if health <= 0.0:
		if track_damage or (repairable() and slot=="furniture"):
			get_tree().call_group("build_mode","turret_broke",self)
		else:
			get_tree().call_group("build_mode", "destroy_piece", self, info)

func damage_fraction() -> float:
	return 1.0 - health / max_health if max_health > 0.0 else 0.0

func setup(piece_def: Dictionary) -> void:
	def = piece_def
	max_health = float(def.get("health", 100))
	health = max_health
	collision_layer = 1
	collision_mask = 0
	_meshes = Catalog.build_meshes(self, def)
	if is_turret():
		max_health = TURRET_HITS
		health = max_health
		head = Node3D.new()
		head.position.y = 1.54
		rotor=Node3D.new()
		head.add_child(rotor)
		add_child(head)
		for part in _meshes.slice(1):   # all but the plinth swivels
			part.reparent(rotor if part.has_meta("rotor") else head, false)
			part.position.y -= 1.54
	for box in Catalog.boxes_for(String(def.get("shape", "box"))):
		if box.size() > 3 and not box[3]:
			continue  # visual only (ladder rungs)
		_add_box_collider(box[0], box[1])
	if def.shape == "stairs":
		# One continuous walking surface under the treads. Rise 3 m over two cells.
		var slope := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for x in [-.92,.92]:
			for z in [1.,-3.]:
				# Meet the upper floor just above its leading edge, even on bare ground.
				var y: float = (1.-z)*.7625
				points.append(Vector3(x,y,z))
				points.append(Vector3(x,y-.18,z))
		slope.points = points
		var ramp := CollisionShape3D.new()
		ramp.shape = slope
		add_child(ramp)
	if String(def.get("shape", "")) == "tower":
		# Where the player climbs: base of the ladder, facing out the open side.
		var ladder := Marker3D.new()
		ladder.name = "Ladder"
		ladder.position = Vector3(0, 0, 1.03)
		ladder.set_meta("top", 3.13)
		ladder.add_to_group("ladders")
		add_child(ladder)

## Wraps an imported model node (already reparented under this body) as a scrappable world object.
func adopt(source: Node3D, piece_def: Dictionary) -> void:
	def = piece_def
	player_built = false
	slot = "free"
	max_health = float(def.get("health", WORLD_OBJECT_HEALTH))
	health = max_health
	collision_layer = 1
	collision_mask = 0
	var nodes: Array = source.find_children("*", "MeshInstance3D", true, false)
	if source is MeshInstance3D:
		nodes.append(source)
	var bounds := AABB()
	var first := true
	var to_local := global_transform.affine_inverse()
	for mi: MeshInstance3D in nodes:
		_meshes.append(mi)
		var box: AABB = (to_local * mi.global_transform) * mi.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	if first:
		return
	# A catalog piece (doorway, window, wall...) whose model fills its usual box gets that
	# piece's real colliders, so you can walk through an imported house's doorway.
	var shape := String(def.get("shape", ""))
	if shape != "" and shape != "box" and def.get("id", "salvage") != "salvage":
		var expected := Catalog.shape_bounds(shape)
		if expected.get_center().distance_to(bounds.get_center()) < 0.35 and (expected.size - bounds.size).abs().x < 0.4 \
				and (expected.size - bounds.size).abs().y < 0.4:
			for box in Catalog.boxes_for(shape):
				if box.size() > 3 and not box[3]:
					continue
				_add_box_collider(box[0], box[1])
			return
	_add_box_collider(bounds.get_center(), bounds.size.max(Vector3.ONE * 0.05))

func _add_box_collider(center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	add_child(collider)

func display_name() -> String:
	return String(def.get("name", "Object"))

## Undamaged pieces return the full receipt. Ruins cannot refund their rebuild cost.
func scrap_yield() -> Dictionary:
	if not player_built: return def.get("salvage", {})
	var cost:Dictionary=get_meta("receipt",{}).get("cost",def.get("cost",{}))
	if not track_damage or health>=max_health: return cost
	var recovered:={}
	for id in cost: recovered[id]=floori(int(cost[id])*health/max_health)
	return recovered

## Hides a scrapped world object and removes its collision (it stays loaded for save/load).
func set_retired(on: bool) -> void:
	visible = not on
	collision_layer = 0 if on else 1

var quest_glow:StandardMaterial3D
func mark_salvage(on:bool) -> void:
	quest_glow=null
	if on:
		quest_glow=StandardMaterial3D.new()
		quest_glow.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		quest_glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		quest_glow.albedo_color=Color(.12,1.,.26,.58)
	set_highlighted(false)

func set_highlighted(on: bool) -> void:
	if _highlight == null:
		_highlight = StandardMaterial3D.new()
		_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_highlight.albedo_color = Color(1.0, 0.8, 0.25, 0.35)
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.material_overlay = _highlight if on else quest_glow
