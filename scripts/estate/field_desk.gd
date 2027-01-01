extends Control
## Live controls for BuildMode. The player keeps the camera and movement.
## Pinned slips on the walking HUD are completely transparent to input.
const Catalog=preload("res://scripts/estate/field_catalog.gd")
const Brief=preload("res://scripts/estate/field_brief.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const FOREST=Color("0c413b")
const SURF=Color("19645a")
const SKY=Color("d5eee3")
const GOLD=Color("ffd666")
const LIGHT=Color("fff7df")
const RED=Color("a63528")
const HEADINGS=["Finances","Production","Contracts"]
const PAGES=["Ledger","Production","Shipping"]
const SIZE=6
var office
var g:
	get:return office.main.estate
var t:
	get:return office.town
var pins=Control.new()
var boards=[false,false,false]
var walking=[false,false,false]
var branch=0
var category=0
var index=0
var depth=0
var choices=[]
var brief={}
var flash=""
var stamp=[]
var sample=0
var dock
var needs={}
var starting=false
var card_open=false
var from_desk=false
var preview

func setup(controller):
	office=controller
	name="FieldDesk"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	office.main.hud.add_child(pins)
	pins.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pins.mouse_filter=MOUSE_FILTER_IGNORE
	pins.hide()
	hide()
	office.panel.visibility_changed.connect(panel_changed)
	resized.connect(func():
		if visible: draw_all.call_deferred()
		stamp=[])
	office.build.constructed.connect(func():
		stamp=[]
		if visible: redraw_after_build.call_deferred()
		if t.civic.has("estate") and g.state.get("plan",{}).get("key")==office.build.current_def().get("id"): g.state.erase("plan"))

func _process(_dt):
	if not office.main.exploring or not t.civic.has("estate"): return
	if visible and office.build.enabled:
		if card_open and not office.main.story.card.is_open:
			refresh_data()
			draw_all()
		card_open=office.main.story.card.is_open
	var show_pins=true in walking and not get_tree().paused and not office.active and not office.returning and not office.build.enabled and not office.main.story.card.is_open and office.player.active and g.planning() and not office.main.photo_mode
	if pins.visible!=show_pins:
		pins.visible=show_pins
		office.main.hud.pin_ledgers(show_pins)
		stamp=[]
	if not show_pins or Time.get_ticks_msec()<sample: return
	sample=Time.get_ticks_msec()+400
	var changed=[t.day,t.money,t.storage_used(),t.storage_limit(),t.trade.loading,t.trade.open_contracts().size(),t.trade.boats(),t.plants().size(),t.wages_due(),t.farmer_levels(true)]
	if stamp!=changed:
		stamp=changed
		brief=Brief.build(g)
		clear(pins)
		slips(pins,walking,true)

func redraw_after_build():
	if visible:
		refresh_data()
		draw_all()

func panel_changed():
	if not office.active or office.overhead or not office.visible: return
	office.desk.visible=office.panel.visible
	if not office.panel.visible:
		if from_desk and g.planning() and t.plot_owned: open()
		else: office.leave(true)

func sections():
	return Catalog.GROUPS.values()[branch]

func open(wanted="",id=""):
	if not g.planning() or not t.plot_owned or office.main.story.card.is_open: return
	if office.active: office.leave(true)
	if not office.build.enabled:
		starting=true
		office.build.set_enabled(true)
		starting=false
	if not visible: return
	select_group(wanted,id)
	refresh_data()
	if id:
		for i in choices.size():
			if choices[i].key==id: index=i
	draw_all()

func select_group(wanted,id):
	flash=""
	if wanted:
		branch=0 if wanted in Catalog.GROUPS.Settlement else 1
		category=maxi(0,sections().find(wanted))
		index=0
		depth=2

func attach():
	office.overhead=false
	office.desk.hide()
	office.show()
	show()
	from_desk=false
	if starting: return
	var def=office.build.current_def()
	open(Catalog.group(def),def.id)

func detach():
	clear_preview()
	hide()
	office.hide()
	clear(self)
	dock=null
	if not office.main.story.card.is_open and office.player.active:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func is_purchase():
	return choices and choices[index].art!="piece"

func follow_piece():
	var d=office.build.current_def()
	select_group(Catalog.group(d),d.id)
	reload_choices()
	for i in choices.size():
		if choices[i].key==d.base_id:
			index=i
			break
	draw_dock()

func clear_preview():
	if is_instance_valid(preview):
		preview.hide()
		preview.queue_free()
	preview=null

func preview_purchase():
	var item=choices[index]
	if preview: return preview.aim(office,item)
	return item.problem if item.problem else "LMB buy "+item.title

func sync_ghost():
	var mode=office.build
	if preview and (not choices or preview.key!=choices[index].key): clear_preview()
	if choices and not preview and (choices[index].art in ["vehicle","boat"] or choices[index].key=="tree"):
		preview=preload("res://scripts/estate/purchase_ghost.gd").new()
		mode.add_child(preview)
		preview.configure(choices[index],t)
	if is_purchase() or not choices:
		mode.target={}
		mode.ghost.hide()
		mode.moving_piece=null
		mode.hud.set_selected(-1)
		return
	var id=choices[index].key
	if mode.current_def().get("base_id")==id:
		if mode.hud._selected_def.is_empty(): mode.hud.set_selected(mode.selected)
		return
	var selected=mode.pieces.find_custom(func(item):return item.base_id==id)
	if selected<0:
		mode.material=0
		mode.pieces=Catalog.Pieces.pieces()
		selected=mode.pieces.find(Catalog.Pieces.get_def(id))
		mode.hud.set_build_mode(true,mode.pieces,selected,true)
		reload_choices()
	mode.select(selected)

func handle(event):
	if event is InputEventKey and not event.echo:
		var code=event.physical_keycode
		if code==KEY_ALT:
			Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if event.pressed else Input.MOUSE_MODE_CAPTURED
			return true
		if not event.pressed: return false
		if code>=KEY_1 and code<=KEY_9:
			var i=int(index/SIZE)*SIZE+code-KEY_1
			if i<choices.size(): select_row(2,i)
			return true
		return navigate(code)
	if event is InputEventJoypadButton and event.pressed:
		var keys={JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_Y:KEY_B,JOY_BUTTON_BACK:KEY_ESCAPE}
		if keys.has(event.button_index): return navigate(keys[event.button_index])
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			navigate(KEY_LEFT if event.button_index==MOUSE_BUTTON_WHEEL_UP else KEY_RIGHT)
			return true
	return false

func refresh_data():
	brief=Brief.build(g)
	needs=g.Turn.actions(g)
	reload_choices()
	stamp=[]

func reload_choices():
	choices=Catalog.choices(g,sections()[category])
	if office.build.material:
		for d in office.build.pieces:
			var i=choices.find_custom(func(opt):return opt.art=="piece" and opt.key==d.base_id)
			if i>=0:
				choices[i]=Catalog.piece(g,d)
				choices[i].key=d.base_id
	index=clampi(index,0,maxi(0,choices.size()-1))

func toggle(i):
	if visible:
		boards[i]=not boards[i]
		draw_all()
	else:
		walking[i]=not walking[i]
		stamp=[]
		sample=0

func route(page):
	if page=="Specialists":
		g.Turn.visited(g,page)
		office.main._open_heroes()
	else: office.main.campaign.open_tab(page)

func place(id):
	var def=Catalog.Pieces.get_def(id)
	if def: open(Catalog.group(def),id)

func plan():
	if not choices: return
	var item=choices[index]
	if g.state.get("plan",{}).get("key")==item.key: g.state.erase("plan")
	else:
		g.state.plan={"group":sections()[category],"key":item.key}
		boards[0]=true
	flash=""
	refresh_data()
	draw_all()

func recall():
	var target=g.state.get("plan",{})
	if target: open(target.group,target.key)

func commit():
	if choices.is_empty(): return
	var option=choices[index]
	if option.problem.begins_with("Builder"):
		route("Skills")
		return
	if option.problem:
		flash=option.problem
		draw_dock()
		return
	if option.art=="piece":
		office.build.place()
		return
	var money=t.money
	var trees=t.plants().size()
	var slot=preview.slot if preview and option.key=="small" else Vector2.INF
	if option.key=="tree" and preview: office.desk.plant_here(preview.plot)
	else: option.run.call()
	if slot.is_finite() and money>t.money:
		var rig=t.Freight.routes(t).get("rig%d"%t.civic.rig_seq,{})
		if rig: rig.yard=[slot.x,slot.y]
	if preview: preview.reset(t)
	var delta=money-t.money
	if (delta>0 or trees<t.plants().size()) and g.state.get("plan",{}).get("key")==option.key: g.state.erase("plan")
	flash=option.title+"   ·   "+Paper.dollars(-delta) if delta else "Check stock and payroll reserve"
	if trees<t.plants().size(): flash="Tree planted   ·   Blooms tomorrow"
	refresh_data()
	draw_all()

func select_row(row,i):
	flash=""
	depth=mini(2,row+1)
	match row:
		0:
			if branch!=i: category=0
			branch=i
			index=0
		1:
			category=i
			index=0
		2: index=i
	if row<2: reload_choices()
	draw_dock()

func slide(amount):
	if not choices: return
	index=posmod(index+amount,choices.size())
	depth=2
	flash=""
	draw_dock()

func scroll_row(i):
	flash=""
	match depth:
		0:
			branch=i
			category=0
			index=0
		1:
			category=i
			index=0
		2: index=i
	if depth<2: reload_choices()

func navigate(code):
	match code:
		KEY_LEFT,KEY_RIGHT:
			var current=[branch,category,index][depth]
			var length=[2,sections().size(),choices.size()][depth]
			if length:
				scroll_row(posmod(current+(1 if code==KEY_RIGHT else -1),length))
		KEY_UP,KEY_BACKSPACE: depth=maxi(0,depth-1)
		KEY_DOWN: depth=mini(2,depth+1)
		KEY_ENTER,KEY_KP_ENTER:
			if depth==2:
				commit()
				return true
			else: depth+=1
		KEY_ESCAPE,KEY_B: office.build.set_enabled(false)
		KEY_TAB: office.main._show_overview()
		KEY_K: route("Specialists")
		KEY_I: route("Villages")
		KEY_M: return false
		KEY_L: route("Ledger")
		KEY_U: route("Skills")
		KEY_P: plan()
		KEY_T: g.next_task()
		_: return false
	if visible and code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_BACKSPACE,KEY_DOWN,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]: draw_dock()
	return true

