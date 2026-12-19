extends PanelContainer

const Town=preload("res://scripts/town/town.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const Symbols=preload("res://scripts/ui/settlement_bar.gd")
const GREEN=Color("175446")
const CREAM=Color("fff7e2")
const TABS={"Ledger":"Money","Hiring":"Crew","Shipping":"Crates","Settlement":"Shelter","Skills":"Happiness","Lab":"Plants"}
var office
var page="Ledger"
var worker=""
var plot=-1
var details=[]
var scroll=ScrollContainer.new()
var body=VBoxContainer.new()
var tabs={}
var timer=0.
var signature=0
var timers=[]
const COLUMNS=7            # jobs across one hiring chart
const CELL=74
const ROW_HEAD=40
const ROW_CELL=46
const ROW_TOTAL=24

func setup(m):
	office=m
	anchor_left=0
	anchor_right=.5   # half journal, half map
	anchor_bottom=1
	offset_top=64
	offset_bottom=-68
	grow_horizontal=GROW_DIRECTION_END
	add_theme_stylebox_override("panel",Paper.sheet(Color("f4ecd6"),Paper.INK,2,11))
	var stack=VBoxContainer.new()
	add_child(stack)
	var top=HBoxContainer.new()
	stack.add_child(top)
	label(top,"BUSINESS JOURNAL",16,GREEN,true).add_theme_font_override("font",Paper.stencil())
	button(top,"Hide   L",hide)
	var grid=GridContainer.new()
	grid.columns=3
	stack.add_child(grid)
	for title in TABS:
		var b=button(grid,title,open.bind(title))
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		var icon=Symbols.Icon.new()
		icon.kind=TABS[title]
		b.add_child(icon)
		icon.position=Vector2(6,6)
		b.custom_minimum_size.y=32
		b.add_theme_constant_override("outline_size",0)
		b.text="     "+title
		tabs[title]=b
	stack.add_child(scroll)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",7)
	hide()

func label(parent,words,pt=14,color=Paper.INK,expand=true):
	var l=Paper.label(str(words),pt,color,ThemeDB.fallback_font,expand)
	if expand: l.size_flags_horizontal=SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func paint(b,on):
	b.add_theme_stylebox_override("normal",Paper.sheet(GREEN if on else Color("e7d6ad"),Color("b19c73"),1,6,3))
	b.add_theme_color_override("font_color",CREAM if on else Paper.INK)
	for child in b.get_children():
		child.color=CREAM if on else GREEN
		child.queue_redraw()

func button(parent,words,action,selected=false,locked=false,tip=""):
	var b=Button.new()
	b.text=words
	b.focus_mode=FOCUS_NONE
	b.disabled=locked
	b.tooltip_text=tip
	b.add_theme_font_size_override("font_size",13)
	paint(b,selected)
	for state in ["hover","pressed","disabled"]:
		b.add_theme_stylebox_override(state,Paper.sheet(Color("e6e0cf") if state=="disabled" else Color("efc76c"),Color("c3af83"),1,6,3))
		b.add_theme_color_override("font_"+state+"_color",Color("746e5e") if state=="disabled" else Paper.INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func open(title):
	if office.building: office.set_build(false)
	page=title
	show()
	scroll.scroll_vertical=0
	if title in TABS: office.main.campaign.switch_tab(title)
	refresh()

## Rebuild the page where it stands, after something new went up.
func recount():
	var at=scroll.scroll_vertical
	refresh()
	await get_tree().process_frame
	scroll.scroll_vertical=at

func property(title,desc):
	details=[{"band":title},{"say":desc},{"text":"Settlement summary","do":open.bind("Settlement")}]
	open("Property")

func field(index):
	plot=index
	open("Field")

func _process(dt):
	if not visible or not office.active or office.main.story.card.is_open: return
	timer-=dt
	if timer<=0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		timer=.45
		refresh(false)
		update_countdowns()

func refresh(force=true):
	var g=office.main.campaign
	var t=office.town
	var items=[]
	if page=="Property": items=details
	elif page=="Field":
		var field_info=office.desk.field(plot)
		items=field_info.items
		items.push_front({"band":field_info.who})
	elif page=="Hiring":
		if not t.plot_owned: items.append({"say":"Meet Remedios in the plaza before hiring."})
		else: roster(items,t)
	elif page=="Shipping" and t.civic.get("shipping",false):
		items=dashboard(g,t)
	else:
		g.section=page
		match page:
			"Ledger":
				items=[ledger(t)]
				g.requests(items)
			"Settlement": items=g.settlement_rows()
			"Skills": g.skills(items)
			"Lab": items=g.lab_rows()
			"Radio": items=g.community.radio_rows()
			"Shipping": g.shipping(items)
	var key=hash(items)
	if not force and signature==key: return
	signature=key
	timers.clear()
	for title in tabs: paint(tabs[title],page==title)
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	for item in items: render(item)
	update_countdowns()

## Render journal items into a fresh column (for the on-foot journal card, which has no panel).
func embed(_act,items):
	var keep=body
	var box=VBoxContainer.new()
	box.add_theme_constant_override("separation",7)
	box.custom_minimum_size.x=560
	box.size_flags_horizontal=SIZE_EXPAND_FILL
	body=box
	for item in items: render(item)
	body=keep
	return box

func village_header(i):
	var bar=PanelContainer.new()
	bar.add_theme_stylebox_override("panel",Paper.sheet(Paper.LABEL_RED if i.get("alert",false) else GREEN,Color.TRANSPARENT,0,7,5))
	body.add_child(bar)
	var line=HBoxContainer.new()
	bar.add_child(line)
	var words=VBoxContainer.new()
	words.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(words)
	label(words,String(i.village).to_upper(),16,CREAM).add_theme_font_override("font",Paper.stencil())
	if i.get("note","")!="": label(words,i.note,12,Color("e8dcc0"))
	var word=i.get("button","Build")
	var b=button(line,word,act.bind({"text":word,"do":i.build}),false,false,("Open the map over "+i.village+" and place buildings") if word=="Build" else "Open the village council")
	b.custom_minimum_size=Vector2(86,34)
	b.size_flags_vertical=SIZE_SHRINK_CENTER

## Hiring: one staff table per village you control, each under its name with a rule between.
func roster(items,t):
	var story=office.main.story
	var co=office.main.company
	var jobs=story.crew_book.job_list()
	items.append({"heading":"Puerto Platanera","note":"%d employed   •   $%d a day"%[t.hired().size(),t.daily_wages()]})
	# Seven jobs fit across the page. Shops, once you have some, get a chart of their own below.
	for at in range(0,jobs.size(),COLUMNS):
		if at>0: items.append({"heading":"Shops","note":"8 am to 8 pm"})
		items.append({"grid":jobs.slice(at,at+COLUMNS),"people":t.present(),"skills":t.civic.xp,"specialists":t.civic.get("specialists",{}),"radios":t.civic.get("radios",0)})
	if co.s.signed and not co.front.occupied:
		var people=[]
		for k in co.north.people.size():
			if not co.north.people[k].has("away"): people.append(k)
		items.append({"heading":"San Plátano","note":"%d of %d jobs filled   •   $%d per worker a day"%[co.north.hired().size(),int(co.s.offer.jobs),int(co.s.offer.wage)]})
		items.append({"north_grid":people})
	items.append({"say":"Each cell shows output, level and daily wage. Hover for perks. Click a guard’s name to choose their post. ★ Talent   •   Green = assigned   •   Gold = suggested. Click to assign; click again to idle.","size":12})
	if not worker.is_empty() and t.present().has(t.person(worker)):
		var p=t.person(worker)
		items.append({"band":p.name+"   /   "+story._doing(p)})
		if p.hired and p.job=="guard": items.append(office.main.campaign.posts(p))
		if p.hired: items.append({"text":"Dismiss "+p.name,"off":p.state=="driving","do":story.crew_book.release.bind(p.id)})

func heading(i):
	body.add_child(HSeparator.new())
	var line=HBoxContainer.new()
	body.add_child(line)
	label(line,String(i.heading).to_upper(),17,GREEN).add_theme_font_override("font",Paper.stencil())
	label(line,i.get("note",""),12,Color("655942"),false)

func north_grid(i):
	var co=office.main.company
	var n=co.north
	var jobs=["farmer","shipper","guard"]
	var grid=GridContainer.new()
	grid.columns=1+jobs.size()
	body.add_child(grid)
	label(grid,"Resident / job",13,GREEN,false).custom_minimum_size.x=126
	for job in jobs:
		var h=label(grid,Town.JOB_NAMES[job]+" · "+str(n.with_job(job).size()),12,GREEN)
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for k in i.north_grid:
		var p=n.people[k]
		var name=label(grid,p.name+"\n"+(Town.JOB_NAMES[p.job] if p.hired else "Available"),12,Paper.INK,false)
		name.custom_minimum_size.x=126
		for job in jobs:
			var lv=n.level(p,job)
			var on=p.hired and p.job==job
			var b=button(grid,"%s\n%sL%d"%["Drives" if job=="shipper" else n.job_output(p,job),"★ " if p.talent==job else "",lv],act.bind({"text":job,"do":co.assign.bind(k,"idle" if on else job)}),on)
			b.add_theme_font_size_override("font_size",12)
			b.size_flags_horizontal=SIZE_EXPAND_FILL

func select_worker(id):
	worker=id
	if office.main.story.card.is_open: office.main.story.card.refresh()
	else: refresh()

func staff_grid(i):
	var t=office.town
	var story=office.main.story
	var crew=story.crew_book
	# Names on the left, jobs beside them, row for row. It all fits: nothing scrolls sideways.
	var both=HBoxContainer.new()
	both.add_theme_constant_override("separation",3)
	body.add_child(both)
	var names=VBoxContainer.new()
	names.add_theme_constant_override("separation",4)
	names.custom_minimum_size.x=112
	both.add_child(names)
	var grid=GridContainer.new()
	grid.columns=i.grid.size()
	grid.add_theme_constant_override("v_separation",4)
	grid.add_theme_constant_override("h_separation",3)
	grid.size_flags_horizontal=SIZE_EXPAND_FILL
	both.add_child(grid)
	var short={"logger":"Timber","shipper":"Sales","botanist":"Botany","recruiter":"Recruit"}
	label(names,"Resident / job",13,GREEN,false).custom_minimum_size.y=ROW_HEAD
	var units={"farmer":"trees","shipper":"pay","guard":"≤ 25 m","logger":"per load","miner":"per load","recruiter":"per day","botanist":"a day","stand":"customers a day"}
	for job in i.grid:
		var h=label(grid,short.get(job,Town.JOB_NAMES[job])+" · "+str(t.with_job(job).size())+"\n"+units.get(job,"per day"),11,GREEN)
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		h.custom_minimum_size=Vector2(CELL,ROW_HEAD)
	for p in i.people:
		var role=Town.JOB_NAMES[p.job] if p.hired else "Available"
		var name_button=button(names,p.name+"\n"+role,select_worker.bind(p.id),worker==p.id)
		name_button.add_theme_font_size_override("font_size",12)
		name_button.clip_text=true
		name_button.custom_minimum_size.y=ROW_CELL
		name_button.tooltip_text=p.name+" • "+story._doing(p)
		for job in i.grid:
			var lv=t.level(p,job)
			var active=p.hired and p.job==job
			var title="%s\n%sL%d%s"%[compact(t.job_output(p,job)),"★ " if p.talent==job else "",lv,"" if p.get("special",false) else " · "+Town.wage_text(Town.wage_at(lv))]
			var why=crew.job_block(p,job)
			var opt={"text":title,"do":crew.assign.bind(p.id,job)}
			var b=button(grid,title,act.bind(opt),active,why!="",(why+"\n" if why!="" else "")+story._job_tip(p,job))
			b.add_theme_font_size_override("font_size",12)
			b.custom_minimum_size=Vector2(CELL,ROW_CELL)
			if not active and not b.disabled and crew.recommended(p,job):
				b.add_theme_stylebox_override("normal",Paper.sheet(Color("ffcf55"),Color("986422"),1,6,3))
			elif not active and not b.disabled:
				b.add_theme_stylebox_override("normal",Paper.sheet(CREAM,Color("ceb98f"),1,6,3))
			b.size_flags_horizontal=SIZE_EXPAND_FILL

	var totals=crew.staffing_totals(i.grid)
	for k in 2:
		for col in totals[k].size():
			var into=names if col==0 else grid
			crew.total_cell(into,totals[k][col],totals[2][col] if k==0 or col==0 else "Daily wages for this job",k==0,col==0)
			into.get_child(-1).custom_minimum_size.y=ROW_TOTAL

## "40% accuracy" → "40%": the unit is already in the heading.
func compact(words):
	var w=String(words)
	return w.get_slice(" ",0)+(" / "+w.get_slice(" / ",1).replace(" ","") if " / " in w else "")

func meter(data):
	var n=int(data[1])
	var goal=int(data[2])
	var color=GREEN if n>=goal else Paper.LABEL_RED
	var line=HBoxContainer.new()
	body.add_child(line)
	label(line,data[0],14,color)
	if goal>0:
		var bar=ProgressBar.new()
		bar.show_percentage=false
		bar.max_value=goal
		bar.value=n
		bar.custom_minimum_size=Vector2(132,8)
		bar.size_flags_vertical=SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background",Paper.sheet(Color("d7caaa"),Color.TRANSPARENT,0,0,4))
		bar.add_theme_stylebox_override("fill",Paper.sheet(color,Color.TRANSPARENT,0,0,4))
		line.add_child(bar)
	label(line,str(n)+(" / "+str(goal) if goal>0 else ""),14,color,false).custom_minimum_size.x=72
	if data.size()>3: label(body,data[3],12,Color("655942"))

func render(i):
	if i.has("custom"):
		var made=i.custom.call(act)
		if made is Control: body.add_child(made)
	elif i.has("chart") or i.has("sea"):
		var chart=preload("res://scripts/ui/sea_chart.gd").new()
		chart.trade=office.town.trade
		chart.custom_minimum_size=Vector2(0,270)
		body.add_child(chart)
	elif i.has("days"): days_table(i)
	elif i.has("yield"): yield_table(i)
	elif i.has("village"): village_header(i)
	elif i.has("heading"): heading(i)
	elif i.has("north_grid"): north_grid(i)
	elif i.has("ledger"): ledger_table(i)
	elif i.has("order"): order_card(i)
	elif i.has("band"):
		var l=label(body,i.band,14,CREAM)
		l.add_theme_stylebox_override("normal",Paper.sheet(Paper.LABEL_RED if i.get("alert",false) else GREEN,Color.TRANSPARENT,0,7,2))
	elif i.has("meter"): meter(i.meter)
	elif i.has("grid"): staff_grid(i)
	elif i.has("headers"):
		for idx in i.rows.size():
			var row=i.rows[idx]
			if i.headers[0]=="Service":
				meter(row)
				continue
			var line=HBoxContainer.new()
			body.add_child(line)
			for j in row.size():
				var cell=VBoxContainer.new()
				cell.size_flags_horizontal=SIZE_EXPAND_FILL
				line.add_child(cell)
				if idx==0: label(cell,i.headers[j],12,Color("756343"))
				label(cell,row[j],13,Paper.LABEL_RED if str(row[j]).begins_with("−") else GREEN)
	elif i.has("say"): label(body,i.say,14,i.get("color",Paper.INK))
	elif i.has("line"):
		var line=HBoxContainer.new()
		body.add_child(line)
		label(line,i.line,13)
		var l=label(line,i.get("value",""),13,GREEN)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		line.tooltip_text=i.get("tip","")
		line.mouse_filter=MOUSE_FILTER_STOP
	elif i.has("row") or i.has("text"):
		if i.get("row","")!="": label(body,i.row+"   "+i.get("tag",""),14,GREEN)
		if i.get("note","")!="": label(body,i.note,13)
		var flow=HFlowContainer.new()
		body.add_child(flow)
		for opt in i.get("buttons",[i]):
			var off=opt.get("off",false)
			var locked=off!="" if off is String else off
			var b=button(flow,opt.text,act.bind(opt),opt.get("on",false),locked,off if off is String and locked else opt.get("tip",""))
			if b.get_combined_minimum_size().x>375:
				b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.x=365

func act(opt):
	if opt.text=="Assign farmers":
		open("Hiring")
		return
	if opt.has("do"): opt["do"].call()
	if office.main.story.card.is_open:   # the same pages embedded in the on-foot journal
		office.main.story.card.refresh()
		return
	if not visible: return
	if page in TABS and office.main.campaign.section!=page: open(office.main.campaign.section)
	else: refresh()

## Shipping, after the notebook sketch: the sea chart, then every contract as a day-by-day table of
## crates sailing and money arriving, the signed ones totalled, then the offers with a Sign button.
const DAYS_SHOWN=6

func fleet_row(run,tr,kind):
	var line=HBoxContainer.new()
	var icon=preload("res://scripts/ui/boat_icon.gd").new()
	icon.kind=kind
	icon.custom_minimum_size=Vector2(88,54)
	line.add_child(icon)
	var info=VBoxContainer.new()
	info.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(info)
	var titles={"schooner":"Wooden cargo schooner","coaster":"Coastal steamer","freighter":"Steel tramp freighter","liner":"Great White liner"}
	var routes={"schooner":"Havana & Miami","coaster":"Adds New Orleans & Houston","freighter":"Adds New York & Boston","liner":"Adds Liverpool"}
	var count=tr.fleet().count(kind)
	var live=tr.data().fleet.has(kind)
	label(info,titles[kind]+("   × %d"%count if live else "   /   Preview"),14,GREEN)
	label(info,routes[kind],12)
	if kind=="schooner" and tr.town.civic.get("free_starter",false):
		label(info,"Your first schooner is free and already in your fleet.",12,GREEN)
	if live:
		label(info,"%d crates  •  %s  •  +%d prestige"%[tr.hold_size(kind),"1 day each way" if kind=="schooner" else "2 days to the Gulf, 1 to Havana & Miami",tr.data().fleet[kind].prestige],12)
		var actions=HFlowContainer.new()
		info.add_child(actions)
		var price=tr.boat_price(kind)
		if price:
			var buy={"text":("Buy another $%d" if kind=="schooner" and count else "Buy $%d")%price,"do":tr.buy_boat.bind(kind)}
			button(actions,buy.text,run.bind(buy),false,tr.town.money<price)
		if count and tr.boats()>1:
			var i=tr.fleet().rfind(kind)
			var reason=tr.sale_problem(i)
			var sell={"text":"Sell $%d"%tr.resale(i) if tr.resale(i) else "Retire free starter","do":tr.sell_boat.bind(i)}
			button(actions,sell.text,run.bind(sell),false,reason!="",reason)
	return line

func dashboard(g,t):
	var tr=t.trade
	var active=tr.open_contracts()
	var plan=tr.capacity_plan()
	var rows=[{"sea":true}]
	rows.append(yield_plan(t,plan))
	rows.append({"band":"Boats   /   %d of 6   •   %d fleet prestige   •   %d partner slots"%[tr.boats(),tr.prestige(),t.civic.get("partners",0)]})
	rows.append({"say":"Boats leave at noon and land at noon. Each takes one order per sailing and adds two contract slots. Spare boats help with larger orders. Partner share %d%%."%(5*t.civic.get("partners",0))})
	for kind in tr.CLASSES: rows.append({"custom":fleet_row.bind(tr,kind)})
	rows.append({"band":"Existing contracts    /    %d of %d slots    •    next sailing %s"%[active.size(),tr.slots(),Paper.when(tr.next_sailing())]})
	if active.size()>=tr.slots(): rows.append({"say":tr.berth_problem({}),"color":Paper.LABEL_RED})
	if active.is_empty(): rows.append({"say":"No signed contracts."})
	var total_ship=[]
	var total_pay=[]
	for k in DAYS_SHOWN:
		total_ship.append(0)
		total_pay.append(0)
	for o in active:
		var table=contract_table(o,plan[o.id],true,rows[1])
		for k in DAYS_SHOWN:
			total_ship[k]+=table.ship[k]
			total_pay[k]+=table.pay[k]
		rows.append(table)
	if active.size()>1:
		rows.append({"days":true,"title":"Total","sub":"All signed contracts","ship":total_ship,"pay":total_pay,"good":true,"total":true})
	rows.append({"band":"Available contracts   /   %d new tomorrow"%(t.day+1+int(tr.owned.has("wire")))})
	var lesson=g.c.get("briefed",false) and active.is_empty() and not tr.contracts.any(func(o):return o.state=="done")
	var offers=tr.offers.duplicate()
	if lesson:
		offers=offers.filter(func(o):return not o.get("starter",false))
		offers.push_front(g.starter_preview())
	for o in offers:
		var fit=tr.capacity_plan(o)[o.id]
		if o.id==-1 and not g.staffed(): fit.reason="Need a farmer and two guards"
		rows.append(contract_table(o,fit,false,rows[1]))
	if offers.is_empty(): rows.append({"say":"No offers on the board. A new telegram arrives each morning."})
	rows.append({"band":"Improvements"})
	for u in tr.upgrades():
		var have=tr.owned.has(u.id)
		var why=tr.upgrade_problem(u.id)
		rows.append({"row":"%s   $%d"%[u.name,int(u.cost)],"note":String(u.text),"buttons":[{"text":"Owned" if have else "Buy","on":have,"off":why if not have and why!="" else have,"do":tr.buy_upgrade.bind(u.id)}]})
	return rows

## Crates you should have each day: what ripens, plus what is left from the day before, less what
## signed contracts send out.
func yield_plan(t,plan):
	var grown=t.trade.daily_yield(DAYS_SHOWN)
	var out=[]
	var carried=[]
	var left=[]
	for k in DAYS_SHOWN: out.append(0)
	for o in t.trade.open_contracts():
		for sail in plan[o.id].get("ships",{}):
			var k=floori(float(sail)/1440.)+1-t.day
			if k>=0 and k<DAYS_SHOWN: out[k]+=int(plan[o.id].ships[sail])
	var have=0
	for at in ["store","loose","cart","hands","ship"]: have+=t.count(at)
	var stand=Town.Shops.stand_crates(t)
	var shop=[]
	for k in DAYS_SHOWN:
		carried.append(have)
		var sold=mini(stand if k>0 else (Town.Shops.wanted(t) if stand>0 else 0),maxi(0,have+int(grown[k])-out[k]))
		shop.append(sold)
		have=have+int(grown[k])-out[k]-sold
		left.append(have)
	return {"yield":true,"shop":shop if stand>0 else [],"grown":grown,"carried":carried,"out":out,"left":left}

func yield_table(i):
	var box=PanelContainer.new()
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("fbf1cf"),Color("b8862b"),2,6,6))
	body.add_child(box)
	var column=VBoxContainer.new()
	box.add_child(column)
	label(column,"Expected banana crates",15,Color("6b4a0c")).add_theme_font_override("font",Paper.stencil())
	label(column,"What you'll have by noon each day, when the boats sail.",11,Color("756343"))
	var grid=GridContainer.new()
	grid.columns=1+DAYS_SHOWN
	grid.add_theme_constant_override("h_separation",4)
	column.add_child(grid)
	label(grid,"",11,GREEN,false).custom_minimum_size.x=128
	for k in DAYS_SHOWN:
		var h=label(grid,"Today" if k==0 else "Day %d"%(office.town.day+k),12,Color("756343"))
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var ink=Color("4d4535")
	var lines=[["Expected yield",i.grown,"+",ink],["Carried over",i.carried,"+",ink],["Contracts",i.out,"−",Color("982e22")],["Left over",i.left,"",GREEN]]
	if not i.shop.is_empty(): lines.insert(3,["Banana stand",i.shop,"−",Color("982e22")])
	for line in lines:
		var total=line[0]=="Left over"
		label(grid,line[0],13 if total else 12,line[3],false)
		for v in line[1]:
			var words=str(v) if total else ((line[2]+str(v)) if v>0 else "0")
			var cell=label(grid,words,14 if total else 12,(Paper.LABEL_RED if v<0 else line[3]) if total or v>0 else Color("a39577"))
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

