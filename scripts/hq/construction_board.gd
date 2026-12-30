extends "res://scripts/ui/settlement_board.gd"
## Reuse the original Have / Build board, replacing its catalogue and
## preview models with the same estate pieces as the on-foot build strip.
const Estate=preload("res://scripts/hq/catalog.gd")
const VILLAGE={
	"Food":["coop","ranch","market"],
	"Water":["well","pump","purifier"],
	"Beds":["cottage","duplex","apartment"],
	"Happiness":["church","park","field","statue","clinic","pool","school"]
}
var ui

# This board is populated by the estate journal, after entering the tree.
func _ready():
	pass

func draw_board():
	var builder=g.build
	var plan=builder.requested
	if builder.materials:
		stock()
		return
	var groups=GridContainer.new()
	groups.columns=Estate.GROUPS.size()
	add_child(groups)
	for group in Estate.GROUPS:
		var choose=ui.make_button(groups,group,builder.show_buildings.bind(group),false,"",true,group==builder.category)
		choose.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	timing()
	if builder.category=="Production":
		ui.make_button(self,"Fruit to plant    •    "+builder.variety+"    ›",builder.cycle,g.s.varieties.size()==1)
	var sections=VILLAGE if builder.category=="Village" else {builder.category:Estate.GROUPS[builder.category]}
	var order=sections.keys()
	for section in sections:
		if plan in sections[section]:
			order.erase(section)
			order.push_front(section)
	var locked=[]
	for section in order:
		var kinds=sections[section].duplicate()
		if plan in kinds:
			kinds.erase(plan)
			kinds.push_front(plan)
		var needs={"Food":g.s.food,"Water":g.s.water,"Beds":g.s.beds,"Happiness":g.s.happy,"Defense":g.town.defense}
		if needs.has(section):_heading(section,needs[section],g.need() if section=="Happiness" else g.population())
		else:add_child(Paper.label(section,17,Paper.LABEL_GREEN,Paper.typed_bold()))
		var have=[]
		for kind in kinds:
			var count=g.town.count(kind)
			if count:have.append("%d × %s"%[count,Estate.ITEMS[kind].title])
		var owned=Paper.label(", ".join(have) if have else "None built",14,Paper.INK,Paper.typed(),true)
		owned.custom_minimum_size.x=maxf(140.,ui.body.size.x-110.)
		_line("Have").add_child(owned)
		var options=_line("Build")
		for kind in kinds:
			var d=Estate.ITEMS[kind]
			if d.level>g.s.level:locked.append([d.title,d.benefit,"Level %d"%d.level])
			else:piece(options,kind,d)
		_rule()
	ui.action("Clear trees or boulders    •    Preview time and materials",builder.choose_overhead.bind("clear"))
	ui.text("Wheel, pinch or + / − to zoom. R rotates. F switches between regular and instant building. Right click finishes. Click a tree or rock for clearing details, or drag to clear a strip or lay a road or wall.")
	ui.buttons([["Work queue",g.show_page.bind("Works")],["Assign builders",g.show_page.bind("Hiring")]])
	if locked:
		locked.sort_custom(func(a,b):return a[2].naturalnocasecmp_to(b[2])<0)
		ui.table(["Later construction","Benefit","Opens"],locked)

func timing():
	var builder=g.build
	if builder.guided() or g.s.get("trade_intro","")=="shipping":return
	var toggle=HBoxContainer.new()
	add_child(toggle)
	for rush in [false,true]:
		var title="Instant build   •   4× cash" if rush else "Builder queue   •   1× cash"
		var tip="New buildings finish immediately at four times the cash price. Materials stay the same." if rush else "Builders complete new construction in order at the regular price."
		var option=ui.make_button(toggle,title,builder.set_instant.bind(rush),false,tip,true,builder.instant()==rush)
		option.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func operations(kinds):
	timing()
	if "farm" in kinds and g.s.varieties.size()>1:
		ui.make_button(self,"Fruit to plant    •    "+g.build.variety+"    ›",g.build.cycle)
	var flow=row_of_cards()
	for kind in kinds:piece(flow,kind,Estate.ITEMS[kind])

func row_of_cards():
	var flow=HFlowContainer.new()
	flow.alignment=FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation",8)
	flow.add_theme_constant_override("v_separation",10)
	add_child(flow)
	return flow

func offer(flow,shot,title,callback,blocked=false,tip="",selected=false,width=200):
	var tile=VBoxContainer.new()
	tile.custom_minimum_size.x=width
	tile.add_theme_constant_override("separation",2)
	flow.add_child(tile)
	var frame=PanelContainer.new()
	frame.add_theme_stylebox_override("panel",Paper.sheet(Color("e9f1e4"),Paper.LABEL_GREEN,1,3))
	tile.add_child(frame)
	shot.custom_minimum_size.y=64
	shot.mouse_filter=Control.MOUSE_FILTER_STOP
	frame.add_child(shot)
	var action=ui.make_button(tile,title,callback,blocked,tip,true,selected)
	action.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	shot.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if not blocked else Control.CURSOR_ARROW
	shot.tooltip_text=tip
	shot.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed and not action.disabled:
			shot.accept_event()
			action.pressed.emit())
	return tile

