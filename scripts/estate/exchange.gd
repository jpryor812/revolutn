extends RefCounted
## One dated shipment per deal. Only manifested freight enters the city clearing.
## Keys are strings so a JSON save between sailing and payday preserves identity.
const Events=preload("res://scripts/estate/market_events.gd")
const DAYS={"havana":2,"new_orleans":2,"miami":3,"houston":3,"new_york":4,"boston":4,"liverpool":5}
const REPORT_COST=35
const REPORT_DAYS=7
const KEYS=["port","sail_day","pay_day","delivery_day","low_cents","high_cents","premium_pct","emergency","original_day","mid_cents"]

static func copy_terms(source,target):
	for k in KEYS:
		if source.has(k): target[k]=source[k]
	if source.get("inland","")!="": target.inland=source.inland

static func city(o)->String:
	return o.inland if o.get("inland","")!="" else o.get("port","")

static func ranged(o)->bool:
	return o.has("low_cents") and not o.get("emergency",false)

static func departure(o)->int:
	return int(o.get("sail_day",0))

static func payday(o)->int:
	return int(o.get("pay_day",0))

static func caption(o,discount:int=0)->String:
	if ranged(o): return "$%.2f–$%.2f"%[(o.low_cents-discount)*.01,(o.high_cents-discount)*.01]
	return "$%.2f"%[(o.get("price_cents",o.get("price",0)*100.)-discount)*.01]

# Dated contracts occupy each hull until the promised return day.
# Cash clears at that day's close. A same-day rush still needs sailing time.
static func return_time(o,physical:float)->float:
	return maxf(physical,(payday(o)-1)*1440.)

static func quote(t,o,day:int,auction:=false,opening:=false):
	var days=lag(city(o))
	o.sail_day=day if opening else day+1
	o.pay_day=o.sail_day+(0 if o.get("emergency",false) else days)
	if o.get("emergency",false):
		o.pay_day=_unloading_day(t,o,0)
		if o.pay_day!=o.sail_day: o.original_day=o.sail_day
	o.delivery_day=o.pay_day
	o.due=o.pay_day*1440.-1.
	o.window=0
	o.window_minutes=0
	o.erase("book_days")
	if o.get("emergency",false):
		o.note="Emergency • fixed price, Havana pays Day %d. Reserve spare crates today."%o.pay_day
		return
	if not o.has("base_cents"):
		o.base_cents=int(o.max_cents)
		o.private_cents=int(o.price_cents)
	# Public risk is priced at listing. Private research never reduces the premium.
	var risk=Events.public_risk(t,o.port,o.pay_day)
	var demand=Events.demand(t,o.port,day)
	o.premium_pct=roundi(risk*65.)
	var factor=demand*(1.+o.premium_pct*.01)
	o.max_cents=maxi(10,roundi(o.base_cents*factor/5.)*5)
	o.mid_cents=o.max_cents if auction else maxi(10,roundi(o.private_cents*factor))
	o.price_cents=o.mid_cents
	o.price=o.price_cents*.01
	var spread=maxi(5,roundi(o.mid_cents*.25/5.)*5)
	o.low_cents=o.mid_cents-spread
	o.high_cents=o.mid_cents+spread

static func minimum_bid(o)->int:
	return int(o.max_cents)-int(o.low_cents)+5 if ranged(o) else 5

static func price_at(o,n:int)->int:
	if not ranged(o): return int(o.price_cents)
	return roundi(lerpf(o.high_cents,o.low_cents,(clampi(n,1,4)-1)/3.))

static func book(t)->Dictionary:
	if not t.civic.has("exchange"): t.civic.exchange={"days":{},"reports":{}}
	return t.civic.exchange

static func get_sales(t,dest:String,d:int)->Dictionary:
	return t.civic.get("exchange",{}).get("days",{}).get(str(d),{}).get(dest,{})

static func register(t,o,firm:int,n:int):
	if not o.has("sail_day") or n<=0 or t.trade.projecting: return
	var days=book(t).days
	var d=str(payday(o))
	var dest=city(o)
	if not days.has(d): days[d]={}
	if not days[d].has(dest): days[d][dest]={}
	var entries=days[d][dest]
	var id=str(firm)
	if not entries.has(id): entries[id]={"crates":0,"gross":0,"sold":0}
	entries[id].crates+=n

