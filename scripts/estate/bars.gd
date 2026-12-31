extends Control
## Management chrome from the overhead journal. Planning has no clock.
const Paper=preload("res://scripts/ui/paper.gd")
const Firms=preload("res://scripts/town/rival_ledger.gd")
const Trade=preload("res://scripts/town/company_trade.gd")
# Frozen from the original HQ portrait renderer at its native 192 × 192.
const FACES=[preload("res://assets/journal/leader_0.res"),preload("res://assets/journal/leader_1.res"),preload("res://assets/journal/leader_2.res")]
const GREEN=Color("144639")
const GOLD=Color("f9ce59")
const CREAM=Color("fff5d4")
const BRASS=Color("c7994e")
const TEAL=Color("13554a")
const NIGHT=Color("082f2e")
var office
var clock=Label.new()
var stats=Label.new()
var needs=[]
var conditions=Label.new()
var rivals=VBoxContainer.new()
var end_button
var advance
var race_button
var payment_button
var deadline_button
var hint=Label.new()

func link(parent,words,action,primary=false):
	var b=office.panel.button(parent,words,action,primary,false,"",[],not primary)
	b.add_theme_font_size_override("font_size",14)
	b.focus_mode=FOCUS_NONE
	return b

func setup(controller):
	office=controller
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	var header=HBoxContainer.new()
	panel(GOLD,[0,0,1,0],[0,0,0,60],header)
	var time_box=VBoxContainer.new()
	header.add_child(time_box)
	time_box.add_child(clock)
	time_box.add_child(stats)
	for l in [clock,stats]:
		l.add_theme_color_override("font_color",GREEN)
		l.add_theme_font_size_override("font_size",15)
		l.clip_text=true
	clock.add_theme_font_override("font",Paper.stencil())
	time_box.size_flags_horizontal=SIZE_EXPAND_FILL
	var services=VBoxContainer.new()
	header.add_child(services)
	services.size_flags_horizontal=SIZE_EXPAND_FILL
	services.size_flags_stretch_ratio=1.25
	var levels=HBoxContainer.new()
	services.add_child(levels)
	levels.add_theme_constant_override("separation",7)
	for title in ["People","Beds","Food","Water","Defense","Joy"]:
		var cell=Paper.label("",14,GREEN,ThemeDB.fallback_font)
		levels.add_child(cell)
		needs.append([title,cell])
	services.add_child(conditions)
	conditions.add_theme_font_size_override("font_size",13)
	conditions.add_theme_color_override("font_color",GREEN)
	conditions.clip_text=true
	advance=link(header,"Next Task   T",func(): office.main.estate.next_task(),true)
	end_button=link(header,"End Day",func(): office.main.estate.end_day())
	end_button.tooltip_text="Run production and shipping, then defend the flag in third person."
	link(header,"Save",office.main.save_settlement)
	link(header,"Load",restore)
	var footer=HBoxContainer.new()
	panel(GREEN,[0,1,1,1],[0,-50,0,0],footer)
	link(footer,"Third person   Tab",office.leave)
	payment_button=link(footer,"Shipping",office.panel.open.bind("Shipping"))
	race_button=link(footer,"Milestones",office.panel.open.bind("Competition"))
	deadline_button=link(footer,"Path to the palace",office.panel.open.bind("Revolution"))
	link(footer,"Scouts   M",office.main._open_map)
	link(footer,"Build   B",func(): office.set_build(not office.building))
	link(footer,"Journal   L",office.toggle_panel)
	footer.add_child(hint)
	hint.size_flags_horizontal=SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size",14)
	hint.add_theme_color_override("font_color",CREAM)
	hint.clip_text=true
	add_child(rivals)
	edge(rivals,[1,0,1,0],[-310,70,-12,222])
	for i in 3: rivals.add_child(badge(i))

func restore():
	office.leave(true)
	office.main.load_settlement()

