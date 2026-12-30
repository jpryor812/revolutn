extends RefCounted
## Company broadsides share the journal's paper, press and fleet engravings.
const Paper=preload("res://scripts/ui/paper.gd")
const Boat=preload("res://scripts/ui/boat_icon.gd")
const Stock=preload("res://scripts/ui/stock_plate.gd")
const Scene=preload("res://scripts/hq/harbor_print.gd")
const FOREST=Color("124d43")
const LIGHT=Color("fff8dc")
const GOLD=Color("ffcf68")
const RED=Color("a53a24")
const MUTED=Color("71583b")

static func box(parent,vertical=true,gap=6):
	var b=VBoxContainer.new() if vertical else HBoxContainer.new()
	b.add_theme_constant_override("separation",gap)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if parent:parent.add_child(b)
	return b

static func text(parent,words,points=16,color=FOREST,font=null):
	var l=Paper.label(str(words),points,color,font if font else Paper.typed())
	parent.add_child(l)
	return l

static func pad(parent,color,margin=12):
	var p=PanelContainer.new()
	p.add_theme_stylebox_override("panel",Paper.sheet(color,Color.TRANSPARENT,0,margin))
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	return p

static func line(parent,label,value,ink=FOREST):
	var pair=box(parent,false,15)
	text(pair,label,16,Paper.INK).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text(pair,value,17,ink,Paper.typed_bold())

static func strip(parent,words,color=FOREST):
	var l=text(parent,words,15,color)
	l.clip_text=true
	l.tooltip_text=words
	l.mouse_filter=Control.MOUSE_FILTER_PASS
	l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

static func present(g,page,button,callback=Callable()):
	g.ui.modal("","",[[button,callback]],false,page)
	g.cursor()
	page.modulate.a=0.
	page.create_tween().tween_property(page,"modulate:a",1.,.22)

static func week(g,r,live=false):
	var paper=box(null,true,10)
	paper.custom_minimum_size.x=734
	var mast=box(pad(paper,FOREST,18),false)
	var left=box(mast)
	text(left,"PLATANERA    /    COMPANY LEDGER",14,GOLD,Paper.typed_bold())
	text(left,"Weekly report",32,LIGHT,Paper.stencil())
	text(mast,g.turns.date(int(r.turn)),16,LIGHT)
	var row=box(paper,false,9)
	for item in [["farm","Packed",r.packed],["Shipping","Shipped",r.sent],["crates","Spoiled",r.lost]]:
		var group=box(pad(row,Color("ebdfbd")),false,10)
		group.add_child(Stock.new(item[0]))
		var column=box(group,true,0)
		text(column,item[1]+" crates",14,MUTED)
		text(column,int(item[2]),24,RED if item[1]=="Spoiled" and item[2] else FOREST,Paper.typed_bold())
	var columns=box(paper,false,10)
	var money=box(pad(columns,Color("fff9e7"),16))
	line(money,"Revenue",Paper.dollars(r.earned))
	line(money,"Spending",Paper.dollars(r.spent),RED)
	money.add_child(HSeparator.new())
	line(money,"Net cash flow",Paper.dollars(r.net),RED if r.net<0 else FOREST)
	line(money,"Cash on hand",Paper.dollars(r.cash))
	var town=box(pad(columns,Color("fff9e7"),16))
	line(town,"Orders paid",int(r.orders))
	line(town,"Residents","%d (%+d)"%[r.population,r.change])
	line(town,"Buildings finished",int(r.built))
	line(town,"Job levels gained",int(r.levels))
	line(town,"Milestones earned",int(r.marks))
	var action=g.turns.Review.next_title(g) if live else "Back to planning"
	var callback=Callable()
	var records=g.s.get("bid_history",[])
	if records and records.front().week==r.turn:
		var rows=records.front().results
		var won=rows.filter(func(b):return b.winner==0).size()
		var count=rows.filter(func(b):return b.mine>0).size()
		var summary=box(paper,false,10)
		text(summary,"Bids   •   %d won   /   %d placed"%[won,count],16).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if live:
			action="View bid results"
			callback=preload("res://scripts/hq/bid_book.gd").history.bind(g,0,true)
	var news=box(pad(paper,Color("e1e9ce"),15))
	if r.get("trade",""):strip(news,r.trade)
	if r.get("invitation",""):strip(news,r.invitation,FOREST)
	if r.fruit:strip(news,"Research complete    •    "+r.fruit)
	elif r.research:strip(news,"In the lab    •    "+r.research)
	if r.scout:strip(news,r.scout)
	strip(news,"Next week    •    %d exclusive   /   %d competitive%s"%[r.offers,r.get("competitive",0),"    •    "+" / ".join(r.news) if r.news else ""],FOREST)
	present(g,paper,action,callback)

static func era(g,e):
	var paper=box(null,true,12)
	paper.custom_minimum_size.x=840
	var art=Scene.new()
	art.era=e
	paper.add_child(art)
	var banner=MarginContainer.new()
	art.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner.add_theme_constant_override("margin_left",28)
	var title=box(banner,true,10)
	title.alignment=BoxContainer.ALIGNMENT_CENTER
	text(title,"◆   ERA  "+["I","II","III","IV"][e]+"     /     "+g.turns.date(g.s.week),15,GOLD,Paper.typed_bold())
	text(title,g.office.NAMES[e],35,LIGHT,Paper.stencil())
	text(title,["","The Gulf opens up","The northern ports","Across the Atlantic"][e],20,LIGHT,Paper.typed())
	var heading=box(paper,false)
	text(heading,"NEW ROUTES",16,MUTED,Paper.typed_bold())
	text(heading,"   "+g.office.ROUTES[e],22,FOREST,Paper.typed_bold())
	var cards=box(paper,false,10)
	var ship=g.economy.HULLS.values()[e]
	var vessel=Boat.new()
	vessel.kind=g.economy.HULLS.keys()[e]
	vessel.custom_minimum_size=Vector2(100,65)
	var fleet=box(pad(cards,Color("deebd7")),false)
	fleet.add_child(vessel)
	var hull=box(fleet)
	text(hull,"FLEET",13,MUTED,Paper.typed_bold())
	text(hull,ship[0],18,FOREST,Paper.typed_bold())
	text(hull,"%d crates   •   $%d"%[ship[2],g.economy.equipment_cost(ship[1])],15)
	for item in [["LISTED CRATES",g.office.LIMITS,""],["PRICE PREMIUM",g.office.PREMIUM,"+$"]]:
		var card=box(pad(cards,Color("ecdfbe"),16))
		card.size_flags_stretch_ratio=.72
		text(card,item[0],13,MUTED,Paper.typed_bold())
		var change="%d  →  %d"%[item[1][e-1],item[1][e]]
		if item[2]:change="+$%.2f  →  +$%.2f"%[item[1][e-1]*g.economy.CONTRACT_RATE,item[1][e]*g.economy.CONTRACT_RATE]
		text(card,change,18 if item[2] else 22,FOREST,Paper.typed_bold())
		text(card,"per order" if not item[2] else "per crate",15)
	var note=box(pad(paper,FOREST,14),true,4)
	text(note,"Office expanded   •   $%d invested   •   $%d remaining"%[g.office.TERMS[e][0],g.s.cash],16,GOLD)
	text(note,"New offers start next week. Buy the ship in Fleet at level %d%s."%[ship[5]," with a shipyard" if ship[5]>=5 else ""],15,LIGHT)
	present(g,paper,"Continue")
