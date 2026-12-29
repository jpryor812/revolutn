extends RefCounted
## One continuous sheet per operation. The signed ledger uses exactly the
## same day boundaries, withdrawals and cached set of orders as the P&L.
const Paper=preload("res://scripts/ui/paper.gd")
const Buyers=preload("res://scripts/town/trade.gd")
const BoatIcon=preload("res://scripts/ui/boat_icon.gd")
const HaulIcon=preload("res://scripts/hq/haul_icon.gd")
const GREEN=Color("145343")
const RED=Color("a43422")
const PARCHMENT=Color("fff8e5")
const SHADE=Color("f1e7cc")
const AMBER=Color("eed89d")
const PLUS=Color("e1ebd3")
const MINUS=Color("f7e3d3")
const CAPITALS=Color("fff3d1")
var schedule={}
var signature=null
var expanded=""

func draw(sim,ui,key):
	match key:
		"Production":production(sim,ui)
		"Shipping":shipping(sim,ui)
		"Fleet":fleet(sim,ui)
		"Logistics":production(sim,ui)

# Weights are proportional, so no fixed minimum width can push a column
# under the scrollbar. Each row is a single HBox to support full-width bands.
func line(ui,cells,weights=[],style="",icon=""):
	var strip=HBoxContainer.new()
	strip.add_theme_constant_override("separation",1)
	ui.body.add_child(strip)
	var bg={"head":AMBER,"add":PLUS,"less":MINUS,"sum":GREEN,"sub":SHADE,"warn":MINUS}.get(style,PARCHMENT)
	var bold=style in ["head","sum"]
	if icon:
		var mat=PanelContainer.new()
		strip.add_child(mat)
		mat.add_theme_stylebox_override("panel",Paper.sheet(bg,Color.TRANSPARENT,0,2))
		var model=HaulIcon.new() if icon in ["small","large","truck","train"] else BoatIcon.new()
		model.kind=icon
		model.custom_minimum_size=Vector2(56,33)
		mat.add_child(model)
	for i in cells.size():
		var ink=GREEN if bold or style=="add" else Paper.INK
		if (style=="less" and i>0 and str(cells[i])!="—") or style=="warn":ink=RED
		if style=="sum":ink=CAPITALS if not i else Color("ffdd6c")
		var label=Paper.label(str(cells[i]),12,ink,Paper.stencil() if bold else ThemeDB.fallback_font,true)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT if i else HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if icon:label.size_flags_vertical=Control.SIZE_FILL
		label.size_flags_stretch_ratio=weights[i] if weights else 1.
		label.add_theme_stylebox_override("normal",Paper.sheet(bg,Color.TRANSPARENT,0,3))
		strip.add_child(label)

func action(ui,title,callback,blocked=false):
	var b=ui.sidebar.button(ui.body,title,ui.invoke.bind(callback),false,blocked)
	b.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size",12)
	return b

func debit(n):
	return "−%d"%n if n else "—"

func credit(n):
	return "+%d"%n if n else "—"

func flow_strip(sim,ui):
	var r=sim.insights
	var a=sim.e.today
	line(ui,["Capacity • crates/day","Picking base  %d"%r.base,"After travel  %d"%floori(r.farm)],[1.4,1.,1.],"head")
	line(ui,["Reachable crop  %d"%floori(r.crop),"Packing  %d"%floori(r.pack),"Potential packed  %d"%floori(r.rate),"To dock  %d"%floori(r.haul)],[1.35,1.,1.45,.95],"sub")
	line(ui,["Today so far","Packed  %d"%a.picked,"Hauled  %d"%a.get("hauled",0),"Sent  %d"%a.sent,"Net  $%d"%a.paid],[1.25,1.,1.,.85,1.],"sum")
	line(ui,["Stored now  %d / %d"%[sim.stored(sim.e),sim.road.storage],"%d at dock"%sim.staged(sim.e)],[],"sub")

# A quarter-hour matters when the ship reaches the deadline. Paper.span
# normally rounds longer durations down to whole hours.
func eta(hours):
	var minutes=maxi(0,roundi(hours*60.))
	if minutes%60 and minutes>=60:return "%d h %02d min"%[int(minutes/60),minutes%60]
	return Paper.span(minutes)

func gauge(ui,title,value,maximum,caption,warning=false):
	var bar=ProgressBar.new()
	bar.show_percentage=false
	bar.max_value=maxf(1.,maximum)
	bar.value=value
	bar.custom_minimum_size.y=27
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",Paper.sheet(Color("f5ead1"),Color.TRANSPARENT,0,0))
	bar.add_theme_stylebox_override("fill",Paper.sheet(Color("efb399") if warning else Color("b0d7bb"),Color.TRANSPARENT,0,0))
	ui.body.add_child(bar)
	var words=Paper.label("  "+title,14,GREEN,ThemeDB.fallback_font)
	var amount=Paper.label(caption+"  ",14,RED if warning else GREEN,Paper.stencil())
	for l in [words,amount]:
		bar.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return bar

func find_buyers(g):
	g.show_page("Shipping")
	if g.page=="Shipping" and g.s.get("trade_intro","")!="shipping":
		g.ui.sidebar.anchor="Offers"

func storage_actions(sim,ui):
	var g=sim.g
	if not g.get("town"):return
	ui.buttons([["Find buyers",find_buyers.bind(g),false,"",true],
		["Sell surplus",g.show_page.bind("Market"),false,"Review Hale’s price before selling"],
		["Expand storage",g.town.plan.bind("small_warehouse")]])

