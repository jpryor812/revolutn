extends Button
## Compute only when Godot actually opens a tooltip. The copy has no world
## connections, so hiring and assigning cannot emit live events or touch a save.
const Town=preload("res://scripts/town/town.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const Production=preload("res://scripts/overhead/production.gd")
var journal
var change=[]
var popup:PanelContainer
var explanation=""
var pending=0

func configure(panel,request):
	journal=panel
	change=request
	explanation=tooltip_text
	tooltip_text=""
	mouse_entered.connect(schedule)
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
	journal.comparing=self
	var ticket=pending
	await get_tree().create_timer(.20,true,false,true).timeout
	if ticket!=pending or not is_visible_in_tree(): return
	show_comparison()

func show_comparison():
	popup=make_panel(explanation)
	if not popup: return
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
	for field in ["people","plots","crates","civic","towers","cart","ledger","crafted"]:
		sim.set(field,t.get(field).duplicate(true))
	for field in ["rep","loading","spot_today","_sailed_day"]:
		sim.trade.set(field,t.trade.get(field))
	for field in ["contracts","voyages","owned"]:
		sim.trade.set(field,t.trade.get(field).duplicate(true))
	return sim

static func metrics(panel,t):
	var f=Production.forecast(t)
	var harvest=0
	for q in t.minded_plants():
		if t.person(q.minder).get("state","")!="bonked": harvest+=t.yield_next_day(q)
	var profits=panel.ledger(t).profit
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
	var research=0
	for p in t.with_job("botanist"): research+=t.level(p,"botanist")
	var radio=0
	for p in t.with_job("recruiter"): radio+=t.radio_hours(p)
	var visits=0
	for id in t.Shops.LIST: visits+=t.Shops.visitors(t,id)
	var guards=0
	for p in t.home_guards(): guards+=t.guard_defense(p)
	return {
		"New orders after 15m":sales,"Wood loads / day":loads.logger,"Ore loads / day":loads.miner,
		"Research / day":research,"Shop visits / day":visits,"Radio hours saved":radio,"Guard defense":guards,
		"Harvest / 24h":harvest,"Growth cycle":Production.duration(t.grow_minutes()),"Guards at home":t.home_guards().size(),"Staff wages / day":t.daily_wages(),
		"Storage capacity":t.storage_limit(),"Export window":Production.duration(tr.shelf_minutes()*2./3./t.storage_rate()),
		"Storage life":Production.duration(tr.shelf_minutes()/t.storage_rate()),
		"Fruit aging at sea":"%d%%"%roundi(tr.sea_ageing()*100),
		"Fleet capacity":capacity,"Fleet / day":tr.daily_cost(tr.next_sailing()),
		"Next shipment":f.ready[1],"Contract shortage":f.risk,
		"Est. profit / day":snappedf(daily/profits.size(),.01)}

static func compare(panel,request):
	var sim=snapshot(panel.office.town)
	var before=metrics(panel,sim)
	var title=""
	var cost=0
	var kind=request[0]
	var id=request[1]
	var keep=["Next shipment","Contract shortage","Est. profit / day"]
	match kind:
		"job":
			var p=sim.person(id)
			var role="idle" if p.hired and p.job==request[2] else request[2]
			title=p.name+"  →  "+Town.JOB_NAMES.get(role,"Idle")
			if p.hired:
				if not sim.assign(id,role): return {}
			elif not sim.hire(id,role): return {}
			keep.append_array(["Harvest / 24h","Staff wages / day"])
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
			facilities[id]=true
			sim.set_facilities(facilities)
			keep.append_array(["Storage capacity","Export window","Storage life"] if id!="ice_hold" else ["Fruit aging at sea"])
		"upgrade":
			var def=sim.trade.upgrade(id)
			title=def.name
			cost=def.cost
			sim.trade.owned[id]=true
			if def.has("shelf"): keep.append_array(["Export window","Storage life"])
			if def.has("hold"): keep.append("Fleet capacity")
	var after=metrics(panel,sim)
	var rows=[]
	for key in before:
		if key in keep or before[key]!=after[key]:
			rows.append([key,before[key],after[key]])
	return {"title":title,"rows":rows,"cost":cost}

static func display(key,v):
	if key=="New orders after 15m": return "+%d%%"%v
	if key in ["Staff wages / day","Fleet / day","Est. profit / day"]:
		return ("−" if v<0 else "")+Town.wage_text(absf(v))
	return str(v)

func make_panel(original:String) -> PanelContainer:
	if change.is_empty() or not is_instance_valid(journal): return null
	var result=compare(journal,change)
	if result.is_empty(): return null
	var panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Paper.sheet(Color("fff8e6"),Color("175446"),2,12,5))
	var stack=VBoxContainer.new()
	panel.add_child(stack)
	var green=Color("175446")
	var title=Paper.label(result.title+("   •   $%d upfront"%result.cost if result.cost else ""),15,green,Paper.stencil(),true)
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
				var lower_better=row[0] in ["Staff wages / day","Fleet / day","Contract shortage"]
				if (row[2]>row[1])==lower_better: color=Paper.LABEL_RED
			var text=display(row[0],row[i]) if i and row[0]!="" else row[i]
			var cell=Paper.label(text,13,color,ThemeDB.fallback_font)
			if i: cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			else: cell.size_flags_horizontal=SIZE_EXPAND_FILL
			grid.add_child(cell)
	stack.add_child(HSeparator.new())
	for line in [original,"Profit averages today and four forecast days. Excludes purchase price and unsigned orders."]:
		if line=="" or line=="Compare before deciding": continue
		var note=Paper.label(line,12,Color("655942"),ThemeDB.fallback_font,true)
		note.custom_minimum_size.x=345
		stack.add_child(note)
	return panel
