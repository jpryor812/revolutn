extends "res://scripts/ui/workbench_screen.gd"
## Share the original camera, floating models, panels and controls. The estate
## pays out of the company stores and saves equipment with the defense roster.
const RECIPES = preload("res://scripts/hq/catalog.gd").GUN_COSTS
const PRICE = 1000
const MODS = [
	{"id":"spring","name":"Return spring","effect":"20% less reload time","metal":2},
	{"id":"capacity","name":"Extended feed","effect":"Holds 2 more bananas","metal":3},
]

func launch(game: Node, at: Vector3) -> void:
	story = game
	_at = at
	gun = 1 if story.combat.raid.rifle else 0
	_place_camera(game, game.combat.player.global_position)
	for node in [game.ui, game.combat.overlay, game.combat.player, game.land.residents, game.landing]:
		_put_away(node)
	_fit()
	draw_page()

func _recipe(id: String) -> Dictionary:
	return RECIPES.get(id, {})

func _owned() -> bool:
	return story.combat.player.armed if gun == 0 else gun == 1 and story.combat.has_repeater()

func _equipped() -> bool:
	return _owned() and story.combat.raid.rifle == (gun == 1)

func _installed(i: int) -> bool:
	return MODS[i].id in story.combat.raid.get("mods", {}).get(GUNS[gun].id, [])

func _locked() -> String:
	if gun > 1: return "No drawing yet"
	if _owned() or gun == 0: return ""
	if story.landing.opening: return "Make the revolver first"
	if not story.sites("armory"): return "Build an armory first"
	return ""

# Guards retain their service weapon. Spares are additional company property
# and can be issued to any resident without taking a gun out of a quick slot.
func _crew() -> Array:
	var active: Array = story.s.people.filter(func(p):return p.status == "active")
	active.sort_custom(func(a,b):return a.role == "guard" and b.role != "guard")
	return active

func guard_order() -> bool:
	return story.landing.stage == "guard_workshop"

func turn_to(to: String) -> void:
	if guard_order(): return
	if to != "give":
		super.turn_to(to)
		return
	if mode != "guns" or not _owned() or story.landing.opening or _crew().is_empty():return
	mode = "give"
	pick = 0
	note = ""
	draw_page()

func _people() -> void:
	var crew := _crew()
	var top := clampi(pick - ROWS + 2, 0, maxi(0, crew.size() - ROWS))
	var b := _box(Rect2(364, 478, 440, 218), "Issue a spare   •   %d of %d" % [pick+1,crew.size()])
	for row in mini(ROWS,crew.size()):
		var i := top+row
		var p: Dictionary = crew[i]
		var held: String = p.get("gun","")
		var label := "Service" if p.role=="guard" else "None"
		if held:label = "Revolver" if held=="38_revolver" else "Repeater"
		_row_button(b,40+row*28,i,i==pick,p.name)
		_line(b,40+row*28,p.name,"%s  •  %s"%[p.role.capitalize(),label],P.INK if i==pick else CREAM,215.)

func _issue() -> void:
	var p: Dictionary = _crew()[pick]
	var id: String = GUNS[gun].id
	var take_back: bool = p.get("gun","") == id
	if not take_back and not story.s.get("spares",{}).get(id,0):
		var cost := _recipe(id)
		if story.s.wood < cost.wood or story.s.metal < cost.metal:return
		story.s.wood -= cost.wood
		story.s.metal -= cost.metal
	elif not take_back:
		story.s.spares[id] -= 1
	story.combat.return_spare(p)
	if not take_back:p.gun = id
	_tell("Returned to stores." if take_back else "Issued to %s." % p.name,true)

