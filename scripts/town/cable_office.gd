extends RefCounted
## The Cable Office: buyers' telegrams to sign, the contracts you're working, the pier and the
## sea chart, and the improvements catalogue. Everything is a card (scripts/ui/card.gd) so it
## pauses time, takes number keys and works the same on foot (O) and from above (Cables).
## Rules are in scripts/town/trade.gd.

const Paper = preload("res://scripts/ui/paper.gd")

var main: Node
var page := "cables"
var source:="port"

var town: RefCounted:
	get: return main.town_world.town
var trade: RefCounted:
	get: return town.trade
var card: CanvasLayer:
	get: return main.story.card

func setup(game: Node) -> void:
	main = game

## Contracts live in the journal's Shipping tab now (the old O cable office is gone).
func open(_which := "cables") -> void:
	main.campaign.open_tab("Shipping")

## The old cable office card, kept for tests and the improvements list.
func open_card(which := "cables") -> void:
	page = which
	card.open(_spec)

func _spec() -> Dictionary:
	var tabs := {"row": "", "buttons": []}
	for t in [["cables", "Telegrams"], ["board", "Contracts"], ["pier", "Pier & chart"], ["catalogue", "Improvements"]]:
		var id: String = t[0]
		tabs.buttons.append({"text": t[1], "width": 150.0, "on": page == id, "do": func(): page = id})
	var items: Array = [tabs, {"rule": true}]
	match page:
		"cables": items.append_array(_cables())
		"board": items.append_array(_board())
		"pier": items.append_array(_pier())
		"catalogue": items.append_array(_catalogue())
	return {"title": "Cable Office", "who": "PUERTO PLATANERA  ·  WIRE OPEN 6 AM TO MIDNIGHT  ·  REPUTATION %s" % _stars(trade.rep),
		"corner": Paper.dollars(town.money), "paper": "form", "band": Paper.NAVY, "seal": "C&W", "form": "WIRE NO. %04d" % (1900 + town.day * 7),
		"width": 720.0, "items": items, "close": "Close the window",
		"footer": "Fruit lasts %s from the knife. Captain Hale sails at 6 pm, every evening." % Paper.span(trade.shelf_minutes())}

static func _stars(n: int) -> String:
	return "★".repeat(mini(n, 8)) + ("☆" if n < 8 else "") if n > 0 else "UNKNOWN"

# ---------------------------------------------------------------- telegrams

func _cables() -> Array:
	var front: Node=main.company.front
	var out: Array = [{"say":front.wire(true),"color":Paper.LABEL_RED,"size":16}]
	if not town.civic.get("shipping",true):
		out.append({"say":"Dock closed. Restore Chencho’s grove before promising a delivery. J shows the steps."})
	else:
		out.append({"say":"L → Shipping compares your expected crates with each order."})
	if not front.owned(source): source="port"
	var buttons: Array=[]
	for id in front.sites:
		if front.owned(id):
			buttons.append({"text":front.sites[id].title,"width":178.,"on":source==id,"tip":"Only crates grown here can fill the next contract.","do":select_source.bind(id)})
	out.append({"row":"Load from","buttons":buttons,"note":"Applies to new orders."})
	if trade.offers.is_empty():
		out.append({"say": "No cables this morning. The operator is reading the newspaper again.", "pencil": true})
	for o in trade.offers:
		out.append({"custom": _telegram.bind(o), "tip": _odds(o)})
	out.append({"say": "Sign at most %d at a time. A contract met pays its full price for every crate landed sound. Miss the date and the buyer pays a quarter, and tells everyone." % trade.slots(), "size": 15})
	return out

## A pencilled guess at whether you can do it, for the hover note.
func select_source(id: String) -> void:
	source=id