func piece(flow,kind,d):
	var builder=g.build
	var shot=TextureRect.new()
	shot.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shot.texture=Thumbs.of({"id":"estate_"+kind},self,builder.belt.model.bind(kind))
	var locked=d.level>g.s.level
	var enough=not locked and builder.can_afford(d,1)
	var tip=builder.price(d,1)+"    •    "+builder.plan_duration(kind)
	var label="Instant Watchtower" if kind=="tower" and builder.tutorial_tower() else "Place "+d.title
	var tile=offer(flow,shot,label,builder.choose_overhead.bind(kind),not enough,tip,kind==builder.requested,168)
	var benefit="10 trees • %d crates/week"%g.economy.grove_output() if kind=="farm" else d.benefit
	caption(tile,benefit,Paper.LABEL_GREEN)
	var cost=builder.cash_cost(d)
	caption(tile,"$%d   •   "%cost+builder.plan_duration(kind),Paper.INK)
	var costs=[]
	var need=[]
	for key in ["wood","stone","metal"]:
		if d[key]:costs.append("%d %s"%[d[key],key])
		if d[key]>g.s[key]:need.append("%d %s"%[d[key]-g.s[key],key])
	if costs:caption(tile,", ".join(costs),Paper.INK)
	if locked:caption(tile,"Opens at level %d"%d.level,Paper.LABEL_RED)
	if need:caption(tile,"Short "+", ".join(need),Paper.LABEL_RED)
	if cost>g.s.cash:caption(tile,"Short $%d"%(cost-g.s.cash),Paper.LABEL_RED)

func caption(tile,words,color):
	var label=Paper.label(words,13,color,ThemeDB.fallback_font,true)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(label)

const SupplyIcon=preload("res://scripts/ui/stock_plate.gd")

func stock():
	var sim=g.economy
	var heading=Paper.label("Captain Hale   /   Materials",14,ui.CREAM,Paper.stencil())
	var header=HBoxContainer.new()
	add_child(header)
	var captain=preload("res://scripts/town/recruit_portrait.gd").new()
	captain.person={"name":"Captain Hale","look":3,"livery":Color("2d4a73d9")}
	captain.live=true
	captain.custom_minimum_size=Vector2(58,58)
	header.add_child(captain)
	heading.add_theme_stylebox_override("normal",Paper.sheet(ui.GREEN,Color.TRANSPARENT,0,10))
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	header.add_child(heading)
	var grid=GridContainer.new()
	grid.columns=7
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",6)
	add_child(grid)
	for title in ["","Resource","Owned","Each","Single","Bundle","Bulk"]:
		var label=Paper.label(title,13,Paper.LABEL_GREEN,Paper.stencil())
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(label)
	for kind in sim.SUPPLIES:
		grid.add_child(SupplyIcon.new(kind))
		var held=sim.stored(sim.e) if kind=="crates" else g.s[kind]
		grid.add_child(Paper.label("Banana crates" if kind=="crates" else kind.capitalize(),13,Paper.INK))
		for value in [str(held),"$%d"%sim.lot_price(kind,1)]:
			var amount=Paper.label(value,13,Paper.INK)
			amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(amount)
		for n in [1,10,50]:
			var cost=sim.lot_price(kind,n)
			var full=kind=="crates" and n>sim.stockroom()
			var title="Buy %d %s"%[n,"crate" if kind=="crates" and n==1 else kind]
			var tip="Need %d more warehouse spaces"%(n-sim.stockroom()) if full else ("Short $%d"%(cost-g.s.cash) if cost>g.s.cash else title+" for $%d"%cost)
			var b=ui.make_button(grid,title+"   $%d"%cost,g.build.buy_material.bind(kind,n),full or cost>g.s.cash,tip)
			b.add_theme_font_size_override("font_size",12)
			b.custom_minimum_size.y=28
	_rule()
	var actions=HFlowContainer.new()
	add_child(actions)
	var sold=mini(10,sim.stored(sim.e))
	ui.sidebar.button(actions,"Sell %d %s   +$%d"%[sold,"crate" if sold==1 else "crates",2*sold],ui.invoke.bind(sim.sell),false,sold==0,"Sell the oldest warehouse crates at $2 each. Cargo at the dock stays loaded.")
	ui.sidebar.button(actions,"Clear land",g.build.choose_overhead.bind("clear"),false,false,"Inspect trees for wood or boulders for stone and metal")
	add_child(Paper.label("Crates arrive as Gros Michel.   •   %d free warehouse spaces"%sim.stockroom(),12,Paper.INK))
