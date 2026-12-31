extends RefCounted

# Display name, minimum level, Builder rank, price per sale in half-dollars, daily stock units per crate.
const LIST={
	"stand":["NOT a Banana Stand",2,1,1,10],
	"rum":["Platanera Rum",4,1,4,8],
	"canoe":["Leaf canoes",6,2,12,4],
	"arms":["Banana Repeaters",8,3,24,3],
	"bakery":["Village bakery",3,1,4,4],
	"chips":["Banana chips",4,1,4,5]}
const LAB=preload("res://scripts/town/lab_tree.gd")
# Base cents and price increment per research row. Keep the original IDs
# so a shopkeeper, sales history and the actual building stay linked.
const LOCAL={"arms":[100,25],"rum":[75,15],"stand":[50,10],"canoe":[600,0],"bakery":[100,25],"chips":[200,0]}
const UNITS:=30
const GOODS=["bananas","rum glasses","canoes","repeaters","loaves","chip bags"]

static func lock_reason(id,level,rank):
	if id not in LIST: return ""
	var spec=LIST[id]
	return "" if level>=spec[1] and rank>=spec[2] else "Requires level %d and Builder %d"%[spec[1],spec[2]]

## Customers in a day. The banana stand goes by its vendor's sales level: 10–15 at level 1, five more
## for each level after that. Every partner village sends two more to any shop.
static func visitors(t,id:="rum",level:=0):
	var workers=t.with_job(id)
	if level==0:
		if workers.is_empty() or workers[0].arrives>t.day or workers[0].state in ["bonked","driving"]: return 0
		if t.civic.get("charter",false) and not t.civic.get("shops",{}).has(id): return 0
		level=t.level(workers[0],id)
	if t.civic.get("charter",false):
		var nearby=int(t.civic.get("known_customers",0))
		var demand=t.present().size()+t.Freight.customers(t)+(nearby+int(t.day%2==0))/2
		return floori(mini(UNITS*(4+level),demand)*t.civic.get("shop_rates",{}).get(id,1.))
	var partners=2*int(t.civic.get("partners",0))
	var row=t.civic.get("shop_sales",{}).get(id,{})
	var luck=int(row.get("luck",0)) if row.get("day",0)==t.day else SPREAD/2
	var audience=t.present().size()*2+partners+maxi(0,t.happiness()-40)/5
	var draw=(10+5*(level-1)+luck if id=="stand" else 4+level*2)+partners
	return mini(draw,audience+level)

static func units_per_customer(id):
	return 2 if id=="stand" else 1

static func crate_budget(t,id,remaining=true):
	if not t.civic.get("shops",{}).has(id) or t.with_job(id).is_empty(): return 0
	var row=t.civic.get("shop_sales",{}).get(id,{})
	var sold=int(row.get("sales",0)) if remaining and row.get("day",0)==t.day and t.minute<CLOSE else 0
	if t.civic.get("charter",false):
		var open_units=remaining_units(t) if remaining else 0
		return maxi(0,ceili((visitors(t,id)-sold-open_units)/float(UNITS)))
	var need=(visitors(t,id)-sold)*units_per_customer(id)-int(row.get("left",0) if remaining else 0)
	return maxi(0,ceili(float(need)/LIST[id][4]))

## What the stand should take on an ordinary day, in dollars, with `crates` to sell. Each customer
## buys two bananas at 50 cents.
static func stand_income(t,crates:int) -> int:
	var who=t.with_job("stand")
	if who.is_empty() or not t.civic.get("shops",{}).has("stand"): return 0
	return roundi(mini(crowd(t,who[0]).x+SPREAD/2+2*int(t.civic.get("partners",0)),crates*5)*(1.3 if t.learned(31) else 1.))

## What it has taken today, and what today's last customers should still bring.
static func stand_today(t) -> int:
	var row=t.civic.get("shop_sales",{}).get("stand",{})
	return int(row.get("income",0)) if row.get("day",0)==t.day else 0

