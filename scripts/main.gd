extends Node3D

@export var standalone := false
var estate: Node
const TITLE_COLOR := Color("f5f1d9")
var expedition=preload("res://scripts/town/expedition.gd").new()
var nights=preload("res://scripts/town/night_watch.gd").new()
var management: CanvasLayer
var overview: Camera3D
var survivor: CharacterBody3D
var interface: CanvasLayer
var campaign: Node
var cables: RefCounted   # scripts/town/cable_office.gd: telegrams, contracts, pier, improvements
var company: Node
var mode_picker:=OptionButton.new()
var graphics_picker:=OptionButton.new()
const GRAPHICS_FILE := "user://graphics.cfg"
const GRAPHICS_NAMES := ["Low power", "Balanced", "High"]
const GRAPHICS_FPS := [24,30,60]
var graphics_profile := 1
var background := false
var shadow_range_scale := 1.0
var founder := LineEdit.new()
var firm := LineEdit.new()
var title_group: Control
var hint_label: Label
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var exploring := false
var night := false
var photo_mode := false
var fast_forward := false   # hold F on foot: the world runs at 4x
var elapsed := 0.0
var capture_path := ""
var capture_frame := 0
var build_grid: Node3D
var build_mode: Node3D
var hud: CanvasLayer
var director: Node3D  # scripts/combat/combat_director.gd
var sites: Node       # scripts/combat/sites.gd
var day: Node         # scripts/core/day_cycle.gd
var inventory_screen: CanvasLayer  # scripts/ui/inventory_screen.gd (P)
var objectives: Node  # scripts/core/objectives.gd: what to do next, and the yellow marker
var updates: PanelContainer   # scripts/ui/daily_updates.gd: the morning list down the right side
var town_world: Node3D   # scripts/town/town_world.gd: the town's rules (.town) and everyone in it
var story: Node          # scripts/town/story.gd: conversations, cards, rest and payroll
var interactions: Node   # scripts/town/interactions.gd: what E does where you stand
var _day_look := {}
var include_prototype_map := false   # Only for the independent map regression test.
var scavenging: Node

const BuildableScript := preload("res://scripts/build/buildable.gd")
const Catalog := preload("res://scripts/build/piece_catalog.gd")
const SaveGame := preload("res://scripts/core/save_game.gd")
const SettlementStats := preload("res://scripts/core/settlement_stats.gd")
## world_id -> scrappable world object imported from Blender.
var world_objects: Dictionary = {}
var save_path := SaveGame.DEFAULT_PATH
var world: Node3D
var graybox: Node3D  # whole-map gray-box (scripts/world/map_graybox.gd)

func _ready() -> void:
	if standalone:
		get_window().title = "Banana Company • Village Defense"
		if save_path == SaveGame.DEFAULT_PATH:
			save_path = "user://saves/village_defense.json"
		estate = preload("res://scripts/estate/village.gd").new()
		add_child(estate)
	_build_lighting()
	world = load("res://scenes/world/world.tscn").instantiate()
	if standalone: world.set_meta("local_only",true)
	add_child(world)
	if include_prototype_map:
		graybox = load("res://scripts/world/map_graybox.gd").new()
		graybox.name = "MapGraybox"
		graybox.ranch_terrain = world.terrain
		world.add_child(graybox)
	_adopt_salvage(world.ranch_buildings)
	# Site buildings Astra makes out of tagged pieces become scrappable like the ranch's.
	var site_buildings: Node = graybox.get_node_or_null("SiteBuildings") if graybox else null
	if site_buildings:
		_adopt_salvage(site_buildings)
	var player_script = load("res://scripts/player.gd")
	if player_script:
		survivor = CharacterBody3D.new()
		survivor.name = "Survivor"
		survivor.set_script(player_script)
		survivor.position = world.spawn_position
		# You arrive with a moustache. The gun gets made at the workbench.
		var args := OS.get_cmdline_user_args()
		survivor.start_unarmed = not ("--armed" in args or "--rifle" in args)
		if "--rifle" in args:  # debug: start with both guns, the rifle in hand
			(func():
				survivor.give_weapon("hunting_rifle", false)
				survivor.add_ammo("bananas", 40)
				survivor.switch_to(survivor.weapons.size() - 1)).call_deferred()
		add_child(survivor)
		_build_construction()
	_build_camera()
	_build_interface()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		if arg == "--street":
			overview.position = Vector3(0, 3.2, 20)
			overview.look_at(Vector3(-2, 3, -9))
		if arg == "--detail":
			overview.position = Vector3(-2, 5, 5)
			overview.look_at(Vector3(-12, 2.7, -7))
		if arg == "--character":
			overview.position = Vector3(2.6, 1.7, 6.2)
			overview.look_at(Vector3(0, 1.1, 9))
		if arg == "--clean":
			interface.hide()
		if arg == "--night":
			_toggle_night()
		if standalone and arg.begins_with("--checkpoint="):
			var file = arg.trim_prefix("--checkpoint=")
			if file == file.get_file() and "-day-" in file and file.ends_with(".json"):
				var checkpoint = "user://playtests/".path_join(file)
				if SaveGame.exists(checkpoint):
					var original = save_path
					save_path = checkpoint
					load_settlement(true)
					save_path = original
					if _loaded_save: _enter_settlement()
		if arg == "--play":
			_enter_settlement()
		if arg == "--build":
			_enter_settlement()
			build_mode.set_enabled(true)
		if arg == "--buildtest":
			_place_test_shelters()
			overview.position = Vector3(19, 11, 19)
			overview.look_at(Vector3(9, 1, 7))
			build_grid.set_overlay_visible(true)
	# Saves are manual (F5/F9) while we iterate on a single day; launch with -- --load to resume one.
	if build_grid and "--load" in OS.get_cmdline_user_args() and SaveGame.exists(save_path):
		load_settlement(true)
	world.configure_presentation(self)
	var settings := ConfigFile.new()
	if settings.load(GRAPHICS_FILE)==OK:
		graphics_profile=clampi(int(settings.get_value("graphics","preset",1)),0,2)
	apply_graphics(graphics_profile,false)
	get_window().focus_exited.connect(_set_background.bind(true))
	get_window().focus_entered.connect(_set_background.bind(false))
	if graybox and "--map-overview" in OS.get_cmdline_user_args():
		graybox.frame_overview(overview)
		world_environment.environment.fog_enabled = false
	# Debug: -- --look=x,y,z,tx,ty,tz puts the overview camera there, looking at the target.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--look="):
			var v := arg.trim_prefix("--look=").split_floats(",")
			if v.size() == 6:
				overview.projection = Camera3D.PROJECTION_PERSPECTIVE
				overview.fov = 60
				overview.position = Vector3(v[0], v[1], v[2])
				overview.look_at(Vector3(v[3], v[4], v[5]))
	print("VILLAGE DEFENSE ready | Enter to take command | M for scouts" if standalone else "VILLAGE ready | Enter: explore | Tab: manage | F: photo mode | N: dusk")

