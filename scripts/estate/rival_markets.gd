extends RefCounted
## Decisions use public dock records and each exporter's own commitments.
## Report purchases, player bids and unrevealed events are never consulted.
const Exchange=preload("res://scripts/estate/exchange.gd")
const US=preload("res://scripts/town/us_network.gd")

static func crowd(t,o,i:int)->float:
	var dest=Exchange.city(o)
	var confirmed=Exchange.get_sales(t,dest,Exchange.payday(o))
	var days=mini(5,t.day-1)
	var count=0.
	for other in 4:
		if other==i: continue
		if confirmed.has(str(other)):
			count+=1.
			continue
		var appearances=0
		for day in range(t.day-days,t.day):
			if Exchange.get_sales(t,dest,day).has(str(other)): appearances+=1
		count+=(appearances+1.)/(days+3.)
	return count/3.

static func score(t,o,i:int)->float:
	# Imperial values volume, El Dorado protects unit margins and Paradise
	# favours fast turnaround, especially if turnover at the port is high.
	var expected=lerpf(o.high_cents,o.low_cents,crowd(t,o,i))
	if o.has("inland"): expected-=100.*US.toll(t,o.inland,i)
	var risk=Exchange.Events.risk(t,o.port,Exchange.payday(o),i)
	var volume=pow(o.crates,[1.,.20,.60][i-1])
	var safety=1.-risk*[.34,.96,.70][i-1]
	var hours=float(t.trade.port(o.port).hours)
	var speed=pow(16./hours,[.05,.4,.75][i-1])
	return expected*volume*safety*speed

static func rank_orders(t,orders:Array,i:int):
	var scores={}
	for o in orders:
		# Weigh the expected auction discount against a guaranteed sale.
		var haircut=[.15,.045,.13][i-1] if o.has("passed_by") else 0.
		scores[o.id]=score(t,o,i)*(1.-haircut)
	orders.sort_custom(func(a,b):return scores[a.id]>scores[b.id] if scores[a.id]!=scores[b.id] else a.id<b.id)

static func room(t,f,o,other_bids:Array=[])->bool:
	# Respect ships already away and reserve a convoy per commitment. A ship
	# assigned to one destination is not spare capacity for another that day.
	var back=f.back.duplicate()
	var claims=f.cargo.duplicate()+other_bids+[o]
	claims.sort_custom(func(a,b):return a.get("sail_day",a.get("due",0))<b.get("sail_day",b.get("due",0)))
	var output=int(f.daily_supply)
	var supply=int(f.storage)+output*maxi(1,int(o.sail_day)-t.day)
	var space=int(f.room)
	for job in claims:
		var sail=int(job.get("sail_day",job.get("due",0)))
		if sail>o.sail_day or sail<t.day: continue
		var needed=int(job.get("left",job.crates))
		supply-=needed
		if sail==o.sail_day: space-=needed
		if supply<0 or space<0: return false
		var group=[]
		var duration=0.
		var depart=(sail-1)*1440.
		for j in f.fleet.size():
			var kind=f.fleet[j]
			if back[j]>=sail*1440.-1. or not t.trade.can_serve(kind,job): continue
			group.append(j)
			depart=maxf(depart,back[j])
			# Match RivalLedger.dispatch without applying the player's upgrades.
			var hours=t.trade.port(job.port).hours*t.trade.data().fleet[kind].time
			duration=maxf(duration,15.*ceilf(4.*hours))
			needed-=int(t.trade.data().fleet[kind].hold)
			if needed<=0: break
		if needed>0: return false
		for j in group: back[j]=Exchange.return_time(job,maxf(depart+duration,sail*1440.))
	return true

# Compare the public offers at dawn with our private board. Keep sealed
# amounts private, even when a player has already bid on the lot.
static func competing_lots(t,f,sail:int)->Array:
	var i=int(f.company_id)
	var pool=[]
	for lot in t.civic.get("auctions",[]):
		if lot.passed_by==i or not Exchange.ranged(lot) or lot.sail_day!=sail: continue
		if lot.strain!="Gros Michel" and lot.strain not in f.tree.known: continue
		if score(t,lot,i)>0.: pool.append(lot)
	return pool

# Reserve capacity for better public lots before submitting a sealed bid.
# Losing an auction can leave a berth idle, as it can for the player.
static func bid_fits(t,f,o)->bool:
	var i=int(f.company_id)
	var pool=competing_lots(t,f,int(o.sail_day))
	if o not in pool: return false
	rank_orders(t,pool,i)
	var reserved=[]
	for lot in pool:
		if lot.id==o.id: break
		if room(t,f,lot,reserved): reserved.append(lot)
	return room(t,f,o,reserved)
