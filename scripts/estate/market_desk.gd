extends RefCounted
## Public arrivals and private forecasts share the same city and settlement date.
const X=preload("res://scripts/estate/exchange.gd")
const US=preload("res://scripts/town/us_network.gd")
const P=preload("res://scripts/overhead/production.gd")
const Press=preload("res://scripts/estate/company_print.gd")
const Paper=preload("res://scripts/ui/paper.gd")

static func _choose(panel,dest):
	panel.set_meta("market_city",dest)
	panel.refresh()

static func _buy(panel,dest):
	X.purchase(panel.office.town,dest)
	panel.refresh()

static func _totals(sales):
	var volume=0
	var gross=0
	var sold=0
	for lot in sales.values():
		volume+=lot.crates
		gross+=lot.get("gross_cents",100*lot.gross)
		sold+=lot.sold
	return {"n":sales.size(),"volume":int(volume),"price":gross/(100.*sold) if sold else 0.}

static func _board(_action,panel,cities,selected):
	var t=panel.office.town
	var grid=GridContainer.new()
	grid.columns=6
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",3)
	for title in ["Market","Available","Last avg.","Change","Inbound","Port risk"]:
		var l=panel.label(grid,title,12,Press.FOREST)
		if title!="Market": l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for dest in cities:
		var last=0.
		var prev=0.
		var stamp=0
		for past in range(t.day-1,maxi(0,t.day-29),-1):
			var avg=_totals(X.get_sales(t,dest,past)).price
			if avg>0.:
				if not last:
					last=avg
					stamp=past
				else:
					prev=avg
					break
		var inbound=0
		var risk=0.
		var first=0
		for d in range(t.day,t.day+7):
			inbound+=_totals(X.get_sales(t,dest,d)).volume
			var chance=X.Events.risk(t,dest,d)
			if chance>risk:
				risk=chance
				first=d
		var change=roundi((last/prev-1.)*100.) if prev else 0
		var diff="%+d%%"%change if prev else "—"
		var tip=X.Events.news(t,dest)
		var b=panel.button(grid,US.city_name(dest),_choose.bind(panel,dest),dest==selected,false,tip)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio=1.4
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		var open=[]
		for o in t.trade.offers+t.civic.get("auctions",[]):
			if X.city(o)==dest and o.get("passed_by",-1)!=0: open.append(o)
		var orders=panel.label(grid,"%d"%open.size() if open else "—",13,Press.FOREST if open else Press.MUTED)
		if open:
			orders.mouse_filter=Control.MOUSE_FILTER_PASS
			orders.tooltip_text="\n".join(open.map(func(o):return "%d crates   %s"%[o.crates,X.caption(o)]))
		var price=panel.label(grid,"$%.2f"%last if last else "—",13,Paper.INK)
		if last:
			price.mouse_filter=Control.MOUSE_FILTER_PASS
			price.tooltip_text="Day %d • average price per crate across all companies and varieties"%stamp
		var move=panel.label(grid,diff,13,Press.FOREST if change>0 else (Press.RED if change<0 else Press.MUTED))
		var freight=panel.label(grid,"%d"%inbound if inbound else "—",13,Paper.INK)
		var risk_label="Closed" if X.Events.closed(t,dest,t.day) else ("%.0f%% · D%d"%[risk*100.,first] if risk else "—")
		var watch=panel.label(grid,risk_label,13,Press.RED if risk else Press.MUTED)
		for l in [orders,price,move,freight,watch]:
			l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if tip:
			watch.mouse_filter=Control.MOUSE_FILTER_PASS
			watch.tooltip_text=tip
	return grid

static func _range(o,probs)->String:
	# Central eighty percent, rounded outwards to whole seller counts.
	var low=3
	var high=0
	var total=0.
	for j in 4:
		total+=probs[j]
		if total>=.10:
			high=j
			break
	total=0.
	for j in range(3,-1,-1):
		total+=probs[j]
		if total>=.10:
			low=j
			break
	var a=X.price_at(o,low+1)
	var b=X.price_at(o,high+1)
	return "$%.2f"%(a*.01) if a==b else "$%.2f–$%.2f"%[a*.01,b*.01]