func primary() -> Dictionary:
	var recipe := _recipe(GUNS[gun].id)
	if guard_order() and gun == 0:
		return {"text":"Craft guard revolver %d / 2" % (story.landing.drill.count()+1),"off":"" if story.s.wood>=recipe.wood and story.s.metal>=recipe.metal else "Check your wood and metal"}
	if mode == "give":
		var id: String = GUNS[gun].id
		if _crew()[pick].get("gun","") == id:return {"text":"Take back","off":""}
		if story.s.get("spares",{}).get(id,0)>0:return {"text":"Issue spare","off":""}
		return {"text":"Craft and issue","off":"" if story.s.wood>=recipe.wood and story.s.metal>=recipe.metal else "Check your wood and metal"}
	if mode == "mods":
		if _installed(pick): return {"text":"Installed","off":"Already fitted"}
		return {"text":"Install","off":"" if story.s.metal >= MODS[pick].metal else "Need more metal"}
	if _locked(): return {"text":"Locked","off":_locked()}
	if _equipped(): return {"text":"Equipped","off":"Already equipped"}
	if _owned(): return {"text":"Equip","off":""}
	var enough: bool = story.s.wood >= recipe.wood and story.s.metal >= recipe.metal
	return {"text":"Craft","off":"" if enough else "Check your wood and metal"}

func press() -> void:
	var action := primary()
	if action.off:
		_tell(action.off)
	elif guard_order() and gun == 0:
		var game := story
		game.landing.drill.craft()
		if not game.workbench: return
		_tell("One ready. Craft a second revolver.",true)
	elif mode == "give":
		_issue()
	elif mode == "mods":
		var part: Dictionary = MODS[pick]
		var raid: Dictionary = story.combat.raid
		if not raid.has("mods"): raid.mods = {}
		var id: String = GUNS[gun].id
		if not raid.mods.has(id): raid.mods[id] = []
		raid.mods[id].append(part.id)
		story.s.metal -= part.metal
		if _equipped(): story.combat.sync_gun()
		_tell(part.name + " fitted.", true)
	elif _owned():
		story.combat.select_gun(gun == 1)
		_tell("Equipped.", true)
	elif gun == 0:
		var game := story
		game.close_workbench()
		game.landing.craft()
		return
	else:
		story.combat.equip("rifle")
		_tell("Banana Repeater crafted.", true)
	draw_page()

func buy() -> void:
	if mode != "guns" or gun != 1 or _owned() or _locked(): return
	if story.pay(PRICE):
		story.combat.select_gun(true)
		_tell("Banana Repeater purchased.", true)
	else: _tell("Not enough cash.")
	draw_page()

func open_crate() -> void:
	var before: int = story.s.ammo
	story.combat.equip("ammo")
	var added: int = story.s.ammo - before
	_tell("+%d bananas" % added if added else "No crates in the warehouse.", added > 0)
	draw_page()

func _stats(g: Dictionary, recipe: Dictionary) -> void:
	var b := _box(Rect2(84, 530, 268, 166), "How it shoots")
	if recipe.is_empty(): return
	var s: Dictionary = story.combat.shooter.stats_for(g.id)
	_line(b, 42, "Body hits to KO", "1" if gun else "2", CREAM, 72)
	_line(b, 71, "Shots a second", "%.1f" % s.rate, CREAM, 72)
	_line(b, 100, "Base reload", "%.2f s" % s.reload, CREAM, 84)
	_line(b, 129, "Bananas held", str(s.magazine), CREAM, 72)

func _guns() -> void:
	var mods := mode == "mods"
	var b := _box(Rect2(364, 478, 440, 218), "Mods" if mods else "Guns")
	for i in (MODS.size() if mods else GUNS.size()):
		var on := i == (pick if mods else gun)
		var label: String = MODS[i].name if mods else GUNS[i].name
		var state := "Locked"
		if mods: state = "Installed" if _installed(i) else "%d metal" % MODS[i].metal
		elif i == 0 and guard_order(): state = "%d / 2 ready" % story.landing.drill.count()
		elif i == 0: state = ("Owned" if story.combat.raid.rifle else "Equipped") if story.combat.player.armed else "Craft"
		elif i == 1:
			if story.combat.has_repeater(): state = "Equipped" if story.combat.raid.rifle else "Owned"
			elif not story.landing.opening and story.sites("armory"): state = "Craft or buy"
		_row_button(b, 40 + i * 28, i, on, label)
		_line(b, 40 + i * 28, label, state, P.INK if on else (FAINT if state == "Locked" else CREAM), 130)
	if mods:
		_line(b, 112, MODS[pick].effect, "", ENOUGH, 5)
		_line(b, 144, "Applies to this weapon only.", "", CREAM, 5)

