extends RefCounted
## One continuous sheet per operation. The signed ledger uses exactly the
## same day boundaries, withdrawals and cached set of orders as the P&L.
const Paper=preload("res://scripts/ui/paper.gd")
const Bids=preload("res://scripts/hq/bid_book.gd")
var all_wins=false
var show_all=false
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
	var bg={"head":AMBER,"add":PLUS,"less":MINUS,"sum":GREEN,"sub":SHADE,"warn":MINUS,"caution":Color("fff0b5")}.get(style,PARCHMENT)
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
		if style=="caution":ink=Color("835300")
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

# A quarter-hour matters when the ship reaches the deadline. Paper.span
# normally rounds longer durations down to whole hours.
func eta(hours):
	return "%.2f wk"%(hours/24.)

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
	for title in ["","Capacity • crates","Week","4 weeks","Improve"]:
		var h=ui.sidebar.label(grid,title,13,GREEN,false)
		if title in ["Week","4 weeks"]:h.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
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
		var values=[str(floori(row[1])),str(floori(row[1]*4))] if row[1]!=null else ["—","—"]
		if kind=="small_warehouse":values=[str(sim.stock(sim.e))+" stored",str(storage)+" max"]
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
	if ui.g.page=="Shipping":
		if kind=="Shipping":
			find_buyers(ui.g)
			return
		ui.g.show_page("Production")
		if ui.g.page!="Production":return
	expanded="" if toggle and expanded==kind else kind
	if expanded!="Logistics":ui.g.economy.visuals.stop_tracking(ui.g)
	ui.sidebar.jump_to_section("op_"+kind)

func operations_board(ui):
	var board=load("res://scripts/hq/construction_board.gd").new()
	board.g=ui.g
	board.ui=ui
	ui.body.add_child(board)
	return board

func improvement(sim,ui,kind):
	var g=sim.g
	match kind:
		"Logistics":freight(sim,ui)
		"Fleet":fleet(sim,ui)
		"Shipping":
			available_contracts(sim,ui)
			action(ui,"Review shipping offers",find_buyers.bind(g))
		"Hiring":
			var crew=g.workers("farmer")
			var board=operations_board(ui)
			var tile=board.offer(board.row_of_cards(),board.SupplyIcon.new("Hiring"),"Open Hiring",g.show_page.bind("Hiring"),false,"Assign a farmer",false,280)
			board.caption(tile,"%d farmers   •   $%d/week"%[crew.size(),g.Payroll.total(crew)],GREEN)
			board.caption(tile,"%d base   •   %d/week after travel"%[sim.insights.base,floori(sim.insights.farm)],Paper.INK)
			ui.text("Each farmer picks 65 crates a week plus 15 per level before travel. Farmers also drive your vehicles.")
		_:
			if kind=="small_warehouse":warehouse(sim,ui)
			operations_board(ui).operations(["small_warehouse","warehouse","depot"] if kind=="small_warehouse" else [kind])

func warehouse(sim,ui):
	ui.heading("Warehouse   /   %d of %d spaces in use"%[sim.stock(sim.e),sim.road.storage])
	line(ui,["Variety","Trees","Total","Reserved*"],[2,1,1,1],"head")
	var fruit_types=sim.road.crop.keys()
	for lot in sim.e.lots:
		if not lot.fruit in fruit_types:fruit_types.append(lot.fruit)
	for f in fruit_types:
		line(ui,[f,sim.road.crop.get(f,0),sim.stock(sim.e,f),sim.staged(sim.e,f)],[2,1,1,1])
	ui.text("*Loading reserves space until departure. Oldest fruit ships first. Shelf life is %s."%eta(sim.shelf_life()))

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
	line(ui,["Shipping staff   •   7-week average","At offer   +%.1f%%"%bonus,"Now   +%.1f%%"%sim.g.town.sales_bonus()],[1.75,1.,1.],"sub")

