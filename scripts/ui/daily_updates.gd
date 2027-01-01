extends PanelContainer
## The morning report collects what happened
## during the day (ships sailing and landing, contracts paid or missed, raids, payroll, specialist and
## village news, the lab) and shows it once per rollover. Later folds the report into a
## small tab. A deferred report and its position survive a save until the next morning.
const Paper = preload("res://scripts/ui/paper.gd")
const Office = preload("res://scripts/town/charter_office.gd")
var _scroll: ScrollContainer
var _footer: HBoxContainer
var _next: Button
var _civic: Dictionary
var _report: Dictionary = {}
var _last_tasks: Array = []
const MAX_LINES := 8
var main: Node
var lines: Array = []      ## collected since the last morning
var shown: Array = []      ## the list on screen
var shown_day := 0
var folded := false
var todo := false          ## × turns the news into a list of things to do next; C closes it
var _todo_timer := 0.0
var _reserve_contracts := false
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
	offset_top = 138.0 if main.standalone else 64.0     # under the XP badge, so the P&L and the list fit above the bottom bar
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
	_title.add_theme_font_size_override("font_size", 14 if main.standalone else 16)
	_title.add_theme_color_override("font_color", Paper.LABEL_GREEN)
	_title.pressed.connect(func(): fold(not folded))
	top.add_child(_title)
	var x := Button.new()
	x.text = "×"
	if main.standalone: x.add_theme_color_override("font_color",Paper.LABEL_GREEN)
	x.flat = true
	x.tooltip_text = "Close task list   C" if main.standalone else "Show what to do next. C closes this panel."
	x.add_theme_font_size_override("font_size", 17 if main.standalone else 20)
	x.pressed.connect(_on_x)
	top.add_child(x)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2 if main.standalone else 4)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_scroll)
	_scroll.add_child(_list)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.minimum_size_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_footer = HBoxContainer.new()
	_box.add_child(_footer)
	_next = _button("Next", _advance)
	_footer.add_child(_next)
	_footer.add_child(_button("Later", fold.bind(true)))
	_civic = main.town_world.town.civic
	hide()
	main.day.morning.connect(func(d: int): _morning.call_deferred(d))
	var town: RefCounted = main.town_world.town
	town.trade.news.connect(_trade)
	main.town_world.raid.over.connect(_raid)

func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(action)
	return button

func _fit() -> void:
	var room := maxf(100.0, get_viewport_rect().size.y - (328.0 if main.standalone else 228.0))
	if _reserve_contracts: room=minf(room,150.)
	_scroll.custom_minimum_size.y = minf(room, _list.get_combined_minimum_size().y)
	reset_size()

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
		"board": post("%d new export offers in Shipping."%info.count)
		"sailed": post("%s sailed for %s with %d crates." % [String(info.boat).capitalize(),info.city, int(info.crates)])
		"landed": post("%d crates landed in %s." % [int(info.crates), info.city])
		"paid": post("%s paid $%d." % [info.city, int(info.paid)])
		"failed": post("%s contract missed. Salvage $%d." % [info.city, int(info.paid)])

func _raid(report: Dictionary) -> void:
	post("Soldiers raided: %d knocked out, %d crates stolen." % [int(report.get("knocked_out", 0)), int(report.get("stolen", 0))])

func _morning(day: int) -> void:
	var town: RefCounted = main.town_world.town
	_civic = town.civic
	if int(_civic.get("briefing", {}).get("day", -1)) == day - 1: return
	shown = lines.slice(maxi(0, lines.size() - MAX_LINES))
	shown_day = day - 1
	lines = []
	todo = false
	var b: Dictionary = town.summary(shown_day)
	books = {"sales": int(b.sales), "loot": int(b.finds), "payroll": int(b.wages),
		"purchases": int(b.running) - int(b.wages) + int(b.invested), "cash": int(town.money)}
	books.finance = int(b.finance)
	var results := []
	for batch in _civic.get("bid_history", []):
		if int(batch.day) != shown_day: continue
		for row in batch.results:
			if row.mine <= 0: continue
			var outcome := "Won" if row.winner == 0 else ("Lost" if row.winner > 0 else "Unawarded")
			results.append("%s • %s, %d crates. Your bid $%.2f per crate." % [outcome, row.city, row.crates, row.mine / 100.0])
	var league = main.company.competition
	if league.active:
		for h in league.s.heroes:
			if h.owner >= 0 and int(h.get("hired", -1)) == day:
				results.append("%s signed with %s. %s" % [h.name, league.firm(h.owner), h.get("reason", "")])
	_report = {"day": shown_day, "books": books, "news": shown, "results": results, "seen": 0, "closed": false}
	_civic.briefing = _report
	if main.standalone:
		hide()
		return
	fold(false)
	show()

func _advance() -> void:
	if todo:
		close()
	elif _report and _report.seen < _report.results.size():
		_report.seen += 1
		_draw_list()
	else:
		show_todo()

func fold(on: bool) -> void:
	folded = on
	if _report: _report.folded = on
	_draw_list()

