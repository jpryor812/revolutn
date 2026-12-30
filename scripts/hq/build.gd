extends Node3D
const Perks=preload("res://scripts/hq/specialist_perks.gd")
const Founder=preload("res://scripts/town/founder.gd")
const C=preload("res://scripts/hq/catalog.gd")
const Inspection=preload("res://scripts/hq/inspection.gd")
var g
var belt
var selected=""
var category="Village"
var requested=""
var materials=false
var land_pin=Vector2.ZERO
var clearing_tags={}
var turn=0
var variety="Gros Michel"
var dragging=false
var origin=Vector2.ZERO
var ghosts=[]
var preview
var preview_code=[]
var outline=Control.new()
var corners=[]
var grove_sites=[]
var allowed=false
var message=""
var last=""
var pin=0

func setup(game):
	g=game
	g.s.upgrades=[]
	add_child(outline)
	outline.mouse_filter=Control.MOUSE_FILTER_IGNORE
	outline.draw.connect(draw_footprint)
	outline.hide()
	set_process(false)

# The inspection uses the same footprint as placement, with a gold outline.
func _process(_dt):
	if g.page=="Inspect":
		outline.queue_redraw()
	else:
		set_process(false)
		if not selected:outline.hide()

# A screen-space rim stays legible even when a wall is only one pixel wide.
func draw_footprint():
	for site in grove_sites:
		var guide=PackedVector2Array()
		for corner in [Vector2(-8,-8),Vector2(8,-8),Vector2(8,8),Vector2(-8,8)]:
			guide.append(g.camera.unproject_position(g.land.ground(site+corner)))
		outline.draw_colored_polygon(guide,Color("76ffac40"))
		guide.append(guide[0])
		outline.draw_polyline(guide,Color("194f38"),4.,true)
		outline.draw_polyline(guide,Color("a5ffbe"),2.,true)
		var anchor=g.camera.unproject_position(g.land.ground(site))
		var text="Plant 10 trees"
		var font=ThemeDB.fallback_font
		if guide[0].distance_to(guide[1])>font.get_string_size(text).x:
			anchor-=Vector2(font.get_string_size(text).x*.5,-6.)
			outline.draw_string_outline(font,anchor,text,HORIZONTAL_ALIGNMENT_LEFT,-1,16,5,Color("194f38"))
			outline.draw_string(font,anchor,text)
	if not corners:return
	var line=PackedVector2Array()
	for p in corners:
		line.append(g.camera.unproject_position(p))
	if pin==-1 and not selected: outline.draw_colored_polygon(line,Color("ffda6555"))
	line.append(line[0])
	outline.draw_polyline(line,Color("1a302c"),4.,true)
	var color=Color("77ffb2") if allowed else Color("ff6b4e")
	outline.draw_polyline(line,color if selected else Color("ffda65"),2.,true)

func plan_model(points,size,valid):
	corners.clear()
	if preview:preview.hide()
	if not points:return
	if g.third:
		allowed=valid
		if selected=="clear" or points.size()>1:return
		var pos3=g.land.ground(points[0])
		var stamp=[selected,true,valid,turn]
		if selected in C.ROADS or selected in ["dock","shipyard"]:stamp.append(points[0])
		if stamp!=preview_code:
			if preview:preview.free()
			preview_code=stamp
			var plan={"id":g.s.next_id,"kind":selected,"x":pos3.x,"z":pos3.z,"progress":1.,"hp":100,"turn":turn,"strain":variety}
			preview=g.land.materials.make(plan,g.land)
			add_child(preview)
			var tint=StandardMaterial3D.new()
			tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			var alpha=.2 if maxf(size.x,size.y)>5. else .5
			tint.albedo_color=Color(.22,1.,.67,alpha) if valid else Color(1.,.23,.15,alpha)
			tint.distance_fade_mode=BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
			tint.distance_fade_min_distance=2.
			tint.distance_fade_max_distance=6.
			for m in preview.find_children("*","GeometryInstance3D",true,false):
				if m is Label3D:m.hide()
				else:
					m.material_override=tint
					m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if selected not in ["dock","shipyard"]:preview.position=pos3
		preview.show()
		return
	for d in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p=points[0].lerp(points[-1],.5)+d*(size+(points[0]-points[-1]).abs())*.5
		corners.append(g.land.ground(p)+Vector3.UP*.2)
	allowed=valid
	if not valid or selected=="clear" or (selected in C.LINES and not guided()):return
	if guided() and points.size()>1:
		var middle=(points[0]+points[-1])*.5
		var key=[selected,turn,g.s.next_id]
		if key!=preview_code:
			if preview:preview.free()
			preview_code=key
			preview=Node3D.new()
			add_child(preview)
			for i in points.size():
				var p=points[i]
				var model=g.land.materials.make({"id":g.s.next_id+i,"kind":selected,"x":p.x,"z":p.y,"progress":1.,"hp":100,"turn":turn},g.land)
				preview.add_child(model)
				model.position=Vector3(p.x-middle.x,0,p.y-middle.y)
		for i in points.size():preview.get_child(i).position.y=g.land.height_at(points[i])
		preview.position=Vector3(middle.x,0,middle.y)
		preview.show()
		return
	var location=g.land.ground(points[0])
	var code=[selected,g.s.next_id,variety]
	if selected in ["dock","shipyard"]:code.append(location.y)
	if code!=preview_code:
		if preview:preview.free()
		preview_code=code
		var b={"id":g.s.next_id,"kind":selected,"x":location.x,"z":location.z,"progress":1.,"hp":100,"turn":turn,"strain":variety}
		preview=g.land.materials.make(b,g.land)
		add_child(preview)
	preview.position.x=location.x
	preview.position.z=location.z
	if selected not in ["dock","shipyard"]:preview.position.y=location.y
	preview.rotation.y=turn*PI*.5
	preview.show()