func _needs(_g: Dictionary, recipe: Dictionary) -> void:
	var b := _box(Rect2(816, 530, 380, 166), "Company stores" if _owned() else "Needed to craft one")
	if guard_order() and gun == 0:
		_line(b,42,"Guards’ revolvers","%d / 2"%story.landing.drill.count(),CREAM)
		_line(b,71,"Wood per gun","%d of %d"%[story.s.wood,recipe.wood],ENOUGH)
		_line(b,100,"Metal per gun","%d of %d"%[story.s.metal,recipe.metal],ENOUGH)
		_line(b,129,"Take both to the barricades.","",CREAM,5)
	elif mode == "give":
		_line(b,42,"Spares on hand",str(story.s.get("spares",{}).get(_g.id,0)),CREAM)
		_line(b,71,"Craft one","%d wood, %d metal"%[recipe.wood,recipe.metal],CREAM,180.)
		_line(b,100,"Guards keep a service weapon.","",FAINT,5)
		_line(b,129,"Other workers fight if armed.","",FAINT,5)
	elif _locked(): _line(b, 42, _locked(), "", SHORT, 5)
	elif _owned():
		_line(b, 42, "Metal", str(story.s.metal), CREAM)
		_line(b, 71, "Shared bananas", str(story.s.ammo), CREAM)
		_line(b, 100, "Stored crates", str(story.economy.stored(story.s.econ)), CREAM)
		if mode == "guns":
			var slot: int = story.combat.shooter.favorites.find(_g.id)
			_line(b, 129, "Assign with 1, 2, 3", "Slot %d" % (slot + 1) if slot >= 0 else "No slot", ENOUGH, 102)
	else:
		for item in recipe:
			var have: int = story.s[item]
			_line(b, 42 if item == "wood" else 71, item.capitalize(), "%d of %d" % [have, recipe[item]], ENOUGH if have >= recipe[item] else SHORT)
		_line(b, 100, "Cash" if gun else "Shared bananas", "$%d" % story.s.cash if gun else str(story.s.ammo), CREAM)
		if not gun: _line(b, 129, "Save a few for healing with H.", "", FAINT, 5)

func _bar() -> void:
	var action := primary()
	var rows := [["E","",action.text,press,true,action.off == ""]]
	if mode == "guns":
		if _owned() and not guard_order(): rows.append(["M","","Mods",turn_to.bind("mods"),false,true])
		elif gun == 1 and not _locked(): rows.append(["F","","Buy for $%d" % PRICE,buy,false,story.s.cash >= PRICE])
		if _owned() and not story.landing.opening: rows.append(["G","","Give to a citizen",turn_to.bind("give"),false,not _crew().is_empty()])
		if not story.landing.opening: rows.append(["B","","Open a crate",open_crate,false,story.economy.stored(story.s.econ) > 0])
		rows.append(["Esc","","Leave",story.close_workbench,false,true])
	else: rows.append(["Esc","","Back",turn_to.bind("guns"),false,true])
	_buttons(rows, false)

func move(by: int) -> void:
	if mode == "mods": _choose_row(posmod(pick + by, MODS.size()))
	else: super.move(by)

func key(event: InputEvent) -> bool:
	if event is InputEventJoypadButton and event.pressed:
		var mapping := {Pad.CROSS:KEY_E,Pad.CIRCLE:KEY_ESCAPE,Pad.SQUARE:KEY_M,Pad.TRIANGLE:KEY_G,Pad.R1:KEY_B,Pad.DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN}
		if not mapping.has(event.button_index):return false
		var button := InputEventKey.new()
		button.keycode = mapping[event.button_index]
		button.pressed = true
		return key(button)
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode if event.keycode else event.physical_keycode
		match k:
			KEY_1, KEY_2, KEY_3:
				if mode == "guns" and _owned():
					story.combat.shooter.set_favorite(k - KEY_1, GUNS[gun].id)
					draw_page()
			KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: press()
			KEY_ESCAPE:
				if mode == "guns": story.close_workbench()
				else: turn_to("guns")
			KEY_G: turn_to("give")
			KEY_M:
				if mode == "guns" and _owned(): turn_to("mods")
			KEY_B:
				if mode == "guns" and not story.landing.opening: open_crate()
			KEY_F: buy()
			KEY_DOWN, KEY_S: move(1)
			KEY_UP, KEY_W: move(-1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: move(-1)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: move(1)
	return true
