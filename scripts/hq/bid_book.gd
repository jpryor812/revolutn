extends RefCounted
const Market=preload("res://scripts/hq/contract_market.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const GREEN=Color("124d43")
const MUTED=Color("71583b")
const GOLD=Color("f1cf77")
const LIGHT=Color("fff8df")
const RED=Color("972e20")

static func dollars(cents):
	return "$%.2f"%(cents/100.)

static func column(width):
	var page=VBoxContainer.new()
	page.custom_minimum_size.x=width
	page.add_theme_constant_override("separation",9)
	return page

static func cell(parent,words,ink=GREEN,bg=LIGHT,pt=15,left=false):
	var item=Paper.label(words,pt,ink,ThemeDB.fallback_font,true)
	item.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	item.add_theme_stylebox_override("normal",Paper.sheet(bg,Color.TRANSPARENT,0,7))
	parent.add_child(item)
	return item

static func banner(page,title):
	var heading=Paper.label(title,23,GOLD,Paper.stencil())
	heading.add_theme_stylebox_override("normal",Paper.sheet(GREEN,Color.TRANSPARENT,0,12))
	page.add_child(heading)

static func money_input(field):
	var number=field.text.strip_edges().trim_prefix("$")
	if not number.is_valid_float() or number.get_slice(".",1).length()>2 or "e" in number.to_lower():return 0
	return roundi(clampf(number.to_float(),0.,100000.)*100.)

static func adjust(field,max_cents,change):
	field.text="%.2f"%(clampi(money_input(field)+change,Market.STEP,max_cents)/100.)
	field.text_changed.emit(field.text)

static func instructions(sim,o,status,field,submit,_changed):
	var cents=money_input(field)
	submit.disabled=cents<=0 or cents%Market.STEP!=0 or cents>Market.ceiling(o)
	if submit.disabled:
		status.text="Enter $0.05 to %s in $0.05 steps."%dollars(Market.ceiling(o))
		return
	var gross=roundi(cents*o.n/100.)
	status.text="%d crates   ×   %s     •     $%d net after shares"%[o.n,dollars(cents),gross-roundi(gross*sim.shares()*.01)]

static func apply_bid(sim,id,field):
	var cents=money_input(field) if field else 0
	if field and cents<=0:return
	if Market.bid(sim.e,id,cents):
		sim.g.note("Sealed bid   •   %s per crate"%dollars(cents) if cents else "Bid withdrawn")
		sim.refresh_orders()

static func editor(sim,o):
	if o not in sim.e.auctions or o.source==0:return
	var g=sim.g
	var page=column(550)
	banner(page,"Sealed bid    /    %s   #%d"%[o.city,o.id])
	cell(page,"%s passed   •   %d crates of %s   •   Max %s"%[g.s.rivals[o.source-1].name,o.n,o.fruit,dollars(Market.ceiling(o))])
	var row=HBoxContainer.new()
	page.add_child(row)
	var field=LineEdit.new()
	field.name="BidPrice"
	field.alignment=HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size.x=150
	field.max_length=9
	field.add_theme_stylebox_override("normal",Paper.sheet(LIGHT,GREEN,1,6,3))
	field.add_theme_color_override("font_color",GREEN)
	field.add_theme_color_override("caret_color",GREEN)
	field.add_theme_font_size_override("font_size",20)
	field.text="%.2f"%(o.bid_cents/100. if o.bid_cents else o.base)
	field.select_all_on_focus=true
	for change in [-50,-5,0,5,50]:
		if change==0:row.add_child(field)
		else:g.ui.make_button(row,("−" if change<0 else "+")+dollars(absi(change)),adjust.bind(field,Market.ceiling(o),change))
	var status=cell(page,"",GREEN,Color("dfead5"),17)
	var pending=sim.e.auctions.filter(func(other):return other.bid_cents or other.id==o.id)
	var forecast=sim.bid_outlook(pending)
	var condition="If this bid wins" if pending.size()==1 else "If all %d bids win"%pending.size()
	var warning="This bid fits the current shipping schedule." if pending.size()==1 else "All %d bids fit the current shipping schedule."%pending.size()
	if forecast.short:warning="%s, %d crates miss their deadlines at current rates."%[condition,forecast.short]
	if forecast.over:warning+=" %d orders would wait for a planning slot."%forecast.over
	cell(page,warning,RED if forecast.short or forecast.over else GREEN,Color("fae9be"),15,true)
	var records=g.s.get("bid_history",[])
	if records:
		var averages=trends(records,0)
		var profiles=HBoxContainer.new()
		page.add_child(profiles)
		cell(profiles,"Winning bids\nAvg. discount",GOLD,GREEN,14)
		for i in range(1,4):
			if i!=o.source:cell(profiles,records.front().companies[i]+"\n"+averages[i].replace("\n","  •  "),GREEN,Color("ebdfbd"),13)
	cell(page,"Lowest price wins. Ties are random. Wins are binding. Missing delivery costs 10%% of the shortfall. Edit or withdraw before ending Week %d. Losing costs nothing."%g.s.week,MUTED,LIGHT,14,true)
	var actions=[["Update bid" if o.bid_cents else "Submit bid",apply_bid.bind(sim,o.id,field)]]
	if o.bid_cents:actions.append(["Withdraw bid",apply_bid.bind(sim,o.id,null)])
	actions.append(["Cancel",Callable()])
	g.ui.modal("","",actions,false,page)
	var submit=g.ui.dialog.get_child(1)
	field.text_changed.connect(func(t):instructions(sim,o,status,field,submit,t))
	instructions(sim,o,status,field,submit,"")
	g.cursor()

# Only published winning prices inform the trends, even when we entered
# a losing bid. Average discounts compare ports with different price caps.
static func statistics(history,index):
	var totals=[0.,0.,0.,0.]
	var counts=[0,0,0,0]
	for batch in history.slice(index,index+8):
		for result in batch.results:
			var i=result.winner
			if i<0:continue
			totals[i]+=100.*(result.max_cents-result.winning)/result.max_cents
			counts[i]+=1
	var stats=[]
	for i in counts.size():
		stats.append({"wins":counts[i],"discount":"%.1f%% off"%(totals[i]/counts[i]) if counts[i] else "—"})
	return stats

static func trends(history,index):
	return statistics(history,index).map(func(stat):
		return "%s\n%d win%s"%[stat.discount,stat.wins,"s" if stat.wins!=1 else ""] if stat.wins else "No wins")

static func grid_on(parent,columns):
	var grid=GridContainer.new()
	grid.columns=columns
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",2)
	grid.add_theme_constant_override("v_separation",1)
	parent.add_child(grid)
	return grid

static func outcome(item):
	if item.winner<0:return "Expired"
	if item.winner==0:return "Won"
	if item.source==0:return "Passed"
	return "Lost" if item.mine else "No bid"

static func history(g,index=0,report=false):
	var records=g.s.get("bid_history",[])
	if not records:return
	index=clampi(index,0,records.size()-1)
	var batch=records[index]
	var page=column(minf(948.,g.get_viewport().get_visible_rect().size.x-84.))
	banner(page,("Bid results" if report else "Bid history")+"    /    Week %d"%batch.week)
	if not report:
		var nav=HBoxContainer.new()
		page.add_child(nav)
		g.ui.make_button(nav,"‹  Older",history.bind(g,index+1),index==records.size()-1)
		g.ui.make_button(nav,"Latest results",history.bind(g,0),index==0)
		g.ui.make_button(nav,"Newer  ›",history.bind(g,index-1),index==0)
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y=mini(226,34+batch.results.size()*34)
	page.add_child(scroll)
	var grid=grid_on(scroll,6)
	for label in ["Order & destination","Crates","Winner","Winning price","Your bid","Result"]:
		cell(grid,label,LIGHT,GREEN,14)
	for j in batch.results.size():
		var item=batch.results[j]
		var bg=LIGHT if j%2==0 else Color("f1e7cc")
		if item.winner==0:bg=Color("c5e6c4")
		var order=cell(grid,"#%d  %s"%[item.id,item.city],GREEN,bg,14,true)
		order.tooltip_text="%s   •   Max %s   •   Passed by %s"%[item.fruit,dollars(item.max_cents),batch.companies[item.source]]
		order.mouse_filter=Control.MOUSE_FILTER_PASS
		cell(grid,str(int(item.n)),MUTED,bg,14)
		cell(grid,batch.companies[item.winner] if item.winner>=0 else "No winner",GREEN,bg,14).add_theme_font_override("font",Paper.typed_bold())
		cell(grid,dollars(item.winning) if item.winning else "—",GREEN,bg,15)
		cell(grid,dollars(item.mine) if item.mine else "—",GREEN if item.mine else MUTED,bg,14)
		cell(grid,outcome(item),RED if outcome(item)=="Lost" else GREEN,bg,14)
	var span=mini(8,records.size()-index)
	cell(page,"Winning prices   /   Last %d round%s"%[span,"s" if span!=1 else ""],GREEN,GOLD,15,true)
	var profiles=grid_on(page,3)
	for label in ["Company","Contracts won","Average winning discount"]:cell(profiles,label,LIGHT,GREEN,14)
	var averages=statistics(records,index)
	for i in batch.companies.size():
		var bg=LIGHT if i%2==0 else Color("f1e7cc")
		cell(profiles,batch.companies[i],GREEN,bg,14,true)
		cell(profiles,str(averages[i].wins),GREEN,bg,14)
		cell(profiles,averages[i].discount,GREEN,bg,14)
	cell(page,"Prices per crate. Only winning prices and your own bids are revealed.",MUTED,LIGHT,13)
	g.ui.modal("","",[[g.turns.Review.next_title(g) if report else "Back to shipping",Callable()]],false,page)
	g.cursor()