func capacity(sim,ui):
	var r=sim.insights
	var g=sim.g
	var grid=GridContainer.new()
	grid.columns=5
	grid.add_theme_constant_override("h_separation",12)
	ui.body.add_child(grid)
	var storage=sim.road.storage
	var rows=[
		["Crop",r.crop,"Plant trees","farm",r.crop<r.pack],
		["Picking",r.base,"Add farmers","Hiring",false],
		["After travel",r.farm,"","",r.farm<r.crop],
		["Packing",r.pack,"Add packing house","packing",r.pack<minf(r.crop,r.farm)],
		["Into storage",r.rate,"","",false],
		["Warehouse",null,"Increase storage","small_warehouse",not sim.stockroom()],
		["To dock",r.haul,"Vehicles","Logistics",r.haul<r.rate],
		["Shipments",r.vessels if r.demand else null,"Fleet & chart","Fleet",r.demand>0 and r.vessels<minf(r.rate,minf(r.haul,r.demand))],
		["Orders left",null,"Contracts","Shipping",r.demand<r.rate]]
	for title in ["","Capacity • crates","Day","Week","Improve"]:
		var h=ui.sidebar.label(grid,title,13,GREEN,false)
		if title in ["Day","Week"]:h.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for row in rows:
		var kind=row[3]
		var icon
		if kind in ["farm","packing","small_warehouse","Hiring","Shipping"]:
			icon=preload("res://scripts/ui/stock_plate.gd").new(kind)
		elif kind in ["Fleet","Logistics"]:
			icon=BoatIcon.new() if kind=="Fleet" else HaulIcon.new()
			icon.kind="schooner" if kind=="Fleet" else "small"
		else:icon=Control.new()
		icon.custom_minimum_size=Vector2(44,29)
		grid.add_child(icon)
		var ink=RED if row[4] else GREEN if not kind else Paper.INK
		var title=ui.sidebar.label(grid,row[0],13,ink)
		if not kind:title.add_theme_font_override("font",Paper.stencil())
		var values=[str(floori(row[1])),str(floori(row[1]*7))] if row[1]!=null else ["—","—"]
		if kind=="small_warehouse":values=[str(sim.stored(sim.e))+" stored",str(storage)+" max"]
		if kind=="Shipping":values=["—",str(r.demand)+" total"]
		for value in values:
			var cell=ui.sidebar.label(grid,value,13,ink,false)
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not kind:
			grid.add_child(Control.new())
			continue
		var btn=ui.sidebar.button(grid,row[2],ui.invoke.bind(open_improvement.bind(ui,kind)))
		btn.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		btn.add_theme_font_size_override("font_size",12)
	var hint=r.hint if r.haul or not sim.road.docks else "Transport • no staffed cart to the dock."
	ui.sidebar.label(ui.body,hint,12,RED if r.efficiency<100 else GREEN)

func production(sim,ui):
	ui.sidebar.render({"band":"Capacity   /   weekly comparison"})
	capacity(sim,ui)
	expected_crates(sim,ui)
	for kind in IMPROVEMENTS:
		var active=expanded==kind
		var b=ui.sidebar.button(ui.body,IMPROVEMENTS[kind],ui.invoke.bind(open_improvement.bind(ui,kind,true)),active)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y=29
		b.set_meta("anchor","op_"+kind)
		var arrow=Label.new()
		arrow.text="▲" if active else "▼"
		arrow.add_theme_font_size_override("font_size",12)
		arrow.add_theme_color_override("font_color",CAPITALS if active else GREEN)
		arrow.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.add_child(arrow)
		arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		arrow.position.x-=12
		if active:improvement(sim,ui,kind)

const IMPROVEMENTS={"farm":"Plant trees","Hiring":"Add farmers","packing":"Add packing house","small_warehouse":"Increase storage","Logistics":"Vehicles","Fleet":"Fleet & chart","Shipping":"Contracts"}

func open_improvement(ui,kind,toggle=false):
	expanded="" if toggle and expanded==kind else kind
	if expanded!="Logistics":ui.g.economy.visuals.stop_tracking(ui.g)
	ui.sidebar.jump_to_section("op_"+kind)

func improvement(sim,ui,kind):
	var g=sim.g
	match kind:
		"Logistics":freight(sim,ui)
		"Fleet":fleet(sim,ui)
		"Shipping":
			available_contracts(sim,ui)
			action(ui,"Review shipping offers",find_buyers.bind(g))
		"Hiring":
			line(ui,["Farmers","Base / day","After travel / day"],[1,1,1],"head")
			line(ui,[g.workers("farmer").size(),sim.insights.base,floori(sim.insights.farm)],[1,1,1])
			ui.text("Each farmer picks 65 crates a day plus 15 per level before travel. Farmers also drive your vehicles.")
			action(ui,"Open Hiring",g.show_page.bind("Hiring"))
		_:
			if kind=="small_warehouse":warehouse(sim,ui)
			var gains={"farm":"+10 trees  •  +40 crates/day","packing":"+240 crates/day","small_warehouse":"+250 spaces","warehouse":"+500 spaces","depot":"+1,000 spaces"}
			var choices={"farm":"Choose grove","packing":"Choose packing house","small_warehouse":"Choose warehouse","warehouse":"Choose medium warehouse","depot":"Choose large warehouse"}
			for item in (["small_warehouse","warehouse","depot"] if kind=="small_warehouse" else [kind]):
				var spec=g.Catalog.ITEMS[item]
				line(ui,[spec.title,gains[item],"$%d"%spec.cash],[1,1.6,.6],"head")
				line(ui,["%d wood"%spec.wood,"%d stone"%spec.stone,"%d metal"%spec.metal,"%d base hours"%spec.hours])
				action(ui,choices[item],g.build.show_buildings.bind("Production",item))