func prepare_queue():
	if not g.s.has("upgrades"):
		g.s.upgrades=[]
		for b in g.s.buildings:
			if C.LEGACY_METAL.has(b.kind):b.old_metal=C.LEGACY_METAL[b.kind]
	# Orders already paid for under the original rules keep their reward and time.
	for task in g.s.clearing:
		if not task.has("yield_goods"):
			task.yield_goods={"stone":16,"metal":10 if Founder.owned(g.s,16) else 5} if task.zone=="rock" else {"wood":24}
		task.erase("job")

func restore():
	materials=false
	requested=""
	prepare_queue()
	cancel()
	pin=0
	last=""
	variety=g.s.varieties[0]

func cancel():
	if belt:
		belt.tools.hide()
		belt.hide()
		belt.choosing=false
		belt.tool_plan=""
	dragging=false
	selected=""
	message=""
	for n in ghosts:n.hide()
	if preview:preview.free()
	preview=null
	preview_code=[]
	outline.hide()
	corners.clear()
	grove_sites.clear()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if g.third and g.page=="" and not g.frozen() else Input.MOUSE_MODE_VISIBLE

func choose(key):
	cancel()
	selected=key
	if g.third:
		g.pitch=minf(g.pitch,-.32)
		if belt and key=="barricade" and guided():
			belt.choosing=false
			belt.restricted=true
			belt.kinds=["barricade"]
			belt.index=0
			belt.draw_cards()
	turn=0
	suggest_groves()
	g.close_page()
	last=""

func choose_overhead(kind):
	# A service request should keep the same overhead estate the player
	# is looking at, even if they originally opened the journal on foot.
	g.return_on_foot=false
	if g.third:g.set_third(false)
	choose(kind)

func cycle():
	var list=g.s.varieties
	variety=list[(list.find(variety)+1)%list.size()]

func focus(b):
	g.focus(g.pos(b))
	pin=b.id

func select_category(key,plan=""):
	materials=false
	category=key
	requested=plan

func show_buildings(group,plan=""):
	select_category(group,plan)
	g.ui.scroll.scroll_vertical=0
	g.show_page("Build")

func show_materials():
	materials=true
	if g.s.get("trade_intro","")=="services":
		requested=g.ui.coach.service_needed(g)
		category="Defense" if requested=="tower" else "Village"
	g.ui.scroll.scroll_vertical=0
	g.show_page("Build")

func buy_material(kind,n):
	if g.s.cash<g.economy.lot_price(kind,n):return
	g.economy.supply(kind,n)

func panel(ui,key):
	if key=="Build":
		ui.buttons([["Buildings",show_buildings.bind(category,requested),false,"",not materials],["Materials",show_materials,false,"",materials]])
		var board=load("res://scripts/hq/construction_board.gd").new()
		board.g=g
		board.ui=ui
		ui.body.add_child(board)
		board.draw_board()
		return
	ui.heading("Construction & repairs   •   %d builders   •   %.2f work hours / h"%[g.workers("builder").size(),rate("builder")])
	ui.buttons([["Build",g.show_page.bind("Build")],["Assign crew",g.show_page.bind("Hiring")],["Clear land",choose.bind("clear")]])
	ui.text("Builders finish structures and repairs first, then transport upgrades and clearing. Times include work ahead. Select a building on the map to manage it here.")
	var total=0.
	for b in g.s.buildings:
		if b.progress>=1 or b.hp<=0:continue
		total+=b.get("hours",work_hours(b.kind))*(1.-b.progress)
		ui.row(("Repair • " if b.has("repair") else "")+C.ITEMS[b.kind].title,time_left(total))
		ui.buttons([["Locate",focus.bind(b)],["Move first",prioritize.bind(b)],["Cancel & refund",scrap.bind(b)]])
	for u in g.s.upgrades:
		total+=u.left
		ui.row(u.title,duration(total))
		ui.action("Cancel upgrade and refund",cancel_upgrade.bind(u))
	for task in g.s.clearing:
		total+=task.left
		ui.row("Clear %s   •   %s"%[task.zone,yield_line(task.yield_goods)],duration(total))
		ui.buttons([["Locate",g.focus.bind(Vector2(task.x,task.z))],["Cancel clearing",cancel_clearing.bind(task)]])
	if total==0:ui.text("No work pending.")
	ui.heading("Repairs and property")
	var found=false
	for b in g.s.buildings:
		if b.hp>=100 and b.id!=pin:continue
		var d=C.ITEMS[b.kind]
		found=true
		ui.row("%s   •   #%d"%[d.title,b.id],"Condition %d%%"%b.hp)
		if b.id==pin:ui.text(d.benefit+("   •   "+b.strain if b.kind=="farm" else ""))
		var opts=[["Locate",focus.bind(b)]]
		if b.hp<100:
			var bill=repair_bill(b)
			opts.append(["Repair   "+price(bill,1),repair.bind(b),not can_afford(bill,1)])
		if b.kind!="office" and b.progress>=1:opts.append(["Dismantle",ask_scrap.bind(b)])
		ui.buttons(opts)
	if not found:ui.text("All structures in good condition.")