func _build_camera() -> void:
	overview = Camera3D.new()
	overview.name = "SettlementOverview"
	overview.fov = 49
	overview.far = 600
	add_child(overview)
	overview.position = Vector3(33, 17, 36)
	overview.look_at(Vector3(0, 2.7, -8))
	overview.current = true

func _build_lighting() -> void:
	world_environment = WorldEnvironment.new()
	world_environment.name = "WarmDaylight"
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("2676cb")
	sky_material.sky_horizon_color = Color("bedff0")
	sky_material.ground_bottom_color = Color("608a88")
	sky_material.ground_horizon_color = Color("bedff0")
	sky_material.sky_curve = 0.18
	sky_material.sun_angle_max = 12
	sky_material.sun_curve = 0.12
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color("b8dbff")
	environment.ambient_light_energy = 0.27
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.85
	environment.ssao_enabled = true
	environment.ssao_radius = 0.85
	environment.ssao_intensity = 1.35
	environment.ssao_power = 1.4
	environment.glow_enabled = true
	environment.glow_intensity = 0.22
	environment.glow_bloom = 0.03
	environment.fog_enabled = true
	environment.fog_light_color = Color("a1c9dc")
	environment.fog_light_energy = 0.8
	environment.fog_density = 0.0011
	environment.fog_sky_affect = 0.25
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.16
	environment.adjustment_contrast = 1.03
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.name = "LateAfternoonSun"
	sun.rotation_degrees = Vector3(-49, -35, 0)
	sun.light_color = Color("fff0cf")
	sun.light_energy = 1.1
	sun.light_angular_distance = 2.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	add_child(sun)

func _build_structure_collisions() -> void:
	for data in [[Vector3(-12,0,-7),Vector2(10,8)], [Vector3(12,0,-9),Vector2(11,9)], [Vector3(0,0,-22),Vector2(12,8)]]:
		var center: Vector3 = data[0]
		var size: Vector2 = data[1]
		_wall(center + Vector3(-size.x/2, 2, 0), Vector3(0.25,4,size.y))
		_wall(center + Vector3(size.x/2, 2, 0), Vector3(0.25,4,size.y))
		_wall(center + Vector3(0, 2, -size.y/2), Vector3(size.x,4,0.25))
		_wall(center + Vector3(-(size.x+2)/4, 2, size.y/2), Vector3((size.x-2)/2,4,0.25))
		_wall(center + Vector3((size.x+2)/4, 2, size.y/2), Vector3((size.x-2)/2,4,0.25))

func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	body.position = at
	add_child(body)

