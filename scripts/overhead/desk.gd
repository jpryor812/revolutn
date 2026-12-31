extends Control
## Daybook and map pins. All economic actions go through the same Town as on foot.
const Town = preload("res://scripts/town/town.gd")
const VL = preload("res://scripts/world/village_layout.gd")
const Paper = preload("res://scripts/ui/paper.gd")
const INK := Paper.LABEL_GREEN
const PAPER := Paper.FORM
const GOLD := Paper.BANANA
const LEAF := Paper.LABEL_RED
var office: CanvasLayer
var town: RefCounted
var stats: Label
var status := Label.new()
var tools := HBoxContainer.new()
var piece := Label.new()
var buttons := {}
var pins := []
var cooldown := 0.
var font: Font = Paper.stencil()
var services:=[]
var income: Label
var xp: Label
var tips := {
	"Books": "The ledger: today's sales, wages owed, what's at sea.",
	"Crew": "Who works where. Hover a job to see what they'd do.",
	"Field": "The banana field: plant, reserve crates, see what ripens.",
	"Warehouse": "Crates in store, and how long before the oldest turns brown.",
	"Cart": "Check transport between the warehouse and the dock. Donkey carts in Village Defense automatically use a farmer.",
	"Cables": "Telegrams from buyers abroad. Sign contracts, pick the next port, buy improvements.",
	"Journal": "Shipping, settlement services, recruiting and skills.",
	"Build": "Towers, walls, beds. The General's rocket men aim at whatever you build.",
	"½×": "Half speed (0)", "Pause": "Stop the clock.", "1×": "Normal speed.", "2×": "Twice as fast.", "4×": "Four times. A raid drops you back to 1×."}
var hot_pin := ""
var brand: Label

func setup(controller: CanvasLayer) -> void:
	office = controller
	town = office.town
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = _tooltip_theme()
	if office.main.standalone:
		journal_bars=preload("res://scripts/estate/bars.gd").new()
		add_child(journal_bars)
		journal_bars.setup(office)
	else:
		setup_map_bars()
	status.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	status.grow_horizontal = GROW_DIRECTION_BOTH
	status.offset_top = 76
	status.offset_bottom = 116
	var slip := Paper.sheet(Paper.FORM,Paper.NAVY,1,16)
	slip.border_width_top = 4
	slip.shadow_color = Color(0,0,0,0.3)
	slip.shadow_offset = Vector2(4,5)
	slip.shadow_size = 1
	status.add_theme_stylebox_override("normal",slip)
	status.add_theme_color_override("font_color",Paper.INK)
	status.add_theme_font_override("font",Paper.typed())
	status.add_theme_font_size_override("font_size",15)
	if journal_bars:
		status.max_lines_visible=3
		status.size.x=471
		status.add_theme_stylebox_override("normal",Paper.sheet(journal_bars.GREEN,journal_bars.GOLD,2,12))
		status.add_theme_color_override("font_color",journal_bars.CREAM)
		status.add_theme_font_override("font",ThemeDB.fallback_font)
	status.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(status)
	add_child(tools)
	tools.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	tools.offset_top = -130
	tools.offset_bottom = -84
	tools.grow_horizontal = GROW_DIRECTION_BOTH
	button(tools,"Material",cycle_material)
	button(tools,"↑",row_step.bind(-1))
	button(tools,"↓",row_step.bind(1))
	button(tools,"‹",choose.bind(-1))
	piece.add_theme_stylebox_override("normal",box(INK,6))
	label(tools,piece,"",PAPER,16)
	button(tools,"›",choose.bind(1))
	button(tools,"Done",office.set_build.bind(false))
	tools.hide()
	add_child(clocks)
	clocks.bind_day(office.main.day)
	pitches = Hud.reminder()
	add_child(pitches)
	pitches.hide()

var journal_bars