func warehouse(sim,ui):
	ui.heading("Warehouse   /   %d of %d spaces in use"%[sim.stored(sim.e),sim.road.storage])
	line(ui,["Variety","Trees","In stock","At dock*"],[2,1,1,1],"head")
	var fruit_types=sim.road.crop.keys()
	for lot in sim.e.lots:
		if not lot.fruit in fruit_types:fruit_types.append(lot.fruit)
	for f in fruit_types:
		line(ui,[f,sim.road.crop.get(f,0),sim.stored(sim.e,f),sim.staged(sim.e,f)],[2,1,1,1])
	ui.text("*Loaded crates free up warehouse space. Fruit stays fresh for %d hours, including time at the dock."%sim.shelf_life())

func cache_quotes(sim,assume_cart):
	var g=sim.g
	var e=sim.e
	var r=sim.insights
	# Reuse forecasts during a paused read. Reprice after changes to crew,
	# orders, stocks, vehicles or the campaign clock.
	var stamp=hash([assume_cart,g.now(),g.s.cash,g.s.vehicles,e,r,sim.road.signature,g.s.villages,
		sim.route_data,sim.shares(),sim.shelf_life(),sim.local_market_stamp(),e.offers.map(sim.price)])
	if signature!=stamp:
		schedule.clear()
		signature=stamp

func offer_staffing(sim,ui):
	if not sim.e.offers:return
	var bonus=sim.e.offers[0].get("sales_bonus",0.)
	line(ui,["Shipping staff   •   7-day average","At offer   +%.1f%%"%bonus,"Now   +%.1f%%"%sim.g.town.sales_bonus()],[1.75,1.,1.],"sub")

# The calendar uses the same clock as live dispatch and payment.
func calendar_date(clock):
	return "Day %d  %02d:%02d"%[floori(clock/24.)+1,floori(clock)%24,roundi(clock*60.)%60]

func ship_count(n,shortfall):
	return "%d (%d)"%[n,shortfall] if shortfall else str(n) if n else "—"

# Reuse the port directory only. The estate supplies all of the terms.
# A stable order ID also identifies the buyer after signing or loading.
func buyer_name(o):
	if o.get("buyer",""):return o.buyer
	for port in Buyers.data().get("ports",[]):
		if port.city==o.city and port.buyers:
			return port.buyers[posmod(int(o.id)-1,port.buyers.size())]+"   #"+str(int(o.id))
	return "Order #%d"%o.id

# Adapt the whole-order sailing and its net payment to BusinessPanel.days_table.
func order_data(sim,o,active,receipts):
	var e=sim.e
	var now=sim.g.now()
	var due=o.due if active else now+o.window
	var price=o.price if active else sim.price(o)
	var listed=o.get("listed",roundi(o.n/(1.+.01*o.get("sales_bonus",0.))))
	var first=INF
	var last=0.
	var covered=o.delivered
	var net=0
	var start=floori(now/24.)
	var size=maxi(6,floori(due/24.)-start+1)
	var loads=[]
	var paid=[]
	loads.resize(size)
	paid.resize(size)
	loads.fill(0)
	paid.fill(0)
	var eligible=e.fleet.filter(func(b):return sim.suitable(b,o))
	var fastest=sim.duration(e.fleet,sim.convoy(e.fleet,o),o)
	var cutoff=due-fastest
	var cart=false
	var conflict=0
	if not active:
		if not schedule.has(o.id):schedule[o.id]=sim.quote(o,sim.g.s.vehicles.is_empty())
		var q=schedule[o.id]
		receipts=q.voyages
		cart=q.cart
		conflict=q.other_short
	for trip in receipts:
		if trip.order!=o.id:continue
		covered+=trip.crates
		net+=trip.net
		last=maxf(last,trip.at)
		paid[floori(trip.at/24.)-start]+=trip.net
		if trip.departure>now:first=minf(first,trip.departure)
		if floori(trip.departure/24.)>=start:
			loads[floori(trip.departure/24.)-start]+=trip.crates
	var gap=maxi(0,o.n-covered)
	var shortfalls={}
	if gap and is_finite(cutoff):
		var k=maxi(0,floori(cutoff/24.)-start)
		shortfalls[k]=[loads[k]+gap,loads[k]]
	var reason=""
	if not eligible:reason="Needs a %s or better."%sim.HULLS[sim.HULLS.keys()[int(o.tier)]][0].to_lower()
	elif o.sent<o.n and not is_finite(fastest):
		var capacity=0
		for b in eligible:capacity+=sim.HULLS[b.kind][2]
		reason="Need %d more spaces for one full sailing. Eligible fleet holds %d."%[o.n-o.sent-capacity,capacity]
	elif not active and e.signed.size()>=sim.slots():reason="All order slots are full."
	elif not sim.road.docks:reason="Build or repair a dock."
	elif e.get("arrears",0)>0:reason="Pay fleet upkeep before dispatch."
	var good=not reason and not gap and not conflict
	var status=reason
	if not reason:
		if gap:
			status="No sailing forecast   •   Short %d crates"%gap
			if is_finite(first):status+="   •   Ships "+calendar_date(first)
		elif is_finite(first):status="Ships "+calendar_date(first)
		else:status="Already at sea"
		if last:status+="   •   Return & payment "+calendar_date(last)
		if conflict:status+="   •   Signed orders would be %d crates short"%conflict
	if cart:status+="   •   Assumes a $%d cart"%sim.equipment_cost(sim.Routes.RIGS.small[1])
	var sign={}
	if not active:
		sign={"text":"Sign" if good or reason else "Sign at risk","do":sim.propose.bind(o),
			"off":reason!="" or sim.g.s.get("trade_intro","")=="shipping","tip":reason}
	var caption="%s   •   %s or better   •   Sales team +%.1f%%"%[o.fruit,sim.HULLS[sim.HULLS.keys()[int(o.tier)]][0],o.get("sales_bonus",0.)]
	if active:caption+="   •   %d at sea"%(o.sent-o.delivered)
	else:caption+="   •   Sign before "+calendar_date(24.*(e.get("offers_day",start)+1)+6.)
	var fee=ceili(.1*gap*price)
	var sub="Due %s   •   %d / %d covered"%[calendar_date(due),covered,o.n]
	if gap:sub+="   •   Late fee $%d"%fee
	return {"title":"Platanera → %s   /   %s"%[o.city,buyer_name(o)],
		"contract":o,"active":active,"button":sign,"caption":caption,"status":status,"good":good,
		"summary":[["Listed crates",listed],["Final crates",o.n],["Listed price","$%.2f"%o.base],["Final price","$%.2f"%price],
			["Net revenue","$%d"%(net-fee)],["Ship by",calendar_date(cutoff) if o.sent<o.n and is_finite(cutoff) and cutoff>=now else "—"]],
		"tips":{"Ship by":"Latest safe departure for the entire order, including the return journey.",
			"Listed crates":"Original request before negotiations.","Listed price":"Original price per crate.",
			"Final crates":"Agreed volume after bonuses and buyer limits.","Final price":"Agreed price per crate after bonuses.",
			"Net revenue":"Return payment after shares and forecast penalties, before operating costs."},
		"always_show":true,"pay_label":"Net revenue",
		"sub":sub,"today":start+1,"ship":loads,"pay":paid,"short":shortfalls,
		"gap":gap,"cart":cart,"conflict":conflict,"cutoff":cutoff}