func clear(parent):
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func region(parent,x,y,w,h):
	var box=Control.new()
	box.position=Vector2(x,y)
	box.size=Vector2(w,h)
	box.mouse_filter=MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box

func surface(parent,color,margin=8):
	var box=PanelContainer.new()
	box.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",Paper.sheet(color,Color.TRANSPARENT,0,margin,6))
	parent.add_child(box)
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return box

func stack(parent,vertical,gap=4):
	var box=VBoxContainer.new() if vertical else HBoxContainer.new()
	box.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func label(parent,title,pt=16,color=FOREST,font=null,fill=false):
	var l=Paper.label(str(title),pt,color,font if font else ThemeDB.fallback_font)
	parent.add_child(l)
	if fill:
		l.size_flags_horizontal=SIZE_EXPAND_FILL
		l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text=true
		l.tooltip_text=l.text
	return l

func button(parent,title,callback,on=false,focus=false,minimum=38):
	var b=Button.new()
	b.focus_mode=FOCUS_NONE
	b.text=title
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.custom_minimum_size.y=minimum
	b.size_flags_horizontal=SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",16)
	var base=GOLD if focus else SKY if on else SURF
	for key in ["normal","hover","pressed"]:
		var bg=base if key=="normal" else GOLD.lightened(.2) if key=="hover" else Color("eeaf38")
		b.add_theme_stylebox_override(key,Paper.sheet(bg,Color.TRANSPARENT,0,4,5))
	b.add_theme_color_override("font_color",FOREST if on or focus else LIGHT)
	for key in ["font_hover_color","font_pressed_color"]: b.add_theme_color_override(key,FOREST)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func draw_all():
	if not visible or not office.build.enabled: return
	clear(self)
	var top=stack(region(self,16,57,size.x-330,34),false,5)
	top.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	for i in 3:
		var title=HEADINGS[i]+"   F%d"%(i+1)
		tab(top,title,toggle.bind(i),boards[i]).tooltip_text="Toggle this ledger in Build. Use F%d while walking to pin it there."%(i+1)
	for pair in [["Staff","Hiring"],["Specialists  K","Specialists"],["Villages  I","Villages"],["Skills  U","Skills"]]:
		tab(top,pair[0]+("  •" if needs.has(pair[1]) else ""),route.bind(pair[1]))
	tab(top,"Next task   T",g.next_task,true)
	tab(top,"Close   B",office.build.set_enabled.bind(false))
	slips(self,boards,false)
	dock=region(self,16,size.y-258,size.x-32,248)
	draw_dock()

