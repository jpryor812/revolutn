extends RefCounted
## One public auction book, private offers and real, non-overlapping voyages.
## Dates are numbered days. Vessel timestamps use the same minutes as the clock.
const ships={
	"schooner":{"title":"Schooner","price":700,"capacity":160},
	"coaster":{"title":"Coastal steamer","price":3000,"capacity":320},
	"freighter":{"title":"Freighter","price":20000,"capacity":640},
	"liner":{"title":"Great White liner","price":75000,"capacity":1280}}
const PORTS=["Havana","New Orleans","Miami","Houston","New York","Boston","Liverpool"]
const DAYS=[2,2,3,3,4,4,5]
const RATE=[6.5,8.,9.,10.,14.,16.,23.]
const CLOSE=1200.
var g
var data={"seq":0,"news":[],"events":{},"auction":0,"next":0.}
var news:
	get:return data.news

func setup(game): g=game

func prepare(f):
	f.offers=[]
	f.bids=[]
	f.orders=[]
	f.history=[]
	f.stats.paid_orders=0
	f.stats.auctions=0
	for s in f.ships:
		s.left=0.
		s.city=""
	_listings(f,1)

func _wire(line):
	news.push_front("D%d   %s"%[g.day,line])
	if news.size()>24: news.pop_back()
	g.changed()

func _weather(day):
	if day<=1: return
	var city=PORTS[randi_range(0,mini(6,1+day/4))]
	var event=["Dock strike","Tropical storm","Harvest glut","Import rush"].pick_random()
	data.events[str(day)]={"city":city,"event":event,"hit":randf()<.4}
	if day>8: data.events.erase(str(day-8))
	var impact="40% risk of a one-day delay" if event in ["Dock strike","Tropical storm"] else ("prices up" if event=="Import rush" else "prices down")
	_wire("%s   •   %s, %s"%[city,event,impact])

func _offer(f,day,port,n,emergency=false):
	data.seq+=1
	var city=PORTS[port]
	var risk=data.events.get(str(day),{})
	var note=""
	var rate=RATE[port]
	var delay=false
	if not emergency and risk.get("city","")==city:
		match risk.event:
			"Import rush": rate*=1.3
			"Harvest glut": rate*=.78
			_:
				delay=risk.hit
				rate*=1.35
		note=risk.event+("   •   40% delay risk, +35% premium" if risk.event in ["Dock strike","Tropical storm"] else "")
	var sail=day if day==1 else day+1
	# Lots keep the same minimum hull when passed to a smaller company.
	var classes=ships.keys()
	var tier=port/2
	while tier+1<classes.size() and ships[classes[tier]].capacity<n: tier+=1
	var o={"id":data.seq,"city":city,"crates":n,"low":0.,"high":0.,"sail":sail,
		"due":sail+(0 if emergency else DAYS[port]),"state":"offer","discount":-1,
		"emergency":emergency,"ship":-1,"kind":classes[tier],"note":note,
		"rate":15. if emergency else rate,"delay":delay}
	_price(f,o)
	return o

func _price(f,o):
	var adjusted=o.rate*(1.+.01*g.skill(f,"sales"))*(1.-maxi(0,o.discount)*.01)
	o.quoted_premium=0 if o.emergency else preload("res://scripts/town/lab_tree.gd").price(f.get("strain","Gros Michel"))
	o.low=o.quoted_premium+snappedf(adjusted*(1. if o.emergency else .75),.01)
	o.high=o.quoted_premium+snappedf(adjusted*(1. if o.emergency else 1.25),.01)

func _listings(f,day):
	f.offers.clear()
	if day==1:
		f.offers.append(_offer(f,day,0,12))
		f.offers.append(_offer(f,day,1,24))
		return
	var count=clampi(g.economy.capacity(f)/4,12,160)
	var best=0
	for ship in f.ships: best=maxi(best,ships.keys().find(ship.kind))
	for i in 3:
		var port=(day+f.id+i)%2 if i<2 else mini(6,2*best+day%2)
		var crates=mini(ships[ships.keys()[best]].capacity,[count,2*count,4*count][i])
		f.offers.append(_offer(f,day,port,crates))
	if day%7 in [2,5]:
		f.offers.push_front(_offer(f,day,0,10,true))
		g.notify("Emergency order   •   10 crates to Havana, fixed price",f.id)

func _auction(o):
	if o.emergency: return
	var lot=o.duplicate()
	lot.state="bid"
	var lag=o.due-o.sail
	lot.sail=maxi(o.sail,g.day+1+int(g.minute>=CLOSE))
	lot.due=lot.sail+lag
	for f in g.firms:
		var copy=lot.duplicate()
		_price(f,copy)
		f.bids.append(copy)
	g.changed()

func pass_offer(f,o):
	if not f.offers.any(func(a):return is_same(a,o)): return false
	f.offers.erase(o)
	_auction(o)
	g.changed()
	return true

func sink(f,ship):
	var id=f.ships.find_custom(func(s):return is_same(s,ship))
	if id<0 or ship.back>g.now: return false
	f.ships.remove_at(id)
	f.sunk=true
	for o in f.orders:
		if o.ship>id: o.ship-=1
		elif o.ship==id: o.ship=-1
	_wire(f.name+" lost a "+ships[ship.kind].title+" at the dock")
	g.changed()
	return true

