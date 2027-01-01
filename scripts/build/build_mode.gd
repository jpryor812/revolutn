extends Node3D
## Workshop-style build mode: aim to place a snapped ghost piece, aim at a piece to scrap it.
##
## Controls (while active): LMB place · R scrap · Q/E rotate furniture ·
## mouse wheel or 1-9 choose piece · H shelter overlay · B leave.

const Catalog := preload("res://scripts/build/piece_catalog.gd")
const BuildableScript := preload("res://scripts/build/buildable.gd")
const REACH := 16.0
signal constructed

var grid: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var enabled := false
var pieces: Array = []
var selected := 0
const COLUMNS := 5
var material := 0
const Designs=preload("res://scripts/build/designs.gd")
var moving_piece
var history=[]
var confirm_plan=""
var floor_override=-1
var precision=false
var roofs_hidden=false

func reset_edit():
	moving_piece=null
	floor_override=-1
	confirm_plan=""
	if roofs_hidden: toggle_roofs()
	clear_hover()

func toggle_roofs():
	roofs_hidden=not roofs_hidden
	for p in grid.slabs.values():
		if p.def.role=="roof":
			p.visible=not roofs_hidden
			p.collision_layer=0 if roofs_hidden else 1
	hud.toast("Roof view off" if roofs_hidden else "Roofs visible")

func copy_piece(move:bool):
	if move and is_instance_valid(moving_piece):
		moving_piece=null
		hud.toast("Move cancelled")
		return
	if not is_instance_valid(hovered) or not hovered.player_built: return
	material=maxi(0,Catalog.MATERIALS.find(hovered.def.material))
	pieces=Catalog.menu(material)
	var idx=pieces.find_custom(func(x):return x.id==hovered.def.id)
	if idx<0:
		material=0
		pieces=Catalog.pieces()
		idx=pieces.find_custom(func(x):return x.id==hovered.def.id)
	if idx<0: return
	rotation_steps=hovered.rotation_steps
	select(idx)
	if move: moving_piece=hovered
	if enabled:
		hud.set_build_mode(true,pieces,selected,live_menu!=null)
		if live_menu: live_menu.follow_piece()
	hud.toast("Click to move for free • V cancels" if move else "Click to build another")

func relocate():
	var p=moving_piece
	if not is_instance_valid(p) or p.is_queued_for_deletion() or p.def.id!=current_def().id:
		moving_piece=null
		return
	var old=p.key
	var turn=p.rotation_steps
	grid.unregister(p)
	p.key=target.key
	p.level=p.key.z
	p.rotation_steps=rotation_steps
	grid.register(p)
	if grid.unsupported_pieces():
		grid.unregister(p)
		p.key=old
		p.level=old.z
		p.rotation_steps=turn
		grid.register(p)
		hud.toast("This move would remove structural support")
		return
	p.global_transform=target.transform
	p.set_meta("offset",target.get("offset",[0,0]))
	grid.recompute_shelter()
	moving_piece=null
	target={}
	hud.toast("Moved • no charge")


## A job for another village (competition.gd): one piece, placed freely inside the marked ring, or
## snapped onto the broken thing for a repair. {} for ordinary building at home.
var job: Dictionary = {}

func start_job(next: Dictionary) -> void:
	if enabled: set_enabled(false)
	job = next
	set_enabled(true)

func _nearby_job() -> Dictionary:
	var co = get_parent().get("company")
	return co.competition.nearby_job() if co and co.competition else {}

func _job_target(hit: Dictionary) -> void:
	var at: Vector3 = job.at
	var point: Vector3 = at if job.repair else hit.position
	var work = hit.collider.get_meta("work") if job.has("remove") and hit.collider is Node and hit.collider.has_meta("work") else null
	if work != null:   # one you built earlier: R takes it down
		target = {"slot": "job", "key": null, "work": work, "transform": Transform3D(Basis.IDENTITY, hit.position), "reason": "R  take it down and get the materials back"}
		return
	if job.has("remove"):   # defenses line up with each other
		point.x = snappedf(point.x, 1.0)
		point.z = snappedf(point.z, 1.0)
		point.y = get_parent().world.terrain.ground_height(point.x, point.z)
	var xform := Transform3D(Basis(Vector3.UP, rotation_steps * PI * 0.5), point)
	var reason := ""
	if Vector2(hit.position.x - at.x, hit.position.z - at.z).length() > float(job.ring):
		reason = "Aim at the yellow marker" if job.repair else ("Too far from the village flag" if job.has("remove") else "Build inside the yellow ring")
	elif not job.repair and hit.normal.y < 0.75:
		reason = "Find flatter ground"
	elif not job.repair and _job_blocked(xform):
		reason = "Blocked"
	elif not Inventory.can_afford(current_def().cost):
		reason = "Need %s (Captain Hale sells supplies)" % Inventory.format_cost(Inventory.missing(current_def().cost))
	target = {"slot": "job", "key": null, "transform": xform, "reason": reason}