func order_options(sim,journal,column,item):
	var g=sim.g
	var o=item.contract
	journal.label(column,"What could change this forecast?",14,GREEN)
	var notes=[]
	var buy_crates=0
	var budget=g.s.cash-(sim.equipment_cost(sim.Routes.RIGS.small[1]) if item.cart else 0)
	if item.conflict:notes.append("This order competes for cargo or ship time with existing buyers. Review signed orders for overlapping sailings.")
	if item.cart:notes.append("This quote already includes your first cart. Keep a farmer available to drive it.")
	elif not sim.insights.haul:notes.append("No crates are moving to the dock. Check the vehicle, driver and road in Operations → Vehicles.")
	if item.gap and o.fruit=="Gros Michel" and sim.stockroom()>0:
		var n=mini(item.gap,sim.stockroom())
		var key="crates/%d/%d"%[o.id,n]
		if not schedule.has(key):schedule[key]=sim.quote(o,item.cart,"",n)
		var extra=schedule[key]
		var gain=extra.landed-(o.n-item.gap)
		if gain>0:
			var cost=sim.lot_price("crates",n)
			if cost<=budget:
				buy_crates=n
				notes.append("Buying %d crates from Hale now costs $%d and covers %d more on time."%[n,cost,gain])
	if item.gap or item.conflict:
		for kind in sim.HULLS:
			if ship_block(sim,kind) or sim.equipment_cost(sim.HULLS[kind][1])>budget or not sim.suitable({"kind":kind},o):continue
			var key="ship/%d/%s"%[o.id,kind]
			if not schedule.has(key):schedule[key]=sim.quote(o,item.cart,kind)
			var next=schedule[key]
			if next.landed>o.n-item.gap or next.other_short<item.conflict:
				var change="Add a %s for $%d now. Coverage becomes %d / %d."%[sim.HULLS[kind][0].to_lower(),sim.equipment_cost(sim.HULLS[kind][1]),next.landed,o.n]
				if next.other_short:change+=" Other orders fall short by %d."%next.other_short
				notes.append(change)
				break
	if item.gap and not sim.road.crop.get(o.fruit,0):notes.append("No connected %s grove is producing. Check Production and the research lab."%o.fruit)
	if not notes:notes.append("Compare larger ships in Fleet or choose a smaller order." if not is_finite(item.cutoff) else "Check the packing rate and cart schedule against the last safe sailing.")
	for note in notes:journal.label(column,"•  "+note,13,Paper.INK)
	var links=HFlowContainer.new()
	column.add_child(links)
	if buy_crates:
		journal.button(links,"Buy %d crates for $%d"%[buy_crates,sim.lot_price("crates",buy_crates)],journal.game.ui.invoke.bind(sim.supply.bind("crates",buy_crates)))
	for key in ["Fleet","Production","Hiring","Logistics","Materials"]:
		journal.button(links,{"Logistics":"Vehicles","Production":"Operations"}.get(key,key),g.build.show_materials if key=="Materials" else g.show_page.bind(key))