## × once: from the news to the to-do list. × again (or C): close.
func _on_x() -> void:
	if todo: close()
	else: show_todo()

func show_todo() -> void:
	todo = true
	if _report: _report.todo = true
	fold(false)
	show()

func close() -> void:
	if _report: _report.closed = true
	todo = false
	hide()

func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_C and not main.story.card.is_open:
		close()

func _process(dt: float) -> void:
	# Loading a settlement replaces its civic dictionary. Reconnect to the saved
	# report rather than replaying results or retaining another save's news.
	if main and not is_same(_civic, main.town_world.town.civic):
		_civic = main.town_world.town.civic
		_report = _civic.get("briefing", {})
		lines = []
		todo = false
		visible = not _report.is_empty() and not _report.closed
		if visible:
			shown_day = int(_report.day)
			books = _report.books
			shown = _report.news
			todo = main.standalone or _report.get("todo", false)
			fold(_report.get("folded", false))
	if main.standalone:
		visible=todo and main.exploring and not main.build_mode.enabled and not main.management.active and not main.story.card.is_open and main.estate.planning()
		var pinned=main.management.field.walking[2]
		if _reserve_contracts!=pinned:
			_reserve_contracts=pinned
			_fit()
	if not visible or not todo or folded: return
	_todo_timer -= dt
	if _todo_timer <= 0.0:
		_todo_timer = .6 if main.standalone else 3.0
		if suggestions() != _last_tasks:
			var position_before := _scroll.scroll_vertical
			_draw_list()
			_scroll.set_deferred("scroll_vertical", position_before)

## What would help most right now, in a few short lines.
func _task(words: String, page := "", candidate := -1) -> Dictionary:
	return {"text": words, "page": page, "candidate": candidate}

func suggestions() -> Array:
	var out: Array = []
	var t: RefCounted = main.town_world.town
	var g: Node = main.campaign
	var co: Node = main.company
	var d: Node = main.day
	# When the soldiers come.
	if main.standalone:
		var game=main.estate
		for words in game.Turn.actions(game).values(): out.append(_task(words))
		out.append(_task("T   •   End Day" if game.cleared() else "T   •   Next task or start raid"))
		return out
	if main.story.has("raid_1"):
		if d.imminent(): out.append(_task("Soldiers are on the march now. Get home and take cover with your guards.", "Missions"))
		elif d.countdown()!="": out.append(_task(d.countdown()+" • Troops march at 11 pm. Prepare the plaza.", "Missions"))
		else: out.append(_task("Search the fallen soldiers: their orders say when the next attack comes."))
	if t.civic.get("first_signed", false) and not co.s.invited:
		out.append(_task(("Ride out: talk to Doña Remedios to open the road." if co.s.horse else "Buy Canela the donkey from Doña Remedios ($12), then ride out to find villages.")))
	for v in co.competition.s.get("villages", []) if co.competition.active else []:
		if v.owner == 0 and v.has("picks"): out.append(_task("%s: choose who moves to your town. M → %s → View." % [v.name, v.name]))
	var c: Dictionary = t.civic
	var league = co.competition
	if c.get("proposal", {}) and not c.proposal.seen:
		out.append(_task("A trade letter awaits your reply.", "Trade"))
	if league.active:
		for i in league.s.heroes.size():
			var h = league.s.heroes[i]
			if league.open(h) and h.bids[0] <= 0:
				out.append(_task("%s needs a salary offer to sign." % h.name, "Specialists", i))
		var tree = league.Lab.state(league.s)
		if c.get("seed_packages", {}).values().has(true):
			out.append(_task("New seeds ready to collect.", "Lab"))
		elif tree.target and league.Lab.per_day(t) == 0:
			out.append(_task("%s needs a staffed research bench." % tree.target, "Lab"))
	if c.get("shipping", false):
		if c.get("auctions", []).any(func(o): return o.passed_by != 0 and o.bid_cents == 0):
			out.append(_task("Submit competitive bids before ending the day." if main.standalone else "Open lots close at midnight.", "Sealed bids"))
		if not t.trade.offers.is_empty(): out.append(_task("Review new export orders.", "Shipping"))
		var era := int(c.get("office_era", 0)) + 1
		if c.has("office_era") and Office.ready(g, era):
			out.append(_task("Expand to %s for $%d." % [Office.NAMES[era], Office.TERMS[era][0]], "Office"))
	if g.community.arrival(): out.append(_task("Welcome %s to town." % g.community.arrival(), "Hiring"))
	if c.get("routes", {}).values().any(func(r): return r.driver == "" and not (main.standalone and t.Freight.domestic(r))):
		out.append(_task("Assign a driver to an idle route.", "Logistics"))
	for group in g.community.structures.values():
		if group.any(func(obj): return is_instance_valid(obj) and obj.health <= 0):
			if main.standalone: out.append(_task("Rebuild damaged structures under Settlement → Defense.", "Defense"))
			else: out.append(_task("A building is broken. Press B near it to repair.", "Settlement"))
			break
	# The village's needs.
	for row in g.community.levels():
		if int(row[2]) > 0 and int(row[1]) < int(row[2]):
			var fix: String = {"Food": "build a chicken coop ($30 and 4 wood), a dairy cow ($40 and 6 wood) or a banana peeler", "Water": "build a well or a pump", "Defense": "hire or train guards, or build a guard tower", "Happiness": "build a park or a soccer field", "Beds": "build a cottage"}.get(row[0], "build more")
			out.append(_task("%s is short (%d of %d): %s. Press B." % [row[0], int(row[1]), int(row[2]), fix], "Settlement"))
	if t.plot_owned:
		if t.with_job("farmer").is_empty() and t.plants().any(func(q):return q.stage==3): out.append(_task("Hire a farmer to pick ripe bananas.", "Hiring"))
		elif t.with_job("farmer").is_empty() and t.count("loose")+t.count("store")>t.store_target(): out.append(_task("Hire a farmer to carry crates to the dock.", "Hiring"))
		for id in t.Shops.LIST:
			if t.civic.get("shops",{}).has(id) and t.with_job(id).is_empty(): out.append(_task("%s is closed: nobody works there"%t.Shops.LIST[id][0], "Hiring"))
		if main.day.garrison_day()>0 and t.with_job("guard").size()>=2 and t.lookout("dock").is_empty(): out.append(_task("Nobody is watching the dock", "Hiring"))
	var bare: Array = t.unarmed_guards()
	if not bare.is_empty(): out.append(_task("%s no gun • Craft one at the workbench" % ("%s is on guard with" % bare[0].name if bare.size() == 1 else "%d guards have" % bare.size())))
	if t.money<t.bill(): out.push_front(_task("Wages tonight are $%d and you have $%d. Miss them and a random worker leaves for good."%[t.bill(),t.money], "Ledger"))
	# People and points.
	var idle: int = t.present().filter(func(p): return not p.hired or p.job == "idle").size()
	if idle > 0 and t.plot_owned: out.append(_task("%d resident%s without a job." % [idle, "" if idle == 1 else "s"], "Hiring"))
	if g.community.points() > 0: out.append(_task("You have %d skill point%s to spend." % [g.community.points(), "" if g.community.points() == 1 else "s"], "Skills"))
	# Exploring.
	if not main.standalone and co.s.get("invited", false) and co.competition.active:
		var left: int = 0
		for k in co.competition.POSTS.size():
			if not co.competition.visited(k): left += 1
		if left > 0: out.append(_task("%d outpost%s still unexplored up the north road. Specialists may be waiting. M opens the map." % [left, "" if left == 1 else "s"]))
	if out.is_empty(): out.append(_task("Review your defenses and end the day." if main.standalone else "All's well. Grow, ship and explore."))
	return out