func _label(text_value: String, font_size: int, color: Color = TITLE_COLOR) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.04,0.09,0.08,0.5))
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _build_interface() -> void:
	interface = CanvasLayer.new()
	interface.name = "SettlementInterface"
	add_child(interface)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interface.add_child(root)
	title_group = VBoxContainer.new()
	var plaque := PanelContainer.new()
	var green := StyleBoxFlat.new()
	green.bg_color = Color("103e35ed")
	green.border_color = Color("f9cf63")
	green.border_width_left = 5
	green.set_content_margin_all(18)
	green.content_margin_left = 24
	green.content_margin_right = 26
	plaque.add_theme_stylebox_override("panel", green)
	plaque.position = Vector2(44,35)
	root.add_child(plaque)
	title_group.add_theme_constant_override("separation", 1)
	plaque.add_child(title_group)
	title_group.add_child(_label("THE REPUBLIC OF PLATANERA  /  1910", 12, Color("d8ecad")))
	title_group.add_child(_label("BANANA COMPANY", 46, Color("ffda65")))
	title_group.add_child(_label("Village defense   /   Grow by day. Hold the plaza by night." if standalone else "Honest fruit. Questionable management.", 18))
	for input in [founder,firm]:
		input.placeholder_text = "Founder name  ·  J. Peel" if input == founder else "Company name  ·  Banana Company"
		input.max_length = 22 if input == founder else 32
		input.custom_minimum_size.y = 36
		input.text_submitted.connect(func(_name): _enter_settlement())
		title_group.add_child(input)
	for mode in ["Easy","Normal","Hard"]:
		mode_picker.add_item(mode+"   •   "+{"Easy":"Exact warnings, help and releases","Normal":"Day-ahead estimates","Hard":"Same-day reports, no exchanges"}[mode])
	mode_picker.select(1)
	mode_picker.tooltip_text="Choose the campaign difficulty. Saved games keep their original setting."
	title_group.add_child(mode_picker)
	for i in GRAPHICS_NAMES.size():
		graphics_picker.add_item("Graphics    •    %s    /    %d FPS"%[GRAPHICS_NAMES[i],GRAPHICS_FPS[i]])
	graphics_picker.tooltip_text="Lower settings reduce 3D resolution and shadow work. Interface text stays at full resolution."
	graphics_picker.item_selected.connect(apply_graphics)
	title_group.add_child(graphics_picker)
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.position = Vector2(44, -110)
	bottom.add_theme_constant_override("separation", 12)
	root.add_child(bottom)
	var button := Button.new()
	button.text = "STEP ASHORE" if standalone else "STEP ASHORE     ↗"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(260, 48)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color("183e36"))
	button.add_theme_color_override("font_hover_color", Color("183e36"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e7f3a7")
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.content_margin_left = 20
	style.content_margin_right = 20
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = Color("f4ffd3")
	button.add_theme_stylebox_override("hover", hover)
	button.pressed.connect(_enter_settlement)
	bottom.add_child(button)
	if SaveGame.exists(save_path):
		var resume := button.duplicate(0) as Button
		resume.text = "RESUME SAVED GAME"
		resume.pressed.connect(func():
			load_settlement()
			_enter_settlement())
		bottom.position.y -= 60
		bottom.add_child(resume)
	hint_label = _label("ENTER   Meet Doña Remedios     /     M   Scouts" if standalone else "ENTER   Step ashore     /     TAB   Manage in game", 12)
	bottom.add_child(hint_label)
	var corner := VBoxContainer.new()
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	corner.position = Vector2(-260, -93)
	corner.add_theme_constant_override("separation", 5)
	root.add_child(corner)
	corner.add_child(_label("DAY 1    /    THE BANANA FIELD", 14))
	corner.add_child(_label("$1,000   /   Step ashore" if standalone else "$1,000 and a moustache.", 12, Color("dce6d5")))

func _enter_settlement(quick:=false) -> void:
	if not survivor or exploring:
		return
	if not _loaded_save:
		company.front.choose(["Easy","Normal","Hard"][mode_picker.selected])
		var c: Dictionary = town_world.town.civic
		if founder.text.strip_edges() != "":
			c.name = founder.text.strip_edges()
		if firm.text.strip_edges() != "":
			c.company = firm.text.strip_edges()
	founder.release_focus()
	firm.release_focus()
	exploring = true
	expedition.reset()   # place the starting camps now, not on the first frame after
	_update_frame_limit()
	survivor.set_active(true)
	title_group.visible = false
	hint_label.text = "WASD  move  ·  SHIFT  sprint  ·  SPACE  jump  ·  B  build  ·  TAB  manage"
	interface.hide()
	hud.show()
	if standalone and not _loaded_save: estate.begin(quick or "--quick-start" in OS.get_cmdline_user_args())

func _notification(what:int) -> void:
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_UNPAUSED] and is_node_ready():
		_update_frame_limit()

func _set_background(away:bool) -> void:
	background=away
	_update_frame_limit()

func _update_frame_limit() -> void:
	# Limit drawing independently of game time and the physics tick rate.
	if DisplayServer.get_name()=="headless": return
	var cap:int=GRAPHICS_FPS[graphics_profile]
	if not exploring or (get_tree().paused and not (standalone and management and management.active)): cap=mini(cap,20)
	Engine.max_fps=10 if background else cap

func apply_graphics(index:int,remember:=true) -> void:
	_busy_render=false
	graphics_profile=clampi(index,0,2)
	graphics_picker.select(graphics_profile)
	var high:=graphics_profile==2
	var low:=graphics_profile==0
	var viewport:=get_viewport()
	viewport.scaling_3d_scale=[.70,.85,1.][graphics_profile]
	viewport.use_taa=high
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if not high else Viewport.SCREEN_SPACE_AA_DISABLED
	world_environment.environment.ssao_enabled=high
	sun.shadow_enabled=not low
	shadow_range_scale=1.0 if high else .65
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1=.09 if high else .24
	RenderingServer.directional_shadow_atlas_set_size(4096 if high else 2048,not high)
	_update_frame_limit()
	if remember:
		var settings:=ConfigFile.new()
		settings.set_value("graphics","preset",graphics_profile)
		if settings.save(GRAPHICS_FILE)!=OK: push_warning("Could not save graphics preferences.")

func _pause_card() -> Dictionary:
	var choices:=[]
	for i in GRAPHICS_NAMES.size():
		choices.append({"text":"%s  %d FPS"%[GRAPHICS_NAMES[i],GRAPHICS_FPS[i]],"on":graphics_profile==i,"width":148.,"do":apply_graphics.bind(i)})
	var period="Day %d   •   %s"%[day.clock.day,"Defense" if town_world.raid.active else "Planning"] if standalone else day.clock.label()
	var visiting=standalone and estate.visits.active()
	if visiting: period="Day %d   •   %s"%[day.clock.day,estate.league.s.villages[estate.visits.index].name]
	return {"title":"Banana Company", "who":period+"    /    PAUSED",
		"text":objectives.text(),
		"items":[
			{"row":"Graphics","buttons":choices},
			{"text":"Village council" if visiting else "Open management", "do":func():
				story.card.close()
				if visiting: estate.visits.show_council()
				else: _show_overview()},
			{"text":"Save game", "note":"F5   ·   Saves council work. Resume in Platanera." if visiting else "F5   ·   Replaces the company’s last manual save.", "off":"Finish the ambush or retreat first." if visiting and estate.visits.fighting() else "", "do":func():
				story.card.close()
				save_settlement()},
			{"text":"Load last save", "note":"F9   ·   Discards progress since the last save.", "off":"" if SaveGame.exists(save_path) else "No saved game yet", "do":func():
				story.card.close()
				load_settlement()},
			{"rule":true},
			{"say":"Tab opens the village council. Choose Return to Platanera to resume planning at home." if visiting else "M opens Scouts. L opens the ledger. T opens the next decision. Start Raid to defend, then loot and choose End Day." if standalone else "Tab opens your office. Select workers, land and buildings on the map. Explore on foot to lift the clouds."},
			{"say":"E talks to the council at the flag. B builds at a yellow work site or places defenses around the square." if visiting else "B opens Build. Arrow keys browse and Enter selects. F1–F3 pin ledgers. K opens specialists, I opens villages and Tab surveys the map." if standalone else "WASD pans the map. Q and E turn it. Scroll to zoom. Space pauses. 0 runs at half speed. Keys 1, 2 and 3 run at 1×, 2× and 4×. T simulates to the next event at 16×. Tap again to stop."}],
		"close":"Back to the village"}

func _toggle_construction() -> void:
	if not exploring or not build_mode or company.competition.mine.inside: return
	if standalone and not build_mode.enabled and estate.state.get("intro",false) and estate.Opening.step(estate)[0]=="Plant":
		estate.next_task()
	elif standalone and not build_mode.enabled and estate.planning() and estate.t.plot_owned and (not estate.state.get("intro",false) or estate.Opening.step(estate)[0] not in ["House","Storage"]):
		management.field.open("Vehicles" if estate.state.get("intro",false) and estate.Opening.step(estate)[0]=="Logistics" else "")
	else: build_mode.set_enabled(not build_mode.enabled)

func _unhandled_input(event: InputEvent) -> void:
	if standalone and estate.visits.active() and not story.card.is_open:
		if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_TAB,KEY_M,KEY_L,KEY_T,KEY_K]) or (event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_BACK):
			estate.visits.show_council()
			get_viewport().set_input_as_handled()
			return
	# Controller: Options starts exploring, Triangle toggles build mode, Share goes to the overview.
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_START:
				if not exploring:
					_enter_settlement()
			JOY_BUTTON_Y: _toggle_construction()
			JOY_BUTTON_BACK:
				_show_overview()
			JOY_BUTTON_DPAD_UP:
				if exploring and not (build_mode and build_mode.enabled):
					inventory_screen.open()
			JOY_BUTTON_DPAD_DOWN:
				if exploring and not (build_mode and build_mode.enabled):
					_wait_for_horde()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				if exploring and survivor.active and not story.card.is_open:
					day.stop_waiting()
					story.card.open(_pause_card)
			KEY_ENTER:
				_enter_settlement()
			KEY_TAB:
				_show_overview()
			KEY_N:
				if not standalone: _toggle_night()
			KEY_I:
				if standalone and exploring and estate.planning() and estate.t.plot_owned: estate.open_desk("Villages")
			KEY_K:
				if exploring and not survivor.dead: _open_heroes()
			KEY_M:
				if exploring and not survivor.dead and not (build_mode and build_mode.enabled): _open_map()
			KEY_G:
				if exploring and not standalone and survivor.active and not survivor.dead:
					if town_world.carried>0 and company.s.horse and not expedition.at_home() and not town_world.town.civic.has("pack_eta"):
						expedition.dispatch_pack()
					else: company.mount(not company.riding)
			KEY_B: _toggle_construction()
			KEY_Z:
				if exploring and survivor.active and not survivor.dead and not build_mode.enabled: story.offer_sleep()
			KEY_U:
				if exploring and survivor.active and not survivor.dead and not build_mode.enabled:
					day.stop_waiting()
					story.card.open(campaign.community.level_card)
			KEY_L:
				if exploring and not survivor.dead: campaign.journal_map()
			KEY_H:
				if exploring and not survivor.dead and not build_mode.enabled: campaign.eat()
			KEY_P:
				if exploring and inventory_screen:
					inventory_screen.open()
			KEY_T:
				if exploring: day.toggle_sim()
			KEY_F5:
				if exploring: save_settlement("Saved")
			KEY_F9:
				load_settlement()
				if not exploring and _loaded_save: _enter_settlement()
			KEY_F8:
				if exploring: load_morning()
			KEY_Y:
				if exploring and not standalone and not story.card.is_open: campaign.fast_travel("Puerto Platanera")

