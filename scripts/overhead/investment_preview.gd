extends Button
## Compute only when Godot actually opens a tooltip. The copy has no world
## connections, so hiring and assigning cannot emit live events or touch a save.
const Town=preload("res://scripts/town/town.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const Production=preload("res://scripts/overhead/production.gd")
const Freight=Production.Freight
var journal
var change=[]
var popup:PanelContainer
var explanation=""
var pending=0
var as_of=0.
var cached_preview={}

func configure(panel,request):
	journal=panel
	change=request
	explanation=tooltip_text
	tooltip_text=""
	mouse_entered.connect(schedule)
	focus_entered.connect(func():
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): schedule())
	focus_exited.connect(dismiss)
	pressed.connect(dismiss)
	mouse_exited.connect(dismiss)
	tree_exiting.connect(dismiss)
	visibility_changed.connect(func():
		if not is_visible_in_tree(): dismiss())

func dismiss():
	pending+=1
	if is_instance_valid(journal) and journal.comparing==self: journal.comparing=null
	if is_instance_valid(popup):
		popup.hide()
		popup.queue_free()
		popup=null

func schedule():
	dismiss()
	if is_instance_valid(journal.comparing): journal.comparing.dismiss()
	journal.comparing=self
	var ticket=pending
	await get_tree().create_timer(.40 if journal.estate_journal else .20,true,false,true).timeout
	if ticket!=pending or not is_visible_in_tree(): return
	show_comparison()

func show_comparison():
	as_of=journal.office.town.trade.now()
	popup=make_panel(explanation)
	if not popup:
		dismiss()
		return
	# Draw in the journal's canvas, outside the clipping scroll container.
	popup.top_level=true
	popup.z_index=100
	popup.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in popup.find_children("*","Control",true,false):
		child.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(popup)
	var anchor=get_global_rect()
	var screen=get_viewport_rect().size
	var size_needed=popup.get_combined_minimum_size()
	var x=anchor.end.x+10
	if x+size_needed.x>screen.x: x=anchor.position.x-size_needed.x-10
	popup.global_position=Vector2(maxf(6,x),clampf(anchor.get_center().y-size_needed.y/2,6,maxf(6,screen.y-size_needed.y-6)))

static func snapshot(t):
	var sim=Town.new()
	for field in ["day","minute","money","plot_owned","suckers","reserve","auto_cart","alarm","owed","paid_day","guns_needed","_next_crate"]:
		sim.set(field,t.get(field))
	for field in ["people","plots","crates","civic","towers","cart","ledger","crafted","storage_sites"]:
		sim.set(field,t.get(field).duplicate(true))
	for field in ["rep","loading","spot_today","_sailed_day","_next_id","_offered_day"]:
		sim.trade.set(field,t.trade.get(field))
	for field in ["contracts","voyages","receipts","offers","owned","history"]:
		sim.trade.set(field,t.trade.get(field).duplicate(true))
	return sim