func contract(id):
	route("Shipping")
	var panel=office.panel
	if not panel.visible: return
	# Allow containers and contract forecasts to settle before scrolling.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(panel) or not panel.visible or panel.page!="Shipping": return
	for child in panel.body.get_children():
		if child.has_meta("contract_id") and child.get_meta("contract_id")==id:
			panel.scroll.scroll_vertical=int(child.position.y)
			return

const Table=preload("res://scripts/estate/field_table.gd")
const SLIP_WIDTH=440

func slips(parent,flags,walk):
	var top=148 if walk else 100
	var bottom=size.y-(287 if walk else 270)
	var step=16 if walk else 17
	var split=bottom-(232 if walk else 246)
	for i in 3:
		if not flags[i]: continue
		var x=size.x-SLIP_WIDTH-16 if i==2 else 16
		var y=split if i==1 else top
		var end=bottom
		if i==0: end=split-10 if flags[1] else minf(bottom,top+320)
		if i==2:
			if not brief.has("shipping"): brief.shipping=Brief.shipments(office.panel,t)
			var cards=brief.shipping.cards
			if walk:
				end=size.y-222
				y=maxf(358,end-minf(360,113+70*cards.size()))
			else:
				var order_height=cards.reduce(func(n,card):return n+81+(0 if card.good else 17),0)
				end=minf(end,y+119+maxi(22,order_height))
		var holder=region(parent,x,y,SLIP_WIDTH,end-y)
		holder.name=HEADINGS[i]
		var column=stack(surface(holder,Color("fff8eafb"),7),true,1)
		var title=HEADINGS[i]
		if i==0: title+="     ·     "+Paper.dollars(t.money)+" on hand"
		if i==1: title+="     ·     %d / %d stored     ·     %d at sea"%[brief.capacity.stored,brief.capacity.storage,brief.capacity.at_sea]
		if i==2: title+="     ·     %d signed     ·     %d offers"%[t.trade.open_contracts().size(),t.trade.offers.size()]
		if walk:
			var heading_bar=surface(region(column,0,0,0,0),FOREST,2)
			heading_bar.get_parent().custom_minimum_size.y=23
			label(heading_bar,"  F%d     "%(i+1)+title,13,LIGHT)
		else:
			var jump=button(column," "+title+"    ›",route.bind(PAGES[i]),false,false,26)
			jump.add_theme_font_size_override("font_size",14)
			jump.alignment=HORIZONTAL_ALIGNMENT_LEFT
			jump.tooltip_text="Open the full "+HEADINGS[i].to_lower()+" page"
		match i:
			0: show_money(column,walk,step)
			1: show_crop(column,walk,step)
			2: show_orders(column,walk,step,end-y)