## One contract as the notebook's table: crates sailing each day and the payment day.
## The Ledger: a profit-and-loss sheet for today and the next four days. Today mixes what has
## happened with what is still due before midnight; later days are the forecast.
const LEDGER_DAYS=5

func ledger(t):
	var tr=t.trade
	var co=office.main.company
	var league=co.competition
	var today=t.day
	var books=t.summary()
	var paid_today=t.paid_day==today
	var zero=func():
		var a=[]
		for k in LEDGER_DAYS: a.append(0)
		return a
	var day_of=func(minute): return floori(float(minute)/1440.)+1-today
	var coming_in=0     # still to arrive before midnight
	var going_out=0     # still to pay before midnight
	var revenue=[]
	var landing=zero.call()   # contract money by day, for the partners' 5%
	var sold=zero.call()
	sold[0]=int(books.sales)
	revenue.append(["Banana sales",sold])
	var plan=tr.capacity_plan()
	for o in tr.open_contracts():
		var row=plan[o.id]
		var cells=zero.call()
		if row.reason=="" and row.eta>0:
			var k=day_of.call(row.eta)
			if k>=0 and k<LEDGER_DAYS:
				cells[k]=tr.total(o)-int(o.get("paid",0))
				landing[k]+=cells[k]
				sold[k]+=cells[k]
				if k==0: coming_in+=cells[0]
		# Already counted in the line above: these show where the money comes from.
		revenue.append(["%s%s"%[o.city," contract, expected" if row.reason=="" else " contract, will miss"],cells,true])
	var loot=zero.call()
	loot[0]=int(books.finds)
	revenue.append(["Loot",loot])
	var expenses=[]
	var partners=int(t.civic.get("partners",0))
	if partners>0:
		var cut=zero.call()
		for k in LEDGER_DAYS: cut[k]=roundi(landing[k]*.05*partners)
		going_out+=cut[0]
		expenses.append(["Partner villages (5% each)",cut])
	var payroll=zero.call()
	var crew=t.daily_wages()
	for k in LEDGER_DAYS: payroll[k]=crew
	if not paid_today:
		payroll[0]=t.wages_due()
		going_out+=payroll[0]
	expenses.append(["Payroll  (%d workers)"%t.hired().size(),payroll])
	if co.s.signed:
		var north=zero.call()
		for k in LEDGER_DAYS: north[k]=co.north.hired().size()*int(co.s.offer.wage)
		if not paid_today:
			north[0]=co.payroll_due()
			going_out+=north[0]
		expenses.append(["San Plátano payroll",north])
	if league.active:
		var heroes=zero.call()
		for h in league.s.heroes:
			if h.owner!=0 or league.gone(h): continue
			for k in LEDGER_DAYS: heroes[k]+=ceili(league.salary(h)-.001)
			if int(h.hired)>=league.co.clock.day: heroes[0]-=ceili(league.salary(h)-.001)   # first pay is tomorrow
		if league.s.paid!=league.co.clock.day: going_out+=heroes[0]
		expenses.append(["Specialist salaries",heroes])
		if int(league.s.back)>0:
			var back=zero.call()
			back[0]=int(league.s.back)
			going_out+=back[0]
			expenses.append(["Unpaid specialist salaries",back])
	var bought=zero.call()
	bought[0]=int(books.invested)+int(books.materials)+int(books.suckers)+int(books.mishap)+int(books.dividends)
	expenses.append(["Settlement purchases",bought])
	var income=zero.call()
	var spend=zero.call()
	for row in revenue:
		if row.size()>2: continue
		for k in LEDGER_DAYS: income[k]+=row[1][k]
	for row in expenses:
		for k in LEDGER_DAYS: spend[k]+=row[1][k]
	var profit=zero.call()
	var cash=zero.call()
	# Today: cash in hand, plus what still arrives before midnight, less what is still to be paid.
	var running=t.money+coming_in-going_out
	for k in LEDGER_DAYS:
		profit[k]=income[k]-spend[k]
		if k>0: running+=profit[k]
		cash[k]=running
	return {"ledger":true,"today":today,"revenue":revenue,"expenses":expenses,"income":income,"spend":spend,"profit":profit,"cash":cash,"goods":goods(t)}