static func metrics(panel,t):
	# Hovering should never run two new supply simulations in the turn-based
	# game. Compare direct changes here and keep voyage timing on the cards.
	var planning=t.civic.has("estate")
	var f={} if planning else Production.forecast(t)
	var harvest=0
	for q in t.minded_plants():
		if t.person(q.minder).get("state","")!="bonked": harvest+=t.yield_next_day(q)
	if planning: harvest=t.daily_potential()
	var profits=[] if planning else panel.ledger(t,f.plan).profit
	var daily=0.
	for v in profits: daily+=v
	var tr=t.trade
	var capacity=0
	for hull in tr.fleet(): capacity+=tr.hold_size(hull)
	var sales=t.sales_bonus()
	for p in t.with_job("shipper"):
		if not t.sales_active(p) and p.state!="bonked": sales+=t.sales_cut(p)
	var loads={}
	for role in ["miner","logger"]:
		var rate=0.
		for p in t.with_job(role): rate+=1440./t.load_minutes(p)
		loads[role]=snappedf(rate,.01)
	var research=preload("res://scripts/town/lab_tree.gd").per_day(t)
	var radio=0
	for p in t.with_job("recruiter"): radio+=t.radio_hours(p)
	var visits=0
	for id in t.Shops.LIST: visits+=t.Shops.visitors(t,id)
	var guards=0
	for p in t.home_guards(): guards+=t.guard_defense(p)
	var upkeep=0
	var slots=0
	var drivers=0
	var daily_pickup=0
	for rig in Freight.routes(t).values():
		upkeep+=Freight.upkeep(rig)
		slots+=Freight.capacity(rig)
	for rig in Freight.staffed_routes(t):
		drivers+=1
		var minutes=Freight.cycle(t,rig)
		if minutes>0 and is_finite(minutes): daily_pickup+=floori(Freight.capacity(rig)*1440./minutes)
	var paid=0
	for o in tr.open_contracts():
		if planning or f.plan[o.id].left==0:
			var gross=roundi(o.crates*Production.Exchange.expected(panel.office.town,o)/100.) if planning and Production.Exchange.ranged(o) else tr.total(o)
			paid+=gross-o.get("paid",0)
	var values={
		"Home plots":t.capacity(),"Crates / harvest":t.yield_size(),"Reserve":t.reserve,
		"Vehicle slots":slots,"Vehicle upkeep / day":upkeep,"Drivers":drivers,"Haul limit / day":daily_pickup,
		"Order slots":tr.slots(),"Gross due on full orders":paid,
		"New orders after 15m":sales,"Wood loads / day":loads.logger,"Ore loads / day":loads.miner,
		"Research / day":research,"Shop visits / day":visits,"Radio hours saved":radio,"Guard defense":guards,
		"Harvest / 24h":harvest,"Growth cycle":Production.duration(t.grow_minutes()),"Guards at home":t.home_guards().size(),"Staff wages / day":t.daily_wages(),
		"Storage capacity":t.storage_limit(),"Export window":Production.duration(tr.export_age({})/t.storage_rate()),
		"Storage life":Production.duration(tr.shelf_minutes()/t.storage_rate()),
		"Fruit aging at sea":"%d%%"%roundi(tr.sea_ageing()*100),
		"Fleet capacity":capacity,"Fleet / day":tr.daily_cost(tr.next_sailing())}
	if planning:
		values.erase("Gross due on full orders")
		for key in ["Harvest / 24h","Growth cycle","Radio hours saved"]: values.erase(key)
		values["Crates / day"]=harvest
		values["Farmer yield"]="+%d%%"%t.farmer_levels()
		values["Radio days saved"]=snappedf(float(radio)/24.,.1)
		values["Storage life"]="%.1f days"%(tr.shelf_minutes()/t.storage_rate()/1440.)
		values["Export window"]="%.1f days"%(tr.export_age({})/t.storage_rate()/1440.)
		values["Est. gross if filled"]=paid
		values.erase("New orders after 15m")
		values["New order bonus"]=sales
		values["Scouts"]=t.with_job("scout").size()
	else:
		values["Next shipment"]=f.ready[1]
		values["Contract shortage"]=f.risk
		values["Est. profit / day"]=snappedf(daily/profits.size(),.01)
	return values

