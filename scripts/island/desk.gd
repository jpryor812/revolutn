extends CanvasLayer
## Paused island journal. Each action runs the same transaction used by the
## on-foot builder and the rival companies. Only navigation state lives here.
const P=preload("res://scripts/ui/paper.gd")
const Stock=preload("res://scripts/ui/stock_plate.gd")
const Ship=preload("res://scripts/ui/boat_icon.gd")
const Cart=preload("res://scripts/estate/haul_icon.gd")
const GREEN=Color("104b40")
const TEAL=Color("197364")
const RED=Color("a23222")
const GOLD=Color("ffdb68")
const WHITE=Color("fffaf0")
const MINT=Color("dcece4")
const MUTE=Color("54605a")
const PAGES=["Ledger","Staff","Contracts","Fleet","Research","Scouts","Companies","Night","Help"]
const KEYS={KEY_L:"Ledger",KEY_J:"Staff",KEY_O:"Contracts",KEY_F:"Fleet",KEY_U:"Research",KEY_M:"Scouts",KEY_I:"Scouts",KEY_K:"Scouts",KEY_N:"Companies",KEY_Y:"Night"}
var g
var f:
	get: return g.firms[0]
var e:
	get: return g.economy
var market:
	get: return g.market
var scout:
	get: return g.outreach
var page="Ledger"
var forecast
var forward
var night_button
var content=VBoxContainer.new()
var tabs=HBoxContainer.new()
var scroll=ScrollContainer.new()
var mast
var balance
var message
var recruit="farmer"
var confirmation=""
var revision=0
var manifest=[]
var shipping_alert=""
var next_payout=""

func setup(game):
	g=game
	name="CompanyJournal"
	layer=40
	process_mode=Node.PROCESS_MODE_ALWAYS
	hide()
	var shade=ColorRect.new()
	shade.color=Color("101d2394")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame=PanelContainer.new()
	shade.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left=-572
	frame.offset_right=572
	frame.offset_top=-389
	frame.offset_bottom=389
	var paper=P.sheet(P.LEDGER,Color("182c24"),2,0,6)
	paper.shadow_size=15
	paper.shadow_offset=Vector2(5,8)
	paper.shadow_color=Color("10171466")
	frame.add_theme_stylebox_override("panel",paper)
	var col=stack(frame,true,0)
	var header=stack(sheet(col,GREEN,19),false,18)
	mast=word(header,"",25,WHITE,P.stencil(),true)
	balance=word(header,"",21,GOLD,P.typed_bold())
	action(header,"Return    Esc",close,false,true)
	var stripe=ColorRect.new()
	stripe.color=GOLD
	stripe.custom_minimum_size.y=4
	col.add_child(stripe)
	col.add_child(tabs)
	tabs.add_theme_constant_override("separation",3)
	var body=sheet(col,P.LEDGER,20)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	scroll.add_theme_constant_override("scrollbar_h_separation",10)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	scroll.add_child(content)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",7)
	var footer=stack(sheet(col,Color("e9dfc1"),12),false,15)
	message=word(footer,"",16,GREEN,null,true)
	forward=action(footer,"T    Next step",next_step,false,true)
	night_button=action(footer,"Y    Night",open.bind("Night"))

func open(title):
	page=title if title in PAGES else "Ledger"
	confirmation=""
	show()
	refresh(true)

func close():
	hide()
	g.set_modal(false)
	g.changed()

func jump(group,key):
	close()
	g.builder.open(group,key)

func next_step():
	close()
	g.next_step()

func handle(event):
	if not (event is InputEventKey and event.pressed and not event.echo): return false
	var code=event.physical_keycode
	if code in KEYS: open(KEYS[code])
	elif code==KEY_F5: save()
	elif code==KEY_B:
		close()
		g.builder.open()
	elif code==KEY_T: next_step()
	else: return false
	return true

func clear(parent):
	for c in parent.get_children():
		parent.remove_child(c)
		c.queue_free()