## What you own besides cash, each priced at what it would fetch or cost to replace.
func goods(t):
	var rows=[]
	var stock=t.stock
	var prices=Town.data().money
	if stock:
		for id in ["wood","stone","scrap_metal","cloth","leather"]:
			var n=stock.count(id)
			if n>0: rows.append([stock.display_name(id),n,n*int(prices.get(id,1))])
	var crate=t.trade.spot_price()
	var crates=t.count("store")+t.count("loose")+t.count("cart")
	if crates>0: rows.append(["Banana crates",crates,crates*crate])
	var player=office.main.survivor
	if player:
		var shots=int(player.ammo.get("bananas",0))
		if shots>0: rows.append(["Loose bananas",shots,roundi(float(shots)*crate/float(t.shots_per_crate()))])
		for w in player.weapons:
			var recipe=Town.data().recipes.get(String(w.id),{})
			var value=0
			for m in recipe.get("cost",{}): value+=int(recipe.cost[m])*int(prices.get(m,1))
			rows.append([String(w.id).capitalize().replace("38 ",".38 "),1,value if value>0 else 10])
	var c=office.main.campaign.c
	for item in [["watch","Pocket watches",2],["necklace","Necklaces",3]]:
		var n=int(c.get(item[0],0))
		if n>0: rows.append([item[1],n,n*item[2]])
	return rows