# The calendar uses the same clock as live dispatch and payment.
func calendar_date(clock):
	return "Week %d"%(floori(clock/24.)+1)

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
func order_data(sim,o,active,receipts,allow_cart=true):
	var e=sim.e
	var now=sim.g.now()
	var auction=o.has("bid_cents")
	var due=o.due if active else (sim.award_time() if auction else now)+o.window
	var price=o.price if active else sim.price(o)
	if auction:price=o.bid_cents/100. if o.bid_cents else o.base
	var listed=o.get("listed",roundi(o.n/(1.+.01*o.get("sales_bonus",0.))))
	var first=INF
	var last=0.
	var covered=o.delivered
	var gross=roundi(price*o.n)
	var net=gross-roundi(gross*sim.shares()*.01)
	var start=floori(now/24.)
	if active and o.sent>=o.n:
		for boat in e.fleet:
			if boat.load and boat.get("order",-1)==o.id:start=mini(start,floori(boat.start/24.))
	var size=maxi(6,floori(due/24.)-start+1)
	var loads=[]
	var paid=[]
	loads.resize(size)
	paid.resize(size)
	loads.fill(0)
	paid.fill(0)
	var eligible=e.fleet.filter(func(b):return sim.suitable(b,o))
	var ships=sim.convoy(e.fleet,o)
	var fastest=sim.duration(e.fleet,ships,o)
	var cutoff=due-fastest
	var cart=false
	var conflict=0
	var delay=""
	if not active:
		if not schedule.has(o.id):schedule[o.id]=sim.quote(o,allow_cart and sim.tutorial_cart())
		var q=schedule[o.id]
		receipts=q.voyages
		cart=q.cart
		conflict=q.other_short
		delay=q.delay
	for trip in receipts:
		if trip.order!=o.id:continue
		covered+=trip.crates
		last=maxf(last,trip.at)
		paid[floori(trip.at/24.)-start]+=trip.net
		if trip.departure>now:first=minf(first,trip.departure)
		if floori(trip.departure/24.)>=start:
			loads[floori(trip.departure/24.)-start]+=trip.crates
	var gap=maxi(0,o.n-covered)
	var shortfalls={}
	if gap:
		# Even a blocked offer needs a visible target week. When the
		# fleet is too small use the minimum required class for the route.
		var target=sim.last_sailing(o,due,fastest)
		var k=clampi(floori(target/24.)-start,0,size-1)
		shortfalls[k]=[loads[k]+gap,loads[k]]
	var reason=""
	if o.sent==o.n:reason=""
	elif not eligible:reason="Needs a %s or better."%sim.HULLS[sim.HULLS.keys()[int(o.tier)]][0].to_lower()
	elif o.sent<o.n and not is_finite(fastest):
		var capacity=0
		for b in eligible:capacity+=sim.HULLS[b.kind][2]
		reason="Need %d more spaces for one full sailing. Eligible fleet holds %d."%[o.n-o.sent-capacity,capacity]
	elif not active and not auction and sim.outstanding(e).size()>=sim.slots():reason="All planning slots are full. Departures free slots."
	elif not sim.road.docks:reason="Build or repair a dock."
	elif e.get("arrears",0)>0:reason="Pay fleet upkeep before dispatch."
	var good=not reason and not gap and not conflict and not delay
	var caution=gap>0 and not reason and not conflict and not delay and floori(cutoff/24.)>start
	var status=reason
	var spare=-1
	if not reason:
		if gap:
			if not schedule.has(o.id):schedule[o.id]=sim.quote(o)
			status=constraint(sim,o,schedule[o.id].probe,cutoff)
			if is_finite(first):status+="   •   Ships "+calendar_date(first)
		elif is_finite(first):status="Ships "+calendar_date(first)
		else:
			status="Already at sea"
			if receipts:
				for trip in receipts:
					if trip.order==o.id:
						status="Sailed "+calendar_date(trip.departure)
						break
		if last:status+="   •   Return & payment "+calendar_date(last)
		if conflict:status+="   •   Signed orders would be %d crates short"%conflict
	if delay:
		status+="   •   "+delay
		if is_finite(first) and not cart:
			var weeks=1+floori(first/24.)-start
			var key="baseline/%d"%weeks
			if not schedule.has(key):schedule[key]=sim.project(weeks).back().close
			if schedule[key]<o.n:
				spare=schedule[key]
				status+=" Only %d crates left after booked departures in %s."%[spare,calendar_date(first)]
	if caution:status="Plan ahead   •   "+status
	if cart:status+="   •   Assumes a $%d cart"%sim.equipment_cost(sim.Routes.RIGS.small[1])
	var sign={}
	if not active:
		sign={"text":"Sign" if good or reason else "Sign at risk","do":sim.propose.bind(o),
			"off":reason!="" or sim.g.s.get("trade_intro","")=="shipping","tip":reason}
	var caption="%s   •   %s or better   •   Sales team +%.1f%%"%[o.fruit,sim.HULLS[sim.HULLS.keys()[int(o.tier)]][0],o.get("sales_bonus",0.)]
	var specialist_price=o.get("specialist_price",false) if active else sim.Perks.has(sim.g.s,"salesperson")
	if specialist_price:caption+="   •   Specialist +5% price"
	if auction or o.get("competitive",false):
		caption="%s   •   %s or better   •   Passed by %s"%[o.fruit,sim.HULLS[sim.HULLS.keys()[int(o.tier)]][0],sim.g.s.rivals[o.source-1].name]
	if active:caption+="   •   %d at sea"%(o.sent-o.delivered)
	elif auction:
		caption+="   •   Sealed until week end"
		sign={"text":"Edit bid" if o.bid_cents else "Bid","do":Bids.editor.bind(sim,o),"on":o.bid_cents>0}
	else:caption+="   •   Sign this week"
	if not active and ships:caption+="   •   %d ship%s"%[ships.size(),"s" if ships.size()!=1 else ""]
	var fee=ceili(.1*gap*price)
	var sub="Payment deadline "+calendar_date(due)
	if spare>=0:sub+="   •   %d / %d left for this order   •   Need %d more"%[spare,o.n,o.n-spare]
	elif conflict or delay:sub+="   •   Competes with signed orders"
	else:sub+="   •   %d / %d covered"%[covered,o.n]
	if gap:
		sub+="   •   Late fee $%d"%fee
		if is_finite(cutoff):sub+="   •   Last safe sailing "+calendar_date(cutoff)
	var summary=[["Listed crates",listed],["Final crates",o.n],["Listed price","$%.2f"%o.base],["Final price","$%.2f"%price]]
	if auction or o.get("competitive",false):
		summary=[["Crates",o.n],["Max price","$%.2f"%o.base],["Your bid","$%.2f"%price if active or o.bid_cents else "—"]]
		if auction and not o.bid_cents:sub+="   •   Net shown at maximum price"
	summary.append(["Net revenue","$%d"%net])
	summary.append(["Sailing",calendar_date(first) if is_finite(first) else ("At sea" if o.sent>=o.n else "At risk")])
	return {"title":"Platanera → %s   /   %s"%[o.city,buyer_name(o)],
		"contract":o,"active":active,"button":sign,"caption":caption,"status":status,"good":good,"caution":caution,"delay":delay,
		"summary":summary,
		"tips":{"Sailing":"Forecast departure with current stock, ships and carts. Payment is made on return.",
			"Listed crates":"Original request before negotiations.","Listed price":"Original price per crate.",
			"Final crates":"Agreed volume after bonuses and buyer limits.","Final price":"Agreed price per crate after bonuses.",
			"Net revenue":"Full payment after shares if delivered. Penalties and operating costs are separate."},
		"always_show":true,"calendar_visible":true,"pay_label":"Net payment",
		"sub":sub,"today":start+1,"ship":loads,"pay":paid,"short":shortfalls,
		"gap":gap,"spare":spare,"cart":cart,"conflict":conflict,"cutoff":cutoff}