static func compare(panel,request):
	var sim=snapshot(panel.office.town)
	var start=sim.money
	var log_size=sim.ledger.size()
	var before=metrics(panel,sim)
	var title=""
	var cost=0
	var kind=request[0]
	var id=request[1]
	var extras=[]
	var keep=["Next shipment","Contract shortage","Est. profit / day"]
	match kind:
		"job":
			var p=sim.person(id)
			var role="idle" if p.hired and p.job==request[2] else request[2]
			title=p.name+"  →  "+Town.JOB_NAMES.get(role,"Idle")
			if p.hired:
				if not sim.assign(id,role): return {}
			elif not sim.hire(id,role): return {}
			keep.append_array(["Farmer yield","Crates / day","Growth cycle","Harvest / 24h","Staff wages / day"])
		"dismiss":
			title="Dismiss "+sim.person(id).name
			sim.dismiss(id)
			keep.append("Staff wages / day")
		"expand":
			title="Expand the grove"
			sim.expand()
		"yield":
			title="Increase yield"
			sim.upgrade_yield()
			keep.append("Crates / day" if sim.civic.has("estate") else "Harvest / 24h")
		"reserve":
			title="Keep crates for local use"
			sim.set_reserve(id)
		"routing":
			title="Harvest priority"
			extras.append(["Priority",sim.civic.get("routing","shops").capitalize(),str(id).capitalize()])
			Production.route(sim,id)
		"policy":
			title=str(id).capitalize()
			Production.policy(sim,id)
			extras.append(["Automatic action","Off" if sim.civic[id] else "On","On" if sim.civic[id] else "Off"])
		"sign","bid","starter":
			if kind=="bid":
				var tender=request[2].duplicate(true)
				tender.price=request[3]
				sim.trade.offers.push_front(tender)
			if kind=="starter":
				sim.route_harvest(false)
				if sim.trade.charter():
					var offers=sim.trade.offers.filter(func(o):return o.get("starter",false))
					if not offers: return {}
					id=int(offers[0].id)
				else:
					var lesson=sim.trade.starter(0,sim.trade.sure_day(4))
					sim.trade.offers.push_front(lesson)
					id=lesson.id
			title=("If awarded • " if kind=="bid" else "Sign • ")+sim.trade.contract(id).city
			if not sim.trade.accept(id): return {}
			keep.append("Est. gross if filled" if sim.civic.has("estate") else "Gross due on full orders")
		"cancel":
			title="Cancel • "+sim.trade.contract(id).city
			var old_rep=sim.trade.rep
			sim.trade.cancel(id)
			extras.append(["Reputation",old_rep,sim.trade.rep])
			keep.append("Gross due on full orders")
		"shop":
			var spec=sim.Shops.LIST[id]
			title=spec[0]
			cost=Production.Catalog.get_def(id).price
			var visits=sim.Shops.visitors(sim,id,1)
			var charter=sim.trade.charter()
			var units=visits if charter else sim.Shops.units_per_customer(id)*visits
			var per_crate=sim.Shops.UNITS if charter else spec[4]
			var price=sim.Shops.unit_cents(sim,id)*.01 if charter else spec[3]*.5
			if charter and sim.learned(31):price*=1.3
			extras.append(["Visits / day at L1",0,visits])
			extras.append(["Stock needed / day",0,"%d crates"%ceili(float(units)/per_crate)])
			extras.append(["Gross / day at L1","$0","$%.2f"%(units*price)])
		"fertilize":
			title="Compost • next 24 hours"
			if not sim.fertilize(): return {}
			keep.append("Crates / day" if sim.civic.has("estate") else "Harvest / 24h")
			extras.append(["Spoiled crates",sim.count("spoiled")+4,sim.count("spoiled")])
		"loading":
			title="Load "+sim.trade.contract(id).city+" first"
			sim.trade.set_loading(id)
		"manifest":
			title="Change load • vessel %d"%(id+1)
			sim.trade.assign_load.callv(request.slice(1))
		"layup":
			title="Service • vessel %d"%(id+1)
			sim.trade.toggle_layup(id)
			keep.append("Fleet / day")
		"sell":
			title="Release "+sim.trade.fleet()[id]
			sim.trade.sell_boat(id)
		"vehicle":
			title=Freight.RIGS[id][0]
			if Freight.buy(sim,id)=="": return {}
			keep.append("Drivers")
		"driver","stop","car","retire","optimize":
			var rig=Freight.routes(sim)[id]
			var cycle=Freight.cycle(sim,rig)
			title=Freight.RIGS[rig.kind][0]+" • "+kind
			match kind:
				"driver":
					if not Freight.assign(sim,id,request[2]): return {}
					keep.append("Crates / day" if sim.civic.has("estate") else "Harvest / 24h")
				"stop": Freight.toggle_stop(sim,id,request[2])
				"car": Freight.add_car(sim,id)
				"retire": Freight.retire(sim,id)
				"optimize": Freight.optimize(sim,id)
			if kind!="retire":
				var after_cycle=Freight.cycle(sim,rig)
				extras.append(["Round trip",Production.duration(cycle) if is_finite(cycle) else "Blocked",Production.duration(after_cycle) if is_finite(after_cycle) else "Blocked"])
		"estate","road","rail","lease","defense":
			var site=sim.civic.estates[id]
			var prior=site.duplicate(true)
			title=site.name+" • "+(str(request[2]) if kind=="estate" else kind)
			match kind:
				"road": Freight.road(sim,id)
				"rail": Freight.connect_site(sim,id)
				"lease": Freight.Track.lease(sim,id)
				"defense": Freight.Safety.reinforce(sim,site)
				"estate": Freight.improve(sim,id,request[2])
			for key in ["trees","plots","capacity","speed","defense"]:
				if prior.get(key)!=site.get(key): extras.append([key.capitalize(),prior.get(key,1 if key=="speed" else 4),site[key]])
			if kind in ["lease","rail"]: extras.append(["Track","Offline","Linked" if Freight.Track.path(sim,id) else "Upstream break"])
			if kind=="estate" and request[2] in ["plant","replace"]: extras.append(["New trees ready","—","6h"])
		"market":
			title="Finance "+sim.trade.US.city_name(id)
			if not sim.trade.US.buy(sim,id): return {}
			extras.append(["Market access","Closed","Tomorrow"])
		"boat":
			cost=sim.trade.boat_price(id)
			if not cost: return {}
			sim.trade.fleet().append(id)
			title="Add "+id
			keep.append_array(["Fleet capacity","Fleet / day"])
		"facility":
			var def=Production.Catalog.get_def(id)
			title=def.name
			cost=def.price
			var facilities=sim.civic.get("facilities",{}).duplicate()
			facilities[id]=float(facilities.get(id,0))+1.
			sim.set_facilities(facilities)
			if id=="research_bench": keep.append("Research / day")
			elif id=="compost": extras.append(["Use 4 spoiled crates","—","Feed 8 trees"])
			elif id=="ice_hold": keep.append("Fruit aging at sea")
			else: keep.append_array(["Storage capacity","Export window","Storage life"])
		"upgrade":
			var def=sim.trade.upgrade(id)
			title=def.name
			cost=def.cost
			sim.trade.owned[id]=true
			if def.has("shelf"): keep.append_array(["Export window","Storage life"])
			if def.has("hold"): keep.append("Fleet capacity")
	# Capital outlay is shown once, separately from the operating forecast.
	if sim.money!=start: cost=start-sim.money
	sim.ledger.resize(log_size)
	var after=metrics(panel,sim)
	var rows=extras
	if cost: rows.push_front(["Cash",start,start-cost])
	for key in before:
		if key in keep or before[key]!=after[key]:
			rows.append([key,before[key],after[key]])
	var delta=after.get("Est. profit / day",0)-before.get("Est. profit / day",0)
	var note=""
	if cost>0 and delta>0 and kind!="cancel":
		note="Cost recovered in about %.1f days only if the forecast gain repeats."%(cost/delta)
	if kind=="shop": note="Example with a level 1 seller and sufficient stock, before wages and fines. The shop starts unstaffed."
	if kind=="bid": note="Assumes the offered price wins. Stock and rival bids can change before close."
	if kind=="sign" and after.get("Contract shortage",0)>0: note="At risk. Forecast excludes full payment for short orders."
	if kind=="vehicle": note="Donkey carts use an available farmer automatically. All farmers keep their yield bonus." if sim.civic.has("estate") else "No trips until a farmer is assigned. Driver wages are already in payroll."
	if kind=="expand": note="The plots start empty. Each new tree uses a seed crate."
	if kind=="market": note="New buyers depend on shared demand. Future offers are excluded."
	return {"title":title,"rows":rows,"cost":cost,"note":note}