## Cable office news as a line on the screen: signings, sailings, landings, payments, rot.
func _on_trade_news(kind: String, info: Dictionary) -> void:
	if not story:
		return
	match kind:
		"sailed": story.say("Captain Hale sails for %s with %d crates." % [info.city, int(info.crates)], 5.0)
		"aging": story.wire.notice("FRUIT AT RISK","Overripe crates can still supply local shops. Check Production in L.")
		"stayed": story.say("No departure for %s. Check fruit, vessels and load limits in L → Manifest." % info.city, 5.0)
		"landed": story.say("%d crates landed sound in %s." % [int(info.crates), info.city], 5.0)
		"paid":
			story.wire.notice("CONTRACT PAID   /   +$%d" % int(info.paid), "%s: all %d crates landed in %s. The money is in your cash box." % [info.buyer, int(info.crates), info.city])
		"failed": story.say("%s missed. They paid $%d for what came, and they're telling people." % [info.city, int(info.paid)], 6.0)
		"rotted":
			if info.get("where", "") in ["store", "ship"]:
				story.say("A crate on the %s has turned brown. Ship sooner." % ("pier" if info.where == "ship" else "storehouse"), 4.0)

## K: the specialists list once the rival companies have arrived, the company overview before.
func _open_heroes() -> void:
	if standalone and estate.planning(): estate.Turn.visited(estate,"Specialists")
	if company.competition.active: company.competition.ui.show("Specialists")
	else: company.ui.show(company.ui.hub)