static func stand_rest(t,crates:int) -> int:
	if t.minute>=CLOSE or t.with_job("stand").is_empty() or not t.civic.get("shops",{}).has("stand"): return 0
	var row=t.civic.get("shop_sales",{}).get("stand",{})
	if row.get("day",0)!=t.day: row={"left":row.get("left",0)}
	return roundi(clampi(visitors(t,"stand")-int(row.get("sales",0)),0,crates*5+int(row.get("left",0))/2)*(1.3 if t.learned(31) else 1.))

const SPREAD:=5
static func crowd(t,p) -> Vector2i:
	var low:int=10+5*(t.level(p,"stand")-1)
	return Vector2i(low,low+SPREAD)

## Stored crates the open shops still want today (tomorrow's, once they've shut).
static func processing_demand(t) -> int:
	var need=0
	for id in ["stand","rum","bakery","chips"]: need+=crate_budget(t,id)
	return need-t.crates_at("store").filter(func(x):return t.trade.stage(x)==2).size()

static func wanted(t,remaining=true) -> int:
	var n:=0
	if t.civic.get("charter",false):
		for id in t.civic.get("shops",{}):
			var row=t.civic.get("shop_sales",{}).get(id,{})
			var sold=int(row.get("sales",0)) if remaining and row.get("day",0)==t.day and t.minute<CLOSE else 0
			n+=maxi(0,visitors(t,id)-sold)
		return maxi(0,ceili((n-(remaining_units(t) if remaining else 0))/float(UNITS)))
	for id in t.civic.get("shops",{}): n+=crate_budget(t,id,remaining)
	return n

## Crates the stand goes through in a whole day, for the shipping forecast.
static func stand_crates(t) -> int:
	return ceili(visitors(t,"stand")*2/10.) if t.civic.get("shops",{}).has("stand") else 0

const OPEN:=480.
const CLOSE:=1200.

# Independent customer pools share one FIFO inventory. An opened crate is
# no longer available for exports. Preserve its age, identity and variety.
static func remaining_units(t) -> int:
	var part=t.civic.get("retail_lot",{})
	return 0 if not part or t.trade.rotten(part) else int(part.units)

static func unit_cents(t,id,fruit="") -> int:
	var tier=int(LAB.VARIETIES.get(fruit,{}).get("row",0))
	return LOCAL[id][0]+tier*LOCAL[id][1]

static func _open(t,id):
	var c=t.civic
	var stock=t.crates_at("store")
	if stock.size()<=t.reserve:return false
	stock=stock.filter(func(x):return x.get("reserved","")=="" and not t.trade.rotten(x))
	if stock.size()<=t.reserve:return false
	if c.get("routing","shops")=="export" and t.trade.planned():return false
	stock.sort_custom(func(a,b):
		var left=t.trade.expiry(a)
		var right=t.trade.expiry(b)
		return a.id<b.id if left==right else left<right)
	var x=stock.front()
	t._move(x,"retail")
	c.retail_lot={"id":x.id,"born":x.born,"packed":x.get("packed",x.born),"origin":x.get("origin","home"),"strain":x.get("strain",""),"units":UNITS,"at":"retail"}
	c.shop_sales[id].used+=1
	return true