func ledger_table(i):
	var grid=GridContainer.new()
	grid.columns=1+LEDGER_DAYS
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",3)
	body.add_child(grid)
	var head=label(grid,"",12,GREEN,false)
	head.custom_minimum_size.x=168
	for k in LEDGER_DAYS:
		var h=label(grid,("Today" if k==0 else "Day %d"%(i.today+k)),12,GREEN)
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var money=func(v,sign_it=false):
		if v==0: return "—"
		return Paper.dollars(v) if sign_it else "$%d"%v
	var section=func(title,rows,total,ink):
		var t=label(grid,title,14,ink,false)
		t.add_theme_font_override("font",Paper.stencil())
		for k in LEDGER_DAYS:
			var c=label(grid,money.call(total[k]),14,ink)
			c.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		for row in rows:
			var part=row.size()>2
			var name=label(grid,("        " if part else "    ")+row[0],11 if part else 12,Color("84785c") if part else Color("4d4535"),false)
			name.clip_text=true
			name.custom_minimum_size.x=168
			for k in LEDGER_DAYS:
				var c=label(grid,money.call(row[1][k]),11 if part else 12,Color("84785c") if part and row[1][k]!=0 else (Color("4d4535") if row[1][k]!=0 else Color("b0a283")))
				c.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	section.call("REVENUE",i.revenue,i.income,GREEN)
	section.call("EXPENSES",i.expenses,i.spend,Color("8a3a1c"))
	for k in 2:
		var title=["PROFIT","CASH"][k]
		var values=[i.profit,i.cash][k]
		var t=label(grid,title,15,Paper.INK,false)
		t.add_theme_font_override("font",Paper.stencil())
		for v in values:
			var c=label(grid,Paper.dollars(v) if k==0 else "$%d"%v,15,Paper.LABEL_RED if v<0 else GREEN)
			c.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	assets_table(i)

