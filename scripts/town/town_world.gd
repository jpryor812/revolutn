extends Node3D
## The town you can see: shows what scripts/town/town.gd says in 3D and keeps it running.
## People, plants, crates and the cart are all drawn from the rules' state, so loading a
## save, the overhead view and the economy test never disagree with what's on the ground.

const Town = preload("res://scripts/town/town.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
const Art = preload("res://scripts/town/town_art.gd")
const Nav = preload("res://scripts/town/nav.gd")
const Villager = preload("res://scripts/town/villager.gd")
const Bystander = preload("res://scripts/town/bystander.gd")
const Raid = preload("res://scripts/town/raid.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")

const HORSE_RIG := "res://scripts/anim/horse_rig.gd"   # the characters' horse walks by itself
const HIP := 0.62                 # a seated driver's hips above his feet
const CART_LAYER := 8
const CAPTAIN := VL.DOCK + Vector2(-2.6, 1.5)
const SHIPPED := VL.DOCK + Vector2(3.4, 0.5)  # where sold crates wait to go aboard
const PICKUP_LIFE := 240.0

var main: Node
var town: RefCounted = Town.new()
var nav: Node
var raid: Node
var player: Node3D
var clock: Node
var home := Vector3.ZERO
## False while nobody is in the village (title screen): time stands still.
var live := false
## The overhead view sets this to keep the town running without the third-person player.
var overhead := false
var bodies := {}                  # person id -> villager.gd
var elder: Node3D
var captain: Node3D
var cart_node: Node3D
var horse_node: Node3D
## Places on the cart. The finished model says where with its empties "seat", "bed" and "horse".
var seat := Vector3(0.0, 0.42, 0.78)         # the driver's feet
var cart_bed := Vector3(0.0, 0.84, -0.22)    # middle of the floor
var horse_ahead := 2.45
var _horse_rig: Node
## Bananas the guards share, from crates out of the storehouse.
var guard_bananas := 0
## Crate the player is carrying (0 = none).
var carried := 0
var ship: Node3D
var _cart_body: AnimatableBody3D
var _wheels: Array = []
var _legs: Array = []
var _cart_s := -1.0
var _clop := 0.0
var _last_minute := -1.0
var _heights: Array[float] = []
var _plant_sets: Array = []       # per stage: [{mesh instance, local transform}]
var _mound_set: Array = []
var _crate_set: Array = []
var _plants_dirty := true
var _plants_in := 0.0
var _pickups: Array = []          # bananas on the ground: [node, shots, seconds left]
var _terrain: Node

var porter=preload("res://scripts/town/porter.gd").new()
var floor_art=preload("res://scripts/town/packing_floor.gd").new()
var traffic=preload("res://scripts/town/freight_scene.gd").new()

func setup(the_main: Node) -> void:
	main = the_main
	town.start_company()
	town.revive_bananas = 5          # a knocked-out worker needs 5 bananas from you to come round
	player = main.survivor
	clock = main.day.clock
	_terrain = main.world.terrain
	home = main.world.ranch_origin + Vector3.UP * RL.HILL
	town.stock = get_node_or_null("/root/Inventory")
	nav = Nav.new()
	nav.name = "Nav"
	add_child(nav)
	nav.setup(_terrain.ground_height, _terrain.water_depth)
	town.paths = nav.path
	town.cart_blocked = _in_the_road
	raid = Raid.new()
	raid.name = "Raid"
	add_child(raid)
	raid.setup(self, main.director)
	main.build_grid.shelter_changed.connect(nav.rescan)
	_build_dock()
	add_child(traffic)
	traffic.setup(self)
	var port=preload("res://scripts/town/port_activity.gd").new()
	add_child(port)
	port.setup(self)
	add_child(floor_art)
	floor_art.setup(self)

	add_child(porter)
	porter.setup(self)
	for stage in 4:
		var parts := Art.plant_parts(stage)
		var top := 0.0
		for part in parts:
			var bounds: AABB = part[1] * part[0].get_aabb()
			top = maxf(top,bounds.end.y)
		_heights.append(top)
		_plant_sets.append(_batch(parts, town.plots.size(), 140.0))
	_mound_set = _batch(Art.mound_parts(), town.plots.size(), 60.0)
	# Imported cases span 1.11 m. Fit the 70 cm slots used by hands,
	# the cart and the packing racks. The fallback mesh is already sized.
	var cases:=Art.crate_parts()
	if cases:
		var width:float=(cases[0][1]*cases[0][0].get_aabb()).size.x
		if width>1.:
			for part in cases:
				part[1]=part[1].scaled(Vector3(.7/width,.74,.63))
	_crate_set = _batch(cases, 80, 110.0)
	_build_cart()
	for p in town.people:
		var v := Villager.new()
		v.setup(town, self, p)
		add_child(v)
		bodies[p.id] = v
	elder = Bystander.new()
	add_child(elder)
	elder.setup("Doña Remedios", "elder", "9a4f8f", _on_ground(VL.ELDER), PI * 0.04, player, 0.9)
	captain = Bystander.new()
	add_child(captain)
	captain.setup("Captain Hale", "villager_d", "2d4a73", _on_ground(CAPTAIN), PI * 0.5, player, 1.0)
	town.plot_changed.connect(func(_i): _plants_dirty = true)
	town.happened.connect(_on_happened)
	town.trade.changed.connect(_moor)
	player.collision_mask |= CART_LAYER
	sync()
	# The colliders of everything above are in the physics world one frame from now.
	_first_scan.call_deferred()

func _first_scan() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	nav.scan_now()
	if main.standalone: _woodland_sites()

func _woodland_sites() -> void:
	# Choose real trunks on the wooded slopes, clear of the grove and road.
	var trunks=[]
	for obstacle in _terrain.obstacles:
		if not is_equal_approx(float(obstacle[1]),1.2): continue
		var trunk:Vector2=obstacle[0]-RL.CENTER
		if absf(trunk.x)>38 or absf(trunk.x)<22 or trunk.y> -24 or trunk.y< -83: continue
		trunks.append(trunk)
	trunks.sort_custom(func(a,b):return a.distance_squared_to(Vector2(-35,-49))<b.distance_squared_to(Vector2(-35,-49)))
	for trunk in trunks:
		if town.woodland.logger.size()>=16: break
		_add_worksite("logger",trunk,1.35,1)
	# The same coordinates and sizes used to place the real outcrops.
	for spec in preload("res://scripts/world/ranch_pass.gd").CLAIM:
		var rock:=Vector2(spec[0],spec[1])-RL.CENTER
		if absf(rock.x)<17: continue
		_add_worksite("miner",rock,spec[2]+.9,4)

func _add_worksite(role:String,resource:Vector2,radius:float,limit:int) -> void:
	var inward:Vector2=resource.direction_to(VL.PLAZA)
	var sites:Array=town.woodland[role]
	for angle in [0.,1.,-1.,2.,-2.,PI]:
		var foot:Vector2=(resource+inward.rotated(angle)*radius).round()
		if not nav.is_open(foot) or sites.any(func(s):return s[0].distance_to(foot)<1.3): continue
		var path:PackedVector2Array=nav.path(VL.PLAZA,foot)
		if path.is_empty() or path[-1].distance_to(foot)>.5: continue
		sites.append([foot,resource])
		limit-=1
		if limit==0: break

## After loading: put everybody and everything where the rules say, at once.
func sync() -> void:
	_last_minute = clock.minute
	_plants_dirty = true
	_cart_s = -1.0
	for id in bodies:
		var v: Node3D = bodies[id]
		sync_presence(v)
		if v.is_inside_tree():
			v._place(true)
	_move_cart(0.0)
	_draw_crates()
	_moor()

func sync_presence(v):
	v.visible = int(v.person.arrives) <= town.day and not v.person.has("away") and not town.Freight.assigned(town,v.person)
	v.collision_layer = 2 if v.visible else 0
	if not v.visible:
		v.remove_from_group("humans")
	elif v.person.bonked <= 0.0 and not v.is_in_group("humans"):
		v.add_to_group("humans")

func _on_ground(local: Vector2) -> Vector3:
	var at := VL.at(local)
	at.y = ground_at(at.x, at.z)
	return at

## The floor under (x, z): porches, piers and house floors included. `near`: look for it
## around this height; without it, just above the land (so indoors means the floor, not the roof).
func ground_at(x: float, z: float, near := INF) -> float:
	var land: float = _terrain.ground_height(x, z)
	var from := (near if is_finite(near) else land + 0.9) + 1.2
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, land - 1.0, z), 1))
	return hit.position.y if not hit.is_empty() else land

