extends CanvasLayer
## The office shares the player, clock, job cards, inventory and build grid.
const VL = preload("res://scripts/world/village_layout.gd")
const Town = preload("res://scripts/town/town.gd")
const Chart = preload("res://scripts/overhead/discovery.gd")
const Desk = preload("res://scripts/overhead/desk.gd")
const FLIGHT := .68

var main: Node
var world: Node3D
var town: RefCounted
var player: CharacterBody3D
var build: Node3D
var camera := Camera3D.new()
var chart := Chart.new()
var desk := Desk.new()
var active := false
var overhead := true
var field
var returning := false
var flight := 0.
var origin: Transform3D
var start_fov: float
var center := Vector3.ZERO
var yaw := 0.
var distance := 55.
var speed := 1.0
var resume_speed := 1.0
var panel = preload("res://scripts/overhead/business_panel.gd").new()

func toggle_panel():
	if panel.visible:
		panel.hide()
		return
	var target=main.campaign.section
	if main.standalone or target not in panel.TABS:
		target="Ledger"
	panel.open(target)

var building := false
var note := ""
var expires := 0
var landmarks := {}

func setup(game: Node) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 8
	main = game
	player = main.survivor
	world = main.town_world
	town = world.town
	build = main.build_mode
	camera.name = "SurveyCamera"
	camera.far = 2800
	main.add_child(camera)
	camera.add_child(chart)
	add_child(desk)
	desk.setup(self)
	add_child(panel)
	panel.setup(self)
	if main.standalone:
		field=preload("res://scripts/estate/field_desk.gd").new()
		add_child(field)
		field.setup(self)
	hide()
	landmarks = {"Field": VL.FIELD.get_center(), "Cart": VL.CART_YARD, "Warehouse": VL.STOREHOUSE,
		"Workshop": VL.WORKBENCH, "Plaza": VL.ELDER, "Port": VL.DOCK, "Pass": VL.GUARD_POSTS[0]}
	main.day.bugle.connect(func(_n):
		if active and speed>1: set_speed(1)
	)
	world.raid.sighted.connect(func(_n): alert(main.company.front.alert()))
	world.raid.arrived.connect(func(): alert(main.company.front.alert()))
	world.raid.over.connect(func(_report): alert("Raid over  ·  Check your harvest"))
	build.constructed.connect(func(): if active and building and panel.visible: panel.recount.call_deferred())
	main.day.payday.connect(func(): message("Wages settled"))
	main.story.card.pause_on_close = func(): return active and speed == 0

func message(text: String) -> void:
	note = text
	expires = Time.get_ticks_msec()+4700

func alert(text: String) -> void:
	if active:
		if speed>1: set_speed(1)
		message(text)

func enter(map:=false) -> void:
	if main.standalone and main.estate.visits.active(): return
	if main.company.competition.mine.inside:
		main.hud.toast("Backspace • Return to daylight to manage the settlement")
		return
	if active or not main.exploring or player.dead or get_tree().paused:
		return
	main.day.stop_waiting()
	main.objectives._update()
	if field: field.from_desk=field.visible and not map
	build.set_enabled(false)
	origin = player.player_camera.global_transform
	start_fov = player.player_camera.fov
	player.set_active(false)
	main.hud.hide()
	panel.hide()
	active = true
	overhead=map or not main.standalone or not town.plot_owned or not main.estate.planning()
	world.overhead = overhead
	desk.visible=overhead
	if field: field.hide()
	center = player.global_position
	chart.visit(center)
	yaw = player.orbit.rotation.y
	camera.global_transform = origin
	camera.fov = start_fov
	if overhead: camera.current = true
	else: player.player_camera.current=true
	set_speed(0 if main.standalone else 1)
	flight = FLIGHT if overhead else 0.
	note = ""
	show()
	if overhead: desk.refresh()

func leave(instant := false) -> void:
	if not active:
		return
	set_build(false)
	set_speed(1)
	active = false
	if field: panel.hide()
	world.overhead = false
	hide()
	returning = true
	origin = camera.global_transform
	start_fov = camera.fov
	flight = FLIGHT
	get_tree().paused = true
	if field: field.hide()
	if instant or not overhead:
		_finish()

