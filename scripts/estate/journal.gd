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
	"Company":["Ledger","Newspaper","Banking","Accounts"],
	"Operations":["Production","Logistics","Fleet"],
	"Research lab":["Lab","Meteorology"],
	"Commerce":["Shipping","Markets","Trade"],
	"Settlement":["Hiring","Settlement","Build","Defense"],
	"Republic":["Scouts","Villages","Specialists","Competition"]}
const TITLES={"Logistics":"Vehicles","Shipping":"Contracts","Lab":"Research projects","Fleet":"Fleet","Tasks in progress":"Shifts & history","Sealed bids":"Bids","Trade":"Trade","Settlement":"Needs","Specialists":"Recruiting"}
const DEEP={"Office":"Company","Missions":"Company","Revolution":"Republic","Tasks in progress":"Company","Trade":"Commerce","Logistics":"Operations","Field":"Operations","Sealed bids":"Commerce","Manifest":"Commerce","Markets":"Commerce"}
const CUSTOM=["Logistics","Meteorology","Markets","Newspaper","Banking","Ledger","Production","Shipping","Villages","Scouts","Accounts","Build","Defense","Specialists"]
var job_detail=""

func board(_act,panel,g):
	var view=Board.new()
	view.g=g
	view.sidebar=panel
	return view
const JOBS={"scout":["Scout","Search"],"farmer":["Farm","Yield"],"shipper":["Sales","Price"],"guard":["Guard","Aim / def."],"logger":["Timber","Per load"],"miner":["Miner","Per load"],"botanist":["Botany","Research"],"recruiter":["Recruit","Arrival"]}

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
		"Meteorology": return preload("res://scripts/estate/market_events.gd").research_rows(panel)
		"Newspaper":
			var edition=preload("res://scripts/estate/market_events.gd").rows(panel)
			items.append_array(edition.slice(0,2))
			items.append_array(MorningNews.rows(panel))
			items.append_array(edition.slice(2))
		"Scouts": desk.scouts(items,g.main,t,game.league,game.state)
		"Accounts":
			desk.accounts(items,g.main,t,game.state)
			items.append({"buttons":[P.go(g,"Office"),P.go(g,"Tasks in progress")]})
		"Logistics":
			items.append({"band":"Vehicles   /   Warehouse to dock"})
			var controls=[]
			for row in P.logistics(g,t):
				if row.has("project"):
					items.append({"custom":project.bind(panel,row),"detail":row})
					continue
				if row.has("vehicle"):
					controls.append(row)
				else: items.append(row)
			items.insert(1,{"custom":vehicles.bind(panel,controls),"cash":t.money,"vehicles":controls})
			items.insert(2,{"say":"Donkey carts use any farmer. Larger vehicles need a driver. All farmers keep their yield bonus."})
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
			if cm.count("radio_post"): items.append(P.action("Radio office",panel.open.bind("Radio")))
			items.append({"band":"Specialist offers"})
			var active=league.s.heroes.filter(league.open)
			if active.is_empty(): items.append({"say":"Assign a scout in Hiring to find a specialist."})
			for h in active:
				var id=league.s.heroes.find(h)
				items.append(P.section(h.name+"   •   "+league.profession(h),"%d pitches left today   •   "%league.pitches_left(h)+league.ui.left_text(h),P.action("Open offer",league.ui.show.bind("Offer",id))))
			items.append(P.action("All specialists   K",league.ui.show.bind("Specialists")))
		"Villages":
			desk.partners(items,g.main,t,game.league,game.state)
		"Defense":
			desk.watch(items,g.main,t,game.state)
		"Build":
			items.append({"custom":board.bind(panel,g),"category":"Materials","cash":t.money,
				"levels":g.community.levels(),"stock":Board.STOCK.keys().map(func(k):return t.stock.count(k)),
				"buildings":g.main.build_grid.all_pieces().size(),"rank":g.community.rank("Builder")})
		"Ledger":
			items.append_array(MorningNews.headlines(panel))
			desk.arrivals(items,t,game.league)
			# Opening the morning ledger also warms the shared inventory forecast.
			if game.state.history:
				items.append({"line":game.state.history[0][0],"value":"Cash change   "+Paper.dollars(game.state.net)})
			game.workshop.ledger(items)
			items.append(panel.ledger(t,t.trade.project(Supply.DAYS).plan))
		"Production","Shipping":
			var port=panel.page=="Shipping"
			if not port and not t.Freight.has_home_driver(t): items.append({"say":"Build storage, then buy a donkey cart to supply the dock."})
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
			if port: items.append_array(panel.dashboard(g,t))
			else:
				var cost=t.crate_cost("")
				items.append({"row":"Warehouse   •   %d free"%t.storage_free(),"buttons":[P.action("Buy crate   $%d"%cost,t.buy_into_storage,false,not t.storage_free() or not t.can_pay(cost) or not t.plot_owned,"From Hale, directly into storage.")]})
				if t.civic.get("shops",{}) or t.replanting() or not t.auto_cart:
					var priorities=[]
					for key in ["export","shops","store"]:
						priorities.append(P.action({"export":"Exports first","shops":"Shops first","store":"Store only"}[key],P.route.bind(t,key),t.civic.get("routing","shops")==key))
					items.append({"row":"Priority","buttons":priorities})
				items.append({"line":"Contracts","value":"%d crates committed"%r.demand})
	return items