## Below the income statement: goods on hand and their value, then cash + goods = total assets.
func assets_table(i):
	body.add_child(HSeparator.new())
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",3)
	body.add_child(grid)
	var cell=func(words,pt,ink,right=false,font=false):
		var l=label(grid,words,pt,ink,right)
		if right: l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		else: l.custom_minimum_size.x=168
		if font: l.add_theme_font_override("font",Paper.stencil())
		return l
	var ink=Color("4d4535")
	cell.call("WHAT YOU OWN",14,GREEN,false,true)
	cell.call("Count",12,GREEN,true)
	cell.call("Value",12,GREEN,true)
	var cash=office.town.money
	cell.call("    Cash on hand",12,ink)
	cell.call("",12,ink,true)
	cell.call("$%d"%cash,12,ink,true)
	var worth=0
	for row in i.goods:
		worth+=int(row[2])
		cell.call("    "+row[0],12,ink)
		cell.call(str(row[1]),12,ink,true)
		cell.call("$%d"%row[2],12,ink,true)
	cell.call("GOODS",14,Paper.INK,false,true)
	cell.call("",12,Paper.INK,true)
	cell.call("$%d"%worth,14,GREEN,true)
	cell.call("TOTAL ASSETS",15,Paper.INK,false,true)
	cell.call("",12,Paper.INK,true)
	cell.call("$%d"%(cash+worth),15,GREEN if cash+worth>=0 else Paper.LABEL_RED,true)