func _finish() -> void:
	returning = false
	flight = 0.
	chart.hide()
	player.set_active(true)
	main.photo_mode = false
	main.hud.show()
	get_tree().paused = false

func set_speed(value: float) -> void:
	if value!=main.day.SIM_SPEED and main.day.simulating(): main.day.stop_waiting()
	if value > 1 and world.raid.active:
		message("Normal speed during the raid")
		value = 1
	speed = value
	Engine.time_scale = value if value>0 else 1.
	if value>0 and value!=main.day.SIM_SPEED: resume_speed=value
	get_tree().paused = speed == 0 or main.story.card.is_open

func focus_at(at: Vector3) -> void:
	if not chart.known(at):
		message("Explore that area on foot to uncover it")
		return
	center = at
	distance = clampf(distance, 36, 66)

func has_landmark(key: String) -> bool:
	if main.standalone:
		if key=="Warehouse": return not town.storage_sites.is_empty()
		if key=="Cart": return world.traffic.first_cart()!=null
	return true

func location(key: String) -> Vector3:
	if main.standalone:
		if key=="Warehouse" and town.storage_sites: return world._store_at()
		if key=="Cart":
			var cart=world.traffic.first_cart()
			if cart: return cart.global_position
	if key == "Cart" and town.cart.built:
		return world.cart_node.global_position
	return VL.at(landmarks[key], main.world.terrain.ground_height)

func view() -> Transform3D:
	var tilt := deg_to_rad(48. + 21. * inverse_lerp(19.,145.,distance))
	var basis := Basis(Vector3.UP,yaw) * Basis(Vector3.RIGHT,-tilt)
	var offset := 0.
	if panel.visible:
		offset = distance*tan(deg_to_rad(camera.fov*.5))*panel.size.x/get_viewport().get_visible_rect().size.y
	return Transform3D(basis,center + basis.z*distance + basis.x*(-offset))

func _process(delta: float) -> void:
	if not active and not returning:
		if main.exploring and player.active and not player.dead and not main.company.competition.mine.inside:
			chart.visit(player.global_position)
		return
	if not overhead: return
	var dt := minf(.06,delta / maxf(.01,Engine.time_scale))
	if flight > 0.:
		flight = maxf(0., flight-dt)
		var t := smoothstep(0.,1.,1.-flight/FLIGHT)
		var end: Transform3D = player.player_camera.global_transform if returning else view()
		camera.global_transform = origin.interpolate_with(end,t)
		var length := origin.origin.distance_to(end.origin)
		camera.position.y += sin(PI*t)*minf(70.,length*.17)
		camera.fov = lerpf(start_fov,player.player_camera.fov if returning else 46.,t)
		chart.show_map(1.-t if returning else t)
		if returning and flight <= 0.:
			_finish()
		return
	if main.story.card.is_open:
		return
	var turn := float(Input.is_physical_key_pressed(KEY_Q))-float(Input.is_physical_key_pressed(KEY_E))
	yaw += turn * dt * 1.55
	var axis := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	center += axis.normalized().rotated(Vector3.UP,yaw)*dt*distance*.72
	var area: Rect2 = main.estate.perimeter() if main.standalone else main.world.terrain.REGION
	center.x = clampf(center.x, area.position.x, area.end.x)
	center.z = clampf(center.z, area.position.y, area.end.y)
	center.y = main.world.terrain.ground_height(center.x,center.z)
	camera.global_transform = view()
	chart.show_map(1.)
	if world._plants_dirty:
		world._draw_plants()
	if building:
		preview(get_viewport().get_mouse_position())
	desk.update_map(dt)