func project(_act,panel,row):
	var line=HBoxContainer.new()
	var title=VBoxContainer.new()
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.add_child(title)
	panel.label(title,row.project,14,Paper.INK)
	panel.label(title,row.requirements if row.requirements else row.tip,12,Color("775c43"))
	var opt=row.control
	var button=panel.button(line,opt.text,panel.act.bind(opt),not opt.off,opt.off,row.tip,[])
	button.custom_minimum_size=Vector2(120,38)
	return line

func vehicles(_act,panel,controls):
	var grid=GridContainer.new()
	grid.columns=6
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",8)
	for title in ["","Vehicle","Load","Daily","Cost",""]:
		panel.label(grid,title,13,GREEN,title=="Vehicle")
	for row in controls:
		var icon=HaulIcon.new()
		icon.kind=row.vehicle
		icon.custom_minimum_size=Vector2(64,42)
		grid.add_child(icon)
		var name=VBoxContainer.new()
		grid.add_child(name)
		name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		panel.label(name,row.spec[0],14,Paper.INK)
		if row.reason: panel.label(name,row.reason,11,Color("775c43"))
		for value in ["%d crates"%row.spec[3],"$%d"%row.spec[2],"$%d"%row.cost]:
			panel.label(grid,value,13,Paper.INK,false).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		var opt=row.control
		var btn=panel.button(grid,"Buy",panel.act.bind(opt),not opt.off,opt.off,opt.tip,opt.preview)
		btn.custom_minimum_size=Vector2(78,38)
		btn.accessibility_name="Buy "+row.spec[0]
	return grid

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
	r.rate=r.crop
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

func toggle(panel,kind,_collapse=false):
	if kind=="farm": panel.office.field.open("Production","tree")
	elif kind=="small_warehouse": panel.office.field.open("Storage","warehouse")
	elif kind=="Logistics": panel.office.field.open("Vehicles","small")
	elif kind=="Fleet": panel.office.field.open("Fleet","schooner")
	else: panel.open(kind)

func capacity(ui,r):
	var grid=GridContainer.new()
	grid.columns=5
	grid.add_theme_constant_override("h_separation",12)
	ui.body.add_child(grid)
	var rows=[
		["Trees",r.crop,"Plant trees","farm",false],
		["Warehouse",null,"Increase storage","small_warehouse",r.storage==0],
		["To dock",r.haul,"Vehicles","Logistics",r.haul<r.rate],
		["Ships in port",r.vessels,"Fleet","Fleet",r.demand>0 and not r.vessels]]
	for title in ["","Supply chain","Crates","Basis","Improve"]:
		var h=ui.label(grid,title,13,GREEN,false)
		if title in ["Crates","Basis"]:h.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for row in rows:
		var kind=row[3]
		var icon
		if kind in ["farm","small_warehouse"]:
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