func table(parent,rows,step,walk):
	var grid=Table.new(rows,t.day,step,not walk)
	parent.add_child(grid)
	return grid

func scroll_body(parent):
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.focus_mode=FOCUS_NONE
	parent.add_child(scroll)
	var rows=stack(scroll,true,2)
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	return rows

func show_money(column,walk,step):
	var ledger=brief.ledger
	table(column,[Table.headers(t.day,"Forecast")],step,walk)
	var rows=Brief.finances(ledger,false)
	if walk and rows.size()>8: rows=Brief.finances(ledger,true)
	var spacing=step-1 if rows.size()>=8 else step
	table(column if walk else scroll_body(column),rows,spacing,walk)
	table(column,[["Profit",ledger.profit,"total","cash"],["Closing cash",ledger.cash,"cash","cash"]],step,walk)
	if brief.plan:
		if walk:
			label(column,brief.plan,13,FOREST,null,true)
		else:
			var shortcut=button(column,brief.plan,recall,true,false,24)
			shortcut.add_theme_font_size_override("font_size",13)
			shortcut.clip_text=true
			shortcut.tooltip_text=brief.plan+"\nSelect this item. Estimate includes missing materials."

func show_crop(column,walk,step):
	var c=brief.capacity
	var counts=stack(column,false,4)
	label(counts," %d mature trees    ·    %d/day potential"%[t.mature_count(),c.crop],13,FOREST,null,true)
	label(counts,"%d free spaces "%maxi(0,c.storage-c.stored),13,RED if c.stored>=c.storage else FOREST)
	var route_line=stack(column,false,4)
	label(route_line," To dock   %d/day"%c.haul,13,FOREST if c.haul else RED,null,true)
	label(route_line,"Docked holds   %d    ·    %d due "%[c.vessels,c.demand],13,FOREST if c.vessels else RED)
	var rows=Brief.crops(brief.daily)
	if brief.bids:
		# Show the additional load separately. Closing stock and cash
		# stay on the signed-only forecast until an auction settles.
		if not brief.has("conditional"):
			var scenario=t.trade.project(7,t.trade.Auction.pending(t))
			brief.conditional=scenario.daily.slice(0,Table.DAYS).map(func(day):return day.bids)
		rows.append(["If bids win",brief.conditional,"conditional","number"])
		step-=1
	table(column,[Table.headers(t.day,"Crates")]+rows,step,walk)

