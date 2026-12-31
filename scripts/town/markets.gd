extends RefCounted
## Version 1 shared order book. A booking consumes delivery quota exactly once.
const US=preload("res://scripts/town/us_network.gd")
const BASE={"havana":200,"miami":350,"new_orleans":600,"houston":500,"new_york":1500,"boston":800,"liverpool":1800}
const LEVEL={"":0,"Gros Michel":0,"Cavendish":1,"Plantain":1,"Lady Finger":2,"Red Dacca":2,"Pisang Raja":3,"Blue Java":4,"Purple Majesty":4,"Golden Emperor":5}
const BANDS=[[11,20],[20,34],[30,50],[60,100],[125,200],[250,400]]
const MIX=[.4,.30,.15,.09,.04,.02]
static func band(strain)->Array: return BANDS[LEVEL.get(strain,0)]
static func key(city,strain,d):
	if city=="distributor": strain="Gros Michel"
	return str(city,"/",strain if strain!="" else "Gros Michel","/",int(d))
static func limit(city,strain)->int:
	if city=="distributor": return 900
	var size=BASE.get(city,0)*20000./10900.
	if not size: size={"memphis":550,"st_louis":800,"chicago":1500,"philadelphia":650,"pittsburgh":800}.get(city,0)
	return roundi(size*MIX[LEVEL.get(strain,0)])
static func left(t,city,strain,d)->int:
	return maxi(0,limit(city,strain)-int(t.civic.get("bookings",{}).get(key(city,strain,d),0)))
static func arrival(t,o):
	if o.has("ship_by") and not o.has("delivery_day") and not o.has("deadline"): return t.trade.pay_day(o)
	return int(o.get("delivery_day",floori(o.get("due",t.trade.now())/1440.)+1))
static func plan(t,o):
	var n=int(o.crates)
	var city="distributor" if o.get("bulk",false) else o.get("inland",o.port)
	if o.has("inland") and (city not in US.PARENT or US.gateway(city)!=o.port or not US.refresh(t).has(city)): return {}
	if city not in BASE and city!="distributor" and not o.has("inland"): return {}
	var strain=o.get("strain","")
	if city=="distributor" and strain not in ["","Gros Michel","Cavendish"]: return {}
	var due=arrival(t,o)
	# Variable-price customers clear surplus by price instead of rejecting
	# the next supplier. Keep the reservation for cargo and delivery records.
	if o.has("sail_day"): return {key(city,strain,due):n}
	var daily=int(o.get("daily",0))
	var start=due
	if daily>0: start=due-ceili(float(n)/daily)+1
	# A private buyer can pool several dates of remaining demand, with one
	# booking at signing/award and a single convoy. This is not a distributor.
	elif o.has("book_days"):
		start=maxi(maxi(t.day,floori(o.get("award_time",0.)/1440.)+1)+1,due-int(o.book_days)+1)
	elif not o.has("delivery_day"):
		start=maxi(t.day+1,due-maxi(0,int(o.get("ship_by",t.day))-t.day-1))
	var out={}
	for d in range(start,due+1):
		var amount=mini(n,daily if daily>0 else n)
		var available=left(t,city,strain,d)
		if daily and amount>available: return {}
		var take=mini(amount,available)
		if take: out[key(city,strain,d)]=take
		n-=take
		if n<=0: return out
	return {}
static func problem(t,o)->String:
	if o.crates<=0: return "Order must be positive"
	if LEVEL.get(o.get("strain",""),0)>=4 and o.crates>500: return "Premium and luxury orders stop at 500 crates"
	if not o.has("inland") and not o.get("market",false) and not o.get("competitive",false): return ""
	if o.get("booking","")!="": return ""
	if not plan(t,o): return "Customer demand already booked for this date"
	return ""
static func reserve(t,o,firm=0)->bool:
	if o.has("booking") or problem(t,o)!="": return false
	var slots=plan(t,o)
	if not slots: return false
	var c=t.civic
	if not c.has("bookings"): c.bookings={}
	if not c.has("orders_booked"): c.orders_booked={}
	var uid=str(firm,"/",o.id)
	if c.orders_booked.has(uid): return false
	o.booking=uid
	c.orders_booked[uid]={"company":firm,"slots":slots,"landed":0}
	for k in slots: c.bookings[k]=int(c.bookings.get(k,0))+slots[k]
	return true
static func deliver(t,o,n):
	if n<=0: return
	var b=t.civic.get("orders_booked",{}).get(o.get("booking",""),{})
	if not b: return
	var keys=b.slots.keys()
	keys.sort_custom(func(a,b):return int(a.get_slice("/",2))<int(b.get_slice("/",2)))
	for k in keys:
		var take=mini(b.slots[k],n)
		b.slots[k]-=take
		b.landed+=take
		n-=take
		if n<=0: break
static func release(t,o):
	var b=t.civic.get("orders_booked",{}).get(o.get("booking",""),{})
	if not b: return
	for k in b.slots: t.civic.bookings[k]-=b.slots[k]
	b.slots.clear()

## Remaining delivery slots in calendar order. Offset counts earlier in-transit crates.
static func receipt(t,o,offset,earliest):
	var slots=t.civic.get("orders_booked",{}).get(o.get("booking",""),{}).get("slots",{})
	var keys=slots.keys()
	keys.sort_custom(func(a,b):return int(a.get_slice("/",2))<int(b.get_slice("/",2)))
	for k in keys:
		if offset<slots[k]: return maxi(earliest,int(k.get_slice("/",2)))
		offset-=slots[k]
	return earliest