func setup_map_bars():
	brand=Label.new()
	stats=Label.new()
	income=Label.new()
	xp=Label.new()
	var top := bar(PRESET_TOP_WIDE,0,64)
	var identity=VBoxContainer.new()
	top.add_child(identity)
	label(identity,brand,"BANANA COMPANY",Paper.INK,16)
	brand.add_theme_font_override("font",Paper.stencil())
	brand.custom_minimum_size.x=196
	brand.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label(identity,stats,"",Paper.INK,13)
	var middle=VBoxContainer.new()
	middle.size_flags_horizontal=SIZE_EXPAND_FILL
	top.add_child(middle)
	var strip=HBoxContainer.new()
	strip.alignment=BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation",13)
	middle.add_child(strip)
	for i in 6:
		var cell=Label.new()
		label(strip,cell,"",Paper.INK,13)
		services.append(cell)
	label(middle,income,"",Paper.INK,14)
	button(top,"Pause",office.set_speed.bind(0))
	button(top,"½×",office.set_speed.bind(.5))
	for n in [1,2,4]:
		button(top,"%d×" % n,office.set_speed.bind(n))
	label(top,xp,"",Paper.INK,14)
	xp.custom_minimum_size.x=192
	var bottom := bar(PRESET_BOTTOM_WIDE,-68,68)
	for item in ["Books","Field","Warehouse","Cart"]:
		button(bottom,item,office.inspect.bind(item))
	button(bottom,"Company",func(): office.main.company.ui.show(office.main.company.ui.hub))
	button(bottom,"Journal",office.toggle_panel)
	button(bottom,"Build",func(): office.set_build(not office.building))
	var hint := Label.new()
	label(bottom,hint,"WASD pan   ·   Q/E turn   ·   scroll zoom",PAPER,14)
	hint.add_theme_font_override("font",Paper.pencil())
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	button(bottom,"Tab   Return",office.leave)

const Hud = preload("res://scripts/ui/game_hud.gd")
var clocks := preload("res://scripts/ui/countdowns.gd").new()
var pitches: Button   # "you can still pitch today", as on foot

func _tooltip_theme() -> Theme:
	var t := Theme.new()
	var note := Paper.sheet(Color("fbf3c4"),Color(0,0,0,0),0,12)
	note.shadow_color = Color(0,0,0,0.35)
	note.shadow_offset = Vector2(4,5)
	note.shadow_size = 1
	t.set_stylebox("panel","TooltipPanel",note)
	t.set_font("font","TooltipLabel",Paper.pencil())
	t.set_font_size("font_size","TooltipLabel",18)
	t.set_color("font_color","TooltipLabel",Paper.PENCIL)
	return t