## Aiming at a knocked-about Peel turret repairs it instead of building.
const TURRET_REPAIR := {"scrap_metal": 3, "wood": 2}

func _repair_target(piece) -> void:
	var stock = supplies(piece.global_transform)
	var bill=piece.repair_cost() if piece.track_damage else TURRET_REPAIR
	var reason="" if stock.can_afford(bill) else "Repair needs %s" % Inventory.format_cost(stock.missing(bill))
	if piece.track_damage and not get_parent().estate.planning(): reason="Repair during planning"
	target = {"slot":"repair","key":null,"piece":piece,"transform":piece.global_transform,"reason":reason,"bill":bill}

func turret_broke(piece) -> void:
	if player and player.active: hud.toast("%s broken!  Repair it in build mode (B)" % piece.display_name())

func _job_blocked(xform: Transform3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.8, 1.4)
	query.shape = shape
	query.transform = xform.translated(Vector3.UP * 1.1)
	query.collision_mask = 1 | 2
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func change_material() -> void:
	if not job.is_empty(): return
	var id: String = current_def().base_id
	if live_menu and (live_menu.is_purchase() or id=="cottage" or id in Catalog.Services): return
	material = (material+1)%Catalog.MATERIALS.size()
	pieces = Catalog.menu(material)
	var index := pieces.find_custom(func(d):return d.base_id==id)
	select(maxi(index,0))
	if enabled:
		hud.set_build_mode(true,pieces,selected,live_menu!=null)
		if live_menu: live_menu.follow_piece()

## Up/down moves between rows of the menu (walls, homes, defense, food, water...).
func change_row(step: int) -> void:
	if not job.is_empty():
		select(selected + step)
		return
	var rows: Array = []
	for d in pieces:
		if not rows.has(int(d.get("row", 0))): rows.append(int(d.get("row", 0)))
	var here: int = rows.find(int(current_def().get("row", 0)))
	var want: int = rows[posmod(here + step, rows.size())]
	var first := pieces.find_custom(func(d): return int(d.get("row", 0)) == want)
	select(maxi(first, 0))

## The row name and "piece k of n" inside it, for labels.
func row_info(index: int) -> Array:
	var r: int = int(pieces[index].get("row", 0)) if index < pieces.size() else 0
	var members: Array = []
	for i in pieces.size():
		if int(pieces[i].get("row", 0)) == r: members.append(i)
	return [Catalog.ROWS[r], members.find(index) + 1, members.size()]

func navigate(code: Key) -> bool:
	if live_menu and code in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]: return live_menu.navigate(code)
	match code:
		KEY_LEFT: select(selected-1)
		KEY_RIGHT: select(selected+1)
		KEY_UP: change_row(-1)
		KEY_DOWN: change_row(1)
		KEY_M: change_material()
		KEY_V: copy_piece(true)
		KEY_C: copy_piece(false)
		KEY_G:
			precision=not precision
			hud.toast("Free furniture placement" if precision else "Snap to grid")
		KEY_F6: hud.toast(Designs.record(self))
		KEY_F7: hud.toast(Designs.stamp(self))
		KEY_Z:
			while history:
				var batch=history.pop_back()
				var valid=batch.filter(func(p):return is_instance_valid(p) and not p.is_queued_for_deletion())
				if not valid: continue
				for p in valid:
					if not p.is_queued_for_deletion():
						_set_hover(p)
						scrap()
				break
		KEY_J: toggle_roofs()
		KEY_HOME: floor_override=-1
		KEY_PAGEUP,KEY_PAGEDOWN:
			floor_override=maxi(-1,floor_override+(1 if code==KEY_PAGEUP else -1))
			hud.toast("Auto floor" if floor_override<0 else "Floor %d"%floor_override)
		KEY_DELETE: scrap()
		_: return false
	return true