# ---------------------------------------------------------------- every tick

func rollover() -> void:
	town.tick(0.0,maxf(0,1440.0-_last_minute))
	town.next_day()
	_last_minute = 0.0
	if raid.active:
		raid.started_at -= 1440
		raid._turned -= 1440

# Account for this frame's harvest and trade receipts before the payday signal spends them.
func advance_books() -> void:
	if town.day!=clock.day or clock.minute<=_last_minute: return
	var passed=clock.minute-_last_minute
	_last_minute=clock.minute
	town.civic.awake+=passed
	town.tick(0.,passed)
	town.minute=clock.minute

func _physics_process(dt: float) -> void:
	live = main.exploring or overhead
	if not live:
		_last_minute = clock.minute
		return
	var passed := maxf(clock.minute - _last_minute, 0.0)
	if town.day != clock.day:
		passed = 0.0
	_last_minute = clock.minute
	town.civic.awake += passed
	town.tick(dt, passed)
	town.minute = clock.minute
	_harbor_motion()
	player.burdened = carried > 0
	_move_cart(dt)
	if _waited > 0.0 and cart_node.global_position.distance_to(player.global_position) > 5.5:
		_waited = 0.0
	if _waited >= 100.0:
		_cart_body.collision_layer = 0   # brushing past, not shoving
	_plants_in -= dt
	if _plants_dirty or _plants_in <= 0.0:
		_draw_plants()
	_update_pickups(dt)