static func display(key,v):
	if key in ["New orders after 15m","New order bonus"]: return "+%d%%"%v
	if key in ["Cash","Est. gross if filled","Gross due on full orders","Vehicle upkeep / day","Staff wages / day","Fleet / day","Est. profit / day"]:
		return ("−" if v<0 else "")+Town.wage_text(absf(v))
	return str(v)

func make_panel(original:String) -> PanelContainer:
	if change.is_empty() or not is_instance_valid(journal): return null
	# Standalone controls are recreated on any change to the plan. Hovering
	# the same control again need not simulate the purchase a second time.
	if cached_preview.is_empty() or not journal.estate_journal:
		cached_preview=compare(journal,change)
	var result=cached_preview
	if result.is_empty(): return null
	var panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Paper.sheet(Color("fff8e6"),Color("175446"),2,12,5))
	var stack=VBoxContainer.new()
	panel.add_child(stack)
	var green=Color("175446")
	var title=Paper.label(result.title+("   •   $%d upfront"%result.cost if result.cost>0 else "   •   $%d back"%-result.cost if result.cost<0 else ""),15,green,Paper.stencil(),true)
	title.custom_minimum_size.x=345
	stack.add_child(title)
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",12)
	stack.add_child(grid)
	for row in [["","Now","After"]]+result.rows:
		for i in 3:
			var changed=i==2 and row[1]!=row[2] and row[0]!=""
			var color=green if i==2 or row[0]=="" else Paper.INK
			if changed and (row[2] is float or row[2] is int):
				var lower_better=row[0] in ["Vehicle upkeep / day","Staff wages / day","Fleet / day","Contract shortage"]
				if (row[2]>row[1])==lower_better: color=Paper.LABEL_RED
			var text=display(row[0],row[i]) if i and row[0]!="" else row[i]
			var cell=Paper.label(text,13,color,ThemeDB.fallback_font)
			if i: cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			else: cell.size_flags_horizontal=SIZE_EXPAND_FILL
			grid.add_child(cell)
	stack.add_child(HSeparator.new())
	for line in [original,result.note,"See Shipping for shipments and payments." if journal.estate_journal else "Daily profit averages today and four forecast days. Excludes upfront costs and future offers."]:
		if line=="" or line=="Compare before deciding": continue
		var note=Paper.label(line,12,Color("655942"),ThemeDB.fallback_font,true)
		note.custom_minimum_size.x=345
		stack.add_child(note)
	return panel