var rotation_steps := 0
var target: Dictionary = {}
var hovered = null
var ghost: Node3D
var ghost_material: StandardMaterial3D

func setup(build_grid: Node3D, survivor: CharacterBody3D, game_hud: CanvasLayer) -> void:
	grid = build_grid
	player = survivor
	hud = game_hud
	add_to_group("build_mode")
	pieces = Catalog.pieces()
	ghost_material = StandardMaterial3D.new()
	ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost = Node3D.new()
	ghost.name = "BuildGhost"
	ghost.visible = false
	add_child(ghost)
	_rebuild_ghost()

const VL=preload("res://scripts/world/village_layout.gd")
func suggest_cottage() -> void:
	var main=get_parent()
	if main.standalone and main.estate.state.get("intro",false):
		var goal=main.estate.Opening.step(main.estate)[0]
		if goal in ["House","Storage"]:
			material=0
			pieces=Catalog.pieces()
			select(pieces.find(Catalog.get_def("cottage" if goal=="House" else "warehouse")))
			rotation_steps=1
			return
	var campaign=get_parent().get("campaign")
	if campaign==null: return
	var q=campaign.quests
	if q.current()=="alcazar" and q.heard("alcazar") and not q._house_ready():
		material=0
		pieces=Catalog.pieces()
		select(pieces.find(Catalog.get_def("cottage")))
		rotation_steps=1

# The home builder owns movement and placement throughout browsing.
# Mission work sites and the exploration campaign retain their own tools.
var live_menu

func set_enabled(on: bool) -> void:
	if not on and live_menu:
		live_menu.detach()
		live_menu=null
	if on:
		if job.is_empty(): job = _nearby_job()
		if job.is_empty(): suggest_cottage()
		else:
			pieces = job.get("defs", [job.get("def", {})])
			rotation_steps = 0
			select(0)
	elif not job.is_empty():
		job = {}
		pieces = Catalog.pieces()
		select(0)
	enabled = on
	ghost.visible = false
	target = {}
	if not on:
		reset_edit()
		grid.set_overlay_visible(false)
	var main=get_parent()
	if on and not job and main.standalone and main.estate.planning() and main.estate.t.plot_owned and not main.management.active:
		live_menu=main.management.field
	hud.set_build_mode(on, pieces, selected,live_menu!=null)
	if on and live_menu: live_menu.attach()

func current_def() -> Dictionary:
	if selected>=pieces.size():return {}
	return priced(pieces[selected])

func priced(def:Dictionary) -> Dictionary:
	var game=get_parent()
	if game and game.get("campaign") and game.campaign.town and game.campaign.town.learned(10):
		def=def.duplicate(true)
		for k in def.cost:def.cost[k]=maxi(1,roundi(def.cost[k]*.85))
	if game and game.get("campaign") and game.campaign.town and game.campaign.town.civic.get("profession_perks",{}).has("builder") and def.get("price",0)>0:
		def=def.duplicate(true)
		def.price=roundi(def.price*.9)
	return def

func select(index: int) -> void:
	if pieces.is_empty():
		return
	moving_piece=null
	selected = posmod(index, pieces.size())
	target = {}
	_rebuild_ghost()
	if enabled: hud.set_selected(selected)

func _rebuild_ghost() -> void:
	for child in ghost.get_children():
		child.queue_free()
	if not current_def().is_empty():
		Catalog.build_meshes(ghost, current_def(), ghost_material)

const Pad = preload("res://scripts/core/gamepad.gd")
var _r2_down := false

func _input(event: InputEvent) -> void:
	if enabled and event is InputEventKey and event.pressed and not event.echo and navigate(event.physical_keycode):
		get_viewport().set_input_as_handled()
		return
	if enabled and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		_pad_input(event)
		return
	# Handled in _input so the click that places a piece isn't swallowed by the player's mouse capture.
	if live_menu and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED: return
	if not enabled or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if live_menu: live_menu.commit()
		else: place()
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
		change_row(-1)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		change_row(1)