func ship_problem(f,kind):
	if kind not in ships: return "Unknown class"
	if f.cash<ships[kind].price: return "Insufficient cash"
	return ""

func buy_ship(f,kind):
	if ship_problem(f,kind)!="": return false
	if not g.pay(f,ships[kind].price,ships[kind].title): return false
	f.ships.append({"kind":kind,"back":0.,"left":0.,"city":""})
	g.award(f,3.)
	g.notify(ships[kind].title+" ready at the dock",f.id)
	return true

# Reserve one hull for the full voyage. A same-day rush still needs that
# day's vessel. The booking and the actual sailing use this identical test.
func _berth(f,o):
	var back=INF
	var duration=maxi(1,o.due-o.sail)
	var bookings=f.orders.filter(func(other):return other.id!=o.id and other.state=="signed")
	bookings.sort_custom(func(a,b):return a.sail<b.sail)
	var best=-1
	for i in f.ships.size():
		var ship=f.ships[i]
		if ships.keys().find(ship.kind)<ships.keys().find(o.kind) or ships[ship.kind].capacity<o.crates: continue
		# A later reservation can block the suggested replacement date too.
		var free=maxi(o.sail,floori(ship.back/1440.)+1)
		for other in bookings:
			if other.sail>=free+duration: break
			if other.ship==i: free=maxi(free,maxi(other.sail+1,other.due))
		if free<=o.sail:
			if best<0 or ships[ship.kind].capacity<ships[f.ships[best].kind].capacity: best=i
		else: back=minf(back,free)
	if best>=0: return [best,""]
	if is_finite(back): return [-1,"No ship for Day %d   •   next free Day %d"%[o.sail,back]]
	return [-1,"Need %s or better   •   %d spaces"%[ships[o.kind].title,o.crates]]

func problem(f,o):
	if not f.id and g.get("turns") and g.turns.phase!="Planning": return "Dispatch closed   •   Review next morning"
	if o.state=="bid" and (o.sail<=g.day or (o.sail==g.day+1 and g.minute>=CLOSE)): return "Bidding closed"
	return _booking_problem(f,o)

func _booking_problem(f,o):
	if o.sail<g.day: return "Sailing missed"
	var berth=_berth(f,o)
	if berth[0]<0: return berth[1]
	if o.emergency and o.state!="sailing":
		var needed=o.crates
		for prior in f.orders:
			if prior.id==o.id: break
			if prior.state=="signed" and prior.sail<=o.sail: needed+=prior.crates
		if f.dock_crates<needed: return "Reserve %d crates on the dock"%needed
	return ""

func _book(f,o):
	o.ship=_berth(f,o)[0]
	o.state="signed"
	f.orders.append(o)
	g.notify("Signed   •   %d crates to %s, Day %d"%[o.crates,o.city,o.sail],f.id)
	g.changed()

func sign(f,o):
	if not f.offers.any(func(a):return is_same(a,o)) or problem(f,o)!="": return false
	f.offers.erase(o)
	_book(f,o)
	return true

func bid(f,o,discount:int):
	if not f.bids.any(func(a):return is_same(a,o)) or discount<0 or discount>30 or problem(f,o)!="": return false
	o.discount=discount
	_price(f,o)
	g.changed()
	return true

func _close_bids():
	for lot in g.firms[0].bids.duplicate():
		if lot.sail>g.day+1: continue
		var winner={}
		var best={}
		var participated=lot.discount>=0
		for f in g.firms:
			var match_id=f.bids.find_custom(func(o):return o.id==lot.id)
			if match_id<0: continue
			var o=f.bids.pop_at(match_id)
			if o.discount<0 or _booking_problem(f,o)!="": continue
			if not best or o.discount>best.discount or (o.discount==best.discount and (f.id+o.id)%5<(winner.id+o.id)%5):
				best=o
				winner=f
		if best:
			_book(winner,best)
			winner.stats.auctions+=1
			_wire("%s wins %s   •   %d crates, %d%% discount"%[winner.name,best.city,best.crates,best.discount])
		if participated and (not winner or winner.id!=0):
			g.notify("Bid lost   •   "+lot.city+"   •   "+(winner.name if winner else "No available vessel"))
	g.changed()

func rivals_on(lot):
	var names=[]
	for f in g.firms:
		if f.id==0: continue
		for o in f.bids:
			if o.id==lot.id and o.discount>=0 and not _booking_problem(f,o):
				names.append(f.name)
				break
	return names

func _bid_cut(f,o):
	return 3+(o.id+f.id*3)%12

func _return_per_day(f,o):
	var factor=1.
	if o.state=="bid": factor-=_bid_cut(f,o)*.01
	return (o.high+o.low)*.5*o.crates*factor/maxi(1,o.due-o.sail)