func _odds(o: Dictionary) -> String:
	var origin: String=o.get("source",source)
	var p: Dictionary = trade.port(String(o.port))
	var last: float = trade.last_sailing(o)
	if last < trade.next_sailing():
		return "Too late: the last ship that could make it has gone."
	var have := 0
	for c in town.crates:
		if trade.matches(c,o) and trade.origin(c)==origin and c.at in ["store", "ship", "loose", "cart"] and trade.would_land(c, p, maxf(trade.next_sailing(), trade.now())):
			have += 1
	var hours: float = (last - trade.now()) / 60.0
	var grow := 0
	for q in town.plants():
		if float(q.get("due", 0)) <= 0.0:
			grow += maxi(0, floori(hours / (float(town.data().growth.new_minutes) / 60.0)) + (1 if int(q.stage) == 3 else 0))
	if origin=="ridge":
		grow=0
		if not main.company.front.occupied:
			have+=main.company.s.fruit
			for due in main.company.s.grove:
				if due>=0: grow+=maxi(0,1+floori((hours*60.-maxf(0.,due-main.company.now()))/240.))
	if o.get("strain","")!="": return "%d matching %s crates on hand. Grow this variety in L → Lab."%[have,o.strain]
	var need: int = int(o.crates)
	var verdict: String = "Enough fruit if you deliver it, including any reserves." if have >= need else ("Doable if the field keeps up." if have + grow >= need else "Not with the plants you have.")
	return "%s\n%d sound crates on hand, about %d more could ripen before the last sailing (%s). Voyage %s." % [
		verdict, have, grow, Paper.when(last), Paper.span(trade.voyage_minutes(p))]

func _telegram(act: Callable, o: Dictionary) -> Control:
	var form := PanelContainer.new()
	var paper := Paper.sheet(Paper.FORM.lightened(0.15), Paper.NAVY, 1, 16)
	paper.border_width_top = 5
	form.add_theme_stylebox_override("panel", paper)
	form.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	form.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var l := Paper.label("PLATANERA CABLE & WIRELESS", 12, Paper.NAVY, Paper.plate())
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	head.add_child(Paper.label("FROM %s" % String(o.city).to_upper(), 12, Paper.NAVY, Paper.plate()))
	var due: String = Paper.when(float(o.due)).to_upper()
	var body := "WANT %d CRATES SOUND BANANAS LANDED %s BEFORE %s STOP PAY $%d PER CRATE STOP" % [
		int(o.crates), String(o.city).to_upper(), due, int(o.price)]
	if o.has("ship_by"):
		body = "SHIP %d CRATES SOUND BANANAS ON THE DAY %d SAILING STOP PAY $%d PER CRATE ON LANDING DAY %d STOP" % [
			int(o.crates), int(o.ship_by), int(o.price), trade.pay_day(o)]
	if String(o.get("note", "")) != "":
		body += " %s STOP" % String(o.note).to_upper().trim_suffix(".").replace(". ", " STOP ")
	body += " %s" % String(o.buyer).to_upper()
	v.add_child(Paper.label(body, 17, Paper.INK, Paper.typed(), true))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 18)
	v.add_child(foot)
	var facts := Paper.label("PURSE $%d   ·   VOYAGE %s   ·   LAST SHIP %s" % [int(o.crates) * int(o.price),
		Paper.span(trade.voyage_minutes(trade.port(String(o.port)))).to_upper(), Paper.when(trade.last_sailing(o)).to_upper()], 12, Paper.NAVY, Paper.plate())
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(facts)
	var why: String = trade.sign_problem(int(o.id))
	var stamp := _stamp("ACCEPT" if why == "" else "FULL", Paper.STAMP_RED if why == "" else Color(Paper.INK, 0.3))
	stamp.set_meta("words", "Accept %s, %s" % [o.buyer, o.city])
	stamp.disabled = why != ""
	stamp.tooltip_text="Reserve a contract for "+main.company.front.sites[o.get("source",source)].title
	stamp.pressed.connect(func(): act.call(func():
		if trade.accept(int(o.id),source):
			main.story.say("Signed. %s expects %d crates." % [o.city, int(o.crates)], 4.0)))
	foot.add_child(stamp)
	return form

