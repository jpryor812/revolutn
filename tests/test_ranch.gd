extends SceneTree
## The tropical village, coast, cart road, salvage, workbench and afternoon approach.
## Run: Godot --headless --path . -s res://tests/test_ranch.gd

const RL = preload("res://scripts/world/ranch_layout.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const Catalog = preload("res://scripts/build/piece_catalog.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func _check(label: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		failures += 1

## Walks the survivor from `from` toward `to` (world x/z) for up to 8 s; returns how
## close it got (flat distance).
func _walk(p: CharacterBody3D, from: Vector2, to: Vector2, height := RL.HILL) -> float:
	p.global_position = Vector3(from.x, height + 0.5, from.y)
	p.velocity = Vector3.ZERO
	await _frames(10)
	var best := 1e9
	for i in range(8 * 60):
		var d := Vector2(to.x - p.global_position.x, to.y - p.global_position.z)
		best = minf(best, d.length())
		if d.length() < 0.8:
			break
		p.orbit.rotation.y = atan2(-d.x, -d.y)
		p.intent.move = Vector2(0, -1)
		await physics_frame
	p.intent.move = Vector2.ZERO
	await _frames(5)
	return best

## The height of whatever is solid at world x/z, from 20 m up.
func _standing_height(p: CharacterBody3D, at: Vector2) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 20.0, at.y), Vector3(at.x, -10.0, at.y), 1, [p.get_rid()])
	var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else -10.0

## A solid box `height` tall across the path, 6 m wide.
func _block(p: Node, at: Vector2, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, height, 1.2)
	shape.shape = box
	body.add_child(shape)
	p.get_parent().add_child(body)
	body.global_position = Vector3(at.x, RL.HILL + height * 0.5, at.y)
	return body