func show_orders(column,walk,step,space):
	var data=brief.shipping
	table(column,[Table.headers(t.day,"Signed"),["Ships · crates",data.sails,"","number"],
		["Est. payout",data.receipts,"positive","money"]],step,walk)
	var list=column if walk else scroll_body(column)
	var remaining=space-23-3*step-35
	if not data.cards: label(list," No orders or offers today",13,FOREST)
	for i in data.cards.size():
		var card=data.cards[i]
		var after=data.cards.size()-i-1
		if walk and remaining<36+(18 if after else 0):
			label(list," + %d more    ·    B to view all"%(after+1),12,FOREST)
			break
		var compact=walk and remaining<68+minf(36*after,108)
		order_card(list,card,walk,compact)
		remaining-=36 if compact else 68
	var bids="Bids placed   %d / %d"%[brief.bids,brief.bid_count]
	if walk: label(column," "+bids,13,FOREST)
	else:
		var link=button(column,bids+"    ·    Auctions  ›",route.bind("Sealed bids"),true,false,24)
		link.add_theme_font_size_override("font_size",13)

func order_card(parent,card,walk,compact):
	var order=card.contract
	var kind="Signed" if card.active else "Emergency" if order.get("emergency",false) else "Offer"
	var rate=card.caption.get_slice("   •   ",0) if order.has("sail_day") else Paper.dollars(t.trade.total(order))+" total"
	var name_line="%s   ·   %s  × %d"%[kind,order.city,order.crates]
	var dates=""
	if order.has("sail_day"):
		var timing="Sailed" if order.has("departure") else "Sail"
		var day=order.sail_day
		if brief.returns.has(order.id):
			timing="Back"
			day=brief.returns[order.id]
		dates="%s D%d   ·   Pay D%d"%[timing,day,order.pay_day]
	var amounts="Gross %s    Net %s"%[card.summary[2][1],card.summary[3][1]]
	var body
	if walk:
		body=stack(parent,true,0)
	else:
		var open_order=button(parent,"",contract.bind(order.id),true,false,79)
		open_order.set_meta("contract_id",order.id)
		open_order.accessibility_name=name_line+"   "+dates
		open_order.tooltip_text=card.title+"\n"+card.caption+"\n"+card.status+"\n"+card.sub
		var fill=Color("e1efe4") if card.active else Color("f1ead4")
		if not card.good: fill=Color("fae4d9")
		open_order.add_theme_stylebox_override("normal",Paper.sheet(fill,Color.TRANSPARENT,0,1,4))
		body=stack(open_order,true,0)
		body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		body.offset_left=4
		body.offset_right=-4
		body.offset_top=3
	var header=stack(body,false,2)
	label(header,name_line,13,FOREST if card.good else RED,null,true)
	label(header,rate+("" if walk else "   ›"),12,FOREST)
	var details=stack(body,false,2)
	label(details,dates,12,FOREST,null,true)
	label(details,amounts,12,Paper.INK)
	if compact: return
	var ships=card.ship.slice(0,Table.DAYS)
	var shortage=not card.good
	var label_text="Needs" if shortage else "Sailed" if order.has("departure") else "Ships"
	if shortage and order.has("sail_day"):
		var index_day=order.sail_day-t.day
		if index_day>=0 and index_day<Table.DAYS: ships[index_day]=order.crates
	table(body,[[label_text,ships,"warning" if shortage else "","number"],
		["Est. payout",card.pay,"positive","money"]],16,true)
	if shortage and not walk:
		body.get_parent().custom_minimum_size.y+=17
		var reason=card.status.get_slice("   •   ",2) if order.has("sail_day") else card.status
		if card.fit.reason and not reason.begins_with("Signing blocked"): reason=card.fit.reason
		var issue=label(body,reason if reason else "Review sailing requirements",12,RED,null,true)
		issue.size_flags_horizontal=SIZE_EXPAND_FILL