## A rubber stamp you can press: outlined capitals, a little crooked.
static func _stamp(word: String, ink: Color) -> Button:
	var b := Button.new()
	b.text = word
	b.add_theme_font_override("font", Paper.stencil())
	b.add_theme_font_size_override("font_size", 20)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var s := Paper.sheet(Color(ink, 0.08 if st == "hover" else (0.16 if st == "pressed" else 0.0)), ink, 3, 14, 4)
		b.add_theme_stylebox_override(st, s)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(st, ink)
	b.rotation_degrees = -7.0
	b.custom_minimum_size = Vector2(120, 42)
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	return b

# ---------------------------------------------------------------- the contracts board

func _board() -> Array:
	var out: Array = []
	var open: Array = trade.open_contracts()
	if open.is_empty():
		out.append({"say": "Nothing signed. Without a contract the pier sells four crates a day to the ship's galley at $%d, and the rest wait." % trade.spot_price(), "pencil": true})
	for c in open:
		out.append({"custom": _contract.bind(c), "tip": _odds(c) if trade.still_needed(c) > 0 else "Enough is already on its way."})
	if not trade.history.is_empty():
		out.append({"rule": true})
		for c in trade.history.slice(-4):
			var ok: bool = c.state == "done"
			out.append({"line": "%s, %s: %s" % [c.buyer, c.city, "PAID IN FULL" if ok else ("TORN UP" if c.get("why", "") == "cancelled" else "MISSED")],
				"value": Paper.dollars(int(c.paid)), "size": 16, "color": Paper.LABEL_GREEN if ok else Paper.LABEL_RED})
	return out

func _contract(act: Callable, c: Dictionary) -> Control:
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", Paper.sheet(Paper.KRAFT, Paper.INK, 1, 16))
	tag.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	tag.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Paper.label("%s  ·  %s" % [String(c.city).to_upper(), c.buyer], 18, Paper.INK, Paper.stencil()))
	var id: String=c.get("source","port")
	var front: Node=main.company.front
	var risk: bool=front.threatened(id)
	var message: String="From "+front.sites[id].title
	if risk: message+="  •  Under threat" if front.owned(id) else "  •  Occupied"
	v.add_child(Paper.label(message,15,Paper.LABEL_RED if risk else Paper.INK))
	var at_sea: int = int(c.crates) - int(c.landed) - int(trade.still_needed(c))
	v.add_child(Paper.label("%d of %d landed  ·  %d at sea  ·  $%d a crate" % [int(c.landed), int(c.crates), at_sea, int(c.price)], 16, Paper.INK))
	var left: float = float(c.due) - trade.now()
	var last: float = trade.last_sailing(c)
	var hurry: bool = last < trade.now()
	v.add_child(Paper.label(("Last useful sailing has gone. Due %s." % Paper.when(float(c.due))) if hurry else
		"Due in %s. Last ship that makes it: %s." % [Paper.span(left), Paper.when(last)], 17, Paper.LABEL_RED if hurry or left < 1440.0 else Paper.PENCIL, Paper.pencil(), true))
	v.add_child(_progress(int(c.landed), at_sea, int(c.crates)))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	h.add_child(side)
	var loading: bool = trade.loading == int(c.id)
	var load := _stamp("LOADING" if loading else "LOAD", Paper.STAMP_BLUE if loading else Color(Paper.INK, 0.6))
	load.set_meta("words", "Load for %s" % c.city)
	load.pressed.connect(func(): act.call(func(): trade.set_loading(int(c.id))))
	side.add_child(load)
	var tear := Button.new()
	tear.text = "tear up"
	tear.flat = true
	tear.add_theme_font_override("font", Paper.pencil())
	tear.add_theme_color_override("font_color", Paper.LABEL_RED)
	tear.set_meta("words", "Tear up %s" % c.city)
	tear.pressed.connect(func(): act.call(func(): trade.cancel(int(c.id))))
	side.add_child(tear)
	return tag