var _waited := 0.0                # seconds the player has stood in front of the horse

func _in_the_road() -> bool:
	if cart_node == null or not player.is_alive():
		return false
	var ahead: Vector3 = cart_node.to_local(player.global_position)
	if absf(ahead.x) > 1.2 or ahead.z < 0.0 or ahead.z > horse_ahead + 2.4 or absf(ahead.y) > 2.0:
		return false
	# She waits a moment, then comes through anyway: the ship won't be missed for anyone.
	_waited += get_physics_process_delta_time()
	if _waited > 2.5 and _waited < 100.0:
		_waited = 100.0
		main.hud.toast("The horse would like to get past, and has decided to")
	return _waited < 100.0

func _on_happened(kind: String, info: Dictionary) -> void:
	match kind:
		"stored", "loaded":
			var at := _store_at() if kind == "stored" else VL.at(town.cart_pos())
			Sfx.play(self, "thud", at + Vector3.UP, -9.0, 0.12, 30.0)
		"harvested", "planted":
			Sfx.play(self, "pluck", VL.at(town.plots[int(info.plot)].pos) + Vector3.UP, -9.0, 0.15, 26.0)
		"sold":
			Sfx.play(self, "cash", VL.at(VL.DOCK) + Vector3.UP, -7.0, 0.05, 40.0)
		"cart_built":
			_cart_s = -1.0
			_move_cart(0.0)
		"morning":
			guard_bananas = 0
			for id in bodies:
				bodies[id].fresh_morning()
			sync()

# ---------------------------------------------------------------- plants and crates

func _batch(list: Array, most: int, range_end: float) -> Array:
	var out: Array = []
	for part in list:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = most
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = part[2]
		node.custom_aabb = AABB(VL.at(Vector2(-40, -90)) - Vector3.UP * 12.0, Vector3(80, 40, 250))
		node.visibility_range_end = 0.0
		node.set_meta("range", range_end)
		add_child(node)
		out.append([node, part[1]])
	return out

static func _fill(batch: Array, spots: Array) -> void:
	for part in batch:
		var mm: MultiMesh = part[0].multimesh
		var n := mini(spots.size(), mm.instance_count)
		for i in n:
			mm.set_instance_transform(i, spots[i] * (part[1] as Transform3D))
		mm.visible_instance_count = n