func constraint(sim,o,trace,cutoff):
	var want=o.n-o.sent
	var haul=floori(sim.insights.haul)
	if sim.road.storage<want:
		return "Warehouse holds %d / %d. Add %d spaces before sailing."%[sim.road.storage,want,want-sim.road.storage]
	if not haul:
		return "No staffed cart to port. Assign a farmer and vehicle."
	if cutoff<=sim.g.now():return "No time left to load and return by the deadline."
	if not trace and sim.outstanding(sim.e).size()>=sim.slots():return "No planning slot or eligible ship available in time."
	if trace.get("space",0)<want:return "Only %d / %d ship spaces in port before the last sailing."%[trace.get("space",0),want]
	if trace.supply<want:
		return "Only %d / %d %s crates available by sailing. Need %d more."%[trace.supply,want,o.fruit,want-trace.supply]
	if trace.loaded<want:
		return "Carts move %d/week. Only %d / %d loaded in time. Short %d. Add transport or a driver."%[haul,trace.loaded,want,want-trace.loaded]
	return "No full sailing available before the deadline."

func order_options(sim,journal,column,item):
	var g=sim.g
	var o=item.contract
	journal.label(column,"What could change this forecast?",14,GREEN)
	var notes=[]
	var buy_crates=0
	var budget=g.s.cash-(sim.equipment_cost(sim.Routes.RIGS.small[1]) if item.cart else 0)
	if item.spare>=0:notes.append("Find at least %d more crates before this sailing or pass on this offer."%(o.n-item.spare))
	elif item.delay:notes.append("Keep this ship available for its booked sailing or add capacity before signing.")
	if item.conflict:notes.append("This order competes for cargo or ship time with existing buyers. Review signed orders for overlapping sailings.")
	if item.cart:notes.append("This quote already includes your first cart. Keep a farmer available to drive it.")
	elif not sim.insights.haul:notes.append("No crates are moving to the dock. Check the vehicle, driver and road in Operations → Vehicles.")
	if item.gap and o.n>sim.road.storage:notes.append("Expand storage to hold the full order. Loading does not free space until departure.")
	if item.gap and sim.insights.haul and o.n>sim.insights.haul:
		notes.append("Hauling the full order takes about %.1f weeks at %d crates/week. Carts can load only while eligible ships are in port."%[o.n/sim.insights.haul,floori(sim.insights.haul)])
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
	if item.gap or item.conflict or item.delay:
		for kind in sim.HULLS:
			if ship_block(sim,kind) or sim.equipment_cost(sim.HULLS[kind][1])>budget or not sim.suitable({"kind":kind},o):continue
			var key="ship/%d/%s"%[o.id,kind]
			if not schedule.has(key):schedule[key]=sim.quote(o,item.cart,kind)
			var next=schedule[key]
			if next.landed>o.n-item.gap or next.other_short<item.conflict or (item.delay and not next.delay and not next.other_short and next.landed==o.n):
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
	var bids=sim.Market.entries(e)
	if not bids:all_wins=false
	var competing=e.auctions.filter(func(o):return o.source!=0)
	var history=sim.g.s.get("bid_history",[])
	cache_quotes(sim,sim.g.s.vehicles.is_empty())
	if competing or history:
		ui.buttons([["Exclusive (%d)"%e.offers.size(),panel.jump_to_section.bind("Offers")],
			["Competitive (%d)"%competing.size(),panel.jump_to_section.bind("Bids")],
			["Bid history",Bids.history.bind(sim.g),not history]])
	if bids:
		ui.buttons([["Signed only",forecast_mode.bind(false),false,"",not all_wins],
			["If this bid wins" if bids.size()==1 else "If all %d bids win"%bids.size(),forecast_mode.bind(true),false,"",all_wins]])
		if not schedule.has("outlook"):schedule.outlook=sim.bid_outlook(bids)
		var outlook=schedule.outlook
		if outlook.short:panel.label(ui.body,"All wins would leave %d crates short on %s."%[outlook.short,outlook.late],14,RED)
		if outlook.over:panel.label(ui.body,"%d wins would wait for planning slots. Deadlines still apply."%outlook.over,13,RED)
		if all_wins:panel.label(ui.body,"Crate forecast includes all bids. Each offer below is tested separately against signed orders.",13,GREEN)
	port_capacity(sim,ui)
	expected_crates(sim,ui)
	var tip=sim.second_ship_tip()
	if tip and (e.signed or e.get("first_receipt",{})):
		panel.label(ui.body,tip,12,GREEN)
		action(ui,"Compare a second ship",sim.g.show_page.bind("Fleet"))
	if e.get("arrears",0)>0:panel.render({"band":"Shipping paused   •   $%d overdue. Upkeep is paid automatically when funds are available."%e.arrears,"alert":true})
	var planned=sim.planned(e)
	var waiting=sim.outstanding(e).slice(planned.size())
	var sailing=e.signed.filter(func(o):return o.sent>=o.n)
	var trips=sim.itinerary()
	panel.render({"band":"Planned shipments   /   %d of %d slots"%[planned.size(),sim.slots()]})
	for order in planned:panel.days_table(order_data(sim,order,true,trips))
	if not planned:panel.label(ui.body,"Ships leave with the entire order. Each departure frees one planning slot.")
	if waiting:
		panel.render({"band":"Waiting for a slot   /   %d binding orders"%waiting.size(),"alert":true})
		panel.label(ui.body,"These enter the plan in order of signing. Their deadlines and penalties still apply.",13,RED)
		for order in waiting:panel.days_table(order_data(sim,order,true,trips))
	if sailing:
		panel.render({"band":"At sea   /   %d awaiting payment"%sailing.size()})
		for order in sailing:panel.days_table(order_data(sim,order,true,trips))
	panel.render({"band":"Exclusive contracts   /   %d available"%e.offers.size()})
	ui.body.get_child(-1).set_meta("anchor","Offers")
	panel.label(ui.body,"Sign this week to keep a buyer. If you pass, only the other three companies can bid next week.",13)
	panel.label(ui.body,"Green fits. Yellow needs improvements. Red means a conflict or an urgent shortage.",13)
	if not e.offers:panel.label(ui.body,"No exclusive offers left this week.")
	for o in e.offers:
		var item=order_data(sim,o,false,[])
		item.always_show=sim.g.s.get("trade_intro","")!=""
		panel.days_table(item)
		if o==e.offers.front():ui.body.get_child(-1).set_meta("anchor","ContractDetails")
	if e.offers:offer_staffing(sim,ui)
	panel.render({"band":"Competitive contracts   /   %d open   •   %d bid%s placed"%[competing.size(),bids.size(),"s" if bids.size()!=1 else ""]})
	ui.body.get_child(-1).set_meta("anchor","Bids")
	panel.label(ui.body,"Bid on buyers rivals passed up. Lowest price wins. Only winning prices go public at week end. Every win is binding. Orders with no bids expire.",13)
	if not competing:panel.label(ui.body,"No buyers from rivals yet. Check again next week.",13)
	var limit=maxi(0,8-e.offers.size())
	competing.sort_custom(func(a,b):return priority(sim,a)>priority(sim,b))
	for o in (competing if show_all else competing.slice(0,limit)):
		var item=order_data(sim,o,false,[],false)
		item.always_show=false
		panel.days_table(item)
	if competing.size()>limit:ui.action("Show fewer offers" if show_all else "Show all %d competitive contracts"%competing.size(),toggle_more)
	if history:ui.action("Bid history   •   Winners and your bids",Bids.history.bind(sim.g))
	if e.signed or e.get("first_receipt",{}):manifest(sim,ui)

