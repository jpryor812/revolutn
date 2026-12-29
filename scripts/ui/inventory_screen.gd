extends CanvasLayer
## The inventory (P, or D-pad up): weapons, materials, ammo and misc on tabs, a list on the
## left and details on the right. The game is paused while it's open.
##
## Keys: A/D or arrows change tab, W/S or arrows move, E or Enter takes a gun in hand,
## 1-3 puts it in that quick-selector place, F adds or removes it, P or Esc closes.
## Mouse: click tabs, rows and the buttons; double-click a gun to take it in hand.
## Controller: L1/R1 tabs, D-pad moves, Cross equips, Square favorites, Circle closes.

const P = preload("res://scripts/ui/palette.gd")
const Content = preload("res://scripts/core/content.gd")
const Pad = preload("res://scripts/core/gamepad.gd")
const TABS := ["WEAPONS", "MATERIALS", "AMMO", "MISC"]
## Guns you don't own yet but can get, and where. (Black-market guns join this list later.)
const WANTED := {"hunting_rifle": "Captain Hale at the dock sells it for $20."}

var player: Node
var scavenging: Node
var town: RefCounted           # scripts/town/town.gd
var icons: Node
var is_open := false
var tab := 0
var row := 0
## Rows on the current tab: {id, name, amount, color, tag, kind}.
var rows: Array = []
var _root: Control
var _tab_bar: HBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _detail: VBoxContainer
var _footer: Label
var goal := Callable()  # -> what to do next, in words (objectives.gd)
var _goal: Label

func setup(who: Node, the_scavenging: Node, the_town, gun_icons: Node) -> void:
	player = who
	scavenging = the_scavenging
	town = the_town
	icons = gun_icons
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()

func open() -> void:
	if is_open or player == null or player.dead:
		return
	is_open = true
	row = 0
	_root.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.hide()
	get_tree().paused = false
	if player.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------------------------------------------------------- what's in it

func rows_for(which: int) -> Array:
	var out: Array = []
	match which:
		0:
			for w in player.weapons:
				var id := String(w.id)
				var tag := "IN HAND" if String(player.weapon.get("id", "")) == id else ""
				var place: int = player.favorites.find(id)
				if place >= 0:
					tag = ("★ %d   " % (place + 1)) + tag
				out.append({"id": id, "name": String(Content.weapon(id).get("name", id)), "amount": player.rounds_for(id), "color": P.GREEN, "tag": tag})
			for id in WANTED:
				if not player.weapons.any(func(w): return String(w.id) == id):
					out.append({"id": id, "name": String(Content.weapon(id).get("name", id)), "amount": 0, "color": P.DIM, "tag": "NOT YET YOURS", "wanted": true})
		1:
			for id in Inventory.MATERIALS:
				var carried := int(scavenging.pack.get(id, 0)) if scavenging else 0
				if Inventory.count(id) + carried > 0:
					out.append({"id": id, "name": Inventory.display_name(id), "amount": Inventory.count(id), "color": P.resource(id),
						"tag": "+%d in pack" % carried if carried > 0 else ""})
		2:
			var calibers: Array = player.ammo.keys()
			for w in player.weapons:
				var c := String(player.weapon_stats(String(w.id)).get("ammo", ""))
				if c != "" and not calibers.has(c):
					calibers.append(c)
			for c in calibers:
				out.append({"id": c, "name": "Bananas" if c == "bananas" else "%s rounds" % c, "amount": int(player.ammo.get(c, 0)), "color": P.GREEN, "tag": ""})
		3:
			if town:
				out.append({"id": "crates", "name": "Crates of bananas", "amount": town.count("store"), "color": P.GREEN, "tag": "in the storehouse"})
				out.append({"id": "suckers", "name": "Planting crates", "amount": int(town.suckers), "color": P.GREEN, "tag": "to plant"})
				for id in ["watch","necklace"]:
					if town.civic.get(id,0)>0:
						out.append({"id":id,"name":"Watches" if id=="watch" else "Necklaces","amount":int(town.civic[id]),"color":P.GREEN,"tag":"sell or take apart"})
				for id in ["gear","crystal"]:
					if int(town.civic.get(id,0))>0:
						out.append({"id":id,"name":"Gears" if id=="gear" else "Crystals","amount":int(town.civic[id]),"color":P.GREEN,"tag":"generator parts"})
			if scavenging:
				for id in scavenging.pack:
					if not Inventory.MATERIALS.has(id):
						out.append({"id": id, "name": scavenging.item_name(id), "amount": int(scavenging.pack[id]), "color": P.GREEN, "tag": "in pack"})
				out.append({"id": "pack", "name": "Pack weight", "amount": ceili(scavenging.pack_weight()), "color": P.GREEN, "tag": "of %d" % int(scavenging.capacity())})
	return out