func contract_table(o,plan,active,crop={}):
	var tr=office.town.trade
	var today=office.town.day
	var ship=[]
	var pay=[]
	for k in DAYS_SHOWN:
		ship.append(0)
		pay.append(0)
	for sail in plan.get("ships",{}):
		var k=floori(float(sail)/1440.)+1-today
		if k>=0 and k<DAYS_SHOWN: ship[k]+=int(plan.ships[sail])
	var good=plan.reason==""
	if good and plan.eta>0:
		var k=floori(float(plan.eta)/1440.)+1-today
		if k>=0 and k<DAYS_SHOWN: pay[k]+=tr.total(o)-int(o.get("paid",0))
	# Short? On the last sailing, show what's still needed and (in brackets) what you'll have by then.
	var short={}
	var last=floori(tr.last_sailing(o)/1440.)+1-today
	if not good and last>=0 and last<DAYS_SHOWN and tr.next_sailing()<=tr.last_sailing(o)+1. and not crop.is_empty():
		var need=tr.still_needed(o) if active else int(o.crates)
		for k in last: need-=ship[k]
		var have=int(ship[last]) if active else maxi(0,int(crop.left[last]))
		if have<need: short[last]=[need,have]
	var at_sea=0
	for v in tr.voyages:
		if int(v.contract)==int(o.id): at_sea+=int(v.good)
	var sub=tr.requirement(o)+"\n"+"%s   •   %s"%[tr.sum_text(o),tr.terms(o)]
	if o.get("strain","")!="": sub+="   •   "+o.strain+" only"
	if active: sub+="   •   %d landed, %d at sea"%[o.landed,at_sea]
	var status=("On track: paid "+Paper.when(plan.eta) if active else "Fits: paid "+Paper.when(plan.eta)) if good and plan.eta>0 else plan.reason+("   •   This contract will fail. Tear it up so the galley can buy again." if active and tr.loading!=0 else "")
	var button={}
	if active:
		if not good and tr.loading!=0: button={"text":"Tear up","do":tr.cancel.bind(o.id),"tip":"Cancel this contract. The buyer pays for what already landed, and your reputation drops."}
		elif tr.still_needed(o)>0: button={"text":"Loading" if tr.loading==o.id else "Load first","on":tr.loading==o.id,"do":tr.set_loading.bind(o.id)}
	else:
		var starter=o.id==-1
		var problem="" if starter else tr.sign_problem(o.id)
		button={"text":"Sign and load" if starter else "Sign","off":(not office.main.campaign.staffed()) if starter else problem!="","tip":problem,"do":office.main.campaign.sign_lesson if starter else tr.accept.bind(o.id)}
		if problem!="": status="Can't sign yet: "+problem
	return {"days":true,"title":"Platanera → %s   /   %s"%[o.city,o.buyer],"sub":sub,"status":status,"good":good,"ship":ship,"pay":pay,"short":short,"button":button}

