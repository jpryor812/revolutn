extends RefCounted

# Display name, minimum level, Builder rank, price per sale in half-dollars, daily stock units per crate.
const LIST={
	"stand":["NOT a Banana Stand",2,1,1,10],
	"rum":["Platanera Rum",4,1,4,8],
	"canoe":["Leaf canoes",6,2,12,4],
	"arms":["Banana Repeaters",8,3,24,3]}
const GOODS=["bananas","rum glasses","canoes","repeaters"]

static func lock_reason(id,level,rank):
	if id not in LIST: return ""
	var spec=LIST[id]
	return "" if level>=spec[1] and rank>=spec[2] else "Requires level %d and Builder %d"%[spec[1],spec[2]]

## Customers in a day. The banana stand goes by its vendor's sales level: 10–15 at level 1, five more
## for each level after that. Every partner village sends two more to any shop.
static func visitors(t,id:="rum"):
	var more:int=2*int(t.civic.get("partners",0))
	if id!="stand": return 4+int(t.civic.get("owner_level",1))+more
	var who=t.with_job("stand")
	if who.is_empty(): return 0
	var row=t.civic.get("shop_sales",{}).get("stand",{})
	return crowd(t,who[0]).x+more+(int(row.get("luck",0)) if row.get("day",0)==t.day else SPREAD/2)

const SPREAD:=5
static func crowd(t,p) -> Vector2i:
	var low:int=10+5*(t.level(p,"stand")-1)
	return Vector2i(low,low+SPREAD)

## Stored crates the open shops still want today (tomorrow's, once they've shut).
static func wanted(t) -> int:
	var n:=0
	for id in LIST:
		if not t.civic.get("shops",{}).has(id) or t.with_job(id).is_empty(): continue
		if id!="stand":
			n+=2
			continue
		var row=t.civic.get("shop_sales",{}).get("stand",{})
		if row.get("day",0)!=t.day or t.minute>=CLOSE: row={}
		n+=clampi(ceili((2.*(visitors(t,"stand")-int(row.get("sales",0)))-int(row.get("left",0)))/10.),0,4)
	return n

## Crates the stand goes through in a whole day, for the shipping forecast.
static func stand_crates(t) -> int:
	return ceili(visitors(t,"stand")*2/10.) if t.civic.get("shops",{}).has("stand") else 0

const OPEN:=480.
const CLOSE:=1200.

static func run(t):
	if t.alarm or t.minute<OPEN or t.minute>=CLOSE: return
	var c=t.civic
	for id in c.get("shops",{}):
		var workers=t.with_job(id)
		if workers.is_empty() or workers[0].state=="bonked": continue
		if not c.has("shop_sales"): c.shop_sales={}
		if c.shop_sales.get(id,{}).get("day",0)!=t.day:
			c.shop_sales[id]={"day":t.day,"sales":0,"income":0,"left":int(c.shop_sales.get(id,{}).get("left",0)),"baked":c.shop_sales.get(id,{}).get("baked",false),"luck":randi_range(0,SPREAD)}
		var row=c.shop_sales[id]
		var customers=visitors(t,id)
		if row.sales>=mini(customers,1+floori((t.minute-480)*customers/720.)): continue
		var spec=LIST[id]
		if row.left==0:
			var stock=t.crates_at("store").filter(func(x):return not t.trade.rotten(x))
			if stock.size()<=t.reserve: continue
			stock.sort_custom(func(a,b):return a.born<b.born)
			var x=stock.front()
			row.baked=id=="stand" and t.trade.hours_left(x)<=6
			row.left=spec[4]
			t._move(x,"retail")
		var units=mini(row.left,2 if id=="stand" else 1)
		row.left-=units
		row.sales+=1
		if id=="stand" and row.sales%3==0: t.practice(workers[0])   # selling is how you learn to sell
		var half=spec[3]*units+int(c.get("half",0))
		var product=GOODS[LIST.keys().find(id)]
		if row.baked:
			product="banana bread" if row.sales%2 else "banana chips"
			half+=2
		c.half=half%2
		var dollars=int(half/2)
		row.income+=dollars
		t.book(dollars,"sales",spec[0]+" • "+product)
		t.happened.emit("customer",{"shop":id,"product":product})
		if id=="arms" and row.sales==1: c.anger=int(c.get("anger",0))+1
		if id=="rum" and row.sales==1 and randi_range(1,4)==1:
			if t.money>=5: t.book(-5,"mishap","Rum fine")
			else: row.left=0
			t.happened.emit("collector",{})

static func rows(t,items):
	items.append({"band":"Side income   /   B → Shops"})
	for id in LIST:
		var spec=LIST[id]
		var level=t.civic.get("owner_level",1)
		var why=lock_reason(id,level,t.civic.get("skills",{}).get("Builder",0))
		if why=="": why="Build in Shops"
		if id in t.civic.get("shops",{}):
			var staff=t.with_job(id)
			var row=t.civic.get("shop_sales",{}).get(id,{})
			if row.get("day",0)!=t.day: row={}
			why="L → Hiring • Assign "+t.JOB_NAMES[id] if staff.is_empty() else "%s • %d/%d customers • $%d today"%[staff[0].name,row.get("sales",0),visitors(t,id),row.get("income",0)]
		items.append({"line":spec[0],"value":why})
	items.append({"say":"Open 8 am–8 pm. Nothing sells without a worker. Shops use stored crates above reserve. A better salesperson draws more people to the banana stand. Old fruit becomes bread and chips. Rum risks a fine. Selling guns adds one soldier per sales day."})