## Controller in build mode: R2 place, Square scrap, L1/R1 rotate, D-pad left/right
## choose a piece, D-pad up toggles the shelter view.
func _pad_input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and event.axis == Pad.R2:
		var down: bool = event.axis_value > Pad.TRIGGER_DOWN
		if down and not _r2_down:
			if live_menu: live_menu.commit()
			else: place()
		_r2_down = down
		return
	if not event is InputEventJoypadButton or not event.pressed:
		return
	match event.button_index:
		Pad.SQUARE:
			scrap()
		Pad.L1:
			rotation_steps -= 1
		Pad.R1:
			rotation_steps += 1
		Pad.DPAD_LEFT:
			select(selected - 1)
		Pad.DPAD_RIGHT:
			select(selected + 1)
		Pad.DPAD_UP:
			grid.set_overlay_visible(not grid.overlay_visible)

func _unhandled_input(event: InputEvent) -> void:
	if live_menu and event is InputEventKey and event.physical_keycode>=KEY_1 and event.physical_keycode<=KEY_9: return
	if not enabled or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_R:
			scrap()
		KEY_Q:
			rotation_steps -= 1
		KEY_E:
			rotation_steps += 1
		KEY_H:
			grid.set_overlay_visible(not grid.overlay_visible)
		_:
			var n: int = event.physical_keycode - KEY_1
			if n >= 0 and n < 9 and n < pieces.size():
				select(n)

func _physics_process(_delta: float) -> void:
	if enabled:
		_update_aim()

func _update_aim() -> void:
	if live_menu and live_menu.is_purchase():
		_set_hover(null)
		target={}
		ghost.visible=false
		hud.set_hover("",live_menu.preview_purchase())
		return
	var camera: Camera3D = player.player_camera
	var centre := get_viewport().get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(centre)
	var direction := camera.project_ray_normal(centre)
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * REACH, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_set_hover(null)
		target = {}
		ghost.visible = false
		hud.set_hover("", "")
		return
	var piece = buildable_from(hit.collider)
	_set_hover(piece if piece and piece.player_built else null)
	_compute_target(hit, piece, direction)
	if not target.is_empty():
		ghost.global_transform = target.transform
		ghost.visible = not target.has("work")
		var ok: bool = target.reason == ""
		ghost_material.albedo_color = Color(0.35, 1.0, 0.5, 0.45) if ok else Color(1.0, 0.3, 0.25, 0.45)
	else:
		ghost.visible = false
	var hover_text := ""
	if piece and piece.player_built:
		if piece.is_turret(): hover_text = "%d of %d hits left   ·   %d bananas   ·   " % [int(piece.health), int(piece.max_health), piece.rounds]
		hover_text += "%s   ·   R  scrap  →  %s" % [piece.display_name(), Inventory.format_cost(piece.scrap_yield())]
	var def := current_def()
	var status: String = "" if target.is_empty() else (target.reason if target.reason != "" else "LMB  build %s  (%s)" % [def.name, Inventory.price_text(def)])
	if target.get("slot", "") == "repair":
		ghost.visible = false
		if target.reason == "": status = "LMB  %s  (%s)" % ["rebuild" if target.piece.health<=0 else "repair",Inventory.format_cost(target.bill)]
	hud.set_hover(hover_text, status)

func buildable_from(node) -> Node:
	while node:
		if node.get_script() == BuildableScript:
			return node
		node = node.get_parent()
	return null

func _set_hover(piece) -> void:
	if piece == hovered:
		return
	if hovered and is_instance_valid(hovered):
		hovered.set_highlighted(false)
	hovered = piece
	if hovered:
		hovered.set_highlighted(true)