func heading(title):
	var pending=false
	match title:
		"Settlement": pending="Defense" in needs or "Settlement" in needs
		"Shipping": pending="Build" in needs or ("Logistics" in needs and t.storage_limit() and not t.Freight.home_cart(t)) or "Plant" in needs
		"Storage": pending="Build" in needs or "Storage" in needs
		"Production": pending="Plant" in needs
		"Vehicles": pending="Logistics" in needs and t.storage_limit() and not t.Freight.home_cart(t)
	return title+("  •" if pending else "")

const HUD=preload("res://scripts/ui/palette.gd")

func tab(parent,title,do_it,chosen=false,focused=false):
	var b=button(parent,title,do_it,false,false,31)
	b.add_theme_font_size_override("font_size",15)
	var tint=GOLD if focused else HUD.GREEN if chosen else HUD.BRIGHT
	b.add_theme_color_override("font_color",tint)
	b.add_theme_stylebox_override("normal",HUD.box(Color("154729ee") if chosen else HUD.PANEL,tint if chosen else Color("467650"),2 if focused else 1,3))
	return b

func draw_dock():
	if not is_instance_valid(dock): return
	sync_ghost()
	clear(dock)
	var column=stack(dock,true,4)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var top=stack(surface(region(column,0,0,0,0),HUD.PANEL,3),false,10)
	top.get_parent().get_parent().custom_minimum_size.y=26
	label(top,"  TOMORROW",13,GOLD,Paper.plate())
	label(top,brief.lead,15,HUD.BRIGHT,null,true)
	label(top,brief.race+"  ",14,HUD.GREEN)
	var first=stack(column,false,5)
	for i in 2:
		var b=tab(first,heading(Catalog.GROUPS.keys()[i]),select_row.bind(0,i),i==branch,i==branch and depth==0)
		b.size_flags_stretch_ratio=1.5
	var resources=surface(region(first,0,0,0,0),HUD.PANEL,3)
	resources.get_parent().custom_minimum_size.x=382
	var funds=label(resources,"$%d     %d wood     %d stone     %d metal     %d cloth"%[t.money,t.stock.count("wood"),t.stock.count("stone"),t.stock.count("scrap_metal"),t.stock.count("cloth")],15,HUD.BRIGHT)
	funds.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if g.damage.has_damage(): tab(first,"Repairs  •",route.bind("Defense"),true)
	var quote=Catalog.supplies(t,choices[index]) if choices else {"missing":{}}
	if quote.missing and choices[index].problem in ["","Missing materials"]:
		var buy=tab(first,"Supplies $%d"%quote.cost,buy_supplies.bind(quote.missing,quote.cost),true)
		buy.tooltip_text="Buy "+t.stock.format_cost(quote.missing)+" for "+choices[index].title
	else: tab(first,"Materials",materials)
	tab(first,"Research",route.bind("Lab"))
	tab(first,"Auctions"+("  •" if "Sealed bids" in needs else ""),route.bind("Sealed bids"))
	tab(first,"Race",route.bind("Revolution"))
	if not g.state.get("intro",false): tab(first,"End Day" if g.cleared() else "Start Raid",g.Turn.prompt.bind(g))
	var second=stack(column,false,5)
	for i in sections().size():
		tab(second,heading(sections()[i]),select_row.bind(1,i),category==i,category==i and depth==1)
	var shelf=stack(column,false,6)
	shelf.alignment=BoxContainer.ALIGNMENT_CENTER
	shelf.custom_minimum_size.y=102
	if choices.size()>SIZE: arrow(shelf,"‹",slide.bind(-1))
	var start=int(index/SIZE)*SIZE
	for i in range(start,mini(start+SIZE,choices.size())):
		var pick=choices[i]
		var chosen=i==index
		var tile=tab(shelf,"",select_row.bind(2,i),chosen,chosen and depth==2)
		tile.size_flags_horizontal=SIZE_SHRINK_CENTER
		tile.custom_minimum_size.x=211
		tile.tooltip_text=pick.title+"   "+pick.price+"\n"+pick.detail+("\n"+pick.problem if pick.problem else "")
		tile.add_theme_stylebox_override("hover",HUD.box(Color("13452bea"),HUD.BRIGHT,2,3))
		var lines=stack(tile,true,0)
		lines.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		lines.offset_top=4
		var art=Catalog.icon(pick,self)
		art.custom_minimum_size.y=52
		lines.add_child(art)
		label(lines,"%d   %s"%[1+i-start,pick.title],14,HUD.BRIGHT,null,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var caption=pick.price.replace("Scrap Metal","Metal").replace(", ", "  ").replace("Stone","St").replace("Cloth","Cl")
		if pick.problem.begins_with("Builder") or pick.problem.begins_with("Level"):
			caption=pick.problem+("  ·  "+pick.price if pick.cash else "")
		label(lines,caption,14,HUD.WARN if pick.problem else HUD.GREEN,null,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if choices.size()>SIZE: arrow(shelf,"›",slide.bind(1))
	if not choices: return
	var pick=choices[index]
	var foot=stack(surface(region(column,0,0,0,0),HUD.PANEL,3),false,8)
	foot.get_parent().get_parent().custom_minimum_size.y=35
	var text=flash if flash else pick.problem if pick.problem else pick.detail
	label(foot,"  "+text,15,HUD.WARN if flash or pick.problem else HUD.BRIGHT,null,true)
	label(foot,"↑↓ Row   ←→ Select   •   Q/E Rotate   •   Hold Option / Alt",14,LIGHT)
	var pin=tab(foot,"Unpin   P" if g.state.get("plan",{}).get("key")==pick.key else "Plan   P",plan)
	pin.size_flags_horizontal=SIZE_SHRINK_END
	pin.custom_minimum_size.x=100
	var verb="Place" if pick.art=="piece" else "Plant" if pick.key=="tree" else "Buy"
	var action=tab(foot,verb+"    Click / ↵",commit,true)
	action.custom_minimum_size.x=156
	action.size_flags_horizontal=SIZE_SHRINK_END

func arrow(parent,title,callback):
	var nav=button(parent,title,callback)
	nav.size_flags_horizontal=SIZE_SHRINK_CENTER
	nav.custom_minimum_size.x=42
	nav.add_theme_font_size_override("font_size",30)

func buy_supplies(missing,cost):
	if cost+t.bill()>t.money:
		flash="Need "+Paper.dollars(cost-t.money) if cost>t.money else "Not enough cash after payroll"
		draw_dock()
		return
	var before=t.money
	for key in missing:
		if not t.buy_material(key,missing[key]): break
	flash="Supplies   ·   "+Paper.dollars(t.money-before)
	refresh_data()
	draw_all()

func materials():
	route("Materials")