func inspect_land(p:Vector2):
	if guided() or g.battle or g.third or g.mission:return false
	var tile=g.land.resource_patch(p,g.camera.global_position)
	if tile==Vector2.INF:return false
	open_land(tile)
	return true

func open_land(tile):
	pin=-1
	land_pin=tile
	g.ui.scroll.scroll_vertical=0
	g.show_page("Inspect")
	g.center=land_pin
	plan_model([land_pin],g.land.resource_size(land_pin),false)
	outline.show()
	set_process(true)

func land_panel(ui):
	if g.land.resource_kind(land_pin) not in ["forest","rock"]:
		ui.heading("Cleared")
		ui.action("Choose a building",g.show_page.bind("Build"))
		return
	var ahead=queued_work()
	var task=clearing_task(land_pin)
	var queued=false
	for item in g.s.clearing:
		if Vector2(item.x,item.z)==land_pin:
			task=item
			queued=true
			break
		ahead+=item.left
	var terrain=g.land.resource_name(land_pin)
	ui.heading("Clear "+terrain+("" if g.land.single_trees.has(land_pin) else "    •    10 × 10 m"))
	ui.row("Materials on completion",yield_line(task.yield_goods))
	ui.row("Work remaining" if queued else "Clearing time",duration(task.left))
	if rate("builder")<=0:ui.text("Assign builders to start. This patch needs %d hours of work."%task.left)
	elif ahead>0.:ui.row("Including earlier jobs",duration(ahead+task.left))
	if queued:ui.action("Cancel clearing",cancel_clearing.bind(task))
	else:ui.primary("Clear "+terrain,queue_tile.bind(land_pin))
	ui.buttons([["Assign builders",g.show_page.bind("Hiring")],["Work queue",g.show_page.bind("Works")],["Close",g.close_page]])

func queue_tile(point):
	choose("clear")
	commit([point])
	cancel()

func cancel_clearing(task):
	g.s.clearing.erase(task)

func ask_scrap(b):
	g.pause_event("Dismantle "+C.ITEMS[b.kind].title+"?","Recover the original building materials and cash. Damaged structures return only their remaining value.",[["Dismantle",scrap.bind(b)],["Keep it",Callable()]])

func repair_bill(b):
	var bill={}
	for k in ["cash","wood","metal","stone"]:
		bill[k]=ceili(C.ITEMS[b.kind][k]*.4*(1.-b.hp/100.))
	return bill

func repair(b):
	var bill=repair_bill(b)
	if not g.s.buildings.has(b) or b.hp>=100 or b.progress<1. or not can_afford(bill,1):return
	charge(bill,1)
	b.repair={"bill":paid_bill(bill),"hp":b.hp}
	b.hours=maxf(1.,C.ITEMS[b.kind].hours*.4*(1.-b.hp/100.))
	b.progress=0.
	b.hp=100.
	if g.get("town"):g.town.stats()
	g.land.refresh()
	g.note("Repair queued • "+C.ITEMS[b.kind].title)

func scrap(b):
	if not g.s.buildings.has(b):return
	if b.has("repair"):
		# Undo the repair order, never create a pristine building on cancel.
		refund(b.repair.bill,1.)
		b.hp=b.repair.hp
		b.progress=1.
		b.erase("hours")
		b.erase("repair")
		g.note("Repair cancelled")
	else:
		if b.kind=="office":return
		var materials=C.ITEMS[b.kind].duplicate()
		materials.cash=b.get("paid_cash",materials.cash)
		if b.has("old_metal"):materials.metal=b.old_metal
		refund(materials,clampf(b.hp/100.,0.,1.))
		if b.has("replaces"):g.s.buildings.append(b.replaces)
		g.s.buildings.erase(b)
		if b.kind=="tower":
			for guard in g.s.people:
				if guard.get("post",-1)==b.id:
					guard.erase("post")
					guard.erase("watch")
		g.note(C.ITEMS[b.kind].title+" removed")
	if g.get("town"):g.town.stats()
	g.land.refresh()
	move_out_of_worksite()