func shipping(sim,ui):
	var panel=ui.sidebar
	var e=sim.e
	expected_crates(sim,ui)
	cache_quotes(sim,sim.g.s.vehicles.is_empty())
	var tip=sim.second_ship_tip()
	if tip and (e.signed or e.get("first_receipt",{})):
		panel.label(ui.body,tip,12,GREEN)
		action(ui,"Compare a second ship",sim.g.show_page.bind("Fleet"))
	if e.get("arrears",0)>0:panel.render({"band":"Shipping paused   •   $%d overdue. Upkeep is paid automatically when funds are available."%e.arrears,"alert":true})
	if e.signed:
		panel.render({"band":"Signed orders   /   %d of %d slots"%[e.signed.size(),sim.slots()]})
		var trips=sim.itinerary()
		for order in e.signed:panel.days_table(order_data(sim,order,true,trips))
	else:
		panel.render({"band":"Shipping   /   %d open slots   •   %d crates stored"%[sim.slots(),sim.stored(e)]})
		panel.label(ui.body,"No signed orders. A cart takes packed fruit to the dock. Ships leave with the full order. You are paid on return.")
	panel.render({"band":"Open offers   /   Each forecast includes your signed orders"})
	ui.body.get_child(-1).set_meta("anchor","Offers")
	panel.label(ui.body,"Each order sails in one trip. Red flags a capacity or timing problem. New offers at 06:00.",13)
	if not e.offers:panel.label(ui.body,"New offers arrive at 06:00.")
	for o in e.offers:
		panel.days_table(order_data(sim,o,false,[]))
		if o==e.offers.front():ui.body.get_child(-1).set_meta("anchor","ContractDetails")
	if e.offers:offer_staffing(sim,ui)
	if e.signed or e.get("first_receipt",{}):manifest(sim,ui)

func expected_crates(sim,ui,plan=[]):
	var book=ui.sidebar
	var staged=sim.staged(sim.e)
	var afloat=0
	for boat in sim.e.fleet:afloat+=boat.load
	var stock="Now   •   %d at pier   /   %d stored   /   %d at sea"%[staged,sim.stored(sim.e),afloat]
	var note="Potential harvest shows a full day. Parentheses show crates short. "
	note+="Closing stock includes your reserve." if sim.e.reserve else "Exportable left becomes tomorrow’s opening stock."
	var life="Harvest every 24 h   •   Fresh for %s"%eta(sim.shelf_life())
	if sim.e.lots:life+="   •   First spoilage in "+eta(maxf(0.,sim.e.lots.front().born+sim.shelf_life()-sim.g.now()))
	if not plan:plan=sim.project(book.DAYS_SHOWN)
	var rows=[
		["Opening stock",plan.map(func(d):return d.opening),Paper.INK],
		["Potential harvest",plan.map(func(_d):return floori(sim.insights.crop)),Paper.INK],
		["Unpicked • store full",plan.map(func(d):return d.get("blocked",0)),RED],
		["Picked & packed",plan.map(func(d):return credit(d.picked)),GREEN],
		["Partners & purchases",plan.map(func(d):return credit(d.added+d.received)),GREEN],
		["Local sales & use",plan.map(func(d):return debit(d.used)),RED],
		["Spoil entirely",plan.map(func(d):return debit(d.rotted)),RED],
		["Available",plan.map(func(d):return d.sent+d.close),GREEN],
		["Ready for export",plan.map(func(d):return d.sent+maxi(0,d.close-sim.e.reserve)),GREEN],
		["Moved to dock",plan.map(func(d):return d.get("hauled",0)),Paper.INK],
		["Shipped (short)",plan.map(func(d):return ship_count(-d.sent,d.get("short",0))),Paper.INK],
		["Exportable left",plan.map(func(d):return maxi(0,d.close-sim.e.reserve)),GREEN],
		["Closing stock",plan.map(func(d):return d.close),GREEN],
		["Paid after shares",plan.map(func(d):return "$%d"%d.paid),GREEN]]
	# With no reserve, available stock is exactly the amount ready for export.
	if not sim.e.reserve:rows=rows.filter(func(row):return row[0] not in ["Available","Closing stock"])
	book.expected_crates(floori(sim.g.now()/24.)+1,stock,note,life,rows)

func manifest(sim,ui):
	var e=sim.e
	var ships=e.fleet.filter(func(boat):return boat.load>0)
	ships.sort_custom(func(a,b):return a.at<b.at)
	var hold=0
	for b in e.fleet:hold+=sim.HULLS[b.kind][2]
	ui.heading("Arrivals   /   %d at sea   •   Fleet holds %d crates"%[ships.size(),hold])
	ui.body.get_child(-1).set_meta("anchor","Arrivals")
	if e.signed:
		var p=sim.next_payment()
		if p:
			line(ui,["Next payment • "+p.port,"%d crates"%p.crates,"$%d net in %s"%[p.net,eta(p.hours)]],[1.7,1.,1.4],"add")
		else:line(ui,["No payment forecast before the deadline. Check the crop, dock route and ships."],[],"warn")
		for boat in ships:
			var arrival=ceilf((boat.at-sim.g.now())*4.)*.25
			line(ui,[sim.HULLS[boat.kind][0]+" → "+boat.city,"%d aboard"%boat.load,"In "+eta(arrival)],[2,1,1.2],"sub")
		if not ships:ui.text("The whole order must be loaded before departure. Eligible ships can sail together.")
	elif not e.get("first_receipt",{}):
		line(ui,["Choose a contract. Payment comes on return."],[],"sub")
	var first=e.get("first_receipt",{})
	if first:
		line(ui,["First receipt • %s • %d crates • $%d net"%[first.port,first.crates,first.net]],[],"sub")

func ship_block(sim,kind):
	var spec=sim.HULLS[kind]
	if sim.e.fleet.size()>=6:return "Fleet full"
	var needs=[]
	if sim.g.s.level<spec[5]:needs.append("Level %d"%spec[5])
	if spec[5]>=5 and not sim.road.fleet_access:needs.append("shipyard")
	if not needs and sim.g.s.cash<sim.equipment_cost(spec[1]):needs.append("Short $%d"%(sim.equipment_cost(spec[1])-sim.g.s.cash))
	return " + ".join(needs)