func days_table(i):
	var box=PanelContainer.new()
	var good=i.get("good",true)
	var ink=GREEN if good else Color("982e22")
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("efe6cc") if i.get("total",false) else (Color("e9f1e2") if good else Color("fbe5da")),ink,1,6,6))
	body.add_child(box)
	var column=VBoxContainer.new()
	box.add_child(column)
	var top=HBoxContainer.new()
	column.add_child(top)
	label(top,i.title,14,ink)
	if not i.get("button",{}).is_empty():
		var opt=i.button
		var b=button(top,opt.text,act.bind(opt),opt.get("on",false),opt.get("off",false),opt.get("tip",""))
		b.size_flags_horizontal=SIZE_SHRINK_END
	label(column,i.sub,12,Color("4d4535"))
	var grid=GridContainer.new()
	grid.columns=1+DAYS_SHOWN
	grid.add_theme_constant_override("h_separation",4)
	column.add_child(grid)
	label(grid,"",11,ink,false).custom_minimum_size.x=128
	var today=office.town.day
	for k in DAYS_SHOWN:
		var h=label(grid,"Today" if k==0 else "Day %d"%(today+k),12,Color("756343"))
		h.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for line in [["Banana shipments\n(crates)",i.ship,false],["Revenue",i.pay,true]]:
		label(grid,line[0],12,ink,false)
		for k in line[1].size():
			var v=line[1][k]
			var words=("$%d"%v if line[2] else str(v)) if v>0 else "0"
			var lack=[] if line[2] else i.get("short",{}).get(k,[])
			if not lack.is_empty(): words="%d (%d)"%lack
			var loud=v>0 or not lack.is_empty()
			var cell=label(grid,words,13 if loud else 12,ink if loud else Color("a39577"))
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			if not lack.is_empty():
				cell.tooltip_text="%d crates still needed. You should have %d by then."%lack
				cell.mouse_filter=MOUSE_FILTER_STOP
	if i.has("status"): label(column,i.status,12,ink)