func box(bg: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(mini(radius,2))
	style.set_content_margin_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	return style

func bar(anchor: LayoutPreset,y: int,height: int) -> HBoxContainer:
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(anchor)
	panel.offset_top = y
	panel.offset_bottom = y+height
	var band := box(INK,0)
	band.border_color = GOLD
	if anchor == PRESET_TOP_WIDE:
		band.bg_color=Color("ffda65")
		band.border_color=Paper.INK
		band.border_width_bottom=2
	else: band.border_width_top = 5
	panel.add_theme_stylebox_override("panel",band)
	var row := HBoxContainer.new()
	panel.add_child(row)
	row.add_theme_constant_override("separation",8)
	return row

func label(row: Control,node: Label,words: String,color: Color,pt: int) -> void:
	node.text = words
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size",pt)
	node.add_theme_color_override("font_color",color)
	row.add_child(node)

func button(row: Control,words: String,action: Callable) -> void:
	var b := Button.new()
	b.text = words
	b.focus_mode = FOCUS_NONE
	var tag := box(Paper.KRAFT,2)
	tag.border_color = Paper.INK
	tag.set_border_width_all(1)
	tag.border_width_left = 4
	b.add_theme_stylebox_override("normal",tag)
	var hot := tag.duplicate()
	hot.bg_color = GOLD
	b.add_theme_stylebox_override("hover",hot)
	b.add_theme_stylebox_override("pressed",hot)
	b.add_theme_font_override("font",Paper.stencil())
	b.add_theme_font_size_override("font_size",13)
	b.tooltip_text = tips.get(words,"")
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(state,Paper.INK)
	b.pressed.connect(action)
	row.add_child(b)
	buttons[words] = b

func cycle_material() -> void:
	office.build.change_material()
	choose(0)

func row_step(n: int) -> void:
	office.build.change_row(n)
	choose(0)

func choose(step: int) -> void:
	if step != 0: office.build.select(office.build.selected + step)
	var def: Dictionary = office.build.current_def()
	buttons["Material"].text = "M • "+str(def.material)
	var effect: String = String(def.get("benefit", ""))
	if effect == "" and int(def.get("defense", 0)) > 0: effect = "+%d defense" % int(def.defense)
	var where: Array = office.build.row_info(office.build.selected)
	piece.text = "%s  %d/%d   •   %s   •   Costs %s%s   |   R rotate" % [where[0],where[1],where[2],def.name,Inventory.price_text(def),("   •   " + effect) if effect != "" else ""]

func update_map(dt: float) -> void:
	cooldown -= dt
	if cooldown <= 0:
		refresh()
	queue_redraw()

func refresh() -> void:
	cooldown = .16
	var co:Node=office.main.company
	if journal_bars:
		journal_bars.refresh()
		clocks.show_rows(office.main.campaign.community.timers(),office.main.day)
		clocks.sim.hide()
	else:
		refresh_map_bars()
	if office.speed == 0:
		office.main.objectives._update()
	var text: String = office.main.story.hold_reason()
	if text == "": text = office.main.objectives.text()
	var person: Dictionary = town.person(hot_pin)
	if not person.is_empty():
		text = "%s    /    %s    /    %s" % [person.name,Town.JOB_NAMES[person.job] if person.hired else "Available",office.main.story._doing(person)]
	elif not office.chart.known(office.center):
		text = "Uncharted land   ·   Explore on foot to reveal it"
	if office.world.raid.active: text=co.front.alert()
	if office.building:
		var wh: Node = office.main.company.stock if office.center.z < -400. else Inventory
		text = "Wood %d   ·   Metal %d   ·   Stone %d   ·   Cloth %d" % [wh.count("wood"),wh.count("scrap_metal"),wh.count("stone"),wh.count("cloth")]
		if not office.build.target.is_empty() and office.build.target.reason != "":
			text += "   ·   " + office.build.target.reason
	if Time.get_ticks_msec() < office.expires and office.note != "": text = office.note
	if text == "": text = "M   Village desk" if office.main.standalone else "Explore on foot to uncover the map"
	if office.main.day.first_due >= 0 and not office.main.day.raided:
		text = "Soldiers here in %d game min   /   " % ceili(office.main.day.first_due+office.main.day.FIRST_WALK-office.main.day.clock.minute) + text
	status.text = ("PAUSED     /     " if office.speed == 0 and not journal_bars else "") + text
	var room:float=size.x-office.panel.size.x if office.panel.visible and not office.panel.wide() else size.x
	var wide:float=status.get_theme_font("font").get_string_size(status.text,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+40
	# Only wrap what doesn't fit: a label that wraps while it has no width yet grows as tall as the screen.
	if journal_bars:
		status.size.x=minf(room-32,471)
		status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		status.size.y=0
		status.position=Vector2(size.x-status.size.x-14,226 if journal_bars.rivals.visible else 74)
	else:
		status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART if wide>room-32 else TextServer.AUTOWRAP_OFF
		status.size=Vector2(minf(room-32,wide),0)
		status.position=Vector2(size.x-room+(room-status.size.x)*.5,76)
	Hud.dress_reminder(pitches, co.competition.to_do(), office.main._open_heroes)
	pitches.position=Vector2(size.x-room+16,size.y-118)
	var covered:bool=office.panel.visible and office.panel.wide()
	status.visible=not covered
	clocks.visible=not covered and not office.building
	if office.building or covered: pitches.hide()
	if journal_bars:
		clocks.position=Vector2(size.x-clocks.size.x-14,status.position.y+status.size.y+6)
	# Centred over the part of the map you can see.
	var left: float = office.panel.size.x if office.panel.visible and not office.panel.wide() else 0.
	tools.position.x = minf(left+(size.x-left-tools.size.x)*.5, size.x-tools.size.x-8.)

func pin(at: Vector3,key: String,words: String,bg: Color) -> void:
	if not office.chart.known(at) or office.camera.is_position_behind(at):
		return
	var pt: Vector2 = office.camera.unproject_position(at)
	if office.panel.visible and (office.panel.get_rect().grow(24).has_point(pt) if office.panel.wide() else pt.x<office.panel.size.x+42): return
	if pt.x<10 or pt.x>size.x-10 or pt.y<136 or pt.y>size.y-70:
		return
	var width := font.get_string_size(words.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+24.
	var rect := Rect2(pt-Vector2(width*.5,36.),Vector2(width,26.))
	for i in 4:
		if not pins.any(func(p): return p.rect.grow(2.).intersects(rect)): break
		rect.position.y -= 28.
	if rect.position.y < status.position.y+status.size.y+3: return
	var hot := rect.has_point(get_local_mouse_position())
	if hot: hot_pin = key
	draw_line(pt,rect.get_center(),Color(Paper.INK,0.8),1.5,true)
	draw_circle(pt,4.,Paper.LABEL_RED)
	var tag := box(GOLD if hot else (Paper.KRAFT if bg == PAPER else (Paper.LABEL_GREEN if bg == INK else GOLD)),2)
	tag.border_color = Paper.INK
	tag.set_border_width_all(1)
	draw_style_box(tag,rect)
	draw_circle(rect.position+Vector2(6,rect.size.y*.5),2.2,Paper.INK)
	draw_string(font,rect.position+Vector2(12,18),words.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,13,Paper.INK if hot or bg != INK else Paper.FORM)
	pins.append({"rect":rect.grow(3.),"key":key})

func _draw() -> void:
	pins.clear()
	hot_pin = ""
	if office == null or office.flight > 0 or office.building: return
	var camera: Camera3D = office.camera
	if office.panel.visible and office.panel.page=="Shipping" and office.has_landmark("Warehouse"):
		var a=office.location("Warehouse")
		var b=office.location("Port")
		if office.chart.known(a) and office.chart.known(b):
			draw_dashed_line(camera.unproject_position(a),camera.unproject_position(b),GOLD,4,10)
	if town.plot_owned:
		var points := PackedVector2Array()
		for pos in VL.boundary(town.capacity()):
			var at := VL.at(pos)
			if not office.chart.known(at) or camera.is_position_behind(at):
				points.clear()
				break
			points.append(camera.unproject_position(at))
		if points.size()>1: draw_polyline(points,Color("ffdf75c0"),2.,true)
	for key in office.landmarks:
		if not office.has_landmark(key): continue
		pin(office.location(key),key,key if key!="Field" or not town.plot_owned else "Field  ·  %d" % town.plants().size(),INK)
	var co: Node=office.main.company
	if co and co.s.discovered:
		pin(co.scene.loc(co.Road.LEADER),"Council","San Plátano",GOLD)
		pin(co.scene.loc(co.Road.DEPOT),"Depot","Depot",INK)
		pin(co.scene.loc(co.Road.MILL),"Council","Sawmill",INK)
		if co.s.signed: pin(co.scene.wagon.global_position,"Freight","Freight",INK)
		if office.distance<70.:
			for i in co.bodies.size():
				if not co.bodies[i].visible: continue
				pin(co.bodies[i].global_position,"ridge"+str(i),co.north.people[i].name.split(" ")[0],PAPER)
	pin(office.player.global_position,"You","You",GOLD)
	for p in town.present():
		var at: Vector3 = office.world.bodies[p.id].global_position
		if office.distance < 85.:
			var first: String = p.name.split(" ")[0] if p.id!="chencho" else "Chencho"
			pin(at,p.id,first if office.distance < 68. else first.left(1),PAPER)
		elif office.chart.known(at) and not camera.is_position_behind(at):
			draw_circle(camera.unproject_position(at),4.,PAPER)

func plant_here(n:int) -> void:
	if not town.available(n): return
	if town.suckers==0:
		if town.count("store")>0: town.earmark()
		else: town.buy_seed()
	if town.suckers>0: town.plant_at(n)

var chopping := -1   # the tree waiting for a second click
func field(i: int) -> Dictionary:
	var items := []
	var n: int = town.next_free_plot() if i < 0 else i
	if n >= 0 and (town.available(n) or town.plots[n].planted):
		var q: Dictionary = town.plots[n]
		var state := "Empty mound"
		if q.planted:
			state = "%s  ·  %d%%" % [Town.STAGE_NAMES[q.stage] if q.get("due",0)>0 or q.stage==3 else "Next bunch",roundi(q.growth*100.)]
			if q.stage < 3:
				var left := ceili(town.minutes_left(q))
				state += "  ·  %d:%02d left" % [left/60,left%60]
			state += "   /   "+("Sun Gold" if q.get("gold",false) else (String(q.get("strain","")) if String(q.get("strain",""))!="" else "Gros Michel"))
			if q.minder != "": state += "   /   "+town.person(q.minder).name
		items.append({"line":"Plot %d" % (n+1),"value":state})
		if not q.planted:
			items.append({"text":"Plant here   •   "+("Queued crate" if town.suckers>0 else ("One stored crate" if town.count("store")>0 else "Buy from Hale for $%d"%town.crate_cost(""))),"off":"Harvest a crate first" if town.suckers==0 and town.count("store")==0 and not town.civic.get("shipping",false) else ("Need $%d"%town.crate_cost("") if town.suckers==0 and town.count("store")==0 and town.money<town.crate_cost("") else ""),"do":plant_here.bind(n)})
		elif town.plants().size()>1:
			var sure: bool = chopping==n
			items.append({"text":"Really chop it down?" if sure else "Chop down this tree","note":"Gone for good, along with any fruit on it. A tree keeps its variety for life: chop it to plant a new one here.","do":func():
				if sure: town.chop(n)
				chopping = -1 if sure else n})
	items.append_array(office.main.story._sucker_items())
	items.append({"text":"Assign farmers","do":office.main.story.open_crew})
	return {"title":"Banana field","who":"%d OF %d PLANTED   /   %d TENDED   /   %d RESERVED" % [town.plants().size(),town.capacity(),town.plants_minded(),town.suckers],
		"corner":"$%d" % town.money,"items":items,"close":"Done"}

func books() -> Dictionary:
	var s: Dictionary = town.summary()
	var t: RefCounted = town.trade
	var ripe := 0
	var forecast := 0
	var minded: int = town.plants_minded()
	for q in town.plants():
		if q.stage == 3: ripe += 1
		if town.minutes_left(q) <= 240: forecast += 1
	var owed_in := 0
	var at_sea := 0
	for c in t.open_contracts():
		owed_in += t.with_bonus(c, int(c.crates) - t.still_needed(c))
	for v in t.voyages:
		at_sea += int(v.good)
	var items := []
	for row in [["Sales today","$%d" % s.earned],["Operating costs paid","$%d" % s.running],
			["Wages still due","$%d" % town.wages_due()],["Land and equipment","$%d" % s.invested],
			["Contracts open / slots","%d / %d" % [t.open_contracts().size(),t.slots()]],
			["Crates at sea","%d" % at_sea],
			["Owed when contracts land","$%d" % owed_in],
			["Workers hired / available","%d / %d" % [town.hired().size(),town.present().size()]],
			["Plants tended / planted","%d / %d" % [minded,town.plants().size()]],
			["Ripe now / within 4 hours","%d / %d" % [ripe,forecast]],
			["In store / on the pier","%d / %d" % [town.count("store"),town.count("ship")]]]:
		items.append({"line":row[0],"value":row[1]})
	items.append({"say":"Contracts pay when the last crate lands. Until then the money is a promise from a man in %s." % (String(t.open_contracts()[0].city) if not t.open_contracts().is_empty() else "Boston"), "pencil": true})
	items.append({"text":"Open the Cable Office","note":"Contracts, the pier, the sea chart, improvements.","do":func():
		office.main.story.card.close()
		office.main.cables.open.call_deferred("board")})
	return {"title":"Company books","corner":"$%d" % town.money,"who":"DAY %d   /   WAGES AND SAILINGS AT MIDNIGHT" % town.day,"items":items,"close":"Done","paper":"ledger"}

func refresh_map_bars():
	brand.text = String(town.civic.company).to_upper()
	var plus: String=office.main.hud.gain_text()
	stats.text="%s   •   $%d%s"%[office.main.day.clock.label(),town.money,"   "+plus if plus!="" else ""]
	stats.add_theme_color_override("font_color",Color("07702e") if plus!="" else Paper.INK)
	if office.main.campaign and office.main.campaign.community.t:
		var community=office.main.campaign.community
		var rows=community.levels()
		for j in rows.size():
			var row=rows[j]
			var cell=services[j]
			cell.text="%s %d"%[row[0],row[1]]+("/%d"%row[2] if row[2]>0 else "")
			if row[0]=="Happiness": cell.text+=" +%d%%"%community.t.productivity()
			cell.add_theme_color_override("font_color",Color("07502e") if row[1]>=row[2] else Color("a0110e"))
		xp.text=community.badge_text()
		clocks.show_rows(community.timers(),office.main.day)
		clocks.position=Vector2(size.x-clocks.size.x-14,76)
		xp.add_theme_color_override("font_color",Color("07502e") if "+" in xp.text else Paper.INK)
		var books=town.summary()
		var cost=books.running+books.invested
		income.text="Today     Revenue $%d      Expenses $%d      Profit %s"%[books.earned,cost,Paper.dollars(books.earned-cost)]
	for key in ["Pause","½×","1×","2×","4×","Build"]:
		var lit: bool = office.building if key == "Build" else key == ("Pause" if office.speed == 0 else "½×" if office.speed==.5 else "%d×" % office.speed)
		buttons[key].get_theme_stylebox("normal").bg_color = Paper.LABEL_RED if lit else Paper.KRAFT
		buttons[key].add_theme_color_override("font_color",Paper.FORM if lit else Paper.INK)