static func local_sales(t):
	var c=t.civic
	if c.has("retail_lot") and remaining_units(t)==0:
		c.retail_spoiled=int(c.get("retail_spoiled",0))+int(c.retail_lot.units)
		c.erase("retail_lot")
	if t.alarm or t.minute<OPEN or t.minute>=CLOSE:return
	if not c.has("shop_sales"): c.shop_sales={}
	var queues:={}
	for id in LIST:
		if not c.get("shops",{}).has(id):continue
		var buyers=visitors(t,id)
		if buyers<=0:continue
		if c.shop_sales.get(id,{}).get("day",0)!=t.day:
			c.shop_sales[id]={"day":t.day,"sales":0,"income":0,"used":0}
		var row=c.shop_sales[id]
		# The last quarter hour includes all customers. Running this twice at
		# the same time never replays already served visits.
		var expected=mini(buyers,1+floori((t.minute-OPEN)*buyers/(CLOSE-OPEN-15.)))
		if row.sales<expected: queues[id]={"buyers":buyers,"expected":expected}
	# Merge the visit queues by arrival time. Larger forecast steps must give
	# the last units and the fractional dollar to the same tills as live play.
	var takings:={}
	var multiplier:=13 if t.learned(31) else 10
	while queues:
		var id=""
		for shop in queues:
			if id=="" or c.shop_sales[shop].sales*queues[id].buyers<c.shop_sales[id].sales*queues[shop].buyers:
				id=shop
		if not c.has("retail_lot") and not _open(t,id):break
		var row=c.shop_sales[id]
		var n=1 if queues.size()>1 else mini(int(c.retail_lot.units),queues[id].expected-int(row.sales))
		var value=n*unit_cents(t,id,c.retail_lot.strain)*multiplier+int(c.get("retail_fraction",0))
		var amount=int(value/1000)
		c.retail_fraction=value%1000
		takings[id]=int(takings.get(id,0))+amount
		row.income+=amount
		if id=="bakery":c.bread_day=t.day
		if id=="arms" and not row.sales:c.anger=int(c.get("anger",0))+1
		row.sales+=n
		if row.sales>=queues[id].expected: queues.erase(id)
		c.retail_lot.units-=n
		if not c.retail_lot.units:c.erase("retail_lot")
	for id in takings:
		var product=GOODS[LIST.keys().find(id)]
		if takings[id]:t.book(takings[id],"sales",LIST[id][0]+" • "+product)
		t.happened.emit("customer",{"shop":id,"product":product})

static func run(t):
	if t.civic.get("charter",false):
		local_sales(t)
		return
	if t.alarm or t.minute<OPEN or t.minute>=CLOSE: return
	var c=t.civic
	for id in c.get("shops",{}):
		var workers=t.with_job(id)
		if workers.is_empty() or workers[0].state in ["bonked","driving"]: continue
		if not c.has("shop_sales"): c.shop_sales={}
		if c.shop_sales.get(id,{}).get("day",0)!=t.day:
			c.shop_sales[id]={"day":t.day,"sales":0,"income":0,"left":int(c.shop_sales.get(id,{}).get("left",0)),"baked":c.shop_sales.get(id,{}).get("baked",false),"luck":absi(hash([t.day,id,"customers"]))%(SPREAD+1)}
		var row=c.shop_sales[id]
		var customers=visitors(t,id)
		if row.sales>=mini(customers,1+floori((t.minute-480)*customers/720.)): continue
		var spec=LIST[id]
		if row.left==0:
			var stock=t.crates_at("store").filter(func(x):return not t.trade.rotten(x))
			var processing=id in ["stand","bakery","chips","rum"] and c.get("process_old",true)
			if not processing: stock=stock.filter(func(x):return t.trade.stage(x)<2)
			if c.get("routing","shops")=="export" and not t.trade.open_contracts().is_empty():
				stock=stock.filter(func(x):return t.trade.stage(x)==2)
				if t.count("store")<=t.reserve: continue
			if stock.is_empty() or t.count("store")<=t.reserve: continue
			stock.sort_custom(func(a,b):return t.trade.hours_left(a)<t.trade.hours_left(b))
			var x=stock.front()
			row.baked=id=="stand" and t.trade.stage(x)==2
			row.used=int(row.get("used",0))+1
			row.left=spec[4]
			t._move(x,"retail")
		var units=mini(row.left,2 if id=="stand" else 1)
		row.left-=units
		row.sales+=1
		if id=="bakery": c.bread_day=t.day
		var premium=spec[3]*units*3*int(t.learned(31))+int(c.get("shop_fraction",0))
		c.shop_fraction=premium%10
		var half=spec[3]*units+int(premium/10)+int(c.get("half",0))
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
		if id=="rum" and row.sales==1 and absi(hash([t.day,id,"fine"]))%4==0:
			if t.money>=10:
				t.book(-10,"mishap","Rum fine")
				row.fine=10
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
	if t.civic.get("charter",false):
		items.append({"say":"Open 8 am–8 pm. Each clerk can sell five crates a day at level 1 and one more per additional level. Shops share the oldest available fruit and respect your reserve."})
		return
	items.append({"say":"Open 8 am–8 pm. Nothing sells without a worker. Shops use stored crates above reserve. Sales skill, population and partners drive foot traffic. Old fruit becomes bread and chips. Rum risks a fine. Selling guns adds one soldier per sales day."})
