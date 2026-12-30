extends RefCounted
## The wagon stays in the skirmish scene until the player reaches it.
const Print=preload("res://scripts/hq/company_print.gd")
# Allow for the horse and shafts when approaching along the trail.
const REACH=3.65

static func distance(g):
	var site=g.combat.site
	if g.mission!="cart" or not site or site.kind!="cart":return INF
	return g.combat.player.position.distance_to(site.point(site.WAGON))

static func hint(g):
	if distance(g)<=REACH:return "E   Loot the supply cart"
	return "Wagon secured   •   %d m   •   Approach the yellow diamond and press E"%ceili(distance(g))

static func resolve(g,won):
	var first=g.s.get("launch_week",{}).get("cart")=="fight"
	if not first and g.council.c.cart_size<=0:return false
	if won:
		if first:g.s.launch_week.cart="loot"
		var site=g.combat.site
		site.wagon_sign.text="E   •   Loot cart"
		g.note(hint(g))
	else:abandon(g)
	return true

static func abandon(g):
	if g.mission!="cart" or g.battle:return
	g.leave_site()
	if g.s.get("launch_week",{}).get("cart") in ["loot","fight"]:
		g.s.launch_week.cart="missed"
		g.launch_week.instructions(g,false)
	else:g.council.cart_result(false)

static func collect(g):
	if g.battle or g.paused or g.page or g.ui.pop.visible or distance(g)>REACH:return
	g.leave_site()
	if g.s.get("launch_week",{}).get("cart")=="loot":
		g.s.launch_week.cart="looted"
		receipt(g,{"wood":30,"metal":30,"stone":15},true)
	else:g.council.cart_result(true,true)

static func receipt(g,goods,first=false,extras=""):
	var page=Print.box(null,true,10)
	page.custom_minimum_size.x=620
	var mast=Print.box(Print.pad(page,Print.FOREST,15))
	Print.text(mast,"PLATANERA    /    FIELD REPORT",14,Print.GOLD)
	Print.text(mast,"Supply cart recovered",26,Print.LIGHT,Print.Paper.stencil())
	if extras:Print.text(page,extras,16,Print.FOREST)
	var value=0
	var items=Print.box(Print.pad(page,Color("fff9e7"),12))
	for key in goods:
		var row=Print.box(items,false,12)
		var icon=Print.Stock.new(key)
		icon.custom_minimum_size=Vector2(74,55)
		row.add_child(icon)
		var n=goods[key]
		var worth=roundi(.5*g.economy.lot_price(key,n))
		value+=worth
		var name="Banana crates" if key=="crates" else key.capitalize()
		Print.line(row,"%d   %s"%[n,name],Print.Paper.dollars(worth))
	Print.line(page,"Captain Hale  •  50% of purchase price",Print.Paper.dollars(value))
	var choices=[]
	var recovery=g.council.c.recovery
	if recovery>=0:
		Print.text(page,"Stolen from "+g.s.villages[recovery].name,15,Print.RED)
		choices.append(["Return the fruit   •   +15 loyalty",g.council.settle_cargo.bind(true)])
	if goods.has("crates"):
		var room=g.economy.stockroom()
		if goods.crates>room:Print.text(page,"Only %d crates fit in the warehouse."%room,15,Print.RED)
	choices.append(["Keep the cargo",settle.bind(g,goods,0,first)])
	choices.append(["Sell to Hale   •   "+Print.Paper.dollars(value),settle.bind(g,goods,value,first)])
	g.ui.modal("","",choices,false,page)
	g.cursor()

static func settle(g,goods,sale,first):
	if not goods:return
	if g.council.c.recovery>=0:
		g.council.c.recovery=-1
		g.council.c.recovered=0
	if sale:
		g.reward("cash",sale)
		g.note("Hale bought the cargo   •   +$%d"%sale)
	else:
		var items=[]
		for key in goods:items.append("%d %s"%[g.reward(key,goods[key]),key])
		g.note("Recovered   •   "+", ".join(items))
	goods.clear()
	g.economy.preview={}
	g.ui.refresh()
	if first:g.launch_week.instructions(g,true)