func _compete(f):
	# Private orders and public lots compete for the same fruit and hull.
	# Keep a live bid's berth until close. A losing firm can still book a
	# private order this evening. Never look at another company's discount.
	var open=g.minute<CLOSE
	for lot in f.bids:
		if lot.discount>=0 and lot.sail==g.day+1 and (open or data.auction<g.day) and not _booking_problem(f,lot):
			return
	var stock=f.dock_crates
	if g.day>1 and not g.economy.haul_problem(f):
		stock+=f.crates+f.yesterday_grown
	for o in f.orders:
		if o.state=="signed": stock-=o.crates
	var choices=f.offers.duplicate()
	if open: choices.append_array(f.bids)
	choices.sort_custom(func(a,b): return _return_per_day(f,a)>_return_per_day(f,b))
	# Imperial and Crown wait for the evening releases unless they're short
	# of cash. A distressed port takes what it can ship instead of passing
	# up its only affordable load to wait for the auction.
	var distressed=f.back_pay>0 or f.cash<3*g.economy.wages(f)
	var wait_for_wire=not distressed and g.day>1 and f.id in [1,4] and g.minute<1090. and not f.offers.is_empty()
	for o in choices:
		if stock<o.crates or (wait_for_wire and not o.emergency): continue
		if o.state=="bid":
			if o.sail==g.day+1 and o.discount<0 and bid(f,o,_bid_cut(f,o)): break
		elif self.sign(f,o): stock-=o.crates
	# Release one unclaimed regular order while everyone still has time
	# to bid. Keep both first-day contracts open for the late harvest.
	if g.day>1 and g.minute>=1080. and g.minute<CLOSE and f.get("last_pass",0)!=g.day:
		var feasible=f.offers.filter(func(a): return not a.emergency and a.crates<=stock and not problem(f,a))
		for o in f.offers:
			if o.emergency or (feasible.size()==1 and feasible[0]==o): continue
			f.last_pass=g.day
			pass_offer(f,o)
			break

func _dispatch(f):
	for o in f.orders:
		if o.state!="signed" or o.sail!=g.day or f.dock_crates<o.crates: continue
		var berth=_berth(f,o)
		if berth[0]<0: continue
		o.ship=berth[0]
		o.state="sailing"
		o.left=g.now
		if o.delay and not (o.due-o.sail>=3 and g.count(f,"ice_hold")):
			o.due+=1
			o.note="Unloading delayed one day"
			g.notify(o.city+"   •   Delayed until Day %d"%o.due,f.id)
		var vessel=f.ships[o.ship]
		vessel.city=o.city
		vessel.left=g.now
		vessel.back=maxi(o.sail,o.due-1)*1440.
		if g.economy.has_method("lots"):
			g.economy.lots(f)
			var premium=g.economy.take(f,o.crates)
			if not o.emergency:
				var diff=float(premium)/o.crates-o.get("quoted_premium",0)
				o.low+=diff
				o.high+=diff
			vessel.back=maxi(o.sail,o.due-1)*1440.
		f.dock_crates-=o.crates
		f.stats.shipped+=o.crates
		g.notify("%s sailed   •   %d crates to %s"%[ships[vessel.kind].title,o.crates,o.city],f.id)
		g.changed()

func tick(_dt):
	if g.now<data.next and g.minute<1439.999: return
	data.next=floorf(g.now)+1.
	for f in g.firms:
		if f.id and int(g.minute)%10<2: _compete(f)
		_dispatch(f)
	if g.minute>=CLOSE and data.auction<g.day:
		_close_bids()
		data.auction=g.day

func _finish(f,o):
	if o.state=="signed":
		o.state="missed"
		var penalty=mini(ceili(.1*o.low*o.crates),f.cash)
		g.pay(f,penalty,"Missed "+o.city)
		g.notify("Missed "+o.city+"   •   $%d penalty"%penalty,f.id)
	else:
		var sellers=data.sellers.get(o.city,1)
		o.state="paid"
		o.paid=roundi(o.crates*lerpf(o.high,o.low,clampf((sellers-1)/4.,0.,1.)))
		f.stats.sales+=o.paid
		f.stats.paid_orders+=1
		g.credit(f,o.paid,o.city+" freight")
		g.award(f,5.+o.crates*.04)
		g.notify("%s paid $%d   •   %d sellers"%[o.city,o.paid,sellers],f.id)
	f.orders.erase(o)
	f.history.push_front(o)
	if f.history.size()>24: f.history.pop_back()

func midnight(f):
	# Snapshot sellers before freeing any receipt so the order of the five
	# company updates cannot affect the rate. Count each company only once.
	if data.get("closed",0)!=g.day:
		data.closed=g.day
		data.next=g.now
		data.sellers={}
		for seller in g.firms:
			var cities=[]
			for o in seller.orders:
				if o.state=="sailing" and o.due==g.day and o.city not in cities:
					cities.append(o.city)
					data.sellers[o.city]=data.sellers.get(o.city,0)+1
		_weather(g.day+1)
		_auction(_offer(f,g.day+1,(g.day+1)%2,mini(80,12+g.day*4)))
	for o in f.orders.duplicate():
		if (o.state=="signed" and o.sail<=g.day) or (o.state=="sailing" and o.due<=g.day):
			_finish(f,o)
	_listings(f,g.day+1)
