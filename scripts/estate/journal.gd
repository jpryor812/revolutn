extends RefCounted
const MorningNews=preload("res://scripts/estate/morning_news.gd")
## Original estate journal, sharing the village's live economy and commands.
const P=preload("res://scripts/overhead/production.gd")
const Supply=preload("res://scripts/overhead/supply_book.gd")
const Board=preload("res://scripts/estate/construction_board.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const BoatIcon=preload("res://scripts/ui/boat_icon.gd")
const HaulIcon=preload("res://scripts/estate/haul_icon.gd")
const GREEN=Color("175446")
const RED=Paper.LABEL_RED
const CAPITALS=Color("fff7e2")
const PAGES={
	"Company":["Ledger","Newspaper","Banking","Accounts","Tasks in progress"],
	"Operations":["Production","Logistics"],
	"Research lab":["Lab"],
	"Commerce":["Shipping","Sealed bids","Markets","Fleet"],
	"Settlement":["Hiring","Settlement","Build","Defense"],
	"Republic":["Scouts","Villages","Specialists","Trade","Competition","Revolution"]}
const TITLES={"Tasks in progress":"Shifts & history","Sealed bids":"Bids","Trade":"Trade","Settlement":"Needs","Specialists":"Recruiting"}
const DEEP={"Office":"Company","Missions":"Company","Trade":"Republic","Logistics":"Operations","Field":"Operations","Sealed bids":"Commerce","Manifest":"Commerce","Markets":"Commerce"}
const CUSTOM=["Markets","Newspaper","Banking","Ledger","Production","Shipping","Villages","Scouts","Accounts","Build","Defense","Specialists"]
const IMPROVEMENTS={"farm":"Plant trees","Hiring":"Add farmers","packing":"Packing floor","small_warehouse":"Increase storage","Logistics":"Vehicles","Fleet":"Fleet & chart","Shipping":"Contracts"}
var expanded=""
var job_detail=""
var build_page="Village"
var last_build="Village"

func select_build(panel,title):
	if title=="Buildings": title=last_build
	if title!="Materials": last_build=title
	build_page=title
	panel.scroll.scroll_vertical=0
	panel.refresh()

func open_build(panel,title):
	build_page=title
	last_build=title
	panel.open("Build")

func board(_act,panel,g):
	var view=Board.new()
	view.g=g
	view.sidebar=panel
	view.journal=self
	return view
const JOBS={"scout":["Scout","Search"],"farmer":["Farm","Growth"],"shipper":["Sales","Price"],"guard":["Guard","Aim / def."],"logger":["Timber","Per load"],"miner":["Miner","Per load"],"botanist":["Botany","Research"],"recruiter":["Recruit","Arrival"]}

func job_header(panel,grid,t,job):
	var info=JOBS.get(job,[t.JOB_NAMES[job],"Visits"])
	var title="%s · %d\n%s"%[info[0],t.with_job(job).size(),info[1]]
	var header=panel.button(grid,title,show_role.bind(panel,job),job_detail==job,false,panel.MEANS.get(job,"Customers per day"))
	header.add_theme_font_size_override("font_size",11)
	header.custom_minimum_size.y=40
	header.clip_text=true
	header.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func show_role(panel,job):
	job_detail="" if job==job_detail else job
	panel.refresh()

func rows(panel,g,t):
	var game=g.main.estate
	var desk=game.desk
	var items=[]
	match panel.page:
		"Banking": return preload("res://scripts/estate/finance.gd").rows(panel)
		"Markets": return preload("res://scripts/estate/market_desk.gd").rows(panel)
		"Newspaper":
			var edition=preload("res://scripts/estate/market_events.gd").rows(panel)
			items.append_array(edition.slice(0,3))
			items.append_array(MorningNews.rows(panel))
			items.append_array(edition.slice(3))
		"Scouts": desk.scouts(items,g.main,t,game.league,game.state)
		"Accounts": desk.accounts(items,g.main,t,game.state)
		"Specialists":
			var league=game.league
			var cm=g.community
			items.append({"band":"Radio office   •   %d staffed / %d towers"%[t.with_job("recruiter").size(),cm.built("radio_post")]})
			if cm.count("radio_post")==0:
				items.append({"say":"Build a generator and a radio tower under Build → Company to recruit new residents."})
			elif cm.arrival():
				items.append_array(cm.caller_rows())
			elif cm.minutes_to_settler()>=0:
				items.append({"say":"Next arrival   •   "+panel.due_in(cm.minutes_to_settler())})
			items.append({"buttons":[P.action("Radio office",panel.open.bind("Radio")),P.go(g,"Hiring"),P.action("Construction",open_build.bind(panel,"Company"))]})
			items.append({"band":"Specialist offers"})
			var options=[P.action("All specialists   K",league.ui.show.bind("Specialists")),P.action("Send a scout",game.open_desk.bind("Scouts"))]
			items.append({"buttons":options})
			var active=league.s.heroes.filter(league.open)
			if active.is_empty(): items.append({"say":"Send a scout to find a specialist. Review the candidate’s interests before making pitches and promises."})
			for h in active:
				var id=league.s.heroes.find(h)
				items.append(P.section(h.name+"   •   "+league.profession(h),"%d pitches left today   •   "%league.pitches_left(h)+league.ui.left_text(h),P.action("Open offer",league.ui.show.bind("Offer",id))))
		"Villages":
			desk.partners(items,g.main,t,game.league,game.state)
		"Defense":
			desk.watch(items,g.main,t,game.state)
			items.append({"buttons":[P.go(g,"Build"),P.go(g,"Hiring")]})
		"Build":
			if not t.storage_limit() and build_page!="Materials": items.append_array(P.export_steps(g,t,true))
			items.append({"custom":board.bind(panel,g),"category":build_page,"cash":t.money,
				"levels":g.community.levels(),"stock":Board.STOCK.keys().map(func(k):return t.stock.count(k)),
				"buildings":g.main.build_grid.all_pieces().size(),"rank":g.community.rank("Builder")})
		"Ledger":
			items.append_array(MorningNews.headlines(panel))
			desk.arrivals(items,t,game.league)
			items.append({"buttons":[P.action("Accounts",game.open_desk.bind("Accounts")),P.go(g,"Office")]})
			# Opening the morning ledger also warms the shared inventory forecast.
			if game.state.history:
				items.append({"line":game.state.history[0][0],"value":"Cash change   "+Paper.dollars(game.state.net)})
			game.workshop.ledger(items)
			items.append(panel.ledger(t,t.trade.project(Supply.DAYS).plan))
			items.append_array(panel.CharterOffice.rows(panel))
		"Production","Shipping":
			var port=panel.page=="Shipping"
			if not port and t.Freight.instruction(t): items.append_array(P.export_steps(g,t))
			var forecast=Supply.forecast(panel)
			var r=metrics(t)
			if port:
				var bids=t.civic.get("auctions",[]).size()
				var rush=t.trade.offers.filter(func(o):return o.get("emergency",false)).size()
				var shortcuts=[P.action("Exclusive (%d)"%(t.trade.offers.size()-rush),jump.bind(panel,"Open offers")),
					P.action("Competitive bids (%d)"%bids,open_bids.bind(panel,false)),P.action("Bid history",open_bids.bind(panel,true))]
				if rush: shortcuts.push_front(P.action("Emergency (%d)"%rush,jump.bind(panel,"Emergency order"),true))
				items.append({"buttons":shortcuts})
				items.append_array(panel.AuctionBook.losses(t.civic.get("bid_history",[]),t))
			if forecast[1].buttons.size()>1: items.append(forecast[1])
			items.append({"band":"Port and production capacity" if port else "Capacity   /   daily comparison"})
			items.append({"estate_capacity":r})
			if port:
				var docked=0
				var holds=0
				for i in t.trade.boats():
					holds+=t.trade.hold_size(t.trade.fleet()[i])
					if not t.trade.afloat(i,t.trade.now()): docked+=1
				items.append({"line":"Storage %d / %d    •    Ships in port %d / %d"%[r.stored,r.storage,docked,t.trade.boats()],"value":"Hold space %d / %d"%[r.vessels,holds]})
				if not t.Freight.dock_open(t): items.append({"band":"Repair the dock to resume shipping.","alert":true})
				elif not r.haul: items.append({"say":t.Freight.instruction(t),"color":RED,"size":13})
			items.append({"estate_projection":{"data":forecast[2].data,"start":t.day+panel.outlook_start,"stock":r.stored,"sea":t.trade.voyages.reduce(func(n,v):return n+int(v.get("good",0)),0),"bids":panel.include_bids and not panel.AuctionBook.House.pending(t).is_empty()}})
			if forecast[1].buttons.size()==1: items.append(forecast[1])
			if panel.page=="Production":
				for kind in IMPROVEMENTS:
					items.append({"improvement":kind,"active":kind==expanded})
					if expanded==kind: improve(items,kind,panel,g,t)
				desk.supply(items,g.main,t)
			else:
				items.append({"buttons":[P.go(g,"Manifest"),P.go(g,"Markets"),P.go(g,"Logistics")]})
				items.append_array(panel.dashboard(g,t))
	return items

func improve(items,kind,panel,g,t):
	match kind:
		"farm":
			var plot=t.next_free_plot()
			items.append({"buttons":[P.action("Plant next mound",panel.office.desk.plant_here.bind(plot),false,plot<0 or not t.plot_owned),P.action("Inspect field",panel.office.panel.field.bind(-1))]})
			items.append_array(P.overview(g,t))
		"Hiring":
			items.append({"say":"Every farmer level shortens the harvest cycle by 10 minutes, including time spent driving."})
			items.append(P.go(g,"Hiring"))
		"packing":
			items.append({"say":"Packing capacity   •   %d crates per day. Check your skills to improve packing."%t.packing_capacity()})
			items.append(P.action("Skills   U",panel.open.bind("Skills")))
		"small_warehouse":
			items.append({"buttons":[P.build(g,"warehouse"),P.build(g,"extension"),P.build(g,"depot")]})
			items.append({"say":"Warehouses stack. Small holds 80 crates, medium holds 160 and large holds 320."})
		"Logistics": items.append_array(P.logistics(g,t))
		"Fleet": items.append_array(panel.fleet_page(g,t))
		"Shipping":
			items.append({"buttons":[P.go(g,"Shipping"),P.action("Competitive bids",g.open_tab.bind("Sealed bids"))]})
			items.append_array(panel.dashboard(g,t))

func open_bids(panel,history):
	panel.open("Sealed bids",history)

func jump(panel,prefix):
	for child in panel.body.get_children():
		if child is Label and child.text.begins_with(prefix):
			panel.scroll.scroll_vertical=int(child.position.y)
			return

func metrics(t):
	var r=Supply.throughput(t)
	r.crop=t.daily_potential()
	r.farm=t.farmer_capacity()
	r.pack=t.packing_capacity()
	r.rate=minf(r.crop,minf(r.farm,r.pack))
	r.demand=0
	for order in t.trade.open_contracts(): r.demand+=t.trade.still_needed(order)
	r.stored=t.storage_used()
	r.storage=t.storage_limit()
	r.growth=t.growth_label()
	r.trees=t.plants().size()
	return r

func projection(panel,data):
	var lines=[]
	for i in data.data.size():
		var entry=data.data[i]
		var key=Supply.ROWS[i][1]
		var values=entry.slice(1)
		if key in ["partners","used"] and values.all(func(a):return a=="0"): continue
		var ink=GREEN if key in ["picked","partners","closing","paid"] else RED if key in ["used","spoiled"] else Color("185db7") if key=="bids" else Paper.INK
		for k in values.size():
			if values[k]=="0" and key not in ["opening","closing"]: values[k]="—"
			elif key in ["partners","picked"]: values[k]="+"+values[k]
		lines.append([entry[0],values,ink])
	panel.expected_crates(data.start,"Now   •   %d in storage   •   %d at sea"%[data.stock,data.sea],"Staged crates count toward storage until ships sail. Parentheses show shortages.","Oldest crates ship first   •   "+("Including pending wins" if data.bids else "Signed orders"),lines)

func toggle(panel,kind,collapse=false):
	if panel.page=="Shipping" and kind=="Shipping":
		jump(panel,"Open offers")
		return
	expanded="" if collapse and expanded==kind else kind
	if panel.page=="Shipping":
		panel.open("Production")
	else: panel.refresh()
	if expanded!="": reveal(panel,kind)

func reveal(panel,kind):
	var version=panel.revision
	await panel.get_tree().process_frame
	await panel.get_tree().process_frame
	if not is_instance_valid(panel) or not panel.visible or version!=panel.revision: return
	for child in panel.body.get_children():
		if child.get_meta("anchor","")=="op_"+kind:
			panel.scroll.scroll_vertical=int(child.position.y)
			break

func capacity(ui,r):
	var grid=GridContainer.new()
	grid.columns=5
	grid.add_theme_constant_override("h_separation",12)
	ui.body.add_child(grid)
	var rows=[
		["Crop",r.crop,"Plant trees","farm",r.crop<r.pack],
		["Picking",r.base,"Add farmers","Hiring",false],
		["After travel",r.farm,"","",r.farm<r.crop],
		["Packing",r.pack,"Packing floor","packing",r.pack<minf(r.crop,r.farm)],
		["Packed potential",r.rate,"","",false],
		["Warehouse",null,"Increase storage","small_warehouse",r.storage==0],
		["To dock",r.haul,"Vehicles","Logistics",r.haul<r.rate],
		["Docked holds",r.vessels,"Fleet & chart","Fleet",r.demand>0 and r.vessels<minf(r.rate,minf(r.haul,r.demand))],
		["Orders left",null,"Contracts","Shipping",r.demand<r.rate]]
	for title in ["","Supply chain","Crates","Basis","Improve"]:
		var h=ui.label(grid,title,13,GREEN,false)
		if title in ["Crates","Basis"]:h.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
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
		var title=ui.label(grid,row[0],13,ink)
		if not kind:title.add_theme_font_override("font",Paper.stencil())
		var values=["%.1f"%row[1] if floorf(row[1])!=row[1] else str(int(row[1])),"per day"] if row[1]!=null else []
		if kind=="small_warehouse": values=["%d / %d"%[r.stored,r.storage],"%d free"%maxi(0,r.storage-r.stored)]
		if kind=="Fleet": values=[str(r.vessels),"spaces now"]
		if kind=="Shipping": values=[str(r.demand),"committed"]
		for value in values:
			var cell=ui.label(grid,value,13,ink,false)
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not kind:
			grid.add_child(Control.new())
			continue
		var btn=ui.button(grid,row[2],toggle.bind(ui,kind))
		btn.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		btn.add_theme_font_size_override("font_size",12)
	ui.label(ui.body,"%d trees   •   "%r.trees+r.growth,12,GREEN)

func fold(ui,kind):
	var active=expanded==kind
	var b=ui.button(ui.body,IMPROVEMENTS[kind],toggle.bind(ui,kind,true),active)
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