func refund(bill,ratio):
	for k in ["cash","wood","metal","stone"]:
		var amount=floori(bill[k]*ratio)
		g.s[k]+=amount
		# Refunds reduce spending and are never counted as contract sales.
		if k=="cash":
			var offset=mini(amount,g.s.expenses)
			g.s.expenses-=offset
			g.s.revenue+=amount-offset

func move_out_of_worksite():
	# A queued structure may finish after someone walked onto its footprint.
	var combat=g.get("combat")
	if not combat or combat.site or not combat.player:return
	combat.rebuild()
	var p=combat.planar(combat.player.position)
	if not combat.can_walk(p):combat.player.position=combat.free_spot(p)


func prioritize(b):
	if not g.s.buildings.has(b) or b.progress>=1.:return
	g.s.buildings.erase(b)
	g.s.buildings.push_front(b)

func rate(role):
	var levels=g.power(role)
	var speed=1.+.05*levels if levels>0 else 0.
	if role=="builder":
		if Founder.owned(g.s,10):speed*=1.15
		if Founder.owned(g.s,12):speed*=1.25
	return speed

func work_hours(kind):
	var base=C.ITEMS[kind].hours
	if kind=="farm" and Founder.owned(g.s,25):base*=.75
	return base*.75 if kind=="farm" and not g.sites("nursery").is_empty() else base

func duration(h):
	return time_left(h,true)

func time_left(h,compact=false):
	var speed=rate("builder")
	if speed<=0:return "Needs builder"
	var hours=h/speed
	if g.get("turns") and g.turns.preparing(g):
		return "%.1f h"%hours if compact else "%.1f Hours Left"%hours
	# Preparation has already used part of the next turn's builder time.
	var weeks=maxi(1,ceili((hours+g.s.get("prepaid",0.))/24.))
	if compact:return "%d wk"%weeks
	return "1 Week Left" if weeks==1 else "%d Weeks Left"%weeks

func site_time_left(site):
	var total=0.
	for b in g.s.buildings:
		if b.progress>=1. or b.hp<=0:continue
		total+=b.get("hours",work_hours(b.kind))*(1.-b.progress)
		if b.id==site.id:break
	return time_left(total)

func tutorial_tower():
	return g.s.get("trade_intro","") in ["shipping","contracts","cart","cart_bought","services"] and not g.s.get("tower_lesson_done",false)

# Placement only. Repairs, transport upgrades and guided instant plots
# keep their own bills and worker schedules.
func instant(kind=selected):
	if kind=="tower" and tutorial_tower():return true
	return g.s.get("instant_build",false) and not guided() and g.s.get("trade_intro","")!="shipping"

func can_toggle():
	return selected and selected!="clear" and not guided() and g.s.get("trade_intro","")!="shipping" and not (selected=="tower" and tutorial_tower())

func toggle_timing():
	if not can_toggle():return
	set_instant(not instant())
	if belt and belt.visible:belt.draw_cards()
	frame(0.)

func set_instant(on):
	g.s.instant_build=on
	if belt:belt.tool_plan=""
	last=""

func plan_duration(kind):
	return "Instant" if instant(kind) else duration(work_hours(kind))

func cash_cost(d):
	var base=roundi(d.cash*.9) if Perks.has(g.s,"builder") else d.cash
	return base*4 if d.has("size") and instant("tower" if d==C.ITEMS.tower else "") else base

# Store what the builder charged so a later perk never changes a refund.
func paid_bill(d):
	var bill=d.duplicate()
	bill.cash=cash_cost(d)
	return bill

func price(d,n):
	var parts=["$%d"%(cash_cost(d)*n)]
	for key in ["wood","stone","metal"]:
		if d[key]:parts.append("%d %s"%[d[key]*n,key])
	return "   ".join(parts)

func can_afford(d,n):
	if g.s.cash<cash_cost(d)*n:return false
	for k in ["wood","metal","stone"]:
		if g.s[k]<d[k]*n:return false
	return true

func charge(d,n):
	g.pay(cash_cost(d)*n)
	for k in ["wood","stone","metal"]:g.s[k]-=d[k]*n

func queue_upgrade(id:String,title:String,bill:Dictionary,hours:float):
	if id=="" or hours<=0. or upgrade_eta(id)>=0. or not can_afford(bill,1):return false
	charge(bill,1)
	g.s.upgrades.append({"id":id,"title":title,"bill":paid_bill(bill),"left":hours})
	g.note(title+" queued    •    "+duration(queued_work()))
	return true

func cancel_upgrade(u):
	if not u in g.s.upgrades:return
	g.s.upgrades.erase(u)
	refund(u.bill,1.)