func fleet(sim,ui):
	var g=sim.g
	var e=sim.e
	var panel=ui.sidebar
	var full=g.page=="Fleet"
	var current=0.
	for boat in e.fleet:current+=havana(sim,boat.kind)
	panel.render({"band":("Boats" if full else "Fleet")+"   /   %d of 6   •   %d order slots   •   $%d/day ships & vehicles"%[e.fleet.size(),sim.slots(),sim.bill()]})
	ui.body.get_child(-1).set_meta("anchor","Fleet")
	panel.label(ui.body,"Up to %d crates/day to Havana with a full hold. Each ship adds two order slots. Other ports take longer."%floori(current),13)
	for kind in sim.HULLS:
		var spec=sim.HULLS[kind]
		var count=e.fleet.filter(func(b):return b.kind==kind).size()
		var rate=havana(sim,kind)
		var need=ship_block(sim,kind)
		var listing=panel.hull_listing(kind)
		ui.body.add_child(listing[0])
		var info=listing[1]
		info.add_theme_constant_override("separation",1)
		panel.label(info,spec[0]+"   × %d"%count,14,GREEN)
		var ports=sim.PORTS.filter(func(p):return p[2]==sim.HULLS.keys().find(kind)).map(func(p):return p[0])
		panel.label(info,("" if kind=="schooner" else "Adds ")+" & ".join(ports)+"   •   %d crates   •   $%d/day"%[spec[2],spec[4]],13)
		var rates_row=HFlowContainer.new()
		info.add_child(rates_row)
		panel.label(rates_row,"Havana in "+eta(ceilf(sim.PORTS[0][1]*spec[3]*4.)*.25),12,Paper.INK,false)
		panel.label(rates_row,"  •   +%d/day   •   +%d/week   •   %d/day total"%[floori(rate),floori(rate*7),floori(current+rate)],12,GREEN,false)
		var seen=["Havana"]
		for order in e.signed:
			if order.city in seen or not sim.suitable({"kind":kind},order):continue
			seen.append(order.city)
			panel.label(info,order.city+" in "+eta(ceilf(order.hours*spec[3]*4.)*.25),12)
		var actions=HFlowContainer.new()
		info.add_child(actions)
		var title=("Buy another" if count else "Buy") if full else "Buy "+spec[0]
		title+=" $%d"%sim.equipment_cost(spec[1])
		var callback=sim.buy_ship.bind(kind)
		if not full:callback=purchase.bind(ui,callback)
		panel.button(actions,title,ui.invoke.bind(callback),false,need!="",need,["boat",kind])
		if need:panel.label(actions,need,13,RED,false)
	if not full:return
	panel.render({"band":"Improvements"})
	for kind in ["small_warehouse","cold"]:
		var item=g.build.C.ITEMS[kind]
		panel.label(ui.body,item.title+"   •   "+g.build.price(item,1),14,GREEN)
		var improve="Adds %d spaces for fruit waiting to sail."%sim.STORE_CAPACITY[kind]
		if kind=="cold":improve+="   •   Freshness "+eta(sim.shelf_life())+" → "+eta(sim.shelf_life(true))
		panel.label(ui.body,improve,13)
		var choices=HBoxContainer.new()
		ui.body.add_child(choices)
		panel.button(choices,"Place "+item.title.to_lower() if g.s.level>=item.level else "Level %d required"%item.level,g.build.choose_overhead.bind(kind),false,g.s.level<item.level or not g.build.can_afford(item,1))
	panel.render({"band":"Sea chart   /   Fastest owned ship to each port"})
	var chart=preload("res://scripts/ui/sea_chart.gd").new()
	chart.trade=preload("res://scripts/hq/estate_sea_lanes.gd").new(sim)
	chart.custom_minimum_size.y=285
	ui.body.add_child(chart)

func fleet_metrics(sim,kind=""):
	var bill=sim.bill()+(sim.HULLS[kind][4] if kind else 0)
	var days=sim.project(5,kind)
	var today=sim.e.today
	var profit=sim.g.s.revenue-sim.g.s.expenses-today.paid-today.get("shops",0)+today.get("fees",0)
	var shortfall=0
	for order in sim.e.signed:shortfall+=order.n-order.delivered
	for d in days:
		profit+=d.paid+d.get("shops",0)-d.get("fees",0)
	profit-=4*(bill+sim.g.wages())
	var next=0
	var departure=INF
	for trip in sim.itinerary(false,kind):
		shortfall-=trip.crates
		if trip.departure<=sim.g.now() or trip.departure>departure:continue
		if trip.departure<departure:next=0
		departure=trip.departure
		next+=trip.crates
	return [next,shortfall,profit/5.]

func comparison(sim,request):
	var kind=request[1]
	var spec=sim.HULLS[kind]
	var cost=sim.equipment_cost(spec[1])
	var capacity=0
	var upkeep=0
	for b in sim.e.fleet:
		capacity+=sim.HULLS[b.kind][2]
		upkeep+=sim.HULLS[b.kind][4]
	var before=fleet_metrics(sim)
	var after=fleet_metrics(sim,kind)
	return {"title":"Add "+spec[0],"cost":cost,"rows":[["Cash",sim.g.s.cash,sim.g.s.cash-cost],
		["Order slots",sim.slots(),sim.slots()+2],["Fleet capacity",capacity,capacity+spec[2]],
		["Fleet / day",upkeep,upkeep+spec[4]],["Next shipment",before[0],after[0]],
		["Contract shortage",before[1],after[1]],["Est. profit / day",before[2],after[2]]],
		"note":"Next shipment and shortages are in crates. Shortage covers all signed orders. Profit averages five days.",
		"footnote":"Includes scheduled deliveries, wages and upkeep. Excludes the new ship’s purchase price and unsigned offers."}

func havana(sim,kind):
	var spec=sim.HULLS[kind]
	var hold=spec[2]
	return 24.*hold/(ceilf(sim.PORTS[0][1]*spec[3]*4.)*.25)