func _compute_target(hit: Dictionary, piece, ray: Vector3) -> void:
	if not job.is_empty():
		_job_target(hit)
		return
	if piece and piece.repairable() and piece.health < piece.max_health:
		_repair_target(piece)
		return
	var def := current_def()
	var point: Vector3 = hit.position
	if def.shape=="cottage" and point.distance_to(VL.at(VL.LOT))<5.5:
		point=VL.at(VL.LOT)
	var normal: Vector3 = hit.normal
	var on_grid: bool = piece != null and piece.slot != "free"
	var surface: int = piece.level if on_grid else grid.level_of(point.y)
	var flat_ray := Vector3(ray.x, 0, ray.z).normalized()
	var slot: String = def.slot
	if def.shape in ["pump","cottage"]: surface = 0
	var key
	match slot:
		"edge":
			key = piece.key if on_grid and piece.slot == "edge" else grid.nearest_edge(point, surface)
			# Aiming a stone wall at one that's already there puts it on top.
			var there = grid.edges.get(key)
			if def.stacks and there != null and there.def.get("stacks", false):
				key = grid.above(key)
		"cell":
			if on_grid and piece.def.shape == "stairs":
				# Aim at the staircase with a floor to snap a landing beyond the top step.
				var top: Vector3i = grid.stair_end(piece.key,piece.rotation_steps)
				key = top + (top - piece.key) + Vector3i(0,0,1)
			elif on_grid and piece.slot == "cell" and def.role == "roof" and piece.level==0:
				key = Vector3i(piece.key.x,piece.key.y,1)
			elif on_grid and piece.slot == "cell":
				# Aiming at an existing floor or roof extends it in the direction you're looking.
				var step := Vector2i(signi(roundi(flat_ray.x)), 0) if absf(flat_ray.x) > absf(flat_ray.z) else Vector2i(0, signi(roundi(flat_ray.z)))
				var s: Vector3i = piece.key
				key = Vector3i(s.x + step.x, s.y + step.y, s.z)
			else:
				var probe := point if normal.y > 0.7 else point - flat_ray * 0.3
				var c: Vector2i = grid.cell_of(probe)
				key = Vector3i(c.x, c.y, surface + 1 if def.role == "roof" else surface)
		"furniture":
			var c: Vector2i = grid.cell_of(point)
			key = Vector3i(c.x, c.y, surface)
	if floor_override>=0 and def.shape not in ["pump","cottage"]: key.z=floor_override
	var xform := piece_transform(def,slot,key,rotation_steps)
	var shift_xz=[0.,0.]
	if precision and slot=="furniture" and def.shape not in ["pump","stairs","cottage"]:
		shift_xz=[clampf(point.x-xform.origin.x,-.8,.8),clampf(point.z-xform.origin.z,-.8,.8)]
		xform.origin+=Vector3(shift_xz[0],0,shift_xz[1])
	var moving=is_instance_valid(moving_piece) and moving_piece.def.id==def.id
	var reason := ""
	if grid.is_occupied(slot, key):
		reason = "Already two high" if grid.is_upper(slot, key) and def.stacks else "Space taken"
	elif Road.north(xform.origin) and not grid.north_allowed:
		reason = "Visit Doña Luz to get building rights"
	elif Road.north(xform.origin) and reserved(xform.origin):
		reason = "Reserved by the council"
	elif def.shape == "pump":
		reason = pump_problem(xform)
	elif def.shape == "stairs" and not stair_clear(key):
		reason = "Stairs need two clear cells with open space overhead"
	elif slot == "cell" and key.z>0 and grid.over_stairwell(key):
		reason = "Leave the stairwell open"
	elif not grid.in_territory(slot, key):
		reason = "Outside the village"
	elif not grid.has_support(slot, key):
		reason = "Needs support: build walls or a floor first"
	elif slot == "cell" and grid.is_occupied("furniture",key):
		reason = "Move the furniture first"
	if Catalog.Services.has(def.shape):
		var rank_needed:int=def.rank
		var cm=get_parent().campaign.community
		var shops=preload("res://scripts/town/shops.gd")
		var why=shops.lock_reason(def.shape,cm.progress().level,cm.rank("Builder"))
		if why!="": reason=why
		elif def.shape=="rack" and cm.t.storage_limit()==0: reason="Build a warehouse first"
		elif def.shape=="industrial" and cm.count("icehouse")==0: reason="Power an icehouse first"
		elif def.shape in ["vents","icehouse"] and cm.t.storage_limit()==0: reason="Build a warehouse first"
		elif def.shape=="icehouse" and cm.count("vents")==0: reason="Build ventilation first"
		elif def.shape=="ice_hold" and cm.t.trade.owned.has("ice"): reason="Fleet already equipped"
		elif cm.rank("Builder")<rank_needed: reason="Unlock Industrialist level %d in L → Skills"%rank_needed
		elif Road.north(xform.origin): reason="Capital improvement only"
		elif key.z!=0: reason="Place on the ground"
	if reason=="" and def.shape=="cottage":
		if VL.FIELD.grow(3.).has_point(Vector2(xform.origin.x,xform.origin.z)-VL.RL.CENTER): reason="Keep the field clear"
		for piece_here in grid.all_pieces():
			if piece_here==moving_piece: continue
			var offset:Vector3=piece_here.global_position-xform.origin
			if maxf(absf(offset.x),absf(offset.z)) < (6. if piece_here.def.shape=="cottage" else 3.6):
				reason="Cottage needs an open plot"
				break
	elif reason=="":
		for home in grid.furniture.values():
			if home.def.shape!="cottage": continue
			var offset:Vector3=home.global_position-xform.origin
			if maxf(absf(offset.x),absf(offset.z))<3.5: reason="Cottage occupies this plot"
	if reason == "" and _blocked_by_world(def, xform):
		reason = "Blocked"
	elif reason == "" and def.shape!="pump" and _ground_drops_away(slot, key, xform):
		reason = "Ground drops away here"
	elif reason == "" and not moving and not supplies(xform).can_afford(def.cost):
		reason = "Need %s" % Inventory.format_cost(supplies(xform).missing(def.cost))
	elif reason == "" and not moving and int(def.get("price", 0)) > 0 and _town() and _town().money < int(def.price):
		reason = "Need $%d" % int(def.price)
	elif reason == "" and not moving and not _parts_missing(def).is_empty():
		reason = "Need %s (take apart watches and necklaces at the workbench)" % Inventory.parts_text(_parts_missing(def))
	elif reason == "" and String(def.base_id) in Community.POWERED and get_parent().get("campaign"):
		reason = get_parent().campaign.community.wire_problem(xform.origin,def.base_id,moving_piece)
	target = {"offset":shift_xz,"slot": slot, "key": key, "transform": xform, "reason": reason}