func priority(sim,o):
	return int(o.bid_cents>0)*1000000+int(not sim.convoy(sim.e.fleet,o).is_empty())*100000+o.base*o.n

func forecast_mode(on):
	all_wins=on

func toggle_more():
	show_all=not show_all

func port_capacity(sim,ui):
	var e=sim.e
	var r=sim.insights
	var holds=0
	var in_port=0
	for boat in e.fleet:
		holds+=sim.HULLS[boat.kind][2]
		if boat.load==0 and boat.at<=sim.g.now():in_port+=1
	ui.sidebar.render({"band":"Port and production capacity"})
	capacity(sim,ui)
	line(ui,["Storage %d / %d"%[sim.stock(e),sim.road.storage],"Ships in port %d / %d"%[in_port,e.fleet.size()],"Port %d / %d spaces"%[sim.dock_capacity(e,sim.g.now()),holds]],[1.,1.15,1.2],"sub")
	if not sim.road.docks:line(ui,["Repair the dock to resume shipping."],[],"warn")
	elif not r.haul:line(ui,["Haul 0   •   Buy a cart in Operations → Vehicles and assign a farmer."],[],"warn")
	elif floori(r.haul)<floori(r.rate):
		line(ui,["Carts carry %d fewer crates per week than you can pack. Add a vehicle or improve the route."%(floori(r.rate)-floori(r.haul))],[],"caution")
	elif not in_port:line(ui,["Loading resumes when a ship returns."],[],"caution")