func _draw_plants() -> void:
	_plants_dirty = false
	_plants_in = 4.0
	var spots: Array = [[], [], [], []]
	var beds: Array = []
	var starts := [0.0, 0.3, 0.66, 1.0, 1.3]
	for q in town.plots:
		var at := VL.at(q.pos)
		if not q.has("y"):
			q["y"] = _terrain.ground_height(at.x, at.z)
		at.y = q.y
		var turn := Basis(Vector3.UP, float(q.i) * 2.399)
		if q.planted:
			beds.append(Transform3D(turn.scaled(Vector3(.92,.65,.92)),at))
			# Only seedlings start small. Mature trees keep their canopy between bunches.
			var s := int(q.stage) if q.get("due",0) > 0 else maxi(2,int(q.stage))
			var within := clampf((float(q.growth) - starts[s]) / (starts[s + 1] - starts[s]), 0.0, 1.0)
			var factor := (lerpf(0.82, 1.1, within) if q.get("due",0)>0 else 1.0) * (1.0 + 0.07 * sin(q.i * 5.1))
			var variety=preload("res://scripts/town/lab_tree.gd").VARIETIES.keys().find(q.get("strain",""))
			if variety>0:
				factor*=.8+.05*variety
				turn=turn.scaled(Vector3(1.18 if variety%2 else .86,1.,1.18 if variety%2 else .86))
			q["canopy"] = _heights[s] * factor
			spots[s].append(Transform3D(turn.scaled(Vector3.ONE * factor), at))
		elif town.plot_owned and town.available(q.i):
			beds.append(Transform3D(turn, at))
	for s in 4:
		_fill(_plant_sets[s], spots[s])
	_fill(_mound_set, beds)

func _stack(base: Transform3D, i: int, across: int, deep: int) -> Transform3D:
	var layer := i / (across * deep)
	var k := i % (across * deep)
	return base * Transform3D(Basis(Vector3.UP, 0.05 * sin(i * 7.3)), Vector3((k % across - (across - 1) * 0.5) * 0.74, layer * 0.42, (k / across - (deep - 1) * 0.5) * 0.52))

var _stickers:Array[Label3D]=[]

func _packing_label(index:int,c:Dictionary,pose:Transform3D) -> void:
	if index>=_stickers.size():
		var tag:=Label3D.new()
		tag.font_size=32
		tag.pixel_size=.0019
		tag.outline_size=7
		tag.modulate=Color("ffe08b")
		tag.visibility_range_end=8.
		tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		add_child(tag)
		_stickers.append(tag)
	var label:=_stickers[index]
	var fruit:String=c.get("strain","")
	label.text="D%d • %s"%[1+floori(float(c.get("packed",c.born))/1440.),fruit if fruit!="" else "Gros Michel"]
	label.global_position=pose.origin+Vector3.UP*.43
	label.show()

func _process(_dt:float) -> void:
	# Sample the workers' finished hand poses once, after every physics step.
	if live and is_instance_valid(player) and not _crate_set.is_empty():
		_draw_crates()

func _draw_crates() -> void:
	var spots: Array = []
	var stored := []
	# The clerk carries a previously credited crate. Leave the receiving
	# shelf open until the instant he releases it, even at full capacity.
	var receiving:int=floor_art.bays.size()+9 if porter.visible and porter.parcel and porter.parcel.visible else -1
	var bed := (cart_node.global_transform if cart_node else Transform3D.IDENTITY) * Transform3D(Basis(Vector3.UP, PI * 0.5), cart_bed)
	var pile := Transform3D(Basis(Vector3.UP, PI * 0.5), _shipped_at())
	var n := {"store": 0, "cart": 0, "sold": 0}
	var held := {}
	var tags:=0
	for c in town.crates:
		var before:=spots.size()
		match String(c.at):
			"loose":
				if not c.has("y") or c.get("y_at") != c.pos:
					var at := VL.at(c.pos)
					c["y"] = ground_at(at.x, at.z)
					c["y_at"] = c.pos
				spots.append(Transform3D(Basis(Vector3.UP, float(c.id)), Vector3(VL.at(c.pos).x, c.y, VL.at(c.pos).z)))
			"store":
				if n.store<floor_art.display_slots() and n.store!=receiving:
					var pose=floor_art.stow(n.store)
					stored.append(pose)
					if player and player.global_position.distance_squared_to(pose.origin)<64. and tags<6:
						_packing_label(tags,c,pose)
						tags+=1
				n.store += 1
			"cart":
				spots.append(_stack(bed, n.cart, 3, 2))
				n.cart += 1
			"pack":
				var index=int(held.get("pack",0))
				held.pack=index+1
				var mount=main.company.scene.pony if main.company.riding else main.survivor
				var offset=Vector3(-.64 if index==0 else .64,.86,-.3) if main.company.riding else Vector3(0,.79+.41*index,.43)
				spots.append(Transform3D(mount.global_basis.orthonormalized(),mount.global_position+mount.global_basis.orthonormalized()*offset))
			"hands":
				var i: int = held.get(c.by, 0)
				held[c.by] = i + 1
				if bodies.has(c.by):
					if i<2: spots.append(bodies[c.by].carry_spot(i))
				elif int(c.id) == carried:
					spots.append(_in_front_of_player())
			"soldier":
				var who = c.get("soldier")
				if is_instance_valid(who):
					var i: int = held.get(who, 0)
					held[who] = i + 1
					var b := Basis(Vector3.UP, who.visual.rotation.y + PI)
					spots.append(Transform3D(b, who.global_position + b * Vector3(0, 1.0 + 0.42 * i, 0.5)))
			"sold":  # The export crane handles staged ship cargo.
				if int(c.day) == town.day and n.sold < 30:
					spots.append(_stack(pile, n.sold, 3, 2))
					n.sold += 1
		if spots.size()>before and before<80 and player and player.global_position.distance_squared_to(spots[-1].origin)<64.:
			_packing_label(tags,c,spots[-1])
			tags+=1
	for i in range(tags,_stickers.size()): _stickers[i].hide()
	spots.append_array(stored)
	_fill(_crate_set, spots)