const Road = preload("res://scripts/world/north_road.gd")
func supplies(xform: Transform3D) -> Node:
	if Road.north(xform.origin) and get_parent().get("company"): return get_parent().company.stock
	return Inventory

func reserved(at: Vector3) -> bool:
	var q:=Vector2(at.x,at.z)-Road.CENTER
	return absf(q.x)<2. or q.length()<5. or Rect2(6,-21,18,16).has_point(q) or q.distance_to(Road.MILL)<6. or q.distance_to(Road.DEPOT)<3. or q.distance_to(Vector2(22,-26))<5. or q.distance_to(Vector2(-5,12))<3.

func piece_transform(def: Dictionary,slot: String,key,turn: int) -> Transform3D:
	var xf: Transform3D = grid.slot_transform(slot,key,turn)
	if def.shape == "pump":
		xf.origin.y = get_parent().world.terrain.ground_height(xf.origin.x,xf.origin.z)
	return xf

func stair_clear(key: Vector3i) -> bool:
	var end: Vector3i = grid.stair_end(key,rotation_steps)
	return grid.in_territory("furniture",end) and not grid.is_occupied("furniture",end) and not grid.slabs.has(end+Vector3i(0,0,1)) and not grid.slabs.has(key+Vector3i(0,0,1))

## The capital's books, for pieces bought with dollars (coops, dairy cows).
const Community = preload("res://scripts/town/community.gd")

## Salvaged parts a piece still needs (gears, crystals), from the town's stock.
func _parts_missing(def: Dictionary) -> Dictionary:
	var short := {}
	var parts: Dictionary = def.get("parts", {})
	for id in parts:
		var have: int = int(_town().civic.get(id, 0)) if _town() else 0
		if have < int(parts[id]): short[id] = int(parts[id]) - have
	return short

func _town() -> RefCounted:
	var tw = get_parent().get("town_world")
	return tw.town if tw else null

func pump_problem(xf: Transform3D) -> String:
	var main := get_parent()
	if not main.story.has("raid_1") or not main.campaign.c.seal: return "Find the brass seal across the north bridge"
	if grid.furniture.values().any(func(p): return p.def.shape == "pump"): return "Pump already installed"
	var land: Node = main.world.terrain
	var at := xf.origin
	if land.water_depth(at.x,at.z)>0.0: return "Place on dry ground"
	if not land.near_river(at.x,at.z,8.0): return "Place within 8 m of the river"
	return ""