## Crates as a row of little boxes: green landed, blue at sea, empty still to find.
static func _progress(landed: int, sea: int, need: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for i in mini(need, 30):
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(14, 14)
		r.color = Paper.LABEL_GREEN if i < landed else (Paper.NAVY.lightened(0.25) if i < landed + sea else Color(Paper.INK, 0.12))
		row.add_child(r)
	if need > 30:
		row.add_child(Paper.label("+%d" % (need - 30), 13, Paper.INK))
	return row

# ---------------------------------------------------------------- the pier and the chart

func _pier() -> Array:
	var out: Array = []
	var pier: Array = town.crates_at("ship")
	var target: Dictionary = trade.contract(trade.loading)
	var tonight := "Tonight the ship sails for %s." % target.city if target.get("state", "") == "open" else "No contract loading: tonight the ship sails empty."
	out.append({"custom": _chart})
	out.append({"say": "%d crates on the pier. %s Hold: %d crates." % [pier.size(), tonight, trade.hold_size()], "size": 16})
	var groups := {"fresh": 0, "turning": 0, "rotten": 0}
	for c in pier + town.crates_at("store"):
		var f: float = trade.freshness(c)
		groups["rotten" if f <= 0.0 else ("turning" if f < 0.4 else "fresh")] += 1
	out.append({"custom": _freshness_strip.bind(pier + town.crates_at("store")), "tip": "Each mark is a crate in the storehouse or on the pier, freshest left. Green has days left, yellow is turning, brown is pig feed."})
	out.append({"line": "Fresh (more than %s left)" % Paper.span(trade.shelf_minutes() * 0.4), "value": str(groups.fresh), "size": 16})
	out.append({"line": "Turning", "value": str(groups.turning), "size": 16, "color": Paper.ROT})
	out.append({"line": "Gone", "value": str(groups.rotten), "size": 16, "color": Paper.LABEL_RED})
	for v in trade.voyages:
		out.append({"line": "At sea for %s: %d crates" % [v.city, int(v.good)], "value": "lands %s" % Paper.when(float(v.arrive)), "size": 15, "color": Paper.NAVY})
	return out

func _freshness_strip(_act: Callable, crates: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var list := crates.duplicate()
	list.sort_custom(func(a, b): return trade.freshness(a) > trade.freshness(b))
	for c in list.slice(0, 40):
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(12, 26)
		r.color = Paper.freshness_color(trade.freshness(c))
		row.add_child(r)
	if list.is_empty():
		row.add_child(Paper.label("(empty)", 15, Paper.PENCIL, Paper.pencil()))
	return row

func _chart(_act: Callable) -> Control:
	var c: Control = preload("res://scripts/ui/sea_chart.gd").new()
	c.trade = trade
	c.custom_minimum_size = Vector2(720, 330)
	return c

## A pilot's chart: Platanera bottom left, the ports along the routes, ships at sea.
class Chart extends Control:
	var office: RefCounted
	const SPOTS := {"havana": Vector2(0.32, 0.38), "new_orleans": Vector2(0.18, 0.12), "new_york": Vector2(0.62, 0.1), "boston": Vector2(0.76, 0.06), "liverpool": Vector2(0.84, 0.3)}
	const HOME := Vector2(0.08, 0.86)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := Timer.new()
		t.wait_time = 0.5
		t.autostart = true
		t.process_callback = Timer.TIMER_PROCESS_IDLE
		add_child(t)
		t.timeout.connect(queue_redraw)

	func _p(v: Vector2) -> Vector2:
		return Vector2(16, 14) + v * (size - Vector2(32, 34))

	func destination(id:String) -> Vector2:
		var at=_p(SPOTS.get(id,Vector2(.5,.5)))
		if size.x<680:
			at.x=minf(at.x,size.x-113)
			if id=="new_york": at.x=size.x*.49
			if id=="boston": at.x=size.x*.76
			if id=="liverpool": at.y+=22
		return at

	func _draw() -> void:
		var trade: RefCounted = office.trade
		draw_rect(Rect2(Vector2.ZERO, size), Color("cfe0d4"))
		for i in 12:   # latitude and longitude, faint
			var x := size.x * (i + 0.5) / 12.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.2, 0.35, 0.35, 0.12), 1.0)
		for i in 5:
			var y := size.y * (i + 0.5) / 5.0
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.2, 0.35, 0.35, 0.12), 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Paper.NAVY, false, 2.0)
		var font: Font = Paper.plate()
		var loading: Dictionary = trade.contract(trade.loading)
		var home := _p(HOME)
		for p in trade.ports():
			var at:=destination(p.id)
			var lit: bool = loading.get("port", "") == String(p.id) and loading.get("state", "") == "open"
			var locked: bool = int(p.rep) > trade.rep
			var col := Paper.LABEL_GREEN if lit else (Color(Paper.NAVY, 0.25) if locked else Color(Paper.NAVY, 0.7))
			var seg := 14
			for k in seg:   # a dashed route
				if k % 2 == 0:
					draw_line(home.lerp(at, float(k) / seg), home.lerp(at, float(k + 1) / seg), col, 3.0 if lit else 1.5)
			draw_circle(at, 6.0, col)
			draw_string(font, at + Vector2(9, -6), String(p.city).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
			draw_string(font, at + Vector2(9, 9), ("%d ★ NEEDED" % int(p.rep)) if locked else Paper.span(trade.voyage_minutes(p)).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		for v in trade.voyages:   # little ships
			var c: Dictionary = trade.contract(int(v.contract))
			var at:=destination(c.get("port",""))
			var f: float = clampf((trade.now() - float(v.sail)) / maxf(1.0, float(v.arrive) - float(v.sail)), 0.0, 1.0)
			var s := home.lerp(at, f)
			draw_colored_polygon(PackedVector2Array([s + Vector2(-9, 0), s + Vector2(9, 0), s + Vector2(6, 5), s + Vector2(-6, 5)]), Paper.INK)
			draw_line(s, s + Vector2(0, -10), Paper.INK, 2.0)
			draw_colored_polygon(PackedVector2Array([s + Vector2(1, -10), s + Vector2(8, -4), s + Vector2(1, -3)]), Paper.FORM)
		draw_circle(home, 9.0, Paper.LABEL_GREEN)
		draw_circle(home, 4.0, Paper.BANANA)
		draw_string(font, home + Vector2(14, 5), "PUERTO PLATANERA", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Paper.LABEL_GREEN)
		draw_string(Paper.pencil(), Vector2(size.x - 190, size.y - 12), "Hale's soundings, 1909", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(Paper.PENCIL, 0.7))

# ---------------------------------------------------------------- improvements

func _catalogue() -> Array:
	var out: Array = [{"say": "MODERN IMPROVEMENTS FOR THE DISCERNING PLANTER  ·  prices in gold dollars, no haggling, no refunds.", "size": 14}]
	for u in trade.upgrades():
		var id := String(u.id)
		var why: String = trade.upgrade_problem(id)
		var have: bool = trade.owned.has(id)
		var kind: String = {"banana": "FRUIT", "ship": "SHIPPING", "office": "OFFICE"}.get(String(u.kind), "")
		out.append({"text": "%s   %s" % [String(u.name), "(installed)" if have else "$%d" % int(u.cost)], "note": "%s  ·  %s" % [kind, String(u.text)],
			"off": "" if why == "" else ("Already installed." if have else why), "tip": _upgrade_tip(u),
			"do": func():
				if trade.buy_upgrade(id):
					main.story.say("%s: done." % u.name, 3.5)})
	return out

func _upgrade_tip(u: Dictionary) -> String:
	if u.has("shelf"):
		return "Fruit now lasts %s. With this: %s." % [Paper.span(trade.shelf_minutes()), Paper.span(trade.shelf_minutes() + float(u.shelf) * 60.0)]
	if u.has("voyage_age"):
		return "Boston is a %s trip. Fruit would arrive as if it had sailed for %s." % [Paper.span(trade.voyage_minutes(trade.port("boston"))), Paper.span(trade.voyage_minutes(trade.port("boston")) * float(u.voyage_age))]
	if u.has("voyage"):
		return "New York in %s instead of %s." % [Paper.span(trade.voyage_minutes(trade.port("new_york")) * float(u.voyage)), Paper.span(trade.voyage_minutes(trade.port("new_york")))]
	if u.has("hold"):
		return "Every sailing carries %d crates instead of %d." % [trade.hold_size() + int(u.hold), trade.hold_size()]
	return "One extra offer every morning."