func _store_at() -> Vector3:
	if main.standalone and town.storage_sites:
		return _on_ground(town.storage_sites[0])
	if not has_meta("store"):
		set_meta("store", _on_ground(VL.STOREHOUSE))
	return get_meta("store")

func _shipped_at() -> Vector3:
	if not has_meta("shipped"):
		set_meta("shipped", _on_ground(SHIPPED))
	return get_meta("shipped")

func _in_front_of_player() -> Transform3D:
	var yaw: float = player.visual.rotation.y + PI
	var b := Basis(Vector3.UP, yaw)
	return Transform3D(b, player.global_position + b * Vector3(0.0, 0.95, 0.46))

# ---------------------------------------------------------------- the cart

func _build_cart() -> void:
	cart_node = Node3D.new()
	cart_node.name = "Cart"
	add_child(cart_node)
	var cart_art := Art.cart()
	cart_node.add_child(cart_art)
	for mark: Node3D in cart_art.find_children("*", "Node3D", true, false):
		var spot: Vector3 = cart_art.transform * _within(mark, cart_art)
		match String(mark.name).to_lower():
			"seat": seat = spot - Vector3.UP * HIP
			"bed": cart_bed = spot
			"horse": horse_ahead = spot.z
	horse_node = Art.horse()
	horse_node.position.z = horse_ahead
	cart_node.add_child(horse_node)
	if ResourceLoader.exists(HORSE_RIG) and Art.has(Art.PROPS + "horse.glb"):
		_horse_rig = load(HORSE_RIG).new()
		horse_node.add_child(_horse_rig)
		_horse_rig.setup(horse_node)
	for n in cart_node.find_children("*heel*", "Node3D", true, false):
		if not n.get_parent().name.to_lower().contains("heel"):
			_wheels.append(n)
	for n in horse_node.find_children("leg_*", "Node3D", true, false):
		if _horse_rig == null:
			_legs.append(n)
	_cart_body = AnimatableBody3D.new()
	_cart_body.collision_layer = CART_LAYER
	_cart_body.collision_mask = 0
	_cart_body.sync_to_physics = false
	for box in [[Vector3(1.7, 1.3, 2.5), Vector3(0, 0.65, -0.1)], [Vector3(0.7, 1.7, 2.2), Vector3(0, 0.85, horse_ahead)]]:
		var shape := BoxShape3D.new()
		shape.size = box[0]
		var c := CollisionShape3D.new()
		c.shape = shape
		c.position = box[1]
		_cart_body.add_child(c)
	cart_node.add_child(_cart_body)
	cart_node.visible = false

static func _within(n: Node3D, top: Node3D) -> Vector3:
	var at := n.position
	var up := n.get_parent()
	while up != top and up is Node3D:
		at = (up as Node3D).transform * at
		up = up.get_parent()
	return at