static func clear_order(t,o,firm:int,n:int)->int:
	var cents=int(o.get("estimate_cents",o.price_cents)) if t.trade.projecting else price_at(o,get_sales(t,city(o),payday(o)).size())
	o.settled_cents=cents
	o.price_cents=cents
	o.price=cents*.01
	var gross=roundi(cents*n*.01)
	if not t.trade.projecting:
		var sales=get_sales(t,city(o),payday(o))
		o.sellers=sales.size()
		if sales.has(str(firm)):
			# Ledger cash rounds once per contract. Preserve the clearing price
			# separately so the city's average does not inherit dollar rounding.
			var line=sales[str(firm)]
			line.gross_cents=int(line.get("gross_cents",100*line.gross))+n*cents
			line.gross+=gross
			line.sold+=n
	return gross

static func report_until(t,dest:String)->int:
	return int(t.civic.get("exchange",{}).get("reports",{}).get(dest,0))

static func purchase(t,dest:String)->bool:
	if not t.civic.has("estate") or t.trade.projecting: return false
	if not DAYS.has(dest) and not t.civic.get("us_links",{}).has(dest): return false
	if report_until(t,dest)>=t.day or t.money<REPORT_COST: return false
	if not t.book(-REPORT_COST,"civic","Market report • "+dest.replace("_"," ").capitalize(),"report:%s:%d"%[dest,t.day]): return false
	book(t).reports[dest]=t.day+REPORT_DAYS-1
	t.trade.changed.emit()
	return true

static func lag(dest:String)->int:
	var port=preload("res://scripts/town/us_network.gd").gateway(dest)
	return mini(5,int(DAYS.get(port,3))+int(port!=dest))

# Probability distribution for 1–4 sellers conditional on us delivering. We
# count known shipments, then model the three rivals independently. A report
# distinguishes signed cargo from idle capacity. No future events are sampled.
static func odds(t,dest:String,d:int)->Array:
	var sales=get_sales(t,dest,d)
	var probs=[1.,0.,0.,0.]
	var informed=report_until(t,dest)>=t.day
	var sail=d-lag(dest)
	var public_risk=Events.public_risk(t,dest,d)
	for i in range(1,4):
		var history=0
		for past in range(maxi(1,t.day-7),t.day):
			if get_sales(t,dest,past).has(str(i)): history+=1
		var chance=(history+1.)/(mini(7,t.day-1)+3.)
		if informed and i<t.firms.size():
			var planned=t.firms[i].get("cargo",[]).any(func(o):return city(o)==dest and payday(o)==d)
			# A distant sale can still attract new offers. A near departure
			# without signed freight has fewer ways to turn into competition.
			if planned: chance=.87
			elif sail<=t.day+1: chance*=.25
		chance*=1.-.6*public_risk
		if sail<t.day: chance=0.
		if sales.has(str(i)): chance=1.
		for j in range(3,-1,-1):
			probs[j]=probs[j]*(1.-chance)+(probs[j-1]*chance if j>0 else 0.)
	return probs

static func expected(t,o,discount:int=0)->int:
	if not ranged(o) or o.has("settled_cents"): return int(o.get("price_cents",o.get("price",0)*100))-discount
	var probs=odds(t,city(o),payday(o))
	var cents=0.
	for j in 4: cents+=probs[j]*price_at(o,j+1)
	return roundi(cents)-discount