func refresh():
	var m=office.main
	var t=office.town
	var cm=m.campaign.community
	var game=m.estate
	var league=m.company.competition
	if not cm.t or not game: return
	var levels=cm.levels()
	var rows=[levels[0],levels[5],levels[1],levels[2],levels[3],levels[4]]
	for k in mini(rows.size(),needs.size()):
		var cell=needs[k][1]
		cell.text="%s %d"%[needs[k][0],rows[k][1]]+("/%d"%rows[k][2] if rows[k][2]>0 else "")
		cell.add_theme_color_override("font_color",GREEN if rows[k][1]>=rows[k][2] else Paper.LABEL_RED)
	clock.text="Day %d   •   %s"%[t.day,"Defense" if m.town_world.raid.active else "Planning"]
	stats.text="$%d    Wood %d    Stone %d    Metal %d    •    %s"%[t.money,t.stock.count("wood"),t.stock.count("stone"),t.stock.count("scrap_metal"),cm.badge_text().get_slice("\n",0)]
	stats.tooltip_text=stats.text
	stats.mouse_filter=MOUSE_FILTER_PASS
	var books=t.summary()
	conditions.text="Today   •   Sales $%d    Expenses $%d    Profit %s"%[books.earned,books.running+books.invested,Paper.dollars(books.earned-books.running-books.invested)]
	var available=game.planning() and not office.building
	var pending=game.Turn.actions(game) if available else {}
	# Changes in a card (for example, a pitch) can close a decision
	# without rebuilding the underlying journal page.
	if available and office.panel.visible and office.panel.marked_actions!=pending:
		office.panel.action_badges(pending)
	var next=game.Turn.next(game,pending)
	var offensive=available and game.major(game.clock.day) and not game.league.won
	end_button.tooltip_text=("Major offensive tonight   •   "+game.route(game.clock.day)) if offensive else "Resolve the day and start the defense"
	end_button.disabled=not available
	advance.disabled=not available or next==""
	advance.text="All caught up" if available and next=="" else "Next Task   T"
	advance.tooltip_text=pending.get(next,"End Day when ready")
	hint.text="Finish placement to resume planning" if office.building else (game.forecast() if game.t.civic.has("estate") else "")
	hint.add_theme_color_override("font_color",Color("ffbb72") if offensive else Color("fffae4"))
	var active=t.trade.open_contracts().size()
	payment_button.text="Shipping   •   "+("%d orders"%active if active else "Find buyers")
	rivals.visible=league.active and not office.building and not m.town_world.raid.active
	if not league.active: return
	var lead=1
	for i in range(1,4):
		var b=rivals.get_child(i-1)
		b.get_node("Score").text="%d / 25"%league.race.count(i)
		var offer=Trade.proposal(t,i)
		b.get_node("Offer").visible=not offer.is_empty()
		b.get_node("Intel").text=Trade.LEADERS[i]+"    ·    Trade"
		if league.race.count(i)>league.race.count(lead): lead=i
	race_button.text="Milestones   •   You %d   /   %s %d"%[league.race.count(0),Trade.NAMES[lead],league.race.count(lead)]
	deadline_button.text="Path to the palace   •   %d / 20"%league.race.count(0)

func text(parent,words,points,ink,font):
	var l=Paper.label(words,points,ink,font)
	parent.add_child(l)
	l.mouse_filter=MOUSE_FILTER_IGNORE
	return l

func edge(node,anchors,offsets):
	for i in 4:
		node.set_anchor(i,anchors[i])
		node.set_offset(i,offsets[i])

func panel(bg,rect,offsets,child,p=PanelContainer.new()):
	add_child(p)
	p.add_theme_stylebox_override("panel",Paper.sheet(bg,GREEN,1,8))
	edge(p,rect,offsets)
	p.add_child(child)
	return p

static func medallion(parent,i,diameter):
	var rim=PanelContainer.new()
	rim.custom_minimum_size=Vector2.ONE*diameter
	rim.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	rim.clip_children=CanvasItem.CLIP_CHILDREN_AND_DRAW
	rim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rim.add_theme_stylebox_override("panel",Paper.sheet(Color(Firms.FLAGS[i]),GOLD,2,2,diameter/2))
	parent.add_child(rim)
	var face=TextureRect.new()
	face.texture=FACES[i]
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rim.add_child(face)
	return rim

func badge(i):
	var btn=Button.new()
	btn.name="Rival%d"%i
	btn.custom_minimum_size=Vector2(298,48)
	btn.add_theme_stylebox_override("normal",Paper.sheet(Color("103f37f8"),BRASS,1,0,6))
	btn.add_theme_stylebox_override("hover",Paper.sheet(TEAL,GOLD,2,0,6))
	btn.add_theme_stylebox_override("pressed",Paper.sheet(NIGHT,BRASS,2,0,6))
	btn.pressed.connect(office.panel.meet_firm.bind(i+1))
	btn.focus_mode=Control.FOCUS_NONE
	btn.tooltip_text=Firms.LEADERS[i]+"   /   "+Firms.CITIES[i]+"\n"+"Trade or visit the harbor"
	var medal=medallion(btn,i,42)
	medal.position=Vector2(5,3)
	var title=text(btn,Trade.NAMES[i+1],15,CREAM,Paper.typed_bold())
	title.position=Vector2(54,3)
	var mail=text(btn,"OFFER",11,NIGHT,Paper.typed_bold())
	mail.name="Offer"
	mail.position=Vector2(186,2)
	mail.add_theme_stylebox_override("normal",Paper.sheet(GOLD,BRASS,1,2,4))
	mail.hide()
	var score=text(btn,"",15,GOLD,Paper.typed_bold())
	score.name="Score"
	score.position=Vector2(225,3)
	score.size=Vector2(64,22)
	score.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var intel=text(btn,"",12,Color("b5ddcc"),ThemeDB.fallback_font)
	intel.name="Intel"
	intel.position=Vector2(54,24)
	return btn