static func _forecasts(panel,t,items,dest,paid):
	var orders=[]
	var quoted=[]
	for o in t.trade.open_contracts()+t.trade.offers+t.civic.get("auctions",[]):
		if X.city(o)!=dest or not o.has("sail_day") or o.get("passed_by",-1)==0: continue
		var kind="Signed" if o.has("signed") else ("Bid" if o.has("bid_cents") else "Offer")
		if o.get("bid_cents",0): o=t.trade.Auction.contract(o,int(o.bid_cents))
		var forecast="Fixed" if not X.ranged(o) else "—"
		if X.ranged(o) and paid:
			forecast=_range(o,X.odds(t,dest,X.payday(o)))
			quoted.append(o)
		orders.append(["%s #%d"%["Rush" if o.get("emergency",false) and not o.has("signed") else kind,o.id],"D%d"%o.sail_day,"D%d"%o.pay_day,X.caption(o),forecast])
	if orders:
		items.append(P.table(["Order","Ship","Paid","Per crate","Likely"],orders))
	if not paid:
		items.append({"say":"Buy a seven-day report to see rivals’ bookings reflected in the odds and a narrower price estimate. Signed limits stay fixed.","size":13})
	else:
		var dates=["Payment"]
		var data=[]
		for j in 4: dates.append("%d seller%s"%[j+1,"s" if j else ""])
		for o in quoted:
			var odds=X.odds(t,dest,X.payday(o))
			var row=["#%d · D%d"%[o.id,o.pay_day]]
			for j in 4: row.append("$%.2f · %.0f%%"%[X.price_at(o,j+1)*.01,odds[j]*100.])
			data.append(row)
		if not quoted:
			for d in range(t.day+X.lag(dest)+1,t.day+7):
				var odds=X.odds(t,dest,d)
				var row=["Day %d"%d]
				for j in 4: row.append("%.0f%%"%(odds[j]*100.))
				data.append(row)
		items.append(P.table(dates,data))
		items.append({"say":"Odds assume you deliver. Likely prices cover at least 80% of modeled outcomes. Delays or missed departures can change the result.","size":13})
	var dates=["Inbound"]
	var firms=["Companies"]
	var crates=["Crates"]
	for d in range(t.day,t.day+7):
		var total=_totals(X.get_sales(t,dest,d))
		dates.append("Today" if d==t.day else "D%d"%d)
		firms.append(str(total.n) if total.n else "—")
		crates.append(str(total.volume) if total.volume else "—")
	items.append(P.table(dates,[firms,crates]))

static func _history(t,items,dest):
	var dates=["Payment day"]
	var volume=["Crates"]
	var price=["Avg. price"]
	var firms=[]
	for i in 4: firms.append([US.FIRMS[i]])
	for d in range(maxi(1,t.day-6),t.day+1):
		var sales=X.get_sales(t,dest,d)
		var total=_totals(sales)
		dates.append("Today" if d==t.day else "D%d"%d)
		volume.append(str(total.volume) if total.volume else "—")
		price.append("$%.2f"%total.price if total.price else "—")
		for i in 4:
			firms[i].append(str(int(sales[str(i)].crates)) if sales.has(str(i)) else "—")
	items.append({"band":"Delivery log   /   "+US.city_name(dest)})
	if t.day==1 and X.get_sales(t,dest,t.day).is_empty():
		items.append({"say":"The first delivery will start this city’s price history."})
	else:
		items.append(P.table(dates,firms+[volume,price]))

static func rows(panel)->Array:
	var t=panel.office.town
	var cities=X.DAYS.keys()
	cities.append_array(US.refresh(t).keys())
	var dest=panel.get_meta("market_city","")
	if dest not in cities: dest="havana"
	var items=[{"band":"City markets   /   Day %d"%t.day},
		{"buttons":[P.action("Shipping",panel.open.bind("Shipping")),P.action("Competitive bids",panel.open.bind("Sealed bids")),P.action("Newspaper",panel.open.bind("Newspaper"))]},
		{"say":"One seller earns the top price. Four earn the floor. Each company counts once per city on payment day.","size":13},
		{"custom":_board.bind(panel,cities,dest)},
		{"say":"Change compares daily averages. Inbound crates and peak closure risk cover seven days.","size":12}]
	var until=X.report_until(t,dest)
	var paid=until>=t.day
	var control=P.action("Report through D%d"%until if paid else "Buy report  $%d"%X.REPORT_COST,_buy.bind(panel,dest),paid,paid or t.money<X.REPORT_COST)
	var wait=X.lag(dest)
	items.append(P.section(US.city_name(dest),"Paid %d days after sailing"%wait,control))
	var news=X.Events.news(t,dest)
	if news!="": items.append({"say":news,"size":13})
	_forecasts(panel,t,items,dest,paid)
	_history(t,items,dest)
	items.append_array(panel.market_rows(t))
	return items