func selected() -> Dictionary:
	return rows[row] if row >= 0 and row < rows.size() else {}

## What the right-hand side says about a row: a list of [label, value].
func details_for(which: int, entry: Dictionary) -> Array:
	var id := String(entry.get("id", ""))
	match which:
		0:
			var s: Dictionary = player.weapon_stats(id)
			var sheet := Content.weapon(id)
			var get_it: Array = [["Where to get it", WANTED[id]]] if entry.get("wanted", false) else []
			return get_it + [["Type", String(sheet.get("class", ""))], ["Damage", "%d" % int(s.damage)], ["Shots a second", "%.1f" % float(s.rate)],
				["Range", "%d m" % int(s.range)], ["Magazine", str(s.magazine)], ["Reload", "%.1f s" % float(s.reload)],
				["Ammo", "%s  (%d left)" % [s.ammo, player.rounds_for(id)]], ["", String(sheet.get("notes", ""))]]
		1:
			for m in Content.materials():
				if String(m.id) == id:
					return [["In the village", str(Inventory.count(id))], ["In your pack", str(int(scavenging.pack.get(id, 0)) if scavenging else 0)],
						["Rarity", String(m.get("rarity", ""))], ["Found", String(m.get("source", ""))], ["Used for", String(m.get("uses", ""))]]
		2:
			for c in Content.table("ammo_calibers"):
				if String(c.name) == id:
					return [["Spare", str(entry.amount)], ["Fits", String(c.get("used_by", ""))]]
			return [["Spare", str(entry.amount)]]
		3:
			match id:
				"watch","necklace": return [["Sell to Captain Hale","$4 each"],["Workbench","1 %s each"%("gear" if id=="watch" else "crystal")]]
				"gear","crystal": return [["", "A generator takes 3 gears, 2 crystals and 4 metal."]]+([["Sell to Captain Hale","$4 each"]] if id=="gear" else [])
				"crates": return [["", "Plant a full crate at a mound, sell it at the dock or open it for %d bananas at the storehouse." % town.shots_per_crate()]]
				"suckers": return [["", "One crate per new tree. Hold E at a mound in the field, or leave it to your farmers."]]
				"pack": return [["", "Walk into the village to unload your pack into the stockpile."]]
	return []

# ---------------------------------------------------------------- doing things

func set_tab(which: int) -> void:
	tab = posmod(which, TABS.size())
	row = 0
	refresh()

func move(step: int) -> void:
	if not rows.is_empty():
		row = posmod(row + step, rows.size())
		refresh()

func equip() -> void:
	if tab == 0 and not selected().is_empty() and not selected().get("wanted", false):
		player.switch_to_id(selected().id)
		refresh()

func favorite_at(place: int) -> void:
	if tab == 0 and not selected().is_empty() and not selected().get("wanted", false):
		player.set_favorite(place, selected().id)
		refresh()

## Adds the gun to the first empty place (or the last one if they're full), or takes it out.
func toggle_favorite() -> void:
	if tab != 0 or selected().is_empty() or selected().get("wanted", false):
		return
	var id: String = selected().id
	if player.favorites.has(id):
		player.remove_favorite(id)
	else:
		var free: int = player.favorites.find("")
		player.set_favorite(free if free >= 0 else player.favorites.size() - 1, id)
	refresh()

func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey:
		# The game underneath never sees keys while this is open.
		get_viewport().set_input_as_handled()
		if not event.pressed:
			return
		match event.physical_keycode:
			KEY_UP, KEY_W: move(-1)
			KEY_DOWN, KEY_S: move(1)
		if event.echo:
			return
		match event.physical_keycode:
			KEY_P, KEY_ESCAPE: close()
			KEY_LEFT, KEY_A: set_tab(tab - 1)
			KEY_RIGHT, KEY_D, KEY_TAB: set_tab(tab + 1)
			KEY_E, KEY_ENTER: equip()
			KEY_F: toggle_favorite()
			KEY_1, KEY_2, KEY_3: favorite_at(event.physical_keycode - KEY_1)
	elif event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if not event.pressed:
			return
		match event.button_index:
			Pad.DPAD_UP: move(-1)
			JOY_BUTTON_DPAD_DOWN: move(1)
			Pad.L1: set_tab(tab - 1)
			Pad.R1: set_tab(tab + 1)
			Pad.CROSS: equip()
			Pad.SQUARE: toggle_favorite()
			Pad.CIRCLE: close()

