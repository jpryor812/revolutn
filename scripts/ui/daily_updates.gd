extends PanelContainer
## Daily updates: a bulleted list down the right side of the screen. It collects what happened
## during the day (ships sailing and landing, contracts paid or missed, raids, payroll, hero and
## village news, the lab) and shows the list each morning after you sleep. The × folds it into a
## small tab; click the tab to open it again. Nothing is kept past the next morning.
const Paper = preload("res://scripts/ui/paper.gd")
const MAX_LINES := 8
var main: Node
var lines: Array = []      ## collected since the last morning
var shown: Array = []      ## the list on screen
var shown_day := 0
var folded := false
var todo := false          ## × turns the news into a list of things to do next; C closes it
var _todo_timer := 0.0
var _box: VBoxContainer
var _title: Button
var _list: VBoxContainer
var books := {}            ## yesterday's short P&L: {sales, loot, payroll, purchases, cash}

func setup(owner: Node) -> void:
	main = owner
	name = "DailyUpdates"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Paper.sheet(Color(0.98, 0.95, 0.86, 0.94), Paper.LABEL_GREEN, 2, 10, 6))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_top = 64.0     # under the XP badge, so the P&L and the list fit above the bottom bar
	offset_right = -10.0
	custom_minimum_size.x = 320
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 5)
	add_child(_box)
	var top := HBoxContainer.new()
	_box.add_child(top)
	_title = Button.new()
	_title.flat = true
	_title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_override("font", Paper.stencil())
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Paper.LABEL_GREEN)
	_title.pressed.connect(func(): fold(not folded))
	top.add_child(_title)
	var x := Button.new()
	x.text = "×"
	x.flat = true
	x.tooltip_text = "Show what to do next. C closes this panel."
	x.add_theme_font_size_override("font_size", 20)
	x.pressed.connect(_on_x)
	top.add_child(x)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_box.add_child(_list)
	hide()
	main.day.morning.connect(func(d: int): _morning.call_deferred(d))
	var town: RefCounted = main.town_world.town
	town.trade.news.connect(_trade)
	main.town_world.raid.over.connect(_raid)

## Add one line to today's list.
func post(line: String) -> void:
	var words := line
	var cut := words.find("   •   ")
	if words.begins_with("Day ") and cut > 0 and cut < 10: words = words.substr(cut + 7)
	if words == "" or lines.has(words): return
	lines.append(words)

func _trade(kind: String, info: Dictionary) -> void:
	match kind:
		"accepted": post("Signed: %d crates for %s, %s." % [int(info.crates), info.city, info.buyer])
		"offer": post("New telegram: %s wants %d crates at $%d (Shipping tab)." % [info.city, int(info.crates), int(info.price)])
		"sailed": post("Captain Hale sailed for %s with %d crates." % [info.city, int(info.crates)])
		"landed": post("%d crates landed in %s." % [int(info.crates), info.city])
		"paid": post("%s paid $%d." % [info.city, int(info.paid)])
		"failed": post("%s contract missed. Salvage $%d." % [info.city, int(info.paid)])

func _raid(report: Dictionary) -> void:
	post("Soldiers raided: %d knocked out, %d crates stolen." % [int(report.get("knocked_out", 0)), int(report.get("stolen", 0))])

func _morning(day: int) -> void:
	shown = lines.slice(maxi(0, lines.size() - MAX_LINES))
	shown_day = day - 1
	lines = []
	todo = false
	var town: RefCounted = main.town_world.town
	var b: Dictionary = town.summary(shown_day)
	books = {"sales": int(b.sales), "loot": int(b.finds), "payroll": int(b.wages),
		"purchases": int(b.running) - int(b.wages) + int(b.invested), "cash": int(town.money)}
	folded = false
	_draw_list()
	show()

func fold(on: bool) -> void:
	folded = on
	_draw_list()

## × once: from the news to the to-do list. × again (or C): close.
func _on_x() -> void:
	if todo: close()
	else: show_todo()

func show_todo() -> void:
	todo = true
	folded = false
	_draw_list()
	show()

func close() -> void:
	todo = false
	hide()

func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_C and not main.story.card.is_open:
		close()

func _process(dt: float) -> void:
	if not visible or not todo or folded: return
	_todo_timer -= dt
	if _todo_timer <= 0.0:
		_todo_timer = 3.0
		_draw_list()

