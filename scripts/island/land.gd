extends RefCounted
## Each founder owns a rotated grid. Plots are kept in company-local coordinates
## for saves, and checked in world space where two coastal terraces overlap.
const CELL=3.0
const PARCEL=4
const PARCEL_HALF=CELL*PARCEL*0.5
const REPAIR_MATERIALS=["wood","stone","metal"]
const DOCK_ROADS=[Vector2i(7,15), Vector2i(8,15)]
const STEPS=[Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const STORE_TYPES=["warehouse","extension","depot"]
const HOUSE_PARTS=[1,2,4,8,16]
const WALL_COST=15
const ROOF_COST=30
const DEFENSE_RANGE={"tower":30.,"hand_peel":30.,"auto_peel":30.,"mortar":64.}
const MORTAR_MIN=9.
var g
var revision=0
var specs={}

func setup(game):
	g=game
	# Key, name, installed cost, width, depth, health, level, benefit.
	for row in [
		["dirt","Banana plot",12,1,1,50,1,"Plant a seedling for $5"],
		["road","Cart road",5,1,1,100,1,"Join warehouse to dock, edge to edge"],
		["warehouse","Small warehouse",210,3,3,350,1,"Stores 80 crates"],
		["extension","Medium warehouse",480,4,4,550,2,"Stores 160 crates"],
		["depot","Large warehouse",900,5,5,800,4,"Stores 320 crates"],
		["cottage","Timber floor",30,2,2,75,1,"Join floors side by side. Enclose and roof each room for four beds."],
		["well","Well",70,1,1,180,1,"Fresh water for the crew"],
		["coop","Chicken coop",85,2,2,200,1,"Food for the crew"],
		["generator","Generator",180,2,2,240,1,"Power for radio and automatic defenses"],
		["radio_post","Recruiting beacon",180,1,1,150,1,"Recruit new employees with generator power"],
		["wall","Barricade",15,1,1,280,1,"Block intruders and protect cargo"],
		["tower","Guard tower",195,2,2,350,1,"30 m range. One active guard staffs all towers."],
		["hand_peel","Banana turret",160,1,1,250,1,"30 m range. Keep its line of fire clear."],
		["auto_peel","Auto turret",470,1,1,320,3,"30 m range. Requires generator power."],
		["mortar","Banana mortar",590,1,1,350,4,"9–64 m range. Fires over walls."],
		["research_bench","Research lab",290,3,3,280,1,"Research new banana strains"],
		["park","Village garden",95,1,1,125,1,"Happiness for the crew"],
		["stand","Banana stand",135,1,1,140,1,"Surplus bananas • $0.50 each"],
		["rum","Platanera Rum",160,1,1,145,4,"$0.75 per glass • small risk of a $10 fine"],
		["bakery","Village bakery",180,1,1,150,3,"$1 per loaf • +3 food on sales days"],
		["chips","Banana chips",210,1,1,150,4,"$2 per bag of chips"],
		["canoe","Leaf canoes",360,2,1,200,6,"$6 per boat"],
		["arms","Banana Repeaters",400,2,1,180,8,"Repeater sales bring an extra soldier"],
		["dairy","Dairy cow",115,2,2,180,2,"6 food"],
		["butcher","Slaughterhouse",170,2,2,220,3,"8 food"],
		["peeler","Banana peeler",100,1,1,150,2,"Power and one spare crate for 2 food"],
		["water_pump","Water pump",105,1,1,180,2,"8 water"],
		["purifier","Water purifier",230,2,2,235,3,"12 water with generator power"],
		["pitch","Soccer field",130,3,2,165,2,"+6 happiness"],
		["church","Church",180,3,3,310,2,"+8 happiness"],
		["fountain","Plaza fountain",150,2,2,200,2,"+5 happiness"],
		["scrap_wall","Scrap wall",30,1,1,385,2,"Reinforced cover"],
		["stone_wall","Stone wall",45,1,1,520,2,"Heavy cover"],
		["rack","Freight racks",110,1,1,110,1,"+40 capacity with a warehouse"],
		["icehouse","Cold storage",280,2,2,240,2,"Power • 40 more spaces • 4 days fresh"],
		["vents","Ventilation",90,1,1,110,1,"Slow spoilage by 10%"],
		["industrial","Refrigeration",640,2,2,280,4,"Power • icehouse • 6 days fresh"],
		["ice_hold","Ice dock",270,2,1,220,3,"Prevents delays on 3+ day voyages"],
		["compost","Compost yard",110,1,1,125,2,"4 spoiled crates speed up 8 trees"],
		["workbench","Workbench",115,1,1,180,1,"+3 metal for repairs each day"]
	]:
		specs[row[0]]={"title":row[1],"price":row[2],"w":row[3],"h":row[4],"hp":row[5],"level":row[6],"info":row[7]}

func create(_i):
	var plots={}
	for x in range(0,16,PARCEL):
		for z in range(0,16,PARCEL):
			plots[_tag(Vector2i(x,z))]=0
	return {"plots":plots,"buildings":[],"next_id":1}

func yaw(i)->float:
	return TAU*i/5.0

func center(i)->Vector3:
	return Vector3(0,14,90).rotated(Vector3.UP,yaw(i))

func at(i,c:Vector2i)->Vector3:
	return center(i)+Vector3((c.x-7.5)*CELL,0,(c.y-7.5)*CELL).rotated(Vector3.UP,yaw(i))

func cell(i,pos:Vector3)->Vector2i:
	var local=(pos-center(i)).rotated(Vector3.UP,-yaw(i))
	return Vector2i(floori(local.x/CELL+8.),floori(local.z/CELL+8.))

func dock(i)->Vector3:
	return at(i,Vector2i(7,17))

func point(f,b)->Vector3:
	return at(f.id,Vector2i(b.x,b.z))+Vector3((b.w-1)*1.5,0,(b.h-1)*1.5).rotated(Vector3.UP,yaw(f.id))

func parcel(c:Vector2i)->Vector2i:
	return Vector2i(c.x-posmod(c.x,PARCEL),c.y-posmod(c.y,PARCEL))

func _tag(c:Vector2i)->String:
	return "%d,%d"%[c.x,c.y]

func available(_i,c:Vector2i)->bool:
	return c.y>=-4 and c.y<16 and ((c.x>=-8 and c.x<24) or (c.y>=4 and c.x>=-12 and c.x<28))

func owned(f,c:Vector2i)->bool:
	return f.plots.has(_tag(parcel(c)))

func _parcel_center(i,p:Vector2i)->Vector3:
	var offset=PARCEL_HALF-CELL*0.5
	return at(i,p)+Vector3(offset,0,offset).rotated(Vector3.UP,yaw(i))

# A separating axis test for two equal squares, including their rotation.
func _conflict(f,p:Vector2i):
	var midpoint=_parcel_center(f.id,p)
	for other in g.firms:
		if other.id==f.id: continue
		var delta=yaw(f.id)-yaw(other.id)
		var radius=PARCEL_HALF*(1.+absf(cos(delta))+absf(sin(delta)))-0.001
		var base=parcel(cell(other.id,midpoint))
		for x in [-PARCEL,0,PARCEL]:
			for z in [-PARCEL,0,PARCEL]:
				var candidate=base+Vector2i(x,z)
				if not owned(other,candidate): continue
				var offset=_parcel_center(other.id,candidate)-midpoint
				var a=offset.rotated(Vector3.UP,-yaw(f.id))
				var b=offset.rotated(Vector3.UP,-yaw(other.id))
				if maxf(maxf(absf(a.x),absf(a.z)),maxf(absf(b.x),absf(b.z)))<radius:
					return other.name if other.get("name","") else "Another company"
	return ""

func parcel_price(f,_c:Vector2i)->int:
	return 180+45*maxi(0,f.plots.size()-16)

func parcel_problem(f,c:Vector2i)->String:
	var p=parcel(c)
	if not available(f.id,p): return "Beyond the coastal terrace"
	if owned(f,p): return "Already yours"
	var adjacent=false
	for side in STEPS:
		if owned(f,p+side*PARCEL):
			adjacent=true
			break
	if not adjacent: return "Choose a block touching your land"
	var rival=_conflict(f,p)
	if rival!="": return rival+" owns this ground"
	if f.cash<parcel_price(f,p): return "Insufficient cash"
	return ""

func buy_land(f,c:Vector2i)->bool:
	if parcel_problem(f,c)!="": return false
	var price=parcel_price(f,c)
	if not g.pay(f,price,"Land purchase"): return false
	f.plots[_tag(parcel(c))]=price
	revision+=1
	g.award(f,3)
	g.changed()
	return true

func get_at(f,c:Vector2i)->Dictionary:
	for b in f.buildings:
		if c.x>=b.x and c.y>=b.z and c.x<b.x+b.w and c.y<b.z+b.h:
			return b
	return {}

func by_id(f,id)->Dictionary:
	for b in f.buildings:
		if b.id==id: return b
	return {}

func problem(f,key,c:Vector2i,rot=0)->String:
	if not specs.has(key): return "Unknown structure"
	var s=specs[key]
	if f.level<s.level: return "Requires level %d"%s.level
	var w=s.h if int(rot)%2 else s.w
	var h=s.w if int(rot)%2 else s.h
	for x in w:
		for z in h:
			var tile=c+Vector2i(x,z)
			if not available(f.id,tile): return "Outside the coastal terrace"
			if not owned(f,tile): return "Buy the land first"
			if key!="road" and tile in DOCK_ROADS: return "Reserved for the dock road"
			if get_at(f,tile): return "Occupied"
			if g.get("island") and g.island.has_method("wood_problem"):
				var trees=g.island.wood_problem(f,tile)
				if trees: return trees
	if f.cash<s.price: return "Need $%d more"%ceili(s.price-f.cash)
	return ""

func build(f,key,c:Vector2i,rot=0)->Dictionary:
	if problem(f,key,c,rot)!="": return {}
	var s=specs[key]
	if not g.pay(f,s.price,s.title): return {}
	var b={"id":f.next_id,"key":key,"x":c.x,"z":c.y,"w":s.h if int(rot)%2 else s.w,
		"h":s.w if int(rot)%2 else s.h,"rot":posmod(int(rot),4),"hp":float(s.hp),
		"max_hp":float(s.hp),"born":g.now}
	if key=="dirt": b.merge({"planted":false,"grow":0.0,"ripe":0})
	if key=="cottage":
		b.parts=0
		b.stories=0
		b.paid=30
	f.next_id+=1
	f.buildings.append(b)
	if key=="cottage": join_rooms(f,b)
	if f.id and g.get("island") and g.island.has_method("clear_for_rival"):
		g.island.clear_for_rival(f,b)
	revision+=1
	g.award(f,0.25 if key in ["dirt","wall","road","cottage"] else 2.)
	g.changed()
	return b

# Earlier Five Shores saves contain paid, finished houses with no parts field.
# Four sides in local coordinates (front is the doorway), then the roof.
# A floor is a two-cell room. Adjacent rooms share a clear passage. Store
# absolute connections, since the player can turn each doorway separately.
const SIDES=[Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT]
func links(f,b,story):
	var mask=0
	for j in 4:
		var pos=Vector2i(b.x,b.z)+SIDES[j]*2
		var other=get_at(f,pos)
		if other and other.key=="cottage" and other.x==pos.x and other.z==pos.y and other.get("stories",0)>=story:
			mask|=1<<j
	return mask

func local_mask(mask,rot):
	return ((mask>>rot)|(mask<<(4-rot)))&15

func join_rooms(f,b):
	for room in f.buildings:
		if room.key!="cottage": continue
		var join=links(f,room,room.get("stories",0))
		if not join: continue
		if not room.has("paid"): room.paid=invested(room)
		if not room.get("parts",31) and not room.get("stories",0):
			if not is_same(room,b) and join!=15: continue
			# New extensions open towards the existing room.
			for side in 4:
				if join&(1<<side):
					room.rot=side
					break
		room.parts=room.get("parts",31)|local_mask(join,room.rot)

func upper_problem(f,b):
	if not b or b.key!="cottage": return "Aim at a floor"
	if not is_same(by_id(f,b.id),b) or b.hp<=0: return "Repair this room first"
	if b.get("stories",0)>=3: return "Four floors maximum"
	if b.get("parts",31)&15!=15: return "Finish the walls below"
	return "Need $30" if f.cash<30 else ""

func upper(f,b):
	if upper_problem(f,b) or not g.pay(f,30,"Upper floor"): return false
	b.paid=invested(b)+30
	b.stories=b.get("stories",0)+1
	b.parts=local_mask(links(f,b,b.stories),b.rot)
	b.max_hp+=75.
	b.hp+=75.
	join_rooms(f,b)
	revision+=1
	g.changed()
	return true

func beds(b):
	return 4*(b.get("stories",0)+int(not next_piece(b)))

func next_piece(b):
	for bit in HOUSE_PARTS:
		if not (b.get("parts",31)&bit): return bit
	return 0

func title(b):
	if b.key=="cottage" and not next_piece(b): return "House"
	return specs[b.key].title

func piece_name(bit):
	if bit==1: return "Doorway"
	return "Roof" if bit==16 else "House wall"

func piece_tool(bit):
	if bit==1: return "doorway"
	return "roof" if bit==16 else "house_wall"

func walls_built(b):
	var parts=b.get("parts",31)
	return int(bool(parts&2))+int(bool(parts&4))+int(bool(parts&8))

func piece_cost(bit):
	return ROOF_COST if bit==16 else WALL_COST

func invested(b):
	if b.key!="cottage": return specs[b.key].price
	if b.has("paid"): return b.paid
	var total=specs.cottage.price
	for bit in HOUSE_PARTS:
		if b.get("parts",31)&bit: total+=piece_cost(bit)
	return total

func piece_problem(f,b,bit):
	if not b or b.key!="cottage": return "Aim at your floor"
	if b.hp<=0: return "Repair the floor first"
	if not next_piece(b): return "House complete"
	if bit not in HOUSE_PARTS: return "Choose a house part"
	if b.parts&bit: return "Already built"
	if not (b.parts&1) and bit!=1 and not b.get("stories",0): return "Add the doorway first"
	if bit==16 and b.parts!=15: return "Finish all walls first"
	if f.cash<piece_cost(bit): return "Need $%d more"%(piece_cost(bit)-f.cash)
	return ""

func add_piece(f,b,bit):
	if piece_problem(f,b,bit) or not is_same(by_id(f,b.id),b): return false
	if not g.pay(f,piece_cost(bit),"House wall" if bit==1 and b.get("stories",0) else piece_name(bit)): return false
	b.paid=invested(b)+piece_cost(bit)
	b.parts|=bit
	if bit==1: b.parts|=local_mask(links(f,b,b.get("stories",0)),b.rot)
	var strength=65. if bit==16 else 40.
	b.max_hp+=strength
	b.hp+=strength
	revision+=1
	g.award(f,.75 if bit==16 else .25)
	g.changed()
	return true

func plant(f,b)->bool:
	if not b or b.key!="dirt" or b.planted or b.hp<=0 or not is_same(by_id(f,b.id),b): return false
	if not g.pay(f,5,"Seedling"): return false
	b.planted=true
	b.born=g.now
	b.grow=0.
	b.ripe=0
	revision+=1
	g.changed()
	return true

# Each unit of stock replaces $1 of supplies. At least half the bill is labor.
func _repair_bill(f,b)->Dictionary:
	var damage=clampf(b.max_hp-b.hp,0.,b.max_hp)
	var price=ceili(0.5*invested(b)*damage/b.max_hp)
	var allowance=floori(price*0.5)
	var used={}
	for material in REPAIR_MATERIALS:
		if allowance==0: break
		var units=mini(allowance,f.get(material,0))
		if units<=0: continue
		used[material]=units
		allowance-=units
		price-=units
	return {"cash":price,"used":used}

func repair_cost(f,b)->int:
	return _repair_bill(f,b).cash

func damage_report(f):
	# The same plank cannot discount two separate repairs.
	var stock={}
	for k in REPAIR_MATERIALS: stock[k]=f.get(k,0)
	var report={"damaged":0,"disabled":0,"cash":0}
	for b in f.buildings:
		if b.hp>=b.max_hp: continue
		report.damaged+=1
		if b.hp<=0: report.disabled+=1
		var bill=_repair_bill(stock,b)
		for k in bill.used: stock[k]-=bill.used[k]
		report.cash+=bill.cash
	return report

func repair(f,b)->bool:
	if not b or not is_same(by_id(f,b.id),b): return false
	var bill=_repair_bill(f,b)
	if bill.cash<=0 or not g.pay(f,bill.cash,"Repair "+title(b)): return false
	for material in bill.used:
		f[material]-=bill.used[material]
	b.hp=b.max_hp
	revision+=1
	g.changed()
	return true

func remove(f,b)->bool:
	if not b or not is_same(by_id(f,b.id),b): return false
	var refund=floori(0.5*invested(b)*clampf(b.hp/b.max_hp,0.,1.))
	f.buildings.erase(b)
	if refund: g.credit(f,refund,"Salvage "+title(b))
	revision+=1
	g.changed()
	return true

# Flood from both dock entries, stopping on the first reachable warehouse edge.
# Only intact road squares count. Diagonal corners never join a route.
func path(f,b)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	if not b or not b.key in STORE_TYPES or b.hp<=0 or not is_same(by_id(f,b.id),b): return result
	var roads={}
	for tile in f.buildings:
		if tile.key=="road" and tile.hp>0:
			roads[Vector2i(tile.x,tile.z)]=true
	var queue:Array[Vector2i]=[]
	var via={}
	for port in DOCK_ROADS:
		if roads.has(port):
			queue.append(port)
			via[port]=port
	var site=Rect2i(b.x,b.z,b.w,b.h)
	var cursor=0
	while cursor<queue.size():
		var here=queue[cursor]
		cursor+=1
		for step in STEPS:
			var next=here+step
			if site.has_point(next):
				result.append(here)
				while via[here]!=here:
					here=via[here]
					result.append(here)
				return result
			if roads.has(next) and not via.has(next):
				queue.append(next)
				via[next]=here
	return result

func connected(f,b)->bool:
	return not path(f,b).is_empty()