## True when the piece would overlap the player, terrain features or world buildings.
func _blocked_by_world(def: Dictionary, xform: Transform3D) -> bool:
	var space := get_world_3d().direct_space_state
	for box in Catalog.boxes_for(String(def.shape)):
		var shape := BoxShape3D.new()
		shape.size = (box[1] as Vector3) * 0.85
		if def.shape == "slab": shape.size.y = .04
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = shape
		var centre: Vector3 = box[0]
		if (def.shape=="cottage" or def.shape in ["road","pitch"]) and centre.y<.3: centre.y=.45
		if def.shape == "slab": centre.y = .07
		if def.shape == "pump" and centre.y < .3: centre.y = .44
		params.transform = xform * Transform3D(Basis(), centre)
		params.collision_mask = 1 if def.shape=="cottage" else 1 | 2
		for result in space.intersect_shape(params, 8):
			if def.shape in ["slab","pump","cottage"] and result.collider is StaticBody3D and result.collider.is_in_group("ground"): continue
			var other = buildable_from(result.collider)
			if other == moving_piece and is_instance_valid(moving_piece): continue
			if other == null or other.slot == "free": return true
			# A larger shed spans multiple grid cells. Reserve its volume in both directions.
			if other.slot!="cell" and (def.shape in Catalog.STORE_SIZES or other.def.shape in Catalog.STORE_SIZES): return true
	return false

## Pieces sit at fixed storey heights, so a ground-level piece needs ground (or another
## piece) close underneath it. Where the terrain dips more than GROUND_GAP below,
## the piece would float, so it can't be built there.
const GROUND_GAP := 0.6

func _ground_drops_away(slot: String, key, xform: Transform3D) -> bool:
	var level: int = key.z
	if level != 0 or grid.is_upper(slot, key):
		return false
	if slot != "edge" and grid.slabs.has(Vector3i(key.x, key.y, 0)):
		return false
	var probes: Array[Vector3] = [Vector3.ZERO]
	if slot == "edge":
		probes = [Vector3(-0.8, 0, 0), Vector3(0.8, 0, 0)]
	elif slot == "cell":
		probes = [Vector3(-0.7, 0, -0.7), Vector3(0.7, 0, 0.7)]
	var space := get_world_3d().direct_space_state
	for local in probes:
		var at: Vector3 = xform * local
		var params := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * (GROUND_GAP + 4.0), 1)
		var hit := space.intersect_ray(params)
		if hit.is_empty():
			return true
		if buildable_from(hit.collider) != null:
			continue
		if at.y - float(hit.position.y) > GROUND_GAP:
			return true
	return false

func place() -> void:
	if live_menu and live_menu.is_purchase(): return
	if target.is_empty():
		return
	if target.reason != "":
		hud.toast(target.reason)
		return
	var def := current_def()
	if target.slot == "repair":
		if not is_instance_valid(target.piece): return
		if target.piece.track_damage:
			if not get_parent().estate.damage.repair(target.piece): return
		else:
			if not supplies(target.transform).spend(TURRET_REPAIR): return
			target.piece.health = target.piece.max_health
			target.piece.show_turret()
		target = {}
		hud.toast("Structure repaired")
		return
	if not job.is_empty():
		if job.has("limit") and job.limit.call(def) != "":
			hud.toast(job.limit.call(def))
			return
		if not Inventory.spend(def.cost): return
		if job.has("defs"): job.done.call(target.transform, String(def.id))
		else: job.done.call(target.transform)
		job.left = int(job.left) - 1
		target = {}
		constructed.emit()
		hud.toast("%s built" % def.name if job.has("defs") else ("%s finished" % def.name if int(job.left) <= 0 else "%s built   •   %d to go" % [def.name, job.left]))
		if int(job.left) <= 0: set_enabled(false)
		return
	if moving_piece!=null:
		relocate()
		return
	if _town() and not _town().wage_ok(int(def.get("price",0)), "build "+String(def.name)): return
	if not supplies(target.transform).spend(def.cost):
		return
	if int(def.get("price", 0)) > 0 and _town():
		_town().book(-int(def.price), "civic", def.name)
	if _town():
		var parts: Dictionary = def.get("parts", {})
		for id in parts: _town().civic[id] = int(_town().civic.get(id, 0)) - int(parts[id])
	var piece=spawn_piece(def, target.slot, target.key, rotation_steps if target.slot == "furniture" else 0)
	piece.global_transform=target.transform
	piece.set_meta("offset",target.get("offset",[0,0]))
	piece.set_meta("receipt",Designs.receipt(def))
	history.append([piece])
	reward_build()
	hud.toast("Built %s" % def.name)
	if def.shape=="cottage" and enabled:
		if player.global_position.distance_to(target.transform.origin)<4.:
			player.global_position=target.transform*Vector3(0,.35,4.)
		set_enabled(false)

