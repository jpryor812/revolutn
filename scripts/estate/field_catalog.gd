extends RefCounted
## A view of the existing shop, freight yard and construction definitions.
## No inventory or money lives on the interface.
const Pieces=preload("res://scripts/build/piece_catalog.gd")
const Production=preload("res://scripts/overhead/production.gd")
const Board=preload("res://scripts/ui/settlement_board.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const GROUPS={
	"Settlement":["Defense","Shelter","Food","Water","Happiness","Walls & floors","Utilities","Shops"],
	"Shipping":["Fleet","Vehicles","Storage","Production","Upgrades"]}
const HULLS={"schooner":"Schooner","coaster":"Coastal steamer","freighter":"Freighter","liner":"Great White liner"}
const PORTS=["Havana and New Orleans","Adds Miami and Houston","Adds New York and Boston","Adds Liverpool"]

static func group(d):
	if d.id in ["research_bench","compost"]: return "Production"
	if d.id in Pieces.STORAGE: return "Storage"
	if d.id=="workbench": return "Utilities"
	if d.row==1: return "Shelter"
	return Pieces.ROWS[d.row]

static func item(title,art,key,price,detail,problem="",run=Callable(),materials={}):
	var monetary=price is int or price is float
	var cash=int(price) if monetary else 0
	return {"title":title,"art":art,"key":key,"price":Paper.dollars(cash) if monetary else price,"cash":cash,"materials":materials,"detail":detail,"problem":problem,"run":run}

static func supplies(t,option):
	var missing=t.stock.missing(option.materials)
	return {"missing":missing,"cost":t.material_quote(missing)}

static func piece(g,d):
	var option=Production.build(g.m.campaign,d.id)
	d=g.m.build_mode.priced(d)
	var price=int(d.get("price",0))
	var cost=g.t.stock.format_cost(d.cost)
	var lock=option.text.get_slice("   •   ",0) if option.off else ""
	if not g.t.plot_owned: lock="Buy the village first"
	if not lock:
		if d.id in ["rack","vents","icehouse"] and not g.t.storage_limit(): lock="Warehouse required"
		elif d.id=="icehouse" and not g.m.campaign.community.count("vents"): lock="Ventilation required"
		elif d.id=="industrial" and not g.m.campaign.community.count("icehouse"): lock="Cold storage required"
		elif d.id=="ice_hold" and g.t.trade.owned.has("ice"): lock="Already equipped"
	var detail=(benefit(d)+"   ·   " if benefit(d) else "")+"%d HP"%d.health
	if cost: detail+="   ·   "+cost
	return item(d.name,"piece",d.id,price if price else cost,detail,lock,Callable(),d.cost)

static func benefit(d):
	var text=d.get("benefit","")
	if d.id in Pieces.STORE_SIZES: text=text.get_slice(" • ",0)
	if not text: text=Board.gain(d)
	return text.replace("144 h","6 days").replace("96 h","4 days").replace("24h","one day")

static func choices(g,category):
	var t=g.t
	var tr=t.trade
	var out=[]
	match category:
		"Fleet":
			for kind in tr.CLASSES:
				if not tr.data().fleet.has(kind): continue
				var price=tr.boat_price(kind)
				var info="%d crates   ·   $%d/day   ·   %s   ·   %d owned"%[tr.hold_size(kind),tr.data().fleet[kind].upkeep,PORTS[tr.CLASSES.find(kind)],tr.fleet().count(kind)]
				out.append(item(HULLS[kind],"boat",kind,price,info,tr.boat_problem(kind),tr.buy_boat.bind(kind)))
		"Vehicles":
			for row in Production.logistics(g.m.campaign,t):
				if not row.has("vehicle"): continue
				var info="%d crates per trip   ·   $%d/day   ·   "%[row.spec[3],row.spec[2]]
				info+="Any farmer can drive" if row.vehicle=="small" else "Assign a driver in Vehicles"
				out.append(item(row.spec[0],"vehicle",row.vehicle,row.cost,info,row.reason if row.reason else "Insufficient cash" if row.control.off else "",row.control["do"]))
		"Upgrades":
			for key in t.Freight.PROJECTS:
				var spec=t.Freight.PROJECTS[key]
				var price="In service" if t.Freight.has(t,key) else spec[1]
				var info=spec[3]+("   ·   "+t.stock.format_cost(spec[2]) if spec[2] else "")
				out.append(item(spec[0],"stock",key,price,info,t.Freight.project_problem(t,key),t.Freight.project.bind(t,key),spec[2]))
		"Production":
			var plot=t.next_free_plot()
			var source="Seedling" if t.suckers else "1 crate" if t.count("store") else t.crate_cost("")
			out.append(item("Banana tree","stock","tree",source,"%d / %d plots   ·   First harvest tomorrow"%[t.plants().size(),t.capacity()],"Expand your plantation first" if plot<0 else "",g.m.management.desk.plant_here.bind(plot)))
			for entry in [["Expand field",t.expansion_price(),"+4 planting plots",t.expand],["Improve yield",t.yield_price(),"Improve every harvest",t.upgrade_yield]]:
				if entry[1]>0:
					out.append(item(entry[0],"stock","expand" if entry[0]=="Expand field" else "yield",entry[1],entry[2],"Keep wages in reserve" if t.money<entry[1]+t.wages_due() else "",entry[3]))
	if category=="Storage":
		for key in ["warehouse","extension","depot"]: out.append(piece(g,Pieces.get_def(key)))
	for d in Pieces.pieces():
		if group(d)==category and d.id not in ["warehouse","extension","depot"]: out.append(piece(g,d))
	if category=="Vehicles": out.sort_custom(func(a,b):return a.key=="small" and b.key!="small")
	if category=="Shelter": out.sort_custom(func(a,b):return a.key=="cottage" and b.key!="cottage")
	return out

static func icon(entry,host):
	var art
	match entry.art:
		"boat":
			art=preload("res://scripts/ui/boat_icon.gd").new()
			art.kind=entry.key
		"vehicle":
			art=preload("res://scripts/estate/haul_icon.gd").new()
			art.kind=entry.key
		"piece":
			art=TextureRect.new()
			art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			art.texture=Board.Thumbs.of(Pieces.get_def(entry.key),host)
		_: art=preload("res://scripts/ui/stock_plate.gd").new("farm" if entry.key in ["tree","expand","yield"] else "metal")
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return art