# Freight is booked at the arrival tick. Report a completed load and the
# route's current eligible stock separately, never a speculative delivery.
func route_state(sim,index):
	var rig=sim.g.s.vehicles[index]
	var info=sim.route_data[index]
	if sim.e.get("arrears",0):return ["Paused • unpaid upkeep","—"]
	if info.driver<0:
		if sim.driver_ids().size()>=sim.g.workers("farmer").size():return ["Blocked • no driver","—"]
		return ["Blocked • no route","—"]
	var arrival=eta(ceilf((1.-rig.travel)*info.hours*4.)*.25)
	var home=rig.partner<0
	var status="To dock" if home else "To warehouse"
	if rig.travel<.5:status="Returning to store" if home else "To village"
	if home:
		if not sim.needs_cart(sim.e):
			if rig.travel<.5:return ["Returning to store",eta((.5-rig.travel)*info.hours)]
			return ["Order staged at dock" if sim.e.signed.any(func(o):return o.sent<o.n) else "No orders to load","—"]
		if not sim.load_cart(sim.e.duplicate(true),1):
			if sim.stored(sim.e)<=sim.e.reserve and sim.e.reserve:status="Stock reserved"
			else:status="Waiting for fruit"
	elif not sim.stockroom():status="Warehouse full"
	elif not sim.g.s.villages[rig.partner].stock:status="Waiting for pickup stock"
	return [status,arrival]

# This sheet keeps the same dates and type hierarchy as the cash ledger.
# Hauling changes location, not ownership. Deduct crates only at dispatch.
func available_contracts(sim,ui):
	var e=sim.e
	var g=sim.g
	var slots=sim.slots()-e.signed.size()
	ui.heading("Contracts   /   %d signed   •   %d open slot%s"%[e.signed.size(),maxi(0,slots),"" if slots==1 else "s"])
	if e.signed:
		var widths=[1.5,.7,.7,.8,1.]
		line(ui,["Signed order","To load","At sea","Paid for","Due in"],widths,"head")
		for o in e.signed:
			line(ui,[o.city+" • "+o.fruit,o.n-o.sent,o.sent-o.delivered,o.delivered,eta(o.due-g.now())],widths)
	if slots<=0 or not sim.road.docks or e.get("arrears",0) or not e.offers:
		var reason="New offers arrive at 06:00."
		if slots<=0:reason="All slots filled. Each new ship adds two slots."
		elif not sim.road.docks:reason="Repair or build the dock to take orders."
		elif e.get("arrears",0):reason="Clear unpaid upkeep to take orders."
		line(ui,[reason],[],"sub")
		return
	cache_quotes(sim,false)
	var widths=[1.5,.95,1.,1.,1.]
	line(ui,["New order","On time","Due in","Each","Net"],widths,"head")
	var spacer=Control.new()
	spacer.custom_minimum_size.x=48
	ui.body.get_child(-1).add_child(spacer)
	var ready=[]
	for o in e.offers:
		var eligible=e.fleet.any(func(b):return sim.suitable(b,o))
		if eligible and not schedule.has(o.id):schedule[o.id]=sim.quote(o,false)
		var fit=eligible and schedule[o.id].landed==o.n and not schedule[o.id].other_short
		var status="%d / %d"%[schedule[o.id].landed,o.n] if eligible else "Needs "+sim.HULLS[sim.HULLS.keys()[o.tier]][0].to_lower()
		line(ui,[o.city+" • "+o.fruit,status,eta(o.window),"$%.2f"%sim.price(o),"$%d"%schedule[o.id].net if fit else "—"],widths,"add" if fit else "warn")
		if not fit:ui.body.get_child(-1).add_child(spacer.duplicate())
		if fit:
			ready.append(o)
			ui.sidebar.button(ui.body.get_child(-1),"Sign",ui.invoke.bind(purchase.bind(ui,sim.propose.bind(o))),false,g.s.get("trade_intro","")=="shipping").custom_minimum_size.x=48
		elif eligible and schedule[o.id].other_short:
			line(ui,["Signed orders would be %d crates short."%schedule[o.id].other_short],[],"warn")
	if not ready:
		line(ui,["No additional order fits right now. Check the limits above."],[],"warn")
		return
func purchase(ui,callback):
	callback.call()
	ui.sidebar.pending_y=0