func order_card(i):
	var o=i.order
	var row=i.plan
	var tr=office.town.trade
	var good=row.reason==""
	var ink=GREEN if good else Color("982e22")
	var box=PanelContainer.new()
	box.add_theme_stylebox_override("panel",Paper.sheet(Color("e2efdc") if good else Color("fbe1d6"),ink,1,8,3))
	body.add_child(box)
	var column=VBoxContainer.new()
	box.add_child(column)
	var top=HBoxContainer.new()
	column.add_child(top)
	label(top,o.city+"   /   "+o.buyer,14,ink)
	label(top,"$%d"%tr.total(o),17,ink,false)
	var facts="%d crates × $%d   •   %s"%[o.crates,o.price,o.get("strain","Standard fruit")]
	if i.active: facts+="   •   %d delivered   •   %d still to ship"%[o.landed,tr.still_needed(o)]
	label(column,facts,13)
	var bottom=HBoxContainer.new()
	column.add_child(bottom)
	var desc=VBoxContainer.new()
	desc.size_flags_horizontal=SIZE_EXPAND_FILL
	bottom.add_child(desc)
	var message=label(desc,row.reason,13,ink)
	if good:
		timers.append({"label":message,"eta":row.eta,"active":i.active})
	var timeline=tr.terms(o)+"   /   Last ship "+Paper.when(tr.last_sailing(o))
	if not i.active and o.has("expires"): timeline+="   /   Sign by "+Paper.when(minf(o.expires,tr.last_sailing(o)))
	label(desc,timeline,12)
	if i.active:
		if tr.still_needed(o)>0:
			button(bottom,"Loading" if tr.loading==o.id else "Load",act.bind({"text":"Load","do":tr.set_loading.bind(o.id)}),tr.loading==o.id)
		else: label(bottom,"At sea",13,ink,false)
	else:
		var starter=o.id==-1
		var disabled=not office.main.campaign.staffed() if starter else tr.sign_problem(o.id)!=""
		var action=office.main.campaign.sign_lesson if starter else tr.accept.bind(o.id)
		button(bottom,"Sign and load" if starter else "Sign",act.bind({"text":"Sign","do":action}),false,disabled)

func update_countdowns():
	for entry in timers:
		var remaining=ceili(maxf(0,entry.eta-office.town.trade.now()))
		entry.label.text=("On track" if entry.active else "Fits") + "   •   Est. pay in %dh %02dm   •   "%[remaining/60,remaining%60]+Paper.when(entry.eta)