## M: the map of the republic (fog of war) once the rival companies have arrived.
func _open_map() -> void:
	if standalone:
		estate.open_desk()
		return
	if company.competition.active: company.competition.ui.show("Map")
	else:
		day.stop_waiting()
		story.card.open(func():
			var items: Array = [{"custom":company.competition.ui.map_view}]
			campaign.travel_rows(items)
			return {"title": "Fast travel", "map_toggle":true, "close":"Back to town   •   M / Esc", "who": "Search the yellow circle for prisoners. Red dots mark camps.", "items": items})

func _show_overview() -> void:
	if management and exploring:
		management.enter(true)

func _toggle_night() -> void:
	night = not night
	var env := world_environment.environment
	sun.light_energy = 0.32 if night else 1.1
	sun.light_color = Color("a0bdff") if night else Color("fff0cf")
	env.ambient_light_energy = 0.22 if night else 0.27
	env.fog_light_color = Color("5c7291") if night else Color("a1c9dc")
	var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
	sky_mat.sky_top_color = Color("142949") if night else Color("2676cb")
	sky_mat.sky_horizon_color = Color("be9b9c") if night else Color("bedff0")

# Day 1 ends at the survey boundary. Keep feet on the tropical terrain.
func _physics_process(_dt: float) -> void:
	if include_prototype_map or not exploring or not survivor:
		return
	var area: Rect2 = world.terrain.REGION.grow(-9.)
	var pos := survivor.global_position
	var flat := Vector2(pos.x,pos.z)
	var valid := flat.clamp(area.position,area.end)
	if flat != valid:
		survivor.global_position = Vector3(valid.x,pos.y,valid.y)
		if _boundary_notice < Time.get_ticks_msec():
			hud.toast("Edge of the surveyed island   ·   Return to the village")
			_boundary_notice = Time.get_ticks_msec()+4000

var _boundary_notice := 0

var _busy_render:=false
func _process(delta: float) -> void:
	# Reserve GPU time for dense attacks on Balanced. UI remains at native resolution.
	var crowded:=false
	if graphics_profile==1 and exploring:
		crowded=town_world.raid.active and town_world.raid.soldiers.size()>=10
		if campaign and campaign.bay and campaign.bay.phase=="fight":
			crowded=crowded or campaign.bay.fleet.crew.size()>=10
	if crowded!=_busy_render:
		_busy_render=crowded
		if graphics_profile==1:
			get_viewport().scaling_3d_scale=.78 if crowded else .85
	elapsed += delta
	# Time keeps running in the build menu, at normal speed even if you were waiting.
	var building: bool = build_mode != null and build_mode.enabled
	if building and day and day.waiting:
		day.stop_waiting()
	if day and day.clock:
		day.clock.running = exploring and not standalone and not "--no-day" in OS.get_cmdline_user_args()
		if exploring:
			_apply_daylight((0. if town_world.raid.active else 1.) if standalone else day.clock.daylight())
			if building:
				hud.set_settlement_stats(SettlementStats.compute(build_grid, day, town_world.town,company))
			_fast_forward()
			hud.set_clock("Day %d   •   %s"%[day.clock.day,"Defense" if town_world.raid.active else "Planning"] if standalone else day.clock.label()+("   ▶▶ 16×" if day.simulating() else "   ▶▶ 4×" if fast_forward else ""))
			_show_purse()
	if not capture_path.is_empty():
		capture_frame += 1
		if capture_frame == 100:
			_capture.call_deferred()

## Hold F to run the world at 4x: not in a fight, a menu or the build menu.
func _fast_forward() -> void:
	if standalone: return
	if day.waiting: return
	var want: bool = Input.is_physical_key_pressed(KEY_F) and survivor.active and not survivor.dead \
		and not story.card.is_open and not inventory_screen.is_open and not (build_mode and build_mode.enabled) \
		and not town_world.raid.active and not day.imminent()
	if want == fast_forward: return
	fast_forward = want
	Engine.time_scale = 4.0 if want else 1.0