func _move_cart(dt: float) -> void:
	var built: bool = town.cart.built
	cart_node.visible = built
	_cart_body.collision_layer = CART_LAYER if built else 0
	if not built:
		return
	var s := float(town.cart.s)
	var rolled := absf(s - _cart_s) if _cart_s >= 0.0 else 0.0
	var first := _cart_s < 0.0
	_cart_s = s
	if _horse_rig and dt > 0.0:
		_horse_rig.update(rolled / dt, dt)
	if rolled <= 0.0 and not first and town.cart.state == "parked":
		return
	var at := VL.at(town.cart_pos())
	var ahead: Vector2 = town.cart_heading()
	var fwd := VL.at(town.cart_pos() + ahead * horse_ahead)
	at.y = ground_at(at.x, at.z, cart_node.position.y if not first else INF)
	fwd.y = ground_at(fwd.x, fwd.z, cart_node.position.y if not first else INF)
	var want := Basis.looking_at(fwd - at, Vector3.UP, true)
	cart_node.position = at if first else cart_node.position.lerp(at, 0.35)
	cart_node.basis = want if first else cart_node.basis.slerp(want, 1.0 - exp(-4.5 * dt)).orthonormalized()
	for w in _wheels:
		w.rotate_object_local(Vector3.RIGHT, rolled / (0.6 if _horse_rig else 0.55))
	if not _legs.is_empty():
		for i in _legs.size():
			_legs[i].rotation.x = 0.5 * sin(s * 2.6 + (PI if i in [1, 2] else 0.0)) if rolled > 0.0 else lerpf(_legs[i].rotation.x, 0.0, 0.2)
	_clop -= rolled
	if rolled > 0.0 and _clop <= 0.0:
		_clop = 0.85
		Sfx.play(self, "clop", fwd, -8.0, 0.15, 45.0)

# ---------------------------------------------------------------- dropped bananas

## A handful of loose bananas to walk over: `shots` more for your guns.
func drop_bananas(at: Vector3, shots: int) -> void:
	if shots <= 0:
		return
	var node := Node3D.new()
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = Bananas.banana()
		m.scale = Vector3.ONE * 1.6
		m.position = Vector3(0.09 * (i - 1), 0.05, 0.05 * (i % 2))
		m.rotation = Vector3(0, 0.9 * i, 0.2)
		node.add_child(m)
	add_child(node)
	node.global_position = Vector3(at.x, ground_at(at.x, at.z, at.y), at.z)
	_pickups.append([node, shots, PICKUP_LIFE])

func _update_pickups(dt: float) -> void:
	for p in _pickups.duplicate():
		p[2] -= dt
		var near: bool = not player.dead and p[0].global_position.distance_to(player.global_position) < 1.7 and not player.weapons.is_empty()
		if near:
			player.add_ammo("bananas", int(p[1]))
			main.hud.toast("+%d bananas" % int(p[1]))
			Sfx.play(self, "pluck", p[0].global_position, -6.0, 0.1, 20.0)
		if near or p[2] <= 0.0:
			p[0].queue_free()
			_pickups.erase(p)

# ---------------------------------------------------------------- the dock

func _build_dock() -> void:
	if not Art.has(Art.VILLAGE + "pier.glb") and get_tree().get_nodes_in_group("pier").is_empty():
		var start := VL.DOCK + Vector2(0.0, 4.0)
		var pier := Art.pier(VL.PIER_END.y + 3.0 - start.y)
		add_child(pier)
		var at := VL.at(start)
		at.y = _terrain.ground_height(at.x, at.z) + 0.3
		for z in range(int(start.y), int(VL.PIER_END.y) + 3, 2):
			var p := VL.at(Vector2(start.x, z))
			at.y = maxf(at.y, _terrain.ground_height(p.x, p.z) + 0.12)
		pier.position = at
	if not Art.has(Art.VILLAGE + "steamship.glb") and get_tree().get_nodes_in_group("steamship").is_empty():
		ship = Art.ship()
		add_child(ship)
		ship.position = VL.at(VL.SHIP) + Vector3.UP * (0.4 - RL.HILL)
	else:
		ship = get_tree().get_first_node_in_group("steamship")

const Ships=preload("res://scripts/world/industrial_ships.gd")
const ANCHORAGE := [Vector2(-13,13),Vector2(16,26),Vector2(-13,39),Vector2(16,52),Vector2(-13,65)]
var _fleet: Array = []
var _hulls: Dictionary = {}
var _moored: Array = []

