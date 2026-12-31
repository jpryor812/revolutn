extends VBoxContainer
## The clocks ticking against you, top right: when the troops come, and when somebody leaves town.
## On foot under the level badge (community.gd), and on the overhead map (desk.gd).
const Paper = preload("res://scripts/ui/paper.gd")
const WIDTH := 220.0
var sim:=Button.new()
var _shown: Array = []
var _rows: Array = []            # [panel, title, time, why]

func _init() -> void:
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func bind_day(day:Node) -> void:
	add_child(sim)
	sim.custom_minimum_size=Vector2(WIDTH,38)
	sim.focus_mode=Control.FOCUS_NONE
	sim.add_theme_font_size_override("font_size",14)
	sim.add_theme_color_override("font_color",Paper.INK)
	sim.add_theme_color_override("font_hover_color",Paper.INK)
	sim.add_theme_stylebox_override("normal",Paper.sheet(Color("ffda65"),Paper.INK,2,8,5))
	sim.add_theme_stylebox_override("hover",Paper.sheet(Color("fff3cf"),Paper.INK,2,8,5))
	sim.pressed.connect(day.toggle_sim)

## rows: [{title, left (game minutes), why, red}]
func show_rows(rows: Array,day:Node) -> void:
	if day.home_defense():
		sim.hide()
		for row in _rows: row[0].hide()
		return
	var running:bool=day.simulating()
	var target:Dictionary=day.event_target(rows)
	var title:String=day.sim_target if running else target.name
	sim.text=("Stop 16×   [T]" if running else "Sim to next event   [T]")+"\n"+title
	sim.tooltip_text="Return to normal speed" if running else "16× until %s. Stops early for threats, village attacks or departures."%target.name
	sim.disabled=not running and ((day.warned and not day.home_defense()) or day.world.raid.active or target.at<=day.clock.day*1440.+day.clock.minute)
	sim.visible=not (day.home_defense() and day.world.raid.active)
	if rows == _shown: return
	_shown = rows.duplicate(true)
	while _rows.size() < rows.size(): _add()
	move_child(sim,-1)
	for i in _rows.size():
		var mine: Array = _rows[i]
		mine[0].visible = i < rows.size()
		if i >= rows.size(): continue
		var r: Dictionary = rows[i]
		var hot: bool = r.get("red", false)
		mine[0].add_theme_stylebox_override("panel", Paper.sheet(Color("7d1712f2") if hot else Color("103e35f2"), Color("ffb3a1") if hot else Color("ffda65"), 2, 10, 4))
		mine[1].text = String(r.title).to_upper()
		mine[2].text = "On hold" if r.get("pending",false) else span(int(r.left))
		mine[3].text = String(r.get("why", ""))
		mine[3].visible = mine[3].text != ""
	reset_size()

static func span(minutes: int) -> String:
	var m := maxi(0, minutes)
	if m >= 1440: return "%dd %02dh %02dm" % [m / 1440, (m / 60) % 24, m % 60]
	return "%dh %02dm" % [m / 60, m % 60]

func _add() -> void:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = WIDTH
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var made: Array = [p]
	for spec in [[13, Color("fff3cf"), Paper.plate()], [27, Color("ffe27a"), Paper.money()], [13, Color("fff3cf"), Paper.typed()]]:
		var l := Paper.label("", spec[0], spec[1], spec[2], spec[0] == 13)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		made.append(l)
	_rows.append(made)