func _show_purse() -> void:
	var t: RefCounted = town_world.town
	var stock: PackedStringArray = []
	if t.plot_owned:
		stock.append("%d crate%s stored" % [t.count("store"), "s" if t.count("store") != 1 else ""])
		if t.suckers > 0:
			stock.append("%d reserved" % t.suckers)
	stock.append("%d wood" % Inventory.count("wood"))
	stock.append("%d metal" % Inventory.count("scrap_metal"))
	if company and company.s.discovered and company.at_north():
		stock = PackedStringArray(["San Plátano","%d red"%company.s.fruit,"%d wood"%company.stock.count("wood"),"%d metal"%company.stock.count("scrap_metal")])
	hud.set_purse(t.money, "  ·  ".join(stock))
	hud.stock_label.visible = not build_mode.enabled   # the build menu has its own list

func _capture() -> void:
	await RenderingServer.frame_post_draw
	var captured := get_viewport().get_texture().get_image()
	var result := captured.save_png(capture_path)
	print("PREVIEW_CAPTURE ", capture_path, " result=", result, " fps=", Engine.get_frames_per_second(), " objects=", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()

func _build_construction() -> void:
	build_grid = load("res://scripts/build/build_grid.gd").new()
	build_grid.name = "BuildGrid"
	add_child(build_grid)
	if world and not world.ranch_location.is_empty():
		# Build area = the hilltop claim (scripts/world/ranch_layout.gd, 80 x 150 m).
		var RL := preload("res://scripts/world/ranch_layout.gd")
		build_grid.territory = Rect2(RL.CENTER - RL.HALF, RL.CLAIM_SIZE)
		build_grid.territory_shape = func(x: float, z: float) -> bool: return RL.in_claim(x, z, -0.5)
		build_grid.base_y = RL.HILL
	hud = load("res://scripts/ui/game_hud.gd").new()
	hud.name = "GameHUD"
	add_child(hud)
	hud.hide()
	build_mode = load("res://scripts/build/build_mode.gd").new()
	build_mode.name = "BuildMode"
	add_child(build_mode)
	build_mode.setup(build_grid, survivor, hud)
	if survivor:
		survivor.build_mode = build_mode
		survivor.hud = hud
	director = load("res://scripts/combat/combat_director.gd").new()
	director.name = "CombatDirector"
	add_child(director)
	hud.bind_world(survivor, director, graybox, world.terrain, build_grid)
	_build_day()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--aliens="):
			_spawn_test_squad(int(arg.trim_prefix("--aliens=")), 14.0 if "--aliens-near" in OS.get_cmdline_user_args() else 60.0)
		if arg.begins_with("--at="):
			_start_at_site.call_deferred(arg.trim_prefix("--at="))

## Debug: -- --at=redwater starts you beside one of that site's containers.
func _start_at_site(id: String) -> void:
	if not scavenging or not survivor:
		return
	await get_tree().physics_frame
	var made: Array = scavenging.spawn_site(id)
	if made.is_empty():
		push_warning("--at: no containers at '%s'" % id)
		return
	var box: Node3D = made[0]
	var spot := box.global_position + Vector3(0, 0.3, 2.4)
	survivor.global_position = spot
	survivor.velocity = Vector3.ZERO
	survivor.visual.rotation.y = 0.0
	survivor.orbit.rotation = Vector3(-0.25, 0.0, 0.0)

## The playable day: the clock, the town and its people, the noon raid and payday.
func _build_day() -> void:
	var layout: Dictionary = graybox.layout if graybox else {}
	day = load("res://scripts/core/day_cycle.gd").new()
	day.name = "DayCycle"
	add_child(day)
	day.setup(survivor, _settlement_centre())
	day.announce.connect(hud.announce)
	scavenging = load("res://scripts/loot/scavenging.gd").new()
	scavenging.name = "Scavenging"
	add_child(scavenging)
	var ground := Callable(graybox, "height_at") if graybox else Callable(world.terrain, "ground_height")
	scavenging.setup(layout if layout is Dictionary else {}, survivor, ground, null, hud, _settlement_centre())
	if include_prototype_map:
		sites = load("res://scripts/combat/sites.gd").new()
		sites.name = "Sites"
		add_child(sites)
		sites.setup(layout, director, survivor)
		sites.set_process(false)
	town_world = load("res://scripts/town/town_world.gd").new()
	town_world.name = "TownWorld"
	add_child(town_world)
	town_world.setup(self)
	day.bind(town_world)
	day.morning.connect(func(_d: int): save_morning.call_deferred())
	story = load("res://scripts/town/story.gd").new()
	story.name = "Story"
	add_child(story)
	story.setup(self, town_world)
	survivor.on_wake = story.wake_player
	interactions = load("res://scripts/town/interactions.gd").new()
	interactions.name = "Interactions"
	add_child(interactions)
	interactions.setup(self, town_world, story)
	objectives = load("res://scripts/core/objectives.gd").new()
	objectives.name = "Objectives"
	add_child(objectives)
	objectives.setup(self)
	inventory_screen = load("res://scripts/ui/inventory_screen.gd").new()
	inventory_screen.name = "InventoryScreen"
	add_child(inventory_screen)
	inventory_screen.setup(survivor, scavenging, town_world.town, hud.gun_icons)
	inventory_screen.goal = objectives.text
	management = load("res://scripts/overhead/management.gd").new()
	management.name = "Management"
	add_child(management)
	management.setup(self)
	cables = load("res://scripts/town/cable_office.gd").new()
	cables.setup(self)
	town_world.town.trade.news.connect(_on_trade_news)
	campaign = load("res://scripts/town/campaign.gd").new()
	add_child(campaign)
	campaign.setup(self)
	company = load("res://scripts/town/company.gd").new()
	add_child(company)
	company.setup(self)
	add_child(nights)
	nights.setup(self)
	add_child(expedition)
	expedition.setup(self)
	if standalone: estate.setup(self)
	updates = load("res://scripts/ui/daily_updates.gd").new()
	hud.add_child(updates)
	updates.setup(self)
	if "--no-day" in OS.get_cmdline_user_args():
		day.events = false
		day.clock.running = false
	day.start_at(day.START_HOUR)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hour="):
			day.start_at(float(arg.trim_prefix("--hour=")))
	if graybox:
		# The map's place names float in the world, and most belong to the old story.
		for sign: Label3D in graybox.find_children("*", "Label3D", true, false):
			sign.visible = false
	_come_ashore.call_deferred()

## Puts you at the end of the pier, facing the village (north).
func _come_ashore() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if standalone: return
	if "--at-plaza" in OS.get_cmdline_user_args() or _loaded_save:
		return
	survivor.global_position = town_world.pier_end()
	survivor.spawn_point = survivor.global_position
	survivor.velocity = Vector3.ZERO
	survivor.orbit.rotation.y = 0.0

func _wait_for_horde() -> void:
	if standalone:
		estate.next_task()
		return
	if day.waiting:
		day.stop_waiting()
	elif day and not day.start_waiting():
		hud.toast(story.hold_reason() if story.hold_reason() != "" else "Nothing to wait for just now")

## Blends Astra's daytime look toward the night look as the clock runs.
var _last_light_minute:=-100.
func _apply_daylight(f: float) -> void:
	# A single sky writer. Updating a ProceduralSkyMaterial can regenerate
	# environment lighting even when the second writer puts the colour back.
	if world and world.get("evening") and world.evening.clock:
		var minute:float=day.clock.minute
		if absf(minute-_last_light_minute)<.1: return
		_last_light_minute=minute
		world.set_daylight(f)
		if standalone: estate.lanterns.update(self,f)
		return
	var env := world_environment.environment
	var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
	if _day_look.is_empty():
		_day_look = {"sun": sun.light_energy, "sun_color": sun.light_color, "ambient": env.ambient_light_energy,
			"fog": env.fog_light_color, "top": sky_mat.sky_top_color, "horizon": sky_mat.sky_horizon_color}
	sun.light_energy = lerpf(0.32, _day_look.sun, f)
	sun.light_color = Color("a0bdff").lerp(_day_look.sun_color, f)
	env.ambient_light_energy = lerpf(0.22, _day_look.ambient, f)
	env.fog_light_color = Color("5c7291").lerp(_day_look.fog, f)
	sky_mat.sky_top_color = Color("142949").lerp(_day_look.top, f)
	sky_mat.sky_horizon_color = Color("be9b9c").lerp(_day_look.horizon, f)
	if world and world.has_method("set_daylight"):
		world.set_daylight(f)

func _settlement_centre() -> Vector3:
	return world.ranch_origin if world else Vector3.ZERO

## Debug: a squad of Assault aliens straight ahead of where the survivor is looking.
func _spawn_test_squad(count: int, distance: float = 110.0) -> void:
	if not survivor or not director:
		return
	var ahead: Vector3 = -survivor.player_camera.global_transform.basis.z if survivor.active else Vector3.FORWARD
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	director.spawn_squad("assault", count, survivor.global_position + ahead * distance, _settlement_centre())
	hud.toast("%d soldiers %d m ahead" % [count, int(distance)])

## Imported nodes tagged with a piece_id (Blender custom property -> glTF extras) become
## scrappable world objects; untagged meshes keep plain static collision.
func _adopt_salvage(root: Node) -> void:
	var adopted: Array = []
	for node in root.find_children("*", "Node3D", true, false):
		var tags := _piece_tags(node)
		if tags.is_empty() or adopted.any(func(a): return a.is_ancestor_of(node)):
			continue
		var def := Catalog.get_def(String(tags.get("piece_id", "")))
		var salvage := Catalog.parse_amounts(String(tags.get("salvage", "")))
		if def.is_empty():
			def = Catalog.salvage_def(String(tags.get("display_name", node.name)), salvage)
		elif not salvage.is_empty():
			def = def.duplicate()
			def["salvage"] = salvage
		var body := BuildableScript.new()
		body.name = "Salvage_" + node.name
		node.get_parent().add_child(body)
		body.global_transform = node.global_transform
		node.reparent(body, true)
		body.adopt(node, def)
		body.world_id = String(node.name)
		world_objects[body.world_id] = body
		adopted.append(node)
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not adopted.any(func(a): return a == mesh or a.is_ancestor_of(mesh)):
			mesh.create_trimesh_collision()

func _piece_tags(node: Node) -> Dictionary:
	var tags := {}
	if node.has_meta("extras") and typeof(node.get_meta("extras")) == TYPE_DICTIONARY:
		tags = node.get_meta("extras").duplicate()
	for key in ["piece_id", "salvage", "display_name"]:
		if node.has_meta(key):
			tags[key] = node.get_meta(key)
	return tags if tags.has("piece_id") or tags.has("salvage") else {}

## A sheltered 2x1 room with a bed (5 of 6 sides walled) and an open lean-to (2 of 4) for testing.
func _place_test_shelters() -> void:
	for e in [Vector4i(3, 3, 0, 0), Vector4i(4, 3, 0, 0), Vector4i(3, 4, 0, 0), Vector4i(5, 3, 0, 1)]:
		build_mode.spawn_by_id("wood_wall", "edge", e)
	build_mode.spawn_by_id("wood_doorway", "edge", Vector4i(4, 4, 0, 0))
	build_mode.spawn_by_id("wood_floor", "cell", Vector3i(3, 3, 0))
	build_mode.spawn_by_id("wood_floor", "cell", Vector3i(4, 3, 0))
	build_mode.spawn_by_id("metal_roof", "cell", Vector3i(3, 3, 1))
	build_mode.spawn_by_id("metal_roof", "cell", Vector3i(4, 3, 1))
	build_mode.spawn_by_id("bed", "furniture", Vector3i(3, 3, 0))
	build_mode.spawn_by_id("scrap_wall", "edge", Vector4i(6, 3, 0, 0))
	build_mode.spawn_by_id("scrap_wall", "edge", Vector4i(7, 3, 0, 1))
	build_mode.spawn_by_id("metal_roof", "cell", Vector3i(6, 3, 1))
	build_mode.spawn_by_id("barricade", "edge", Vector4i(3, 6, 0, 0))

## A quiet save at each dawn, so a bad day can be replayed from the morning (F8).
func morning_path() -> String:
	return save_path.get_basename() + "_morning.json"

func save_morning() -> void:
	if not build_grid or not exploring or survivor.dead or company.front.lost: return
	var data = _snapshot()
	SaveGame.write(data, morning_path())
	if standalone and estate.recorder: estate.recorder.archive(data)

func load_morning() -> void:
	if not SaveGame.exists(morning_path()):
		hud.toast("No morning save yet. One is made at each dawn.")
		return
	var kept := save_path
	save_path = morning_path()
	load_settlement()
	save_path = kept
	hud.toast("Back to this morning")

func save_settlement(message: String = "Saved") -> void:
	if not build_grid:
		return
	if survivor.dead or company.front.lost:
		hud.toast("Get back on your feet before saving.")
		return
	if standalone and estate.visits.fighting():
		hud.toast("Finish the village defense or retreat before saving.")
		return
	var data := _snapshot()
	var err := SaveGame.write(data, save_path)
	if err == OK:
		if standalone and estate.visits.active(): message+="   •   Resume at home"
		if management.active: management.message(message)
		hud.toast("%s  ·  %d pieces" % [message, data.pieces.size()])
	else:
		hud.toast("Save failed (%s)" % error_string(err))
		push_error("Save failed: %s" % error_string(err))

func _snapshot() -> Dictionary:
	var data := SaveGame.capture(build_grid, Inventory.counts, estate.visits.home if standalone and estate.visits.active() else survivor.global_position)
	if scavenging:
		data["scavenging"] = scavenging.save_state()
	data["kit"] = survivor.kit_state()
	data["health"] = survivor.health.health
	data["day"] = day.save_state()
	data["village"] = town_world.save_state()
	data["company"] = company.save_state()
	data["story"] = story.save_state()
	data["chart"] = management.chart.save_state()
	if standalone and estate.recorder: estate.recorder.stamp(data)
	return data

var _loaded_save := false

func load_settlement(quiet := false) -> void:
	var data := SaveGame.read(save_path)
	if data.is_empty():
		hud.toast("No save found")
		return
	if standalone:
		if estate.recorder: estate.recorder.stop()
		estate.visits.cleanup()
		if town_world.town.civic.has("estate"): estate.siege.finish()
		if campaign.turrets.gun: campaign.turrets.leave()
		for shell in get_tree().get_nodes_in_group("defense_shells"):
			shell.set_physics_process(false)
			shell.queue_free()
	_loaded_save = true
	management.chart.restore(data.get("chart", []))
	build_mode.clear_hover()
	SaveGame.clear(build_grid)
	var warnings := SaveGame.restore(data, build_grid, build_mode.spawn_by_id)
	for warning in warnings:
		push_warning(warning)
	Inventory.set_counts(SaveGame.inventory_from(data))
	if scavenging:
		scavenging.load_state(data.get("scavenging", {}))
	if data.has("kit"):
		survivor.load_kit(data["kit"])
	if survivor.dead:
		survivor.respawn()
	if data.has("day"):
		day.load_state(data["day"])
	company.restore(data.get("company",{}),true)
	if data.has("village"):
		town_world.load_state(data["village"])
	expedition.reset()
	company.competition.restore()
	company.competition.ledger_loaded()
	if data.has("story"):
		story.load_state(data["story"])
	survivor.health.health = clampf(float(data.get("health",100)),1,100)
	survivor._push_hud()
	campaign.restore()
	company.sync_grid()
	company.front.sync_people()
	# Scrapped world objects stay hidden; ones not scrapped in this save come back.
	for id in world_objects:
		world_objects[id].set_retired(build_grid.scrapped_world.has(id))
	var spot = SaveGame.player_position_from(data)
	if spot != null:
		survivor.global_position = spot
		survivor.velocity = Vector3.ZERO
	company.competition.mine.resume()
	if standalone:
		estate.restored()
		if estate.recorder: estate.recorder.start(data.get("playtest",{}))
	if not quiet:
		hud.toast("Loaded save from %s" % String(data.get("saved_at", "?")).replace("T", " "))
