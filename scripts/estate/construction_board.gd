extends "res://scripts/ui/settlement_board.gd"
## Materials counter only. Buildings are selected and placed in the village.
const Production=preload("res://scripts/overhead/production.gd")
const SupplyIcon=preload("res://scripts/ui/stock_plate.gd")
const STOCK={"wood":"Wood","stone":"Stone","scrap_metal":"Metal","cloth":"Cloth"}
var sidebar

func _ready():
	sidebar.button(self,"Return to builder",sidebar.office.field.open)
	stock()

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
			b.custom_minimum_size.y=34
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_rule()
	sidebar.button(self,"Review warehouse stock and shipments",sidebar.open.bind("Production"))