static func tip(t,o)->String:
	var lines=PackedStringArray()
	if o.has("sail_day"):
		lines.append("One shipment • Day %d   /   Payment • Day %d"%[departure(o),payday(o)])
		if ranged(o):
			lines.append("1 seller earns the high end. 4 earn the low end.\nEach company counts once per city on payment day.")
			if o.get("premium_pct",0)>0: lines.append("+%d%% risk premium included."%o.premium_pct)
			if o.has("settled_cents"):
				lines.append("%d sellers • paid $%.2f per crate"%[o.get("sellers",1),o.settled_cents*.01])
			elif report_until(t,city(o))>=t.day:
				var probs=odds(t,city(o),payday(o))
				lines.append("Estimated payout per crate • %s"%caption(o))
				for j in 4: lines.append("%d seller%s   $%.2f   %.0f%%"%[j+1,"s" if j else "",price_at(o,j+1)*.01,100.*probs[j]])
			else: lines.append("Markets sells seven-day forecasts for $%d."%REPORT_COST)
		else: lines.append("Fixed emergency price • no auction.")
	var news=Events.news(t,o.get("port",""))
	if news=="" and o.has("sail_day"): lines.append("No current city alerts.")
	if news!="": lines.append(news)
	return "\n".join(lines)

static func spare(t,o)->int:
	var n=0
	for x in t.crates:
		if t.in_storage(x) and t.trade.origin(x)=="port" and t.trade.matches(x,o) and t.trade.exportable(x,(departure(o)-1)*1440.):
			n+=1
	for c in t.trade.open_contracts():
		if c.get("strain","Gros Michel") in ["","Gros Michel"]: n-=t.trade.still_needed(c)
	return maxi(0,n)

# A confirmed two-day closure is already known in full when it begins.
# Ignore unresolved watches, including those visible to a research station.
static func _unloading_day(t,o,firm:int)->int:
	var due=payday(o)
	var release=due
	for e in t.civic.get("market_wire",{}).get("events",[]):
		if e.kind=="demand" or not e.get("hit",false) or e.passes.get(str(firm),due+1)<=due: continue
		if Events._applies(e,o.port,due): release=maxi(release,int(e.end)+1)
	return release

static func _delay(t,o,firm:int):
	var day=payday(o)
	var release=_unloading_day(t,o,firm)
	if release==day: return
	# A closure postpones the sale without changing the signed terms. Move
	# both the physical ledger and quota so the closed day has no phantom seller.
	var dest=city(o)
	var sales=get_sales(t,dest,day)
	if sales.has(str(firm)):
		var n=sales[str(firm)].crates
		sales.erase(str(firm))
		register(t,{"port":dest,"sail_day":day,"pay_day":release},firm,n)
	var booked=t.civic.get("orders_booked",{}).get(o.get("booking",""),{})
	if booked:
		for k in booked.slots.keys():
			var next=k.get_slice("/",0)+"/"+k.get_slice("/",1)+"/"+str(release)
			t.civic.bookings[k]-=booked.slots[k]
			t.civic.bookings[next]=int(t.civic.bookings.get(next,0))+booked.slots[k]
			booked.slots[next]=booked.slots[k]
			booked.slots.erase(k)
	o.original_day=o.get("original_day",day)
	o.pay_day=release
	o.delivery_day=release
	if firm:
		o.arrive=release*1440.-1.
		if o.has("back"):
			o.back=return_time(o,o.back)
			for j in o.get("berths",[]):
				var fleet=t.firms[firm].back
				if j<fleet.size(): fleet[j]=maxf(fleet[j],o.back)
		return
	o.due=release*1440.-1.
	if not o.has("departure"): return
	o.return_at=o.due
	for v in t.trade.voyages+t.trade.receipts:
		if v.contract!=o.id: continue
		v.receipt=o.due
		if v.has("schedule"):
			v.arrive=return_time(o,v.arrive)
			for part in v.schedule: part.at=o.due
		else: v.arrive=o.due

static func open_day(t,day:int):
	if not t.civic.has("estate") or t.trade.projecting: return
	var b=book(t)
	if b.get("edition",0)>=day: return
	Events.daily(t,day)
	b.edition=day
	for key in b.days.keys():
		if int(key)<day-28: b.days.erase(key)
	for c in t.trade.open_contracts():
		# At midnight a rush shipment may still be loading. It keeps
		# today's sailing slot but cannot collect cash in a closed port.
		if payday(c)>=day: _delay(t,c,0)
	for i in range(1,t.firms.size()):
		for trip in t.firms[i].get("voyages",[]):
			if payday(trip)>=day: _delay(t,trip,i)