func _moor() -> void:
	if not is_instance_valid(ship) or not ship is MeshInstance3D: return
	var kinds:Array=town.trade.fleet()
	if kinds==_moored:
		_harbor_motion()
		return
	_moored=kinds.duplicate()
	while not _fleet.is_empty() and _fleet.size()>kinds.size()-1: _fleet.pop_back().queue_free()
	for i in kinds.size():
		var kind:String=kinds[i]
		if not _hulls.has(kind):
			_hulls[kind]=preload("res://scripts/world/village.gd").mesh_of("boat_"+kind)
		if _fleet.size()<i:
			var other:=MeshInstance3D.new()
			add_child(other)
			other.global_basis=ship.global_basis
			_fleet.append(other)
		var hull:MeshInstance3D=ship if i==0 else _fleet[i-1]
		hull.mesh=_hulls[kind]
		hull.set_meta("class",kind)
		var body:=hull.get_node_or_null("Solid") as StaticBody3D
		if not body:
			body=StaticBody3D.new()
			body.name="Solid"
			body.collision_mask=0
			hull.add_child(body)
		var collider:CollisionShape3D
		if body.get_child_count()>0: collider=body.get_child(0)
		else:
			collider=CollisionShape3D.new()
			collider.shape=BoxShape3D.new()
			body.add_child(collider)
		collider.name="CollisionShape3D"
		var size:Vector3=Ships.DIMENSIONS[kind]
		collider.shape.size=size
		collider.position.y=size.y*.5-(.95 if kind in ["freighter","liner"] else .75)
		body.set_meta("impact_surface","wood" if kind=="schooner" else "metal")
	_harbor_motion()

# All hulls leave east along separate parallel channels. Vessel position
# derives from absolute sailing times, including after loading a save.
func _harbor_motion() -> void:
	if _moored.is_empty() or not is_instance_valid(ship): return
	var stamp:float=town.trade.now()
	var home:=VL.at(VL.SHIP)
	home.y=RL.SEA
	for i in _moored.size():
		var hull:MeshInstance3D=ship if i==0 else _fleet[i-1]
		var offset:Vector2=Vector2.ZERO if i==0 else ANCHORAGE[i-1]
		var berth:=home+Vector3(offset.x,0,offset.y)
		var away:=0.
		for v in town.trade.voyages:
			if int(v.get("hull",-1))!=i or stamp<float(v.sail) or stamp>float(v.arrive): continue
			away=clampf(minf(stamp-v.sail,v.arrive-stamp)/30.,0.,1.)
			break
		hull.visible=away<1.
		hull.get_node("Solid").collision_layer=1 if hull.visible else 0
		hull.global_position=berth+Vector3.RIGHT*away*180.

## Where you step off (world).
func pier_end() -> Vector3:
	var at := VL.at(VL.PIER_END)
	at.y = ground_at(at.x, at.z, 3.0) + 0.1
	return at

func save_state() -> Dictionary:
	var data:={"town": town.save_state(), "raid": raid.save_state(), "guard_bananas": guard_bananas}
	if raid.active and town.civic.has("estate"):
		data.injuries={}
		for id in bodies:
			var h:Node=bodies[id].health
			if not h.dead and (h.health<h.max_health or h.armor<h.max_armor):
				data.injuries[id]=[h.health,h.armor]
	return data

func spawn_worker(p:Dictionary) -> void:
	var v:=Villager.new()
	v.setup(town,self,p)
	add_child(v)
	bodies[p.id]=v

func load_state(s: Dictionary) -> void:
	carried = 0
	for p in _pickups:
		p[0].queue_free()
	_pickups.clear()
	town.load_state(s.get("town", {}))
	guard_bananas = int(s.get("guard_bananas", 0))
	raid.load_state(s.get("raid", {}))
	# The rules keep the same dictionaries only within one game: point the bodies at the new ones.
	for id in bodies.keys():
		if id.begins_with("new"):
			bodies[id].queue_free()
			bodies.erase(id)
	for p in town.people:
		if not bodies.has(p.id): spawn_worker(p)
	for id in bodies:
		bodies[id].adopt(town.person(id))
		if raid.active and town.civic.has("estate") and s.get("injuries",{}).has(id):
			var h:Node=bodies[id].health
			h.health=clampf(s.injuries[id][0],.01,h.max_health)
			h.armor=clampf(s.injuries[id][1],0.,h.max_armor)
	sync()