func refresh(reset=false):
	revision+=1
	var y=0 if reset else scroll.scroll_vertical
	clear(tabs)
	clear(content)
	mast.text=f.name+"    /    "+page
	balance.text="Day %d    %s      %s"%[g.day,g.clock_text(),P.dollars(f.cash)]
	message.text="B   Build      F5   Save"
	forward.visible=page!="Night" and g.turns.phase=="Planning" and g.turns.step<5
	forward.text="T    "+g.turns.guide()
	night_button.visible=page!="Night"
	night_button.text="Y    Night" if g.turns.phase=="Planning" else "Y    Orders"
	forecast=null
	if page in ["Ledger","Contracts"] or f.orders.any(func(o):return o.state=="signed"):
		forecast=preload("res://scripts/island/forecast.gd").new()
		forecast.project(g,f)
	review_freight()
	for title in PAGES:
		var b=action(tabs,title,open.bind(title),false,title!=page)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y=49
		var key=KEYS.find_key(title)
		b.tooltip_text=title+"   /   "+OS.get_keycode_string(key) if key else "Controls and saved games"
		if title=="Staff" and f.points:
			b.text+="  •"
			b.tooltip_text+="\n"+quantity(f.points,"founder skill point")+" to spend"
		if title=="Contracts" and shipping_alert:
			b.text+="  !"
			b.tooltip_text+="\n"+shipping_alert
			b.add_theme_color_override("font_color",GOLD if title==page else RED)
		if title=="Companies": b.tooltip_text+="\nStandings and recent notifications"
	match page:
		"Ledger": ledger()
		"Staff": staff()
		"Contracts": contracts()
		"Fleet": fleet()
		"Scouts": contacts()
		"Research": research()
		"Companies": companies()
		"Night": night_plan()
		"Help": help()
	scroll.scroll_vertical=y
	restore_scroll.call_deferred(y,revision)

func restore_scroll(at,stamp):
	if stamp==revision: scroll.scroll_vertical=at

func transact(callback,success):
	var ok=callback.call()
	g.changed()
	refresh()
	message.text=success if ok else "Could not complete this action. Check the requirements."

func sheet(parent,color,pad=10,border=Color.TRANSPARENT):
	var panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",P.sheet(color,border,1 if border.a>0 else 0,pad,3))
	parent.add_child(panel)
	return panel

func stack(parent,vertical=false,gap=10):
	var box=VBoxContainer.new() if vertical else HBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func word(parent,words,points=17,tint=P.INK,font=null,expand=false):
	var label=P.label(str(words),points,tint,font if font else ThemeDB.fallback_font)
	label.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if expand:
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label

func button_style(b,secondary=false):
	b.custom_minimum_size.y=41
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("normal",P.sheet(MINT if secondary else GREEN,Color.TRANSPARENT,0,14,3))
	b.add_theme_stylebox_override("hover",P.sheet(TEAL,Color.TRANSPARENT,0,14,3))
	b.add_theme_stylebox_override("pressed",P.sheet(GREEN,GOLD,2,12,3))
	b.add_theme_stylebox_override("disabled",P.sheet(Color("e0e5de"),Color.TRANSPARENT,0,14,3))
	b.add_theme_stylebox_override("focus",P.sheet(Color.TRANSPARENT,GOLD,2,0,3))
	b.add_theme_color_override("font_color",GREEN if secondary else WHITE)
	b.add_theme_color_override("font_disabled_color",MUTE)
	b.add_theme_color_override("font_hover_color",WHITE)
	b.add_theme_color_override("font_focus_color",GREEN if secondary else WHITE)

func action(parent,caption,callback,blocked=false,secondary=false):
	var b=Button.new()
	button_style(b,secondary)
	b.text=caption
	b.disabled=blocked
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func picker(parent,items,selected,callback):
	var pick=OptionButton.new()
	button_style(pick)
	for item in items: pick.add_item(item)
	pick.select(selected)
	pick.item_selected.connect(callback)
	parent.add_child(pick)
	return pick

func metrics(entries):
	var row=stack(content,false,7)
	for entry in entries:
		var bg=sheet(row,Color("eee3c5"),14)
		bg.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var line=stack(bg)
		if entry.size()>2: line.add_child(Stock.new(entry[2]))
		var col=stack(line,true,0)
		word(col,entry[0],15,MUTE)
		word(col,entry[1],22,GREEN,P.typed_bold())

