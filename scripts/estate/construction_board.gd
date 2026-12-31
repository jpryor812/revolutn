extends "res://scripts/ui/settlement_board.gd"
## The original construction catalogue, using real village pieces and prices.
const Production=preload("res://scripts/overhead/production.gd")
const SupplyIcon=preload("res://scripts/ui/stock_plate.gd")
const GROUPS=["Village","Production","Transit","Company","Defense"]
const STOCK={"wood":"Wood","stone":"Stone","scrap_metal":"Metal","cloth":"Cloth"}
var journal
var sidebar

func _ready():
	var choice=journal.build_page
	tabs(["Buildings","Materials"],"Materials" if choice=="Materials" else "Buildings")
	if choice=="Materials":
		stock()
		return
	tabs(GROUPS,choice)
	var needs={}
	for row in g.community.levels(): needs[row[0]]=row
	var sections={}
	for d in Catalog.pieces():
		if category(d)!=choice: continue
		var section=Catalog.ROWS[d.row]
		if d.id in Catalog.STORAGE: section="Storage & production"
		if d.id=="research_bench": section="Research lab"
		if d.id=="road": section="Roads"
		if d.id in ["cottage","bed"]: section="Beds"
		if not sections.has(section): sections[section]=[]
		sections[section].append(d)
	for key in ["Food","Water","Beds","Happiness","Defense"]+sections.keys().filter(func(s):return not needs.has(s)):
		if not sections.has(key): continue
		var defs=sections[key]
		if needs.has(key): _heading(key,needs[key][1],needs[key][2])
		else: add_child(Paper.label(key,17,Paper.LABEL_GREEN,Paper.typed_bold()))
		var have=[]
		for d in defs:
			var n=_built(d.id)
			if n: have.append("%d × %s"%[n,d.name])
		var owned=Paper.label(", ".join(have) if have else "None built",14,Paper.INK,Paper.typed(),true)
		owned.custom_minimum_size.x=maxf(140.,sidebar.size.x-150.)
		_line("Have").add_child(owned)
		var options=_line("Build")
		for d in defs: piece(options,d)
		_rule()
	if choice in ["Production","Transit"]:
		var page="Production" if choice=="Production" else "Logistics"
		sidebar.button(self,"Manage trees and production" if choice=="Production" else "Buy vehicles and set routes",sidebar.open.bind(page))
	add_child(Paper.label("Choose a site on the map. R rotates the building. Right-click to finish.",13,Paper.INK,ThemeDB.fallback_font,true))

func category(d):
	if d.id=="road": return "Transit"
	if d.id in ["workbench","radio_post","research_bench","generator"] or d.row==7: return "Company"
	if d.row==2: return "Defense"
	if d.id in Catalog.STORAGE: return "Production"
	return "Village"

func tabs(options,selected):
	var row=GridContainer.new()
	row.columns=options.size()
	add_child(row)
	for title in options:
		var btn=sidebar.button(row,title,journal.select_build.bind(sidebar,title),title==selected)
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y=40
		btn.add_theme_font_size_override("font_size",14)

func piece(flow,d):
	var opt=Production.build(g,d.id)
	var tile=VBoxContainer.new()
	tile.custom_minimum_size.x=168
	tile.add_theme_constant_override("separation",2)
	flow.add_child(tile)
	var frame=PanelContainer.new()
	frame.add_theme_stylebox_override("panel",Paper.sheet(Color("e9f1e4"),Paper.LABEL_GREEN,1,3))
	tile.add_child(frame)
	var shot=TextureRect.new()
	shot.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shot.custom_minimum_size.y=64
	shot.texture=Thumbs.of(d,self)
	frame.add_child(shot)
	var action=sidebar.button(tile,"Place "+d.name,sidebar.act.bind(opt),false,opt.off,opt.tip,opt.preview)
	action.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	action.custom_minimum_size.y=40
	action.add_theme_font_size_override("font_size",14)
	shot.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if not opt.off else Control.CURSOR_ARROW
	shot.tooltip_text=opt.tip
	shot.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed and not action.disabled:
			shot.accept_event()
			action.pressed.emit())
	if d.get("benefit",""): caption(tile,d.benefit,Paper.LABEL_GREEN)
	caption(tile,Inventory.price_text(d),Paper.INK if _affordable(d) else Paper.LABEL_RED)
	if opt.off: caption(tile,opt.text.get_slice("   •   ",0),Paper.LABEL_RED)

func caption(tile,words,color):
	var label=Paper.label(words,13,color,ThemeDB.fallback_font,true)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(label)

func stock():
	var t=g.town
	add_child(Paper.label("Captain Hale   /   Materials",16,Paper.LABEL_GREEN,Paper.stencil()))
	var grid=GridContainer.new()
	grid.columns=7
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",6)
	add_child(grid)
	for title in ["","Supply","Have","Each","1","10","50"]:
		var l=Paper.label(title,13,Paper.LABEL_GREEN,ThemeDB.fallback_font)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(l)
	for kind in STOCK:
		var icon=SupplyIcon.new("metal" if kind=="scrap_metal" else kind) if kind!="cloth" else Control.new()
		icon.custom_minimum_size=Vector2(44,34)
		grid.add_child(icon)
		grid.add_child(Paper.label(STOCK[kind],13,Paper.INK))
		for value in [str(t.stock.count(kind)),"$%d"%t.material_bill(kind,1)]:
			var amount=Paper.label(value,13,Paper.INK)
			amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(amount)
		for n in [1,10,50]:
			var cost=t.material_bill(kind,n)
			var title="Buy %d %s   $%d"%[n,STOCK[kind].to_lower(),cost]
			var buy=Production.action(title,t.buy_material.bind(kind,n))
			var b=sidebar.button(grid,title,sidebar.act.bind(buy),false,not t.can_pay(cost))
			b.add_theme_font_size_override("font_size",12)
			b.custom_minimum_size.y=28
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_rule()
	sidebar.button(self,"Review warehouse stock and shipments",sidebar.open.bind("Production"))