func expected_crates(sim,ui):
	var book=ui.sidebar
	var afloat=0
	for boat in sim.e.fleet:afloat+=boat.load
	var stock="Now   •   %d crates in inventory   •   %d at sea"%[sim.stock(sim.e),afloat]
	var note="Space opens when ships sail. Parentheses show crates short."
	var life="Oldest crates ship first   •   Fresh for %d weeks"%int(sim.shelf_life()/24.)
	if sim.e.lots:life+="   •   Oldest expires "+calendar_date(sim.e.lots.front().born+sim.shelf_life())
	var bids=sim.Market.entries(sim.e)
	var combined=sim.project(book.DAYS_SHOWN,"",true,true) if bids else []
	var include=all_wins and bids and sim.g.page=="Shipping"
	var plan=combined if include else sim.project(book.DAYS_SHOWN,"",false,true)
	if bids:note+=" Blue row "+("included in totals." if include else "excluded from totals.")
	var rows=[
		["Opening inventory",plan.map(func(d):return d.opening),Paper.INK],
		["Picked & packed",plan.map(func(d):return credit(d.picked)),GREEN]]
	if plan.any(func(d):return d.added+d.received>0):
		rows.append(["Partners & purchases",plan.map(func(d):return credit(d.added+d.received)),GREEN])
	if plan.any(func(d):return d.used>0):
		rows.append(["Local sales & use",plan.map(func(d):return debit(d.used)),RED])
	rows.append(["Spoiled",plan.map(func(d):return debit(d.rotted)),RED])
	rows.append(["To be shipped",plan.map(func(d):return ship_count(d.get("bid_sent",0)-d.sent,d.get("sailing_short",0))),Paper.INK])
	rows.append(["Exports if bids win",combined.map(func(d):return ship_count(-d.get("bid_sent",0),d.get("bid_short",0))) if bids else plan.map(func(_d):return "—"),Color("22589d")])
	rows.append(["Closing inventory",plan.map(func(d):return d.close),GREEN])
	rows.append(["Paid after shares",plan.map(func(d):return "$%d"%d.paid),GREEN])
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
	var tier=sim.HULLS.keys().find(kind)
	if tier>sim.Office.level(sim.g):needs.append(sim.Office.NAMES[tier])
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
	panel.render({"band":("Boats" if full else "Fleet")+"   /   %d of 6   •   %d planning slots   •   $%d/week ships & vehicles"%[e.fleet.size(),sim.slots(),sim.bill()]})
	ui.body.get_child(-1).set_meta("anchor","Fleet")
	panel.label(ui.body,"Up to %d crates/week to Havana with a full hold. The first two ships give you two planning slots each. Larger fleets can carry bigger orders."%floori(current),13)
	var board=null if full else operations_board(ui)
	var flow=null if full else board.row_of_cards()
	for kind in sim.HULLS:
		var spec=sim.HULLS[kind]
		var count=e.fleet.filter(func(b):return b.kind==kind).size()
		var rate=havana(sim,kind)
		var need=ship_block(sim,kind)
		var ports=sim.PORTS.filter(func(p):return p[2]==sim.HULLS.keys().find(kind)).map(func(p):return p[0])
		if not full:
			var image=BoatIcon.new()
			image.kind=kind
			var tile=board.offer(flow,image,"Buy "+spec[0],purchase.bind(ui,sim.buy_ship.bind(kind)),need!="",need)
			board.caption(tile,spec[0]+"   × %d"%count,GREEN)
			board.caption(tile,"$%d   •   $%d/week"%[sim.equipment_cost(spec[1]),spec[4]],Paper.INK)
			board.caption(tile,"%d crates   •   +%d/week"%[spec[2],floori(rate)],GREEN)
			board.caption(tile,"Havana in "+eta(ceilf(sim.PORTS[0][1]*spec[3]*4.)*.25),Paper.INK)
			board.caption(tile," & ".join(ports),Paper.INK)
			if need:board.caption(tile,need,RED)
			continue
		var listing=panel.hull_listing(kind)
		ui.body.add_child(listing[0])
		var info=listing[1]
		info.add_theme_constant_override("separation",1)
		panel.label(info,spec[0]+"   × %d"%count,14,GREEN)
		panel.label(info,("" if kind=="schooner" else "Adds ")+" & ".join(ports)+"   •   %d crates   •   $%d/week"%[spec[2],spec[4]],13)
		var rates_row=HFlowContainer.new()
		info.add_child(rates_row)
		panel.label(rates_row,"Havana in "+eta(ceilf(sim.PORTS[0][1]*spec[3]*4.)*.25),12,Paper.INK,false)
		panel.label(rates_row,"  •   +%d/week   •   +%d/4 weeks   •   %d/week total"%[floori(rate),floori(rate*4),floori(current+rate)],12,GREEN,false)
		var seen=["Havana"]
		for order in e.signed:
			if order.city in seen or not sim.suitable({"kind":kind},order):continue
			seen.append(order.city)
			panel.label(info,order.city+" in "+eta(ceilf(order.hours*spec[3]*4.)*.25),12)
		var actions=HFlowContainer.new()
		info.add_child(actions)
		var title="Buy another" if count else "Buy"
		title+=" $%d"%sim.equipment_cost(spec[1])
		var callback=sim.buy_ship.bind(kind)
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
		["Planning slots",sim.slots(),sim.slots(null,1)],["Fleet capacity",capacity,capacity+spec[2]],
		["Fleet / week",upkeep,upkeep+spec[4]],["Next shipment",before[0],after[0]],
		["Contract shortage",before[1],after[1]],["Est. profit / week",before[2],after[2]]],
		"note":"Next shipment and shortages are in crates. Shortage covers all signed orders. Profit averages five weeks.",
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
			if not sim.outstanding(sim.e):return ["No orders to load","—"]
			if not sim.road.docks:return ["Waiting for dock repair","—"]
			if sim.port_loads(sim.e,sim.g.now()).open:return ["Waiting for eligible ship space","—"]
			return ["Orders loaded","—"]
		if not sim.load_cart(sim.e.duplicate(true),1):
			if sim.stock(sim.e)<=sim.e.reserve and sim.e.reserve:status="Stock reserved"
			else:status="Waiting for fruit"
	elif not sim.stockroom():status="Warehouse full"
	elif not sim.g.s.villages[rig.partner].stock:status="Waiting for pickup stock"
	return [status,arrival]