func _draw_list() -> void:
	_title.text = ("▸  " if folded else "▾  ") + ("WHAT TO DO NEXT" if todo else "DAY %d UPDATES" % shown_day)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_scroll.visible = not folded
	_footer.visible = not folded and not main.standalone
	if folded:
		reset_size()
		return
	_next.text = "Close" if todo or main.standalone else "Today's tasks"
	_scroll.scroll_vertical = 0
	if todo:
		_last_tasks = suggestions()
		for task in _last_tasks:
			_bullet(task.text)
			if task.page != "":
				var caption := "Offer salary" if task.candidate >= 0 else "Open " + String(task.page)
				_list.add_child(_button(caption, _open.bind(task.page, task.candidate)))
		return
	if _report and _report.seen < _report.results.size():
		var index := int(_report.seen)
		_bullet(_report.results[index])
		_next.text = "Next result" if index+1 < _report.results.size() else "Day summary"
		_title.text = "▾  RESULT %d / %d" % [index+1, _report.results.size()]
		return
	if not books.is_empty(): _pnl()
	for words in shown: _bullet(words)

func _open(page: String, candidate := -1) -> void:
	if main.story.card.is_open: return
	fold(true)
	var league = main.company.competition
	if candidate >= 0 and league.active and league.open(league.s.heroes[candidate]):
		league.ui._salary(candidate)
	else:
		main.campaign.open_tab(page)

func _bullet(words) -> void:
	var row := HBoxContainer.new()
	var dot := Paper.label("•", 13 if main.standalone else 15, Paper.LABEL_GREEN, Paper.typed_bold())
	dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(dot)
	var l := Paper.label(String(words), 13 if main.standalone else 14, Paper.INK, Paper.typed(), true)
	l.custom_minimum_size.x = 250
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
	if books.finance: line.call("Financing", Paper.dollars(books.finance), faint)
	var net: int = income - spend + books.finance
	line.call("Cash change", Paper.dollars(net), Paper.LABEL_RED if net < 0 else Paper.LABEL_GREEN, true)
	line.call("Cash this morning", "$%d" % books.cash, Paper.INK, true)
	_list.add_child(HSeparator.new())