func update_timers():
	var work=0.
	for b in g.s.buildings:
		if b.progress>=1 or b.hp<=0:continue
		work+=b.get("hours",work_hours(b.kind))*(1.-b.progress)
		if not g.land.structures.has(b.id):continue
		var tag=g.land.structures[b.id].node.get_node_or_null("Completion")
		if not tag:continue
		tag.text=time_left(work)
	if not g.s.clearing and not clearing_tags:return
	for u in g.s.upgrades:work+=u.left
	var active={}
	for task in g.s.clearing:
		work+=task.left
		var point=Vector2(task.x,task.z)
		active[point]=true
		if not clearing_tags.has(point):
			var label=Label3D.new()
			label.modulate=Color("ffdb6e")
			label.outline_modulate=Color("212817")
			label.outline_size=9
			label.font_size=20
			label.pixel_size=.00095
			label.fixed_size=true
			label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test=true
			label.visibility_range_end=280
			g.land.add_child(label)
			clearing_tags[point]=label
		var timer=clearing_tags[point]
		timer.position=g.land.ground(point)+Vector3.UP*(3. if task.zone=="rock" else 7.)
		timer.text="Clear  •  "+duration(work)
	for point in clearing_tags.keys():
		if active.has(point):continue
		clearing_tags[point].queue_free()
		clearing_tags.erase(point)

func structure_work():
	var left=0.
	for b in g.s.buildings:
		if b.hp>0 and b.progress<1.:left+=b.get("hours",work_hours(b.kind))*(1.-b.progress)
	return left

func queued_work():
	var hours=structure_work()
	for u in g.s.upgrades:hours+=u.left
	return hours

func upgrade_eta(id:String,hours=0.):
	var left=structure_work()
	var speed=rate("builder")
	for u in g.s.upgrades:
		left+=u.left
		if u.id==id:return left/speed if speed else INF
	if id!="":return -1.
	return (left+hours)/speed if speed else INF

# One tile is 10 m across. Density sets both the work required and the harvest.
# Save the quoted yield so later skill changes cannot silently revise a contract.
func clearing_task(p):
	if g.land.single_trees.has(p):
		return {"x":p.x,"z":p.y,"zone":"tree","left":8.,"yield_goods":{"wood":24}}
	var zone=g.land.zone(p)
	var density=1+posmod(roundi(p.x*.1)*7+roundi(p.y*.1)*11+int(g.s.seed),3)
	var goods={"wood":100*density}
	if zone=="rock":
		goods={"stone":80*density,"metal":(40 if Founder.owned(g.s,16) else 20)*density}
	return {"x":p.x,"z":p.y,"zone":zone,"left":20.*density,"yield_goods":goods}

func yield_line(goods):
	var parts=[]
	for k in goods:parts.append("+%d %s"%[goods[k],k])
	return ", ".join(parts)

func clearing_quote(points):
	var hours=queued_work()
	for task in g.s.clearing:hours+=task.left
	var goods={}
	for p in points:
		var task=clearing_task(p)
		hours+=task.left
		for k in task.yield_goods:goods[k]=goods.get(k,0)+task.yield_goods[k]
	return "Clear %d   •   %s   •   %s"%[points.size(),yield_line(goods),duration(hours)]

func finish_project(b):
	if not b.has("repair"):
		# Repeatedly dismantling and replacing one piece must not farm XP.
		var key="%s:%d,%d"%[b.kind,roundi(2*b.x),roundi(2*b.z)]
		if not g.s.has("build_credit"):g.s.build_credit={}
		if not g.s.build_credit.has(key):
			g.s.build_credit[key]=true
			g.earn(1 if b.kind in C.LINES else 8)
			g.s.built+=1
			if not b.kind in C.LINES:g.s.projects=g.s.get("projects",0)+1
	b.erase("hours")
	b.erase("repair")
	b.erase("replaces")
	if not b.kind in C.LINES:g.note("Completed   •   "+C.ITEMS[b.kind].title)

func tick(h):
	var budget=h*rate("builder")
	var changed=false
	for b in g.s.buildings:
		if budget<=0:break
		if b.progress>=1 or b.hp<=0:continue
		var hours=b.get("hours",work_hours(b.kind))
		var spend=minf(budget,hours*(1.-b.progress))
		b.progress+=spend/hours
		budget-=spend
		if b.progress>.99999:
			b.progress=1.
			changed=true
			finish_project(b)
	# Spend only the remaining budget. The same crew cannot also work a full
	# shift on road upgrades or clear another plot in parallel.
	while budget>0. and g.s.upgrades:
		var u=g.s.upgrades.front()
		var spent=minf(u.left,budget)
		u.left-=spent
		budget-=spent
		if u.left>.0001:break
		g.s.upgrades.pop_front()
		g.economy.complete_upgrade(u.id)
		g.note("Completed   •   "+u.title)
	while budget>0. and g.s.clearing:
		var task=g.s.clearing.front()
		var spent=minf(task.left,budget)
		task.left-=spent
		budget-=spent
		if task.left>.0001:break
		g.s.clearing.pop_front()
		g.land.set_cleared(Vector2(task.x,task.z))
		for k in task.yield_goods:g.reward(k,task.yield_goods[k])
		g.earn(2)
		g.note("Cleared %s   •   %s"%[task.zone,yield_line(task.yield_goods)])
		changed=true
	if changed:
		g.land.refresh()
		move_out_of_worksite()

func snap(p):
	var unit=10. if selected=="clear" else (4. if selected in C.ROADS else (.5 if selected in C.LINES else 1.))
	return p.snapped(Vector2.ONE*unit)