# This sheet keeps the same dates and type hierarchy as the cash ledger.
# Hauling changes location, not ownership. Deduct crates only at dispatch.
func available_contracts(sim,ui):
	var e=sim.e
	var g=sim.g
	var slots=maxi(0,sim.slots()-sim.outstanding(e).size())
	if e.auctions:ui.action("Competitive contracts and bid history",open_bids.bind(g))
	ui.heading("Exclusive contracts   /   %d planned   •   %d open slot%s"%[sim.planned(e).size(),maxi(0,slots),"" if slots==1 else "s"])
	if e.signed:
		var widths=[1.5,.7,.7,.8,1.]
		line(ui,["Signed order","To load","At sea","Paid for","Due in"],widths,"head")
		var trips=sim.itinerary()
		for o in e.signed:
			line(ui,[o.city+" • "+o.fruit,o.n-o.sent,o.sent-o.delivered,o.delivered,eta(o.due-g.now())],widths)
			operation_calendar(ui,order_data(sim,o,true,trips))
	if slots<=0 or not sim.road.docks or e.get("arrears",0) or not e.offers:
		var reason="New offers arrive each week."
		if slots<=0:reason="All planning slots filled. Departures free slots."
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
	ui.sidebar.label(ui.body,"Rivals can bid on unclaimed offers next week. Sign yellow offers now if you can improve supply in time.",12,GREEN)
	var ready=[]
	for o in e.offers:
		var card=order_data(sim,o,false,[],false)
		var style="add" if card.good else ("caution" if card.caution else "warn")
		var status="%d / %d"%[card.spare if card.spare>=0 else o.n-card.gap,o.n]
		line(ui,[o.city+" • "+o.fruit,status,eta(o.window),"$%.2f"%sim.price(o),card.summary[4][1]],widths,style)
		if card.good or (card.caution and sim.insights.haul>0):
			ready.append(o)
			ui.sidebar.button(ui.body.get_child(-1),"Sign" if card.good else "Risk",ui.invoke.bind(purchase.bind(ui,sim.propose.bind(o))),false,card.button.off).custom_minimum_size.x=48
		else:ui.body.get_child(-1).add_child(spacer.duplicate())
		if not card.good:line(ui,[card.status],[],style)
		operation_calendar(ui,card)
	if not ready:
		line(ui,["No additional order fits right now. Check the limits above."],[],"warn")
		return