## What would help most right now, in a few short lines.
func suggestions() -> Array:
	var out: Array = []
	var t: RefCounted = main.town_world.town
	var g: Node = main.campaign
	var co: Node = main.company
	var d: Node = main.day
	# When the soldiers come.
	if main.story.has("raid_1"):
		if d.imminent(): out.append("Soldiers are on the march now. Get home and take cover with your guards.")
		elif not d.raided and d.raid_minute() < INF:
			out.append("Soldiers expected at %s today (%s). Be home before then." % [d.clock.format_time(d.next_march()), co.front.warning(co.front.day_plan())])
		elif d.night_pending(): out.append("Another raid is planned for tonight at %s." % d.clock.format_time(d.next_march()))
		else: out.append("Next raid: tomorrow around %s." % d.clock.format_time(d.raid_minute() if d.raid_minute() < INF else 720.0))
	# The village's needs.
	for row in g.community.levels():
		if int(row[2]) > 0 and int(row[1]) < int(row[2]):
			var fix: String = {"Food": "build a chicken coop ($30), a dairy cow ($40) or a banana peeler", "Water": "build a well or a pump", "Defense": "hire or train guards, or build a guard tower", "Happiness": "build a park or a soccer field", "Beds": "build a cottage"}.get(row[0], "build more")
			out.append("%s is short (%d of %d): %s. Press B." % [row[0], int(row[1]), int(row[2]), fix])
	# Spare fruit: sign another contract.
	if t.civic.get("shipping", false):
		var tr: RefCounted = t.trade
		var plan: Dictionary = main.management.panel.yield_plan(t, tr.capacity_plan())
		var spare: int = int(plan.left[2])
		if spare >= 6 and tr.open_contracts().size() < tr.slots() and not tr.offers.is_empty():
			out.append("About %d spare crates in two days. Sign another contract in L → Shipping." % spare)
		elif spare >= 6 and tr.open_contracts().size() >= tr.slots():
			out.append("Spare crates, but both contract slots are full. The Telegraph Line adds a slot (L → Shipping).")
	# People and points.
	var idle: int = t.present().filter(func(p): return not p.hired).size()
	if idle > 0 and t.plot_owned: out.append("%d resident%s without a job. L → Hiring." % [idle, "" if idle == 1 else "s"])
	if g.community.points() > 0: out.append("You have %d skill point%s to spend. L → Skills." % [g.community.points(), "" if g.community.points() == 1 else "s"])
	# Exploring.
	if co.s.get("invited", false) and co.competition.active:
		var left: int = 0
		for k in 3:
			if not co.competition.visited(k): left += 1
		if left > 0: out.append("%d outpost%s still unexplored up the north road. Heroes may be waiting. M opens the map." % [left, "" if left == 1 else "s"])
	if out.is_empty(): out.append("All's well. Grow, ship and explore.")
	return out

func _draw_list() -> void:
	_title.text = ("▸  " if folded else "▾  ") + ("WHAT TO DO NEXT" if todo else "DAY %d UPDATES" % shown_day)
	for c in _list.get_children(): c.queue_free()
	_list.visible = not folded
	if todo:
		for words in suggestions(): _bullet(words)
		return
	if not books.is_empty(): _pnl()
	for words in shown: _bullet(words)

func _bullet(words) -> void:
	var row := HBoxContainer.new()
	var dot := Paper.label("•", 15, Paper.LABEL_GREEN, Paper.typed_bold())
	dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(dot)
	var l := Paper.label(String(words), 14, Paper.INK, Paper.typed(), true)
	l.custom_minimum_size.x = 280
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	_list.add_child(row)

## Yesterday's money in a few lines: revenue, expenses, profit, then cash this morning.
func _pnl() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", 0)
	_list.add_child(grid)
	var income: int = books.sales + books.loot
	var spend: int = books.payroll + books.purchases
	var line := func(words: String, value: String, ink: Color, bold := false, indent := false) -> void:
		var l := Paper.label(("     " if indent else "") + words, 14 if bold else 13, ink, Paper.typed_bold() if bold else Paper.typed())
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)
		var v := Paper.label(value, 14 if bold else 13, ink, Paper.typed_bold() if bold else Paper.typed())
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(v)
	var faint := Color(Paper.INK, 0.7)
	line.call("Revenue", "$%d" % income, Paper.LABEL_GREEN, true)
	if books.sales > 0: line.call("Banana sales", "$%d" % books.sales, faint, false, true)
	if books.loot > 0: line.call("Loot", "$%d" % books.loot, faint, false, true)
	line.call("Expenses", "$%d" % spend, Color("8a3a1c"), true)
	if books.payroll > 0: line.call("Payroll", "$%d" % books.payroll, faint, false, true)
	if books.purchases > 0: line.call("Purchases", "$%d" % books.purchases, faint, false, true)
	line.call("Profit", Paper.dollars(income - spend), Paper.LABEL_RED if income < spend else Paper.LABEL_GREEN, true)
	line.call("Cash this morning", "$%d" % books.cash, Paper.INK, true)
	_list.add_child(HSeparator.new())