func rect(b):
	var size=C.size_of(b)
	return Rect2(g.pos(b)-size*.5,size)

# The walkable pier extends beyond the construction lot.
func pier_distance(b,p):
	if b.kind not in ["dock","shipyard"] or b.progress<1 or b.hp<=0:return -1.
	var local=(p-g.pos(b)).rotated(b.get("turn",0)*PI*.5)
	return local.y if absf(local.x)<=3. and local.y>=0. and local.y<=28. else -1.

func inspect_at(p):
	if selected or guided() or g.third or g.battle or g.mission:return false
	for b in g.s.buildings:
		if rect(b).has_point(p) or pier_distance(b,p)>=0:
			open_site(b,"Works")
			return true
	return false

func nearest_site():
	if not g.crates.available(g):return {}
	var p=g.combat.planar(g.combat.player.position)
	var nearest={}
	var distance=5.
	var road={}
	var road_distance=5.
	for b in g.s.buildings:
		if pier_distance(b,p)>=0:return b
		if absf(p.x-b.x)>15. or absf(p.y-b.z)>15.:continue
		var box=rect(b)
		var d=p.distance_to(p.clamp(box.position,box.end))
		# Standing on a road should not prevent inspecting the adjacent store.
		if b.kind in C.ROADS:
			if d<road_distance:
				road=b
				road_distance=d
		elif d<distance:
			nearest=b
			distance=d
	return nearest if nearest else road

func at_market(b):
	return b.kind=="dock" and pier_distance(b,g.combat.planar(g.combat.player.position))>=10.

func walk_menu():
	if g.battle or not g.crates.available(g) or belt.visible or g.frozen():return {}
	if g.landing.near_bench() and g.sites("office"):return {"title":"Workbench","page":"Workbench"}
	if g.s.get("manual_case",{}) and g.crates.action(g):return {}
	if g.landing.nearby() or g.landing.drill.nearby():return {}
	var b=nearest_site()
	var p=g.combat.planar(g.combat.player.position)
	if b and b.kind in C.ROADS:b={}
	# A grove's five-metre reach can overlap a neighbouring tree or rock.
	if not b or pier_distance(b,p)<0:
		var reach=3.
		if b:
			var box=rect(b)
			reach=minf(reach,p.distance_to(p.clamp(box.position,box.end)))
		var tile=g.land.nearby_resource(p,reach)
		if tile!=Vector2.INF:
			return {"title":"Tree clearing" if g.land.resource_kind(tile)=="forest" else "Rock clearing","page":"Inspect","tile":tile}
	if not b:return {}
	var menu=Inspection.menu(b)
	if at_market(b):menu={"title":"Materials","page":"Market"}
	if menu.page in ["Recruiting","Villages"] and g.turns.preparing(g):
		menu={"title":"Defense","page":"Defense"}
	menu.id=b.id
	return menu

func open_walk_menu(menu):
	if menu.page=="Workbench":
		g.open_workbench()
	elif menu.has("tile"):
		open_land(menu.tile)
	else:
		pin=menu.id
		g.show_page(menu.page,menu.get("section",""))

func inspection_hint():
	if g.battle:return ""
	var b=nearest_site()
	if not b or not Inspection.destination(b.kind):return ""
	return "I   Inspect "+C.ITEMS[b.kind].title

func inspect_near():
	if g.battle or not g.crates.available(g):return
	var b=nearest_site()
	if not b:
		g.note("Approach a building to inspect it.")
		return
	var fallback={"office":"Ledger","scout":"Villages","radio":"Recruiting","tower":"Defense"}
	open_site(b,fallback.get(b.kind,"Works"))

func open_site(b,fallback):
	pin=b.id
	if not Inspection.destination(b.kind):
		g.show_page(fallback)
		return
	g.ui.scroll.scroll_vertical=0
	g.show_page("Inspect")
	g.center=g.pos(b)
	plan_model([g.center],C.size_of(b),false)
	outline.show()
	set_process(true)

func inspection_panel(ui):
	if pin==-1:
		land_panel(ui)
		return
	for b in g.s.buildings:
		if b.id==pin:
			Inspection.draw(g,ui,b)
			return
	ui.text("This building has been removed.")
	ui.action("Close",g.close_page)

func guided():
	return g.get("landing") and g.landing.opening

# Extend the actual starter rows, including plantations that were moved
# during landing. Reuse placement validation, so a hint never points at
# another building or a patch that still needs clearing.
func suggest_groves():
	grove_sites.clear()
	if selected!="farm" or g.s.get("trade_intro","")!="shipping":return
	var farms=g.s.buildings.filter(func(b):return b.kind=="farm")
	if farms.size()<4 or farms.size()>=6:return
	for distance in [18,17,16]:
		for direction in [-1,1]:
			for farm in farms:
				var site=g.pos(farm)+Vector2(0,distance*direction)
				if grove_sites.any(func(existing):return absf(existing.x-site.x)<16. and absf(existing.y-site.y)<16.):continue
				if problem([site]):continue
				grove_sites.append(site)
				if grove_sites.size()>=6-farms.size():return