func operation_calendar(ui,card):
	for start in range(0,card.ship.size(),ui.sidebar.DAYS_SHOWN):
		ui.sidebar.sailing_grid(ui.body,card,GREEN if card.good else RED,start)

func open_bids(g):
	g.show_page("Shipping")
	g.ui.sidebar.jump_to_section("Bids")

func purchase(ui,callback):
	callback.call()
	ui.sidebar.pending_y=0

func freight(sim,ui):
	var g=sim.g
	var vehicles=g.s.vehicles
	var haul=sim.insights.haul
	ui.heading("Supply chain efficiency   /   %d hauled this week   •   %d crates/week"%[sim.e.today.get("hauled",0),floori(haul)])
	var coverage=mini(100,floori(100.*haul/sim.insights.rate)) if sim.insights.rate>0 else 0
	line(ui,["Weekly harvest carts can carry","%d%%"%coverage if sim.insights.rate>0 else "No harvest"],[2,1],"add" if coverage==100 else "sub")
	var home=0
	var drivers=0
	for i in vehicles.size():
		if vehicles[i].partner>=0:continue
		home+=1
		if sim.route_data[i].driver>=0:drivers+=1
	line(ui,["Dock vehicles  %d"%home,"Dock drivers  %d / %d"%[drivers,g.workers("farmer").size()],"Capacity %d / 4 weeks"%floori(haul*4)],[1.,1.25,1.25],"head")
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
		line(ui,[spec[0]+"   →   "+dest,"$%d/week"%spec[4]],[3,1],"head")
		var driver="No driver"
		if info.driver>=0:
			var worker=g.workers("farmer")[info.driver]
			driver="%s  •  Level %d"%[worker.get("name","Farmer"),worker.skills.get("farmer",worker.level)]
		var moved="No trips this week"
		if rig.get("spaces_today",0)>0:
			moved="This week • %d / %d spaces used"%[rig.moved_today,rig.spaces_today]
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
		line(ui,["Home carts can carry the whole weekly harvest at current rates."],[],"add")
	ui.heading("Buy transport   /   full loads with one farmer per vehicle")
	ui.body.get_child(-1).set_meta("anchor","Vehicles")
	var board=operations_board(ui)
	var flow=board.row_of_cards()
	var staffed=sim.driver_ids().size()<g.workers("farmer").size()
	if not staffed:board.caption(board,"No free farmer. Rates assume a new level 2 driver.",RED)
	for kind in sim.Routes.RIGS:
		var spec=sim.Routes.RIGS[kind]
		var info=sim.new_route(kind,true)
		var ready=not g.sites(spec[5]).is_empty()
		var need="" if ready else "Build "+spec[5]
		if kind=="train" and is_inf(info.hours):need="Connect warehouse and dock by rail"
		var lesson=sim.rig_lesson_requirement(kind)
		if lesson:need=lesson
		elif not need and sim.equipment_cost(spec[1])>g.s.cash:need="Short $%d"%(sim.equipment_cost(spec[1])-g.s.cash)
		var image=HaulIcon.new()
		image.kind=kind
		var tile=board.offer(flow,image,"Buy "+spec[0],purchase.bind(ui,sim.buy_rig.bind(kind)),need!="",need)
		board.caption(tile,"$%d   •   $%d/week"%[sim.equipment_cost(spec[1]),spec[4]],Paper.INK)
		var travel="   •   %.2f wk / trip"%(info.hours/24.) if is_finite(info.hours) else ""
		board.caption(tile,"%d crates"%spec[2]+travel,Paper.INK)
		board.caption(tile,"%d / week"%floori(info.capacity),GREEN)
		board.caption(tile,"%d / 4 weeks"%floori(info.capacity*4),GREEN)
		board.caption(tile,need if need else spec[5].capitalize(),RED if need else Paper.INK)
	ui.heading("Improvements   /   builder projects")
	for id in sim.UPGRADES:
		var spec=sim.UPGRADES[id]
		var bill=sim.upgrade_cost(id)
		var left=g.build.upgrade_eta(id)
		var done=sim.e.get(id,false)
		var eta=left if left>=0. else g.build.upgrade_eta("",spec[5])
		var cost="$%d"%g.build.cash_cost(bill)
		for project in g.s.upgrades:
			if project.id==id:cost="$%d paid"%project.bill.cash
		for k in ["wood","stone","metal"]:
			if bill[k]:cost+=" + %d %s"%[bill[k],k]
		var time="Needs builder" if is_inf(eta) else "%d wk"%maxi(1,ceili(eta/24.))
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
		line(ui,["Holds %d"%spec[2],"%.2f wk / trip"%(info.hours/24.),"%d / week"%floori(info.capacity),"%d / 4 weeks"%floori(info.capacity*4)],[1.,1.2,1.,1.1],"",kind)