# ---------------------------------------------------------------- drawing it

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0.03, 0.01, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var frame := PanelContainer.new()
	frame.anchor_left = 0.12
	frame.anchor_right = 0.88
	frame.anchor_top = 0.1
	frame.anchor_bottom = 0.9
	frame.add_theme_stylebox_override("panel", P.box(P.PANEL_SOLID, P.DIM, 2, 26))
	_root.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	frame.add_child(column)
	_goal = P.label("", 17, Color("ffd23a"))
	column.add_child(_goal)
	_tab_bar = HBoxContainer.new()
	_tab_bar.add_theme_constant_override("separation", 8)
	column.add_child(_tab_bar)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 34)
	column.add_child(body)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 1.15
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 8)
	body.add_child(_detail)
	_footer = P.label("", 14, P.DIM.lightened(0.25))
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_footer)

func _button(text: String, size: int, lit: bool, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", P.box(Color(0.1, 0.36, 0.17) if lit else Color.TRANSPARENT, P.GREEN if lit else Color(P.DIM, 0.5), 1, 12))
	b.add_theme_stylebox_override("hover", P.box(Color(0.07, 0.25, 0.12), P.DIM, 1, 12))
	b.add_theme_stylebox_override("pressed", P.box(Color(0.1, 0.36, 0.17), P.GREEN, 1, 12))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, P.BRIGHT if lit else P.GREEN)
	b.pressed.connect(action)
	return b

func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func refresh() -> void:
	_goal.text = goal.call() if goal.is_valid() else ""
	_goal.visible = _goal.text != ""
	rows = rows_for(tab)
	row = clampi(row, 0, maxi(rows.size() - 1, 0))
	_clear(_tab_bar)
	for i in TABS.size():
		_tab_bar.add_child(_button(TABS[i], 22, i == tab, set_tab.bind(i)))
	_clear(_list)
	for i in rows.size():
		_list.add_child(_row(i))
	if rows.is_empty():
		_list.add_child(P.label("No weapons yet. There's a workbench in the old house, and drawings." if tab == 0 else "Nothing here yet.", 18, P.DIM.lightened(0.25)))
	elif _list.get_child_count() > row:
		_scroll.ensure_control_visible.call_deferred(_list.get_child(row))
	_show_detail()
	_footer.text = "A / D  tabs    ·    W / S  choose    ·    %sP  close" % ("E  take in hand    ·    1 2 3  put in that quick slot    ·    F  add / remove    ·    " if tab == 0 else "")

func _row(i: int) -> Control:
	var entry: Dictionary = rows[i]
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", P.box(Color(0.1, 0.36, 0.17, 0.85) if i == row else Color(0.04, 0.14, 0.08, 0.6), P.GREEN if i == row else Color.TRANSPARENT, 1, 12))
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			row = i
			if event.double_click:
				equip()
			refresh())
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(line)
	var title := P.label(entry.name, 20, entry.color)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	if entry.tag != "":
		line.add_child(P.label(entry.tag, 14, P.WARN))
	line.add_child(P.label(str(entry.amount), 22, entry.color))
	return panel

func _show_detail() -> void:
	_clear(_detail)
	var entry := selected()
	if entry.is_empty():
		return
	_detail.add_child(P.label(String(entry.name).to_upper(), 28, entry.color))
	if tab == 0:
		var art: Texture2D = icons.icon(entry.id) if icons else null
		if art:
			var pic := TextureRect.new()
			pic.texture = art
			pic.custom_minimum_size = Vector2(0, 170)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_detail.add_child(pic)
	for pair in details_for(tab, entry):
		if String(pair[1]) == "":
			continue
		var line := HBoxContainer.new()
		if pair[0] != "":
			var key := P.label(pair[0], 17, P.DIM.lightened(0.25))
			key.custom_minimum_size.x = 150
			line.add_child(key)
		var value := P.label(pair[1], 17, P.BRIGHT)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(value)
		_detail.add_child(line)
	if tab == 0 and not entry.get("wanted", false):
		var held := String(player.weapon.get("id", "")) == String(entry.id)
		_detail.add_child(_button("IN HAND" if held else "TAKE IN HAND  (E)", 17, held, equip))
		var slots := HBoxContainer.new()
		slots.add_theme_constant_override("separation", 6)
		slots.add_child(P.label("Quick slot", 16))
		for i in player.favorites.size():
			slots.add_child(_button(str(i + 1), 17, player.favorites[i] == entry.id, favorite_at.bind(i)))
		if player.favorites.has(entry.id):
			slots.add_child(_button("Remove (F)", 15, false, toggle_favorite))
		_detail.add_child(slots)