## Creates and registers a grid piece without checks or cost (used by loading and test setups).
func reward_build():
	var t=_town()
	var total=grid.all_pieces().size()
	if t:
		if total<=t.civic.get("construction_peak",0): return
		t.civic.construction_peak=total
	constructed.emit()

func spawn_piece(def: Dictionary, slot: String, key, rotation: int = 0) -> Node:
	var piece := BuildableScript.new()
	piece.name = "%s_%s" % [def.id, str(key).replace(" ", "")]
	piece.setup(def)
	piece.slot = slot
	piece.key = key
	piece.level = key.z
	piece.rotation_steps = rotation
	grid.add_child(piece)
	piece.global_transform = piece_transform(def,slot,key,rotation)
	piece.track_damage=get_parent().get("standalone")==true and not Road.north(piece.global_position) and def.base_id!="road"
	grid.register(piece)
	grid.recompute_shelter()
	return piece

func spawn_by_id(id: String, slot: String, key, rotation: int = 0) -> Node:
	var def := Catalog.get_def(id)
	return null if def.is_empty() else spawn_piece(def, slot, key, rotation)

func clear_hover() -> void:
	_set_hover(null)

## Removes a piece plus anything that loses support because of it. Returns every piece removed.
func _take_down(first) -> Array:
	if hovered == first:
		_set_hover(null)
	var removed: Array = [first]
	# Wrecks are outside the support graph. Retire only that obstacle.
	if not first.player_built and first.world_id != "":
		grid.scrapped_world[first.world_id] = true
		first.set_retired(true)
		if get_parent().get("town_world"):
			get_parent().town_world.nav.invalidate_near(first)
		return removed
	grid.unregister(first)
	for loose in grid.unsupported_pieces():
		grid.unregister(loose)
		removed.append(loose)
	for piece in removed:
		if not piece.player_built and piece.world_id != "":
			# World objects are hidden rather than freed so loading an older save can restore them.
			grid.scrapped_world[piece.world_id] = true
			piece.set_retired(true)
		else:
			piece.queue_free()
	grid.recompute_shelter()
	return removed

## A piece shot or blasted to 0 health: it comes down with no refund.
func destroy_piece(piece, _info: Dictionary = {}) -> void:
	if piece == null or not is_instance_valid(piece) or piece.is_queued_for_deletion():
		return
	var removed := _take_down(piece)
	if hud and player and player.active:
		var message := "%s destroyed" % piece.display_name()
		if removed.size() > 1:
			message += "  ·  %d pieces came down" % (removed.size() - 1)
		hud.toast(message)

func scrap() -> void:
	if not job.is_empty():
		if target.has("work"): job.remove.call(target.work)
		target = {}
		return
	if is_instance_valid(hovered) and not hovered.player_built: return
	if hovered == null or not is_instance_valid(hovered):
		hud.toast("Aim at something to scrap it")
		return
	var first = hovered
	if first.is_queued_for_deletion(): return
	grid.unregister(first)
	var affects=[first]+grid.unsupported_pieces()
	grid.register(first)
	for p in affects:
		var why=Designs.protected(self,p)
		if why!="":
			hud.toast(why)
			return
	moving_piece=null
	_set_hover(null)
	var removed := _take_down(first)
	var total := {}
	for piece in removed:
		var receipt=piece.get_meta("receipt",{})
		var gain:Dictionary=piece.scrap_yield()
		if _town() and receipt:
			var refund=piece.health/piece.max_health if piece.track_damage else 1.
			if receipt.cash and refund>0: _town().book(floori(receipt.cash*refund),"civic","Refund • "+piece.def.name)
			for id in receipt.parts: _town().civic[id]=int(_town().civic.get(id,0))+floori(receipt.parts[id]*refund)
		for id in gain:
			total[id] = int(total.get(id, 0)) + int(gain[id])
	supplies(first.global_transform).refund(total)
	var message := "Scrapped %s  (+%s)" % [first.display_name(), Inventory.format_cost(total)]
	if removed.size() > 1:
		message += "  ·  %d unsupported pieces came down" % (removed.size() - 1)
	hud.toast(message)