func freight(sim,ui):
	var g=sim.g
	var vehicles=g.s.vehicles
	var haul=sim.insights.haul
	ui.heading("Supply chain efficiency   /   %d hauled today   •   %d crates/day"%[sim.e.today.get("hauled",0),floori(haul)])
	var coverage=mini(100,floori(100.*haul/sim.insights.rate)) if sim.insights.rate>0 else 0
	line(ui,["Daily harvest carts can carry","%d%%"%coverage if sim.insights.rate>0 else "No harvest"],[2,1],"add" if coverage==100 else "sub")
	var home=0
	var drivers=0
	for i in vehicles.size():
		if vehicles[i].partner>=0:continue
		home+=1
		if sim.route_data[i].driver>=0:drivers+=1
	line(ui,["Dock vehicles  %d"%home,"Dock drivers  %d / %d"%[drivers,g.workers("farmer").size()],"Capacity %d / week"%floori(haul*7)],[1.,1.25,1.25],"head")
	var road="Stone paving" if sim.e.get("stone",false) else ("Graded dirt" if sim.e.get("grading",false) else "Standard roads")
	var length=0.
	var path=sim.road.chain[1]
	for j in range(1,path.size()):length+=path[j-1].distance_to(path[j])
	var distance="%d m each way"%roundi(length) if path else "No road route"
	line(ui,[road+"   •   "+distance,"Wheel bearings fitted" if sim.e.get("axles",false) else "Standard wheels"],[1.65,1.],"sub")
	if g.s.get("trade_intro","")=="cart" and not g.power("farmer"):
		action(ui,"Assign a farmer to drive the cart",g.show_page.bind("Hiring"))
	if not vehicles and g.s.get("trade_intro","")!="cart":line(ui,["No vehicles yet. A farmer drives each purchase automatically."],[],"sub")
	for i in vehicles.size():
		var rig=vehicles[i]
		var spec=sim.Routes.RIGS[rig.kind]
		var info=sim.route_data[i]
		var dest="Home dock" if rig.partner<0 else g.s.villages[int(rig.partner)].name
		line(ui,[spec[0]+"   →   "+dest,"$%d/day"%spec[4]],[3,1],"head")
		var driver="No driver"
		if info.driver>=0:
			var worker=g.workers("farmer")[info.driver]
			driver="%s  •  Level %d"%[worker.get("name","Farmer"),worker.skills.get("farmer",worker.level)]
		var moved="No trips today"
		if rig.get("spaces_today",0)>0:
			moved="Today • %d / %d spaces used"%[rig.moved_today,rig.spaces_today]
		line(ui,[driver,moved],[1.,1.3],"sub" if info.driver>=0 else "warn")
		var state=route_state(sim,i)
		var last="%d / %d"%[rig.last_load,spec[2]] if rig.has("last_load") else "—"
		line(ui,["Route status","Last load","Next delivery stop"],[1.5,.8,1.25],"sub")
		line(ui,[state[0],last,state[1]],[1.5,.8,1.25],"warn" if state[1]=="—" else "add")
		vehicle_row(ui,rig.kind,spec,info)
		if info.driver>=0 and sim.visuals.path_for(sim,rig).size()>1:
			action(ui,"Stop following" if sim.visuals.tracking==i else "Follow route   •   "+dest,sim.visuals.follow.bind(sim,i))
		var partners=[]
		for j in g.s.villages.size():
			if g.s.villages[j].partner:partners.append(j)
		if partners:
			if rig.partner>=0:action(ui,"Return to the home dock",sim.route.bind(i,-1))
			for j in partners:
				if j==rig.partner:continue
				var v=g.s.villages[j]
				var spur=rig.kind=="train" and not v.get("spur",false)
				action(ui,"Collect from %s   •   %d crates ready"%[v.name,v.stock]+("   /   $1200 rail spur" if spur else ""),sim.route.bind(i,j),spur and g.s.cash<1200)
	if home and haul>=sim.insights.rate and sim.insights.rate>0:
		line(ui,["Home carts can carry the whole daily harvest at current rates."],[],"add")
	ui.heading("Buy transport   /   full loads with one farmer per vehicle")
	ui.body.get_child(-1).set_meta("anchor","Vehicles")
	for kind in sim.Routes.RIGS:
		var spec=sim.Routes.RIGS[kind]
		var info=sim.new_route(kind,true)
		var staffed=sim.driver_ids().size()<g.workers("farmer").size()
		var ready=not g.sites(spec[5]).is_empty()
		line(ui,[spec[0],spec[5].capitalize(),"$%d/day"%spec[4]],[1.45,1,1],"head")
		vehicle_row(ui,kind,spec,info)
		if not staffed:line(ui,["No free farmer. Rates assume a new level 2 driver."],[],"warn")
		var need="" if ready else "Build "+spec[5]
		if kind=="train" and is_inf(info.hours):need="Connect warehouse and dock by rail"
		var lesson=sim.rig_lesson_requirement(kind)
		if lesson:need=lesson
		elif not need and sim.equipment_cost(spec[1])>g.s.cash:need="Short $%d"%(sim.equipment_cost(spec[1])-g.s.cash)
		action(ui,"Buy "+spec[0]+"   •   $%d"%sim.equipment_cost(spec[1])+("   /   "+need if need else ""),purchase.bind(ui,sim.buy_rig.bind(kind)),need!="" or sim.equipment_cost(spec[1])>g.s.cash)
	ui.heading("Improvements   /   builder projects")
	for id in sim.UPGRADES:
		var spec=sim.UPGRADES[id]
		var bill=sim.upgrade_cost(id)
		var left=g.build.upgrade_eta(id)
		var done=sim.e.get(id,false)
		var eta=left if left>=0. else g.build.upgrade_eta("",spec[5])
		var cost="$%d"%bill.cash
		for k in ["wood","stone","metal"]:
			if bill[k]:cost+=" + %d %s"%[bill[k],k]
		var time="Needs builder" if is_inf(eta) else Paper.span(eta*60)
		line(ui,[spec[0],cost,"Complete" if done else time],[1.2,1.3,1.],"head")
		line(ui,[spec[6]],[],"add" if done else "sub")
		if done:continue
		var need=""
		if left>=0.:need="In queue"
		elif id=="stone" and not sim.e.get("grading",false):need="Grade dirt first"
		elif not g.build.can_afford(bill,1):need="More supplies needed"
		action(ui,spec[0]+("   /   "+need if need else "   •   Start construction"),sim.upgrade.bind(id),need!="")

func vehicle_row(ui,kind,spec,info):
	if is_inf(info.hours):
		line(ui,["%d crates per trip"%spec[2],"No rail route" if kind=="train" else "Check driver & route"],[],"warn",kind)
	else:
		line(ui,["Holds %d"%spec[2],"%.2f h / trip"%info.hours,"%d / day"%floori(info.capacity),"%d / week"%floori(info.capacity*7)],[1.,1.2,1.,1.1],"",kind)