func _input(event: InputEvent) -> void:
	if returning:
		get_viewport().set_input_as_handled()
		return
	if field and main.exploring and not main.story.card.is_open and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F1,KEY_F2,KEY_F3]:
		if main.estate.planning() and town.plot_owned and (field.visible or (player.active and not build.enabled and not get_tree().paused)):
			field.toggle(event.physical_keycode-KEY_F1)
			get_viewport().set_input_as_handled()
			return
	if main.story.card.is_open: return
	if field and field.visible and build.enabled:
		if field.handle(event): get_viewport().set_input_as_handled()
		return
	if not active: return
	if event is InputEventKey and event.pressed and not event.echo:
		if field and not overhead:
			match event.physical_keycode:
				KEY_B: field.open()
				KEY_I: field.route("Villages")
				KEY_ESCAPE:
					if panel.visible: panel.hide()
					else: leave(true)
				KEY_TAB: leave(true)
				_: pass
			if event.physical_keycode in [KEY_B,KEY_I,KEY_ESCAPE,KEY_TAB]:
				get_viewport().set_input_as_handled()
				return
		if building and build.navigate(event.physical_keycode):
			desk.choose(0)
			get_viewport().set_input_as_handled()
			return
		if main.standalone and event.physical_keycode in [KEY_SPACE,KEY_0,KEY_1,KEY_2,KEY_3]:
			get_viewport().set_input_as_handled()
			return
		match event.physical_keycode:
			KEY_TAB: leave()
			KEY_ESCAPE:
				if building: set_build(false)
				elif panel.visible: panel.hide()
				else: leave()
			KEY_T: main.day.toggle_sim()
			KEY_0: set_speed(.5)
			KEY_SPACE: set_speed(resume_speed if speed==0 else 0)
			KEY_1: set_speed(1)
			KEY_2: set_speed(2)
			KEY_3: set_speed(4)
			KEY_B: set_build(not building)
			KEY_R: build.rotation_steps = (build.rotation_steps+1)%4
			KEY_U: main.campaign.open_tab("Skills")
			KEY_L: toggle_panel()
			KEY_K: main._open_heroes()
			KEY_M:
				if not building: main._open_map()
			KEY_HOME: focus_at(player.global_position)
			KEY_F5: main.save_settlement()
			KEY_F8:
				if main.standalone:
					leave(true)
					main.load_morning()
			KEY_F9:
				leave(true)
				main.load_settlement()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK:
		leave()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not overhead: return
	if not active or main.story.card.is_open:
		return
	if event is InputEventMouseButton and event.pressed and flight <= 0:
		if building and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			build.change_row(-1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1)
			desk.choose(0)
			get_viewport().set_input_as_handled()
			return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: distance = maxf(19.,distance/1.14)
			MOUSE_BUTTON_WHEEL_DOWN: distance = minf(145.,distance*1.14)
			MOUSE_BUTTON_RIGHT: set_build(false)
			MOUSE_BUTTON_LEFT: select_at(event.position)
	get_viewport().set_input_as_handled()

func ray(at: Vector2) -> Dictionary:
	var start := camera.project_ray_origin(at)
	var query := PhysicsRayQueryParameters3D.create(start,start+camera.project_ray_normal(at)*500.,1)
	return camera.get_world_3d().direct_space_state.intersect_ray(query)