func _run() -> void:
	print("TEST: ranch")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(3)
	var t = main.world.terrain
	var p: CharacterBody3D = main.survivor

	# --- The hill, the creek ring, the land bridge -----------------------------------
	_check("the claim is 64 x 170 m: about 12 s across, 33 s front to back at a jog",
		RL.CLAIM_SIZE == Vector2(64, 170) and RL.CLAIM_SIZE.x / p.JOG_SPEED < 13.0 and RL.CLAIM_SIZE.y / p.JOG_SPEED < 34.0)
	_check("it narrows like a funnel to the front (%.0f m across the front, %.0f at the back)" % [RL.half_width(-RL.HALF.y + 4) * 2.0, RL.half_width(50) * 2.0],
		RL.half_width(-RL.HALF.y + 4) * 2.0 < 28.0 and RL.half_width(50) * 2.0 > 58.0)
	var c := RL.CENTER
	_check("the hilltop is 6 m up and level", is_equal_approx(t.ground_height(c.x, c.y), RL.HILL) and is_equal_approx(t.ground_height(c.x + 20, c.y + 60), RL.HILL) and is_equal_approx(t.ground_height(c.x, c.y - 75), RL.HILL))
	var hill_steep := 0.0
	for q in RL.contour(RL.SLOPE * 0.45, 7.0):
		if RL.bridge(q.x, q.y) > 0.0:
			continue
		var out := (q - RL.CENTER).normalized()
		hill_steep = maxf(hill_steep, absf(t.ground_height(q.x, q.y) - t.ground_height(q.x + out.x, q.y + out.y)))
	_check("the hill's sides are a gradual slope (steepest %.0f°)" % rad_to_deg(atan(hill_steep)), rad_to_deg(atan(hill_steep)) < 30.0 and rad_to_deg(atan(hill_steep)) > 8.0)
	var ring_wet := true
	var ring_points := 0
	for q in RL.moat_line(6.0):
		# Dry at the land bridge; at the back of the hill the creek has opened into the sea.
		if RL.bridge(q.x, q.y) > 0.0 or RL.to_local(q.x, q.y).y > 66.0:
			continue
		ring_points += 1
		ring_wet = ring_wet and t.water_depth(q.x, q.y) > 0.5
	_check("the creek runs down both sides of the hill to the sea (%d points, wading depth)" % ring_points, ring_wet and ring_points > 40)
	var foot := RL.to_world(Vector2(0, -RL.HALF.y - RL.MOAT_D))
	_check("the land bridge is dry", t.water_depth(foot.x, foot.y) == 0.0 and t.water_depth(foot.x + 5.0, foot.y) == 0.0)   # stone causeway: 10 m between the parapets
	var steepest := 0.0
	for k in range(0, 40):
		var z := RL.CENTER.y - RL.HALF.y - k
		steepest = maxf(steepest, absf(t.ground_height(0, z) - t.ground_height(0, z - 1.0)))
	_check("the land bridge is a gentle ramp (steepest %.0f°)" % rad_to_deg(atan(steepest)), rad_to_deg(atan(steepest)) < 20.0)
	var bank := RL.contour(RL.MOAT_D - RL.MOAT_HALF - 1.0, 10.0)
	var low_bank: bool = Array(bank).all(func(q): return RL.bridge(q.x, q.y) > 0.0 or t.ground_height(q.x, q.y) < 1.0)
	_check("the hill comes all the way down to the creek", low_bank)
	_check("Spring Creek still runs in and out", t.creek_lines.size() >= 3)
	_check("the village stands in jungle (%d solid trees and boulders)" % t.obstacles.size(), t.obstacles.size() >= 500)
	var lane_clear: bool = not t.obstacles.any(func(o): return o[2] and t._in_approach(o[0]))
	_check("the approach to the land bridge is kept open", lane_clear)
	var inside: Array = t.obstacles.filter(func(o): return o[2] and t.near_water(o[0].x, o[0].y, 0.0) and RL.inland(o[0].x, o[0].y) > 6.0)
	_check("nothing solid in the creek", inside.is_empty())
	# A few shade trees stand on the hilltop, all out of the way of building and walking.
	var shade: Array = t.obstacles.filter(func(o): return o[2] and RL.edge_distance(o[0].x, o[0].y) < 0.0)
	var in_the_way: Array = shade.filter(func(o):
		var q := RL.to_local(o[0].x, o[0].y)
		return q.y < 0.0 or VL.FIELD.grow(1.0).has_point(q) or q.distance_to(VL.PLAZA) < 9.0 or t._track_distance(o[0]) < 2.2)
	_check("only a few shade trees on the hilltop, none in the way (%d, %d in the way)" % [shade.size(), in_the_way.size()], shade.size() <= 24 and in_the_way.is_empty())

	# --- The coast and the road to the dock -------------------------------------------
	var road_steep := 0.0
	var road_dry := true
	var last := INF
	for k in range(58, 118):
		var q := RL.to_world(Vector2(RL.DOCK_X, k))
		var y: float = t.ground_height(q.x, q.y)
		if last != INF:
			road_steep = maxf(road_steep, absf(y - last))
		last = y
		for side in [-1.5, 0.0, 1.5]:
			road_dry = road_dry and t.water_depth(q.x + side, q.y) == 0.0
	_check("the cart road to the dock is dry and gentle (steepest %.0f°)" % rad_to_deg(atan(road_steep)), road_dry and rad_to_deg(atan(road_steep)) < 16.0)
	p.use_device_input = false
	var legs: Array = Array(VL.CART_ROAD) + [VL.PIER_END]
	var worst := 0.0
	for k in range(legs.size() - 1):
		var from := RL.to_world(legs[k])
		var to := RL.to_world(legs[k + 1])
		# Long legs take more than one walk of 8 s.
		for part in ceili(from.distance_to(to) / 22.0):
			var n := ceili(from.distance_to(to) / 22.0)
			var a := from.lerp(to, float(part) / n)
			worst = maxf(worst, await _walk(p, a, from.lerp(to, float(part + 1) / n), _standing_height(p, a)))
	_check("you can walk the cart road from the yard by the plaza to the end of the pier (worst leg %.1f m short)" % worst, worst < 1.0)
	_check("and the pier holds you above the sea (%.1f m)" % (p.global_position.y - RL.SEA), p.is_on_floor() and p.global_position.y > RL.SEA + 0.6)
	var ship: Vector3 = Vector3(VL.SHIP.x, 8.0, VL.SHIP.y + c.y)
	_check("the steamship is moored there and solid", _standing_height(p, Vector2(ship.x, ship.z)) > 1.5)

	# --- Buildings and the wrecks to scavenge ----------------------------------------
	var objs: Dictionary = main.world_objects
	_check("the corral is gone", not objs.keys().any(func(k): return String(k).begins_with("Corral")))
	var windmill = objs.get("Windmill_Prairie_01")
	_check("the windmill lies fallen and scraps for 24 wood", windmill != null and int(windmill.scrap_yield().get("wood", 0)) == 24 and windmill.def.name == "Fallen windmill")
	var well = objs.get("Well_Limestone_01")
	_check("the caved-in well can't be scrapped (rebuilding it is Lupe's request)", well == null and main.world.broken_well != null)
	var torn := objs.values().filter(func(o): return o.def.get("name", "") == "Torn roof sheet")
	_check("sheets torn off both roofs to scrap (%d)" % torn.size(), torn.size() >= 18)
	_check("the house roof has a hole", objs.has("House_Roof_1_4_0") and objs["House_Roof_1_4_0"].def.name == "Torn roof sheet")
	_check("lamps hang inside the house and barn", main.world.interior_lights.size() == 4)
	var house_door: Node3D = objs.get("Homestead_wood_doorway_0_-1_2")
	var shapes := house_door.find_children("*", "CollisionShape3D", true, false) if house_door else []
	_check("the house doorway has an opening, not a solid box (%d colliders)" % shapes.size(), shapes.size() == 3)
	var house_floor: Node3D = objs.get("Homestead_Floor_0_0")
	_check("the house stands on the hilltop", house_floor != null and absf(house_floor.global_position.y - RL.HILL) < 0.5)
	var far := 1000.0
	for id in objs:
		var o: Node3D = objs[id]
		if String(id).begins_with("RockPile"):
			continue
		far = minf(far, RL.to_local(o.global_position.x, o.global_position.z).y)
	_check("everything is packed in the back of the claim (nearest to the front is %.0f m back from the middle)" % far, far > 20.0)
	var inv: Node = root.get_node("Inventory")
	_check("Day 1 starts with almost no materials", inv.count("wood") <= 6 and inv.count("stone") == 0)

	# --- Walk in through the front doors; step up ledges, not walls ------------------
	p.use_device_input = false
	var house_in := await _walk(p, RL.to_world(RL.SPAWN + Vector2(1.0, 0.0)), RL.to_world(RL.HOUSE + Vector2(1.0, 2.0)))
	_check("you can walk up the porch and in through the house door (got within %.1f m)" % house_in, house_in < 1.5)
	var barn_in := await _walk(p, RL.to_world(RL.BARN + Vector2(0.0, -14.0)), RL.to_world(RL.BARN + Vector2(-1.0, 3.0)))
	_check("you can walk in through the barn doors (got within %.1f m)" % barn_in, barn_in < 1.5)
	var low := _block(p, RL.to_world(Vector2(-20, -30)), 0.45)
	var low_ok := await _walk(p, RL.to_world(Vector2(-20, -24)), RL.to_world(Vector2(-20, -36)))
	low.queue_free()
	_check("you walk up a knee-high step without jumping", low_ok < 1.5)
	var high := _block(p, RL.to_world(Vector2(-20, -30)), 0.75)
	var high_ok := await _walk(p, RL.to_world(Vector2(-20, -24)), RL.to_world(Vector2(-20, -36)))
	high.queue_free()
	_check("but a waist-high ledge still needs a jump", high_ok > 4.0)
	await _frames(2)

	# --- You make your own gun --------------------------------------------------
	_check("you start with empty hands", p.weapon.is_empty() and p.weapons.is_empty())
	_check("and no guns are lying about", main.scavenging.containers.get("ranch_guns") == null)
	_check("the workbench is in the house", main.town_world.VL.WORKBENCH.distance_to(RL.HOUSE) < 7.0)
	inv.add("wood", 10)
	inv.add("scrap_metal", 20)
	main.story._accept()
	main.story.craft("38_revolver")
	_check("only the introductory recipe unlocks",p.has_weapon("38_revolver") and not main.town_world.town.can_craft("hunting_rifle"))
	_check("the matriarch provides 20 bananas", p.mag==6 and p.reserve==14)
	p.mag-=2
	var kit: Dictionary=p.kit_state()
	p.load_kit({})
	p.load_kit(kit)
	_check("starter kit restored",p.weapons.size()==1 and p.mag==4 and p.reserve==14)

	# --- 6:30 start, and time runs in the build menu -----------------------------------
	var day = main.day
	_check("Day 1 starts at 6:30 in the morning", day.clock.label() == "DAY 1  ·  6:30 am")
	main._enter_settlement()
	await _frames(5)
	var a: Array = main.director.spawn_squad("assault", 1, p.global_position + Vector3(0, 0, -60), p.global_position)
	await _frames(20)
	var alien: Node3D = a[0]
	main.build_mode.set_enabled(true)
	await process_frame
	var minute: float = day.clock.minute
	var at := alien.global_position
	await _frames(60)
	_check("building: the clock keeps running", day.clock.minute > minute)
	_check("building: aliens keep coming", not alien.global_position.is_equal_approx(at))
	main.build_mode.set_enabled(false)
	await _frames(30)
	alien.health.apply(1000)
	await _frames(2)

	# --- Guard tower ---------------------------------------------------------------
	var tower_def := Catalog.get_def("guard_tower")
	_check("the Guard Tower is a Defense piece for 12 wood, 2 scrap", tower_def.get("category", "") == "Defense" and tower_def.cost == {"wood": 12, "scrap_metal": 2})
	var spot := RL.to_world(Vector2(-20, -40))
	var key := Vector3i(floori(spot.x / 2.0), floori(spot.y / 2.0), 0)
	var tower: Node3D = main.build_mode.spawn_by_id("guard_tower", "furniture", key, 0)
	await _frames(2)
	var ladder: Node3D = tower.get_node("Ladder")
	p.use_device_input = false
	p.global_position = ladder.global_position + ladder.global_transform.basis.z * 0.9 + Vector3.UP * 0.1
	p.orbit.rotation.y = tower.global_rotation.y  # looking at the tower
	p.intent.move = Vector2(0, -1)
	var top := 0.0
	for i in range(200):
		await physics_frame
		top = maxf(top, p.global_position.y)
	p.intent.move = Vector2.ZERO
	await _frames(20)
	var deck_y := tower.global_position.y + 3.13
	_check("push into the ladder to climb it (reached %.1f m)" % (top - tower.global_position.y), top > deck_y - 0.1)
	_check("and step off onto the deck", p.is_on_floor() and absf(p.global_position.y - deck_y) < 0.25)

	# --- Wading ---------------------------------------------------------------------
	var wet := RL.to_world(Vector2(-RL.HALF.x - RL.MOAT_D, 0))
	p.global_position = Vector3(wet.x, t.ground_height(wet.x, wet.y) + 0.1, wet.y)
	p.velocity = Vector3.ZERO
	p.orbit.rotation.y = 0.0
	p.intent.move = Vector2(0, -1)
	await _frames(40)
	var wade_speed := Vector2(p.velocity.x, p.velocity.z).length()
	var dry := RL.to_world(Vector2(0, 0))
	p.global_position = Vector3(dry.x, RL.HILL + 0.1, dry.y)
	await _frames(40)
	var dry_speed := Vector2(p.velocity.x, p.velocity.z).length()
	p.intent.move = Vector2.ZERO
	_check("wading the creek is slow (%.1f vs %.1f m/s)" % [wade_speed, dry_speed], wade_speed < dry_speed * 0.7 and wade_speed > 1.0)

	# --- Soldiers come over the land bridge ------------------------------------------
	var bridge_foot := RL.bridge_foot()
	var hill_top := RL.to_world(Vector2(0, -RL.HALF.y + 6.0))
	var party: Array = main.director.start_party(2, Vector3(bridge_foot.x, 0, bridge_foot.y - 15.0), [Vector3(bridge_foot.x, 0, bridge_foot.y), Vector3(hill_top.x, 0, hill_top.y)], main._settlement_centre())
	p.global_position = Vector3(c.x + 30, RL.HILL + 0.1, c.y + 60)  # out of their way, out of sight
	var made_it := false
	for i in range(60 * 30):
		await physics_frame
		if party[0].global_position.y > RL.HILL - 0.3 and party[0].global_position.z > RL.CENTER.y - RL.HALF.y:
			made_it = true
			break
	_check("a soldier walks up the land bridge onto the hilltop", made_it)

	print("RANCH TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