func section(title,detail=""):
	var row=stack(content)
	row.custom_minimum_size.y=37
	word(row,title,21,GREEN,P.stencil())
	word(row,detail,16,MUTE,null,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return row

func row(index=0):
	return stack(sheet(content,WHITE if index%2==0 else Color("f4eacf"),10))

func cells(values,widths,index=0,accent=false):
	var line=stack(sheet(content,MINT if accent else WHITE if index%2==0 else Color("f5ecd5"),12))
	for i in values.size():
		var label=word(line,values[i],16,GREEN if accent else P.INK,null,widths[i]==0)
		if widths[i]:
			label.custom_minimum_size.x=widths[i]
			label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return line

func set_job(index,w):
	transact(e.assign.bind(f,w,g.jobs[index]),w.name+"   •   "+g.jobs[index].capitalize())

func change_focus(w):
	w.focus="specialist" if w.focus=="village" else "village"
	g.changed()
	refresh()
	message.text=w.name+" is looking for a "+w.focus

func hire():
	transact(e.hire.bind(f,recruit),"New hire   •   "+recruit.capitalize())

func quantity(n,noun):
	return "%d %s"%[n,noun if n==1 else noun+"s"]

func benefit(job):
	var team=g.skill(f,job)
	match job:
		"farmer": return "+%d%% yield   •   Runs carts"%e.yield_percent(f)
		"guard": return "%d damage per guard shot"%(15+team*2) if g.worker(f,job) else "Assign a guard to defend"
		"botanist": return "%d points / lab each day"%(4+2*team)
		"scout": return "Find villages and specialists"
		"sales": return "+%d%% on new quotes"%team
		"recruiter": return "$%d per hire"%e.hire_cost(f)
		"logger": return "+%d wood per day"%team
		"miner": return "+%d stone and metal per day"%team
	return ""

func staff():
	var people=f.workers.size()+1
	metrics([["Crew + founder",people],["Beds","%d / %d"%[e.beds(f),people]],["Food","%d / %d"%[e.food(f),people]],["Water","%d / %d"%[e.water(f),people]],["Wages","$%d/day"%e.wages(f)]])
	if e.warning(f): word(content,e.warning(f)+"   •   Someone will move to the happier neighbor.",16,RED)
	section("Crew assignments","Select a cell to change jobs. Click a scout’s name to switch targets.")
	var roster=GridContainer.new()
	roster.columns=g.jobs.size()+1
	roster.add_theme_constant_override("h_separation",4)
	content.add_child(roster)
	word(roster,"Resident / job",15,GREEN,P.typed_bold()).custom_minimum_size.x=167
	for job in g.jobs:
		var n=f.workers.filter(func(w):return w.job==job).size()
		var label=word(roster,job.capitalize()+" · "+str(n),14,GREEN)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for w in f.workers:
		var name=w.name+(" ★" if w.get("specialist",false) else "")
		var label
		if w.job=="scout":
			label=action(roster,name+"\nFind "+w.focus,change_focus.bind(w))
			label.add_theme_font_size_override("font_size",14)
		else:
			label=word(roster,name+"\n"+w.job.capitalize(),15,GREEN)
		label.clip_text=true
		label.tooltip_text=name+"   •   "+("Recovering" if w.get("down",0.)>g.combat.time() else "%d / %d job XP"%[w.xp,w.levels[w.job]+1])
		label.mouse_filter=Control.MOUSE_FILTER_STOP
		for i in g.jobs.size():
			var job=g.jobs[i]
			var level=w.levels[job]
			var pay=e.wage({"levels":w.levels,"job":job})
			var effect=["+%d%% yield"%level,"+%d hit"%(2*level),"+%d pts"%(level*2),"−%.1f days"%(level*.5),"+%d%% sale"%level,"−$%d hire"%(2*level),"+%d wood"%level,"+%d each"%level][i]
			var cell=action(roster,effect+"\nL%d · $%d"%[level,pay],set_job.bind(i,w),false,w.job!=job)
			cell.set_meta("worker",w.id)
			cell.set_meta("job",job)
			cell.clip_text=true
			cell.custom_minimum_size=Vector2(104,50)
			cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			cell.add_theme_font_size_override("font_size",14)
			cell.tooltip_text="%s   •   %s   •   $%d per day"%[name,job.capitalize(),pay]
			if job=="farmer": cell.tooltip_text+="\nRuns a cart and keeps the harvest bonus."
	var blocked=e.hire_problem(f)
	var bar=row()
	word(bar,blocked if blocked else "Recruit through your beacon",17,RED if blocked else GREEN,null,true)
	if blocked.begins_with("Build a"):
		action(bar,"Build",jump.bind("Utilities","generator" if not g.count(f,"generator") else "radio_post"))
	picker(bar,g.jobs.map(func(j):return j.capitalize()),g.jobs.find(recruit),func(i):recruit=g.jobs[i])
	action(bar,"Hire   $%d"%e.hire_cost(f),hire,blocked!="")
	section(g.founder+"   /   Founder skills","Level %d    •    %d / %d XP    •    %s to spend"%[f.level,f.xp,f.level*20,quantity(f.points,"point")])
	var grid=GridContainer.new()
	grid.columns=4
	content.add_child(grid)
	for job in g.jobs:
		var can_raise=f.points>0 and f.levels[job]<10
		var caption=job.capitalize()+"    Lv %d    •    Team %d"%[f.levels[job],g.skill(f,job)]+("   +" if can_raise else "")
		var b=action(grid,caption+"\n"+benefit(job),transact.bind(g.level_up.bind(f,job),"Increased "+job+" skill"),not can_raise)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size",14)
		if can_raise: b.tooltip_text="Spend 1 point to raise your "+job+" skill by 1 level"
	word(content,"The founder supports every job. Farmers also run carts. Wood, stone and metal cover up to half the cost of repairs.",16,MUTE)

func ledger():
	var payments=[]
	var totals=f.get("accounts",{}).get(g.day,[0,0])
	var income=totals[0]
	var spent=-totals[1]
	for a in g.events:
		if a.company!=0: continue
		payments.append(a)
		if payments.size()==32: break
	metrics([["Received today",P.dollars(income)],["Spent today",P.dollars(spent)],["Net change",P.dollars(income-spent)],["Payroll tonight",P.dollars(e.wages(f)+f.back_pay)]])
	if g.turns.recap: word(content,g.turns.recap,16,GREEN)
	section("Company ledger","Signed contracts at midpoint prices   •   Includes today’s transactions")
	forecast.render(content,g,f,false)
	var damage=g.land.damage_report(f)
	if damage.damaged:
		var summary="%d damaged   •   %d disabled   •   $%d after materials"%[damage.damaged,damage.disabled,damage.cash]
		if e.capacity(f)>0 and not e.route(f): summary+="   •   Dock disconnected"
		var bar=section("Repairs",summary)
		action(bar,"Repair",jump.bind("Land","repair"))
	section("Supply chain","Pier crates use storage. More storage and larger ships unlock bigger offers at day close.")
	var count=f.buildings.filter(func(b):return b.key=="dirt" and b.planted and b.hp>0).size()
	var farmers=f.workers.filter(func(w):return w.job=="farmer" and w.get("down",0.)<=g.now).size()
	var issue=e.haul_problem(f)
	var fix=jump.bind("Vehicles","road" if not e.route(f) else "cart")
	var prompt="Vehicles"
	if not e.capacity(f):
		fix=jump.bind("Storage","warehouse")
		prompt="Build storage"
	elif issue and e.route(f) and f.cart:
		fix=open.bind("Staff")
		prompt="Assign farmer"
	var shipping=shipping_alert if shipping_alert else next_payout
	if not shipping: shipping=quantity(f.orders.size(),"order")+" booked" if f.orders else quantity(f.offers.size(),"exclusive offer")
	var data=[
		["farm","Plantation","%s    •    +%d%% yield"%[quantity(count,"tree"),e.yield_percent(f)],"%d harvested today"%f.today_grown,"Plant trees",jump.bind("Production","dirt" if not f.buildings.any(func(b):return b.key=="dirt" and not b.planted) else "tree")],
		["small_warehouse","Warehouse","%d / %d spaces"%[f.crates+f.dock_crates,e.capacity(f)],"%d inside"%[f.crates-f.cart_load],"Add storage",jump.bind("Storage","warehouse")],
		["cart","To dock",quantity(f.cart,"cart")+"    •    "+quantity(farmers,"farmer"),issue if issue else "%d delivered today"%f.today_haul,prompt,fix],
		["crates","Shipping",quantity(f.dock_crates,"crate")+" on pier",shipping,"Contracts",open.bind("Contracts")]]
	for i in data.size():
		var a=data[i]
		var r=row(i)
		if a[0]=="cart":
			var cart=Cart.new()
			cart.kind="small"
			cart.custom_minimum_size=Vector2(46,36)
			r.add_child(cart)
		else: r.add_child(Stock.new(a[0]))
		word(r,a[1],17,GREEN,P.typed_bold()).custom_minimum_size.x=160
		word(r,a[2],16,P.INK).custom_minimum_size.x=238
		word(r,a[3],16,RED if (i==2 and issue) or (i==3 and shipping_alert) else MUTE,null,true)
		action(r,a[4],a[5],false,true).custom_minimum_size.x=156
	section("Cash book","Latest transactions   •   Wood %d     Stone %d     Metal %d"%[f.wood,f.stone,f.metal])
	if not payments: word(content,"No payments yet. Buy your first building with B.",17,MUTE)
	for i in payments.size():
		var a=payments[i]
		cells([a.reason,"Day %d"%a.day,P.dollars(a.amount)],[0,180,130],i)

func review_freight():
	# Allocate dock stock in sailing order. Only freight already at sea
	# contributes to a payout, even if more orders are booked for that day.
	manifest.clear()
	shipping_alert=""
	next_payout=""
	var due=0
	var low=0
	var high=0
	var available=f.dock_crates
	var departures=f.orders.duplicate()
	departures.sort_custom(func(a,b):return a.sail<b.sail)
	for o in departures:
		if o.state=="sailing":
			if not due or o.due<due:
				due=o.due
				low=0
				high=0
			if o.due==due:
				low+=roundi(o.crates*o.low)
				high+=roundi(o.crates*o.high)
			continue
		available-=o.crates
		var issue=market._berth(f,o)[1]
		var destination="Fleet" if issue else "Ledger"
		if o.sail<=g.day and g.turns.phase!="Planning": issue="Missed dispatch on Day %d"%o.sail
		var short=forecast.missing.get(o.id,0) if forecast else maxi(0,-available)
		if not issue and short:
			issue="Deliver %d more %s before night on Day %d"%[short,"crate" if short==1 else "crates",o.sail]
			var haul=e.haul_problem(f)
			if haul: issue+="    •    "+haul
		if issue and not shipping_alert:
			shipping_alert=o.city+"   •   "+("Short %d by Day %d"%[short,o.sail] if destination=="Ledger" and short else issue)
		manifest.append([o,issue,destination])
	for o in departures:
		if o.state=="sailing": manifest.append([o,"",""])
	if due: next_payout="Next payout   •   Day %d   •   "%due+money_range(low,high)

func money_range(low,high):
	return P.dollars(low)+("–"+P.dollars(high) if low!=high else "")

func contracts():
	var docked=f.ships.filter(func(s):return s.back<=g.now).size()
	var reserved=0
	for o in f.orders:
		if o.state=="signed": reserved+=o.crates
	metrics([["At dock",f.dock_crates,"crates"],["Promised",reserved],["Ships in port","%d / %d"%[docked,f.ships.size()]],["Sales to date",P.dollars(f.stats.sales)]])
	forecast.render(content,g,f,true)
	if f.orders:
		section("Manifest",next_payout if next_payout else "Payouts depend on shipping the full order.")
		if reserved: word(content,"Deliver before night on sailing day. Missing an order costs 10% of its low estimate.",16,MUTE)
		for item in manifest: order_card(item[0],item[1],item[2])
	section("Exclusive offers","Passing opens regular orders to bids. More sellers per port lower the price.")
	if not f.offers: word(content,"New offers arrive at day close.",16,MUTE)
	for o in f.offers: order_card(o)
	section("Competitive bids","Largest discount wins at dispatch the day before sailing.")
	if not f.bids: word(content,"No open bids.",16,MUTE)
	for o in f.bids: order_card(o)
	if market.news:
		section("Market wire")
		for line in market.news.slice(0,10): word(content,line,16,GREEN)
	if f.history:
		section("Closed orders")
		for i in f.history.size():
			var o=f.history[i]
			cells([o.city,quantity(o.crates,"crate"),"Day %d"%o.sail,P.dollars(o.paid) if o.state=="paid" else "Missed"],[0,120,120,150],i)

func quote_text(o):
	var prices="$%.2f–$%.2f"%[o.low,o.high] if o.high!=o.low else "$%.2f"%o.low
	var gross=money_range(roundi(o.low*o.crates),roundi(o.high*o.crates))
	return "%s / crate    •    %s total"%[prices,gross]

func order_card(o,blocked="",destination=""):
	var at_sea=o.state=="sailing"
	if o.state in ["offer","bid"]: blocked=market.problem(f,o)
	var box=stack(sheet(content,WHITE,13,Color("d3c7a6")),true,3)
	var top=stack(box)
	var city=("Emergency   /   " if o.emergency else "")+o.city
	var sub=stack(top,true,4)
	sub.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var berth=o.ship if o.state in ["signed","sailing"] else market._berth(f,o)[0]
	var vessel="Requires "+market.ships[o.kind].title+" or better"
	if berth>=0:
		var spec=market.ships[f.ships[berth].kind]
		vessel="Ship %d   /   %s (%d max)"%[berth+1,spec.title,spec.capacity]
	word(sub,"%s    •    %s    •    %s"%[city,quantity(o.crates,"crate"),vessel],18,GREEN,P.typed_bold())
	word(sub,"%s    •    %s Day %d    •    Pays Day %d"%[quote_text(o),"Sailed" if at_sea else "Sails",o.sail,o.due],16)
	match o.state:
		"offer":
			action(top,"Pass",transact.bind(market.pass_offer.bind(f,o),"Order declined" if o.emergency else "Moved to competitive bids"),false,true)
			action(top,"Sign",transact.bind(market.sign.bind(f,o),"Signed for "+o.city),blocked!="")
		"bid":
			var options=[]
			for n in 31: options.append("%d%% off"%n)
			var quote=word(box,"",15,GREEN)
			var preview=func(n):
				var revised=o.duplicate()
				revised.discount=n
				market._price(f,revised)
				quote.text="Preview at %d%% off    •    "%n+quote_text(revised)
				quote.visible=n!=maxi(o.discount,0) or revised.low!=o.low or revised.high!=o.high
			var discount=picker(top,options,maxi(o.discount,0),preview)
			# Sales skill may have changed since the lot was listed.
			preview.call(discount.selected)
			action(top,"Update" if o.discount>=0 else "Bid",submit_bid.bind(o,discount),blocked!="")
			word(box,"Closes Day %d at dispatch    •    "%(o.sail-1)+("Current bid %d%% off"%o.discount if o.discount>=0 else "No bid submitted"),15,MUTE)
			var rivals=market.rivals_on(o)
			if rivals: word(box,"Also bidding   •   "+", ".join(rivals),15,GREEN)
		"signed","sailing":
			word(top,"At sea" if at_sea else "Booked",16,GREEN,P.typed_bold())
			if blocked: action(top,"Check fleet" if destination=="Fleet" else "Check supply",open.bind(destination),false,true)
	if o.note: word(box,o.note,16,MUTE)
	if blocked: word(box,blocked,16,RED)

func submit_bid(o,discount):
	transact(market.bid.bind(f,o,discount.selected),"Bid submitted for "+o.city)

func fleet():
	section("Your ships","One ship handles one order at a time.")
	for i in f.ships.size():
		var ship=f.ships[i]
		var spec=market.ships[ship.kind]
		var place=ship.city+"    •    back "+("Day %d"%(1+floori(ship.back/1440.))) if ship.back>g.now else "At dock"
		for o in f.orders:
			if o.state=="signed" and o.ship==i: place+="    •    "+o.city+" Day %d"%o.sail
		cells(["Ship %d    /    "%(i+1)+spec.title,"%d crates"%spec.capacity,place],[265,120,0],i)
	section("Shipyard","Each class also serves all ports listed above it.")
	var i=0
	for kind in market.ships:
		var spec=market.ships[kind]
		var blocked=market.ship_problem(f,kind)
		var r=row(i)
		var icon=Ship.new()
		icon.kind=kind
		icon.custom_minimum_size=Vector2(90,52)
		r.add_child(icon)
		word(r,spec.title,18,GREEN,P.typed_bold()).custom_minimum_size.x=227
		word(r,"%d crates"%spec.capacity,16,MUTE).custom_minimum_size.x=140
		var ports=", ".join(market.PORTS.slice(2*i,2*i+2))
		var details=stack(r,true,0)
		details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		word(details,ports,16,GREEN)
		if blocked: word(details,blocked,15,RED)
		action(r,"Buy    "+P.dollars(spec.price),transact.bind(market.buy_ship.bind(f,kind),spec.title+" delivered"),blocked!="").custom_minimum_size.x=178
		i+=1
	action(content,"Review contracts",open.bind("Contracts"),false,true)

func contacts():
	var r=section("Scouting","Your founder searches both. Assign scouts to speed up discoveries.")
	action(r,"Assign scouts",open.bind("Staff"))
	for kind in ["village","specialist"]:
		var eta=scout.eta(f,kind)
		var title="Village partnerships" if kind=="village" else "Specialists"
		section(title,"Next report   •   "+("Day %d"%(g.day+ceili(eta/1440.))) if eta>0 else "All found")
		var list=f[kind+"s"]
		if not list:
			word(row(),"The first search is underway.",17,MUTE)
		for i in list.size():
			var c=list[i]
			var blocked=scout.problem(f,c)
			var bar=row(i)
			var info=stack(bar,true,2)
			info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			word(info,c.name,18,GREEN,P.typed_bold())
			var benefit=c.benefit
			if kind=="village" and c.has("accepted"):
				benefit="Last delivery   •   %d of %d crates"%[c.accepted,c.supply]
				if c.accepted<c.supply: benefit+="   •   Storage full"
			elif kind=="specialist" and not c.signed:
				benefit+="   •   $%d/day"%e.wage({"job":c.job,"levels":{c.job:5}})
			word(info,benefit,16,MUTE)
			word(bar,blocked,16,GREEN if c.signed else RED)
			if not c.signed:
				var label="Recruit" if c.job else "Partner"
				action(bar,label+"   "+P.dollars(c.cost),transact.bind(scout.sign.bind(f,c),c.name+" signed"),blocked!="").custom_minimum_size.x=164

func research():
	var labs=g.count(f,"research_bench")
	var eta=scout.research_eta(f)
	var r=section("Banana varieties",quantity(labs,"working lab")+"    •    %.1f points per day"%scout.points(f))
	if not labs: action(r,"Build a lab",jump.bind("Utilities","research_bench"))
	var main=stack(content,false,18)
	var view=preload("res://scripts/island/varieties.gd").new()
	view.s=f
	view.economy=e
	view.points=int(scout.points(f))
	view.on_target=func(strain):
		var index=scout.projects.find(strain)
		var problem=scout.research_problem(f,index)
		if problem: message.text=problem
		else: transact(scout.research.bind(f,index),"Breeding "+strain)
	view.on_grow=func(strain): transact(scout.grow.bind(f,strain),"New harvests will be "+strain)
	main.add_child(view)
	view.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	view.custom_minimum_size=Vector2(610,504)
	var panel=sheet(main,WHITE,18)
	panel.custom_minimum_size.x=331
	var details=stack(panel,true,10)
	var lines=[["GROWING",f.strain],["CRATE PREMIUM","+$%d   •   Keeps %.1f days"%[scout.Lab.price(f.strain),e.shelf(f,f.strain)/24.]],["RESEARCH",f.tree.target if f.research>=0 else "Choose a variety"]]
	if f.research>=0:
		lines.append(["PROGRESS","%d%%   •   "%int(f.progress*100)+("Day %d"%(g.day+ceili(eta/1440.)) if eta>0 else "Lab offline")])
	for line in lines:
		word(details,line[0],13,MUTE,P.plate())
		word(details,line[1],19,GREEN,P.typed_bold())
	word(details,"Follow the branches to breed new varieties. Click a known fruit to grow it. Stored crates keep their variety.",16).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func night_plan():
	var t=g.turns
	if t.phase==t.HOLD:
		var r=section("Defend the village","%d soldiers left"%g.combat.remaining(0))
		action(r,"Resume defense",close)
		return
	if t.phase==t.RAID:
		var r=section("Raiding "+g.firms[t.target].name,"%.0f seconds left"%(maxf(0,t.return_at-t.elapsed)/1.5))
		action(r,"Return home",t.retreat)
		action(r,"Continue",close,false,true)
		raid_notes()
		return
	if t.phase==t.PLAN:
		var r=section("Night %d"%g.day,"Harvest and dispatch, then defend your settlement.")
		action(r,"Start night",t.launch)
		var guards=f.workers.filter(func(w):return w.job=="guard" and g.on_duty(w)).size()
		var defense=g.count(f,"hand_peel")+g.count(f,"mortar")
		if g.count(f,"generator"): defense+=g.count(f,"auto_peel")
		if guards: defense+=g.count(f,"tower")
		var damaged=g.land.damage_report(f)
		metrics([["Guards",guards],["Active defenses",defense],["Damaged sites",damaged.damaged],["Payroll due",P.dollars(e.wages(f)+f.back_pay)]])
		if damaged.damaged:
			var repair_bar=section("Repairs","$%d after materials"%damaged.cash)
			action(repair_bar,"Repair",jump.bind("Land","repair"))
		var note=e.warning(f)
		if note: word(content,note,16,RED)
		if shipping_alert: word(content,shipping_alert,16,RED)
		var nav=row()
		action(nav,"1    Build",jump.bind("Shelter","cottage"),false,true)
		for title in ["Contracts","Staff","Scouts","Ledger"]:
			action(nav,"%d    "%(nav.get_child_count()+1)+title,open.bind(title),false,true)
		section("Neighbor alliances","A $100 pact opens trade, fire support and access to the next coast.")
		for index in [1,4]:
			var neighbor=g.firms[index]
			var bar=row(index/4)
			word(bar,neighbor.name,18,GREEN,P.typed_bold(),true)
			word(bar,"Happiness %d    •    %d crates free"%[e.happiness(neighbor),e.surplus(neighbor)],16,MUTE)
			if t.ally==index:
				action(bar,"Buy 10   $60",transact.bind(t.trade.bind(true),"Bought 10 crates"),false,true)
				action(bar,"Sell 10   $40",transact.bind(t.trade.bind(false),"Sold 10 crates"),false,true)
			else:
				var problem=t.ally_problem(index)
				action(bar,problem if problem else "Ally   $100",transact.bind(t.pact.bind(index),"Pact signed"),problem!="")
		if t.ally>=0:
			word(content,"Trade requires 10 spare crates, storage space and cash. Signed orders are protected.",16,MUTE)
			word(content,g.firms[t.ally].name+" can help you raid "+g.firms[2 if t.ally==1 else 3].name+" after the defense.",16,GREEN)
		else:
			word(content,"After the defense, collect supplies, raid another company or end the day. Attacks can bring reprisals.",16,MUTE)
	else:
		var r=section("After battle",g.combat.data.get("outcome",""))
		action(r,"Collect loot",close,false,true)
		action(r,"End day",t.end_day)
		if not t.attacked:
			section("Optional offensive","One raid tonight. Rivals may retaliate.")
			for index in range(1,5):
				if not t.can_reach(index) or t.ally==index: continue
				var other=g.firms[index]
				var bar=row(index)
				word(bar,other.name,18,GREEN,P.typed_bold(),true)
				word(bar,"%d crates    •    %d in port    •    %d workers"%[other.crates+other.dock_crates,other.ships.filter(func(ship):return ship.back<=g.now).size(),other.workers.size()],16,MUTE)
				action(bar,"Raid",t.attack.bind(index))
			raid_notes()

func raid_notes():
	word(content,"Shoot warehouses to disable them. Press E at a warehouse to steal cargo, at the dock to sink one ship, or beside a downed worker to take them home. Y opens the retreat order.",16,MUTE).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func companies():
	var standings=g.firms.duplicate()
	standings.sort_custom(func(a,b):return g.value(a)>g.value(b))
	section("Island standings","First to $1,000,000 in value and $100,000 cash at day close wins.")
	if g.winner>=0: word(content,g.firms[g.winner].name+" won the race",21,GREEN,P.typed_bold())
	var widths=[0,116,102,56,70,64,64,78,107]
	cells(["Company","Value","Cash","Team","Happy","Tiles","Ships","Sent","Sales"],widths,0,true)
	for i in standings.size():
		var firm=standings[i]
		var r=cells(["%d    "%(i+1)+firm.name,P.dollars(g.value(firm)),P.dollars(firm.cash),firm.workers.size()+1,e.happiness(firm),firm.plots.size()*16,firm.ships.size(),firm.stats.shipped,P.dollars(firm.stats.sales)],widths,i,firm.id==0)
		if g.combat.waves.has(firm.id):
			r.get_child(0).text+="   •   Raid"
			r.get_child(0).add_theme_color_override("font_color",RED)
	section("Notifications","Most recent first")
	for line in g.logs: word(content,line,16,GREEN).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func help():
	var bar=stack(content)
	action(bar,"Return to village",close)
	action(bar,"Save game",save,g.combat.active or g.survivor.dead,true)
	action(bar,"Reload save",confirm.bind("Reload"),not g.has_save(),true)
	action(bar,"Quit game",confirm.bind("Quit"),false,true)
	if g.combat.active: word(content,"Finish the skirmish before saving.",16,RED)
	if confirmation:
		var ask=row()
		word(ask,confirmation+" and lose unsaved progress?",17,RED,null,true)
		action(ask,"Cancel",confirm.bind(""),false,true)
		action(ask,confirmation,leave)
	section("Getting started","Plan freely. T guides decisions and Y starts the night.")
	for step in ["Lay adjoining floors. Enclose the outer walls and roof each room. Add another story for more beds.","Build a well and chicken coop. Lay dirt plots and plant a tree on each.","Build a warehouse. Lay an unbroken road from it to the dock entrance, then buy a cart.","Farmers also run carts. Sign a contract before nightfall. Dispatch runs automatically.","Buy land along the coast. Press E beside your trees to cut them or assign a logger.","Defend each night, then loot, raid a rival or end the day. Attacking invites retaliation."]:
		word(content,step,17)
	section("Controls")
	var lines=[
		["B    /    Arrows","Build    /    select row and item","Q  E    /    R","Rotate    /    repair in builder"],
		["Y","Night and alliances","T    /    Tab","Next task    /    survey"],
		["←    /    →","Watch neighboring ports","1–5 in survey","Watch a port, click crew to follow"],
		["L    /    J","Ledger    /    staff and skills","O    /    F","Contracts    /    fleet"],
		["U    /    M","Research    /    scouts","N    /    E","Companies    /    interact"],
		["F1   F2   F3","Toggle side ledgers","F5    /    F9","Save    /    reload in world"]]
	for i in lines.size(): cells(lines[i],[135,0,135,0],i)

func save():
	var ok=g.save_game()
	confirmation=""
	refresh()
	message.text="Game saved" if ok else g.logs.front()

func confirm(choice):
	confirmation=choice
	refresh(true)

func leave():
	if confirmation=="Quit": get_tree().quit()
	elif confirmation=="Reload": g.reload_save()