func select_at(at: Vector2) -> void:
	if building:
		preview(at,true)
		if not build.target.is_empty() and build.target.reason == "":
			var fixing: bool = build.target.slot == "repair"
			build.place()
			message("Structure repaired" if fixing else "Built " + build.current_def().name)
		return
	for pin in desk.pins:
		if pin.rect.has_point(at):
			inspect(pin.key)
			return
	var hit := ray(at)
	if hit.is_empty() or not chart.known(hit.position):
		message("Explore on foot to chart this area")
		return
	var piece = build.buildable_from(hit.collider)
	var local: Vector2 = Vector2(hit.position.x,hit.position.z)-VL.RL.CENTER
	if piece and piece.player_built:
		if main.standalone and main.estate.damage.damaged(piece):
			panel.open("Defense")
			return
		var detail:String=piece.def.get("benefit","Built structure   •   %d / %d condition"%[piece.health,piece.max_health])
		if piece.def.base_id=="cottage":
			var occupants:Array=[]
			for p in town.present():
				if p.home.distance_to(Vector2(piece.position.x,piece.position.z)-VL.RL.CENTER)<4.2: occupants.append(p.name)
			detail="Vacant   •   Two open beds" if occupants.is_empty() else "%d / 2 occupied   •   "%occupants.size()+", ".join(occupants)
		if piece.def.base_id=="guard_tower": detail="Defense +%d   •   Assign a guard under Hiring"%(3+main.campaign.community.extra())
		if piece.def.base_id=="water_pump": detail="Water +%d"%(6+main.campaign.community.extra())
		if piece.def.base_id=="radio_post":
			panel.open("Radio")
			return
		property_sheet(piece.display_name(),detail)
		return
	if local.distance_to(VL.CHAPEL)<6.:
		property_sheet("Village chapel","Happiness +8   •   Included in the village total")
		return
	if piece:
		property_sheet(piece.display_name(),"Village property")
		return
	if VL.FIELD.has_point(local):
		var nearest: Dictionary = town.plots[0]
		for q in town.plots:
			if local.distance_to(q.pos) < local.distance_to(nearest.pos):
				nearest = q
		inspect("Field",nearest.i)
		return
	for key in landmarks:
		if not has_landmark(key): continue
		var spot: Vector2=landmarks[key]
		if main.standalone and key in ["Warehouse","Cart"]:
			var site=location(key)
			spot=VL.RL.to_local(site.x,site.z)
		if local.distance_to(spot) < 7.:
			inspect(key)
			return
	for hut in VL.HUTS:
		if local.distance_to(hut)<5.:
			var residents:Array=town.present().filter(func(p):return p.home.distance_to(hut)<4.).map(func(p):return p.name)
			property_sheet("Village home","Vacant" if residents.is_empty() else "Occupied   •   "+", ".join(residents))
			return
	message("Select a marked workplace or crew member")

func property_sheet(title:String,detail:String) -> void:
	panel.property(title,detail)

func inspect(key: String, index := -1) -> void:
	var ui: RefCounted=main.company.ui
	if key.begins_with("ridge") or key in ["Council","Depot","Freight"]:
		if main.company.competition.active: main.company.competition.ui.show("Council",2)
		return

	if building: set_build(false)
	if key == "Books":
		main.story.card.open(desk.books)
		return
	if key == "You":
		focus_at(player.global_position)
		return
	if town.person(key) != {}:
		panel.worker=key
		panel.open("Hiring")
		return
	if not town.plot_owned:
		message("Meet Doña Remedios in person at the plaza to buy the field")
		return
	if key in landmarks and key != "Cart" and not chart.known(location(key)):
		message("Explore on foot to chart the " + key.to_lower())
		return
	match key:
		"Crew": panel.open("Hiring")
		"Field": panel.field(index)
		"Cart":
			if main.standalone: panel.open("Logistics")
			else: main.story.open_cart()
		"Warehouse": panel.open("Shipping")
		"Workshop": message("Walk to the workbench and press E to craft.")
		"Plaza": main.story.talk_elder()
		"Port": panel.open("Shipping")
		"Pass": main.story.open_crew()

func set_build(on: bool, keep_panel := false) -> void:
	if on and field and main.estate.planning() and town.plot_owned:
		field.open()
		return
	if on and not town.plot_owned:
		message("Buy the field before building")
		return
	if not on: build.reset_edit()
	building = on
	build.ghost.hide()
	build.target = {}
	if on and not keep_panel: panel.hide()
	desk.tools.visible = on
	if on:
		build.suggest_cottage()
		desk.choose(0)

func preview(at: Vector2, clicked := false) -> void:
	build.target = {}
	build.ghost.hide()
	if not clicked and get_viewport().gui_get_hovered_control() != null:
		return
	var hit := ray(at)
	if hit.is_empty() or not chart.known(hit.position):
		return
	build._set_hover(build.buildable_from(hit.collider))
	build._compute_target(hit,build.buildable_from(hit.collider),camera.project_ray_normal(at))
	var target: Dictionary = build.target
	var pos: Vector3 = target.transform.origin
	var local := Vector2(pos.x,pos.z)-VL.RL.CENTER
	if not chart.known(pos):
		target.reason = "Uncharted"
	elif VL.FIELD.grow(1.).has_point(local):
		target.reason = "Keep the field clear"
	build.ghost.global_transform = target.transform
	build.ghost.visible = target.slot != "repair"
	build.ghost_material.albedo_color = Color(.25,1,.52,.6) if target.reason == "" else Color(1,.32,.15,.6)