func path(target):
	var end=snap(target)
	if guided():return g.landing.plots(end)
	if selected=="clear" and g.camera and (not dragging or origin==end):
		var hit=g.land.resource_patch(target,g.camera.global_position)
		if hit!=Vector2.INF:return [hit]
	for site in grove_sites:
		if absf(target.x-site.x)<=8. and absf(target.y-site.y)<=8.:return [site]
	var start=origin if dragging else end
	if not selected in C.LINES and selected!="clear":return [end]
	var delta=end-start
	var vertical=absf(delta.y)>absf(delta.x)
	if delta.length()>=1.:
		if selected in ["rail","bridge"]:turn=int(not vertical)
		elif not selected in C.ROADS:turn=int(vertical)
	var unit=10. if selected=="clear" else C.ITEMS[selected].size.x
	var axis=Vector2.DOWN if vertical else Vector2.RIGHT
	var steps=roundi(delta.dot(axis)/unit)
	var list=[]
	for i in mini(101,absi(steps)+1):
		var point=start+axis*i*signi(steps)*unit
		if selected=="clear" and steps!=0:
			# A clearing stroke can cross open ground and earlier work orders.
			if g.land.zone(point) not in ["forest","rock"]:continue
			if g.s.clearing.any(func(job):return job.x==point.x and job.z==point.y):continue
		if selected in C.ROADS and steps!=0:
			if g.s.buildings.any(func(b):return b.kind==selected and g.pos(b)==point):continue
		list.append(point)
	return list

# Keep paths and small service lots usable. Extra housing and
# plantations go on the new land opened up by the building crew.
func expansion_lot(kind):
	var kinds=[]
	var allowance=0
	var opening_lots=g.s.has("trade_intro") or g.s.get("founding_needs",false)
	match kind:
		"farm":
			kinds=["farm"]
			allowance=6 if opening_lots else 4
		"cottage","duplex","apartment","barracks":
			kinds=["cottage","duplex","apartment","barracks"]
			allowance=5 if opening_lots else 4
		_:return false
	var occupied=0
	for b in g.s.buildings:
		if b.kind in kinds:occupied+=1
	return occupied>=allowance

func problem(points):
	if points.is_empty():return "No new tiles in this line"
	if not selected:return "Choose a structure"
	if guided():
		var msg=g.landing.site_error(points)
		if msg:return msg
	if selected=="farm" and variety not in g.s.varieties:return "Research the variety first"
	if selected!="clear":
		var d=C.ITEMS[selected]
		if g.s.level<d.level:return "Locked"
		if not can_afford(d,points.size()):return "Need "+price(d,points.size())
	for p in points:
		var z=g.land.zone(p)
		if selected=="clear":
			if g.land.resource_kind(p) not in ["forest","rock"]:return "Select trees or boulders"
			if g.s.clearing.any(func(job):return job.x==p.x and job.z==p.y):return "Already queued"
			continue
		var r=rect({"kind":selected,"x":p.x,"z":p.y,"turn":turn}).grow(-.04)
		if not Rect2(-400,-680,800,800).encloses(r):return "Outside the estate"
		var waterfront=selected in ["dock","shipyard"]
		if waterfront:
			if turn!=0:return "Rotate the pier toward the southern sea"
			if p.y<60 or z=="water" or g.land.zone(p+Vector2(0,23))!="water":return "Place the pier on the southern shore"
		var check=[p,r.position,r.end,Vector2(r.end.x,r.position.y),Vector2(r.position.x,r.end.y)]
		# Check every intersected 10 m resource patch, including midpoints
		# along the long edges of plantations and warehouses.
		if r.size.x>10 or r.size.y>10:
			for x in range(roundi(r.position.x/10.),roundi(r.end.x/10.)+1):
				for y in range(roundi(r.position.y/10.),roundi(r.end.y/10.)+1):
					check.append(Vector2(x*10,y*10).clamp(r.position,r.end))
		var high=g.land.height_at(p)
		for q in check:
			var at=g.land.zone(q)
			if at=="water" and not waterfront and selected!="bridge":return "Requires land"
			if at in ["forest","rock"]:return "Clear "+at+" first"
			if not waterfront and selected not in C.ROADS and absf(g.land.height_at(q)-high)>.48:return "Too steep   •   Find flatter ground"
		for b in g.s.buildings:
			if b.kind=="gate" and selected in C.ROADS or selected=="gate" and b.kind in C.ROADS:continue
			if selected in C.ROADS and b.kind in C.ROADS and g.pos(b)==p and selected!=b.kind and b.progress==1:continue
			if rect(b).intersects(r):return "Occupied by "+C.ITEMS[b.kind].title
		if expansion_lot(selected) and not g.s.cleared.has(g.land._tile(p)):
			return "Expand onto a patch cleared by builders   •   B → Clear trees or boulders"
	return ""

func commit(points):
	# Validate the entire stroke before charging a single piece.
	var seen={}
	for point in points:
		var tree=selected=="clear" and g.land.single_trees.has(point)
		if seen.has(point) or (not tree and point!=snap(point)):return false
		seen[point]=true
	var reason=problem(points)
	if reason!="":
		g.note(reason)
		return false
	var confirmation=clearing_quote(points) if selected=="clear" else "%s ×%d queued   •   %s to finish"%[C.ITEMS[selected].title,points.size(),duration(structure_work()+work_hours(selected)*points.size())]
	var rush=selected!="clear" and instant()
	if rush:confirmation="%s ×%d built   •   Instant"%[C.ITEMS[selected].title,points.size()]
	if selected!="clear":charge(C.ITEMS[selected],points.size())
	for p in points:
		if selected=="clear":
			g.s.clearing.append(clearing_task(p))
			continue
		var previous=null
		if selected in C.ROADS:
			for old in g.s.buildings:
				if old.kind in C.ROADS and g.pos(old)==p:
					previous=old
					g.s.buildings.erase(old)
					break
		var planting=selected=="farm" and g.s.get("trade_intro","")=="shipping" and g.sites("farm").size()<6
		var b=g.place(selected,p,1. if guided() or planting or rush else 0.)
		b.paid_cash=cash_cost(C.ITEMS[selected])
		if planting:g.economy.recompute()
		b.turn=turn
		if previous:b.replaces=previous
		if selected=="farm":b.strain=variety
		if rush:finish_project(b)
	g.land.refresh()
	if rush:
		if selected=="tower" and tutorial_tower():
			g.s.tower_lesson_done=true
			set_instant(false)
		if g.get("town"):
			g.town.stats()
			if g.town.desk.get("petition",{}):g.town.petition()
		if g.economy.has_method("recompute"):g.economy.recompute()
		move_out_of_worksite()
	if guided():
		g.landing.built()
		return true
	suggest_groves()
	if g.s.has("trade_intro") and g.ui.coach.placed(g,selected):
		requested=""
		return true
	if not rush and g.get("paused"):confirmation+="   •   End the week to advance work"
	g.note(confirmation)
	requested=""
	last=""
	return true

func rotate_plan():
	if selected not in ["dock","shipyard"]:turn=(turn+1)%4
	else:g.note("Piers face the southern sea.")

func input(event):
	if not selected:return false
	if event is InputEventKey and event.pressed and not event.echo:
		if belt and belt.tools.visible and belt.navigate(event.keycode):return true
		if event.keycode==KEY_F:
			toggle_timing()
			return true
		if event.keycode==KEY_R:
			rotate_plan()
			return true
		if event.keycode==KEY_ESCAPE:cancel();return true
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			cancel()
			return true
		if event.button_index==MOUSE_BUTTON_LEFT:
			var at=g.aim_point(event.position)
			var p=Vector2(at.x,at.z)
			if event.pressed:
				dragging=true
				origin=snap(p)
			elif dragging:
				commit(path(p))
				dragging=false
			return true
	return false

func frame(_dt):
	if not selected:return
	if belt:belt.sync_tools()
	if dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):dragging=false
	var at=g.aim_point()
	var points=path(Vector2(at.x,at.z))
	outline.visible=not g.third
	if outline.visible:outline.queue_redraw()
	var signature=str([points,turn,selected,g.third,g.s.next_id,g.s.buildings.size(),g.s.cleared.size(),g.s.cash,g.s.wood,g.s.metal,g.s.stone,g.s.clearing.size(),g.land.revision])
	if last==signature:
		if selected=="clear" and allowed:message=clearing_quote(points)
		return
	last=signature
	var why=problem(points)
	var size=g.land.resource_size(points[0]) if selected=="clear" and points else (Vector2(10,10) if selected=="clear" else C.size_of({"kind":selected,"turn":turn}))
	message=(C.ITEMS[selected].title+"   •   "+why) if why and selected!="clear" and not guided() else why
	plan_model(points,size,not why)
	if not why:
		if selected=="clear":
			message=clearing_quote(points)
		else:
			message=C.ITEMS[selected].title+" ×%d    "%points.size()+price(C.ITEMS[selected],points.size())+("   •   Instant 4×" if instant() else "")
	if g.third and can_toggle() and not (belt and belt.visible):message+="   •   F "+("Queue" if instant() else "Instant 4×")
	for n in ghosts:n.hide()
	if preview and preview.visible:return
	for i in points.size():
		if ghosts.size()<=i:
			var node=MeshInstance3D.new()
			node.mesh=BoxMesh.new()
			var mat=StandardMaterial3D.new()
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			node.material_override=mat
			add_child(node)
			ghosts.append(node)
		var ghost=ghosts[i]
		ghost.visible=true
		ghost.mesh.size=Vector3(size.x,.36,size.y)
		ghost.position=g.land.ground(points[i])+Vector3.UP*.21
		if selected=="bridge":ghost.position.y=maxf(ghost.position.y,1.1)
		ghost.material_override.albedo_color=Color(.96,.16,.1,.68) if why else Color(.1,1.,.42,.67)
