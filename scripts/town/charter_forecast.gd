extends RefCounted
## Project the existing Town, not a second stock or fleet ledger. On-foot farmer
## activity uses hourly armfuls. Freight events, expiry, wages and contracts use
## the active rules on isolated state without advancing the market or its RNG.
const InventoryModel=preload("res://scripts/core/inventory.gd")

static func _clone(source, hulls:Array):
	var t=source.get_script().new()
	for key in ["day","minute","money","plot_owned","suckers","reserve","auto_cart","alarm","owed","paid_day","_next_crate"]:
		t.set(key,source.get(key))
	for key in ["civic","people","plots","cart","crates","storage_sites"]:
		t.set(key,source.get(key).duplicate(true))
	t.civic.fleet=hulls.duplicate()
	for f in source.firms: t.firms.append({"roster":[],"cash":f.get("cash",0)} if f.has("roster") else {})
	t.trade.projecting=true
	t.trade.load_state(source.trade.save_state().duplicate(true))
	t.stock=InventoryModel.new()
	if source.stock and source.stock is InventoryModel: t.stock.set_counts(source.stock.counts)
	t._mind()
	return t

static func _new_day(stock:int) -> Dictionary:
	return {"shops":{},"opening":stock,"picked":0,"partners":0,"used":0,"spoiled":0,
		"shipped":0,"bids":0,"closing":stock,"paid":0,"short":0}

static func _project_crew(t, step:float, _handoff:bool) -> void:
	var farmers=t.field_farmers()
	if t.civic.has("estate") and (not farmers or t.alarm):
		t._grow(step)
		return
	if not farmers or t.alarm: return
	# An assigned grower is assumed to tend the crop, and packs the harvest
	# within the current quarter hour. Manual player work is never assumed.
	for q in t.plots:
		if q.planted: q.care=maxf(q.care,step)
	t._grow(step)
	for q in t.plots:
		if not q.planted or q.stage!=3: continue
		if not t.storage_free(): break
		var worker=farmer_for(t,q,farmers)
		if not worker: continue
		if t.harvest(q.i,q.pos,worker):
			for id in worker.carrying:
				var x=t.crate(id)
				if x and x.at=="hands": t._move(x,"store",t.VL.STOREHOUSE)
			worker.carrying.clear()

static func farmer_for(t,q,farmers):
	if not q.minder: return farmers[0]
	var assigned=t.person(q.minder)
	return assigned if assigned in farmers else {}

static func _put_trial(t,trial:Array,at:float):
	while trial and trial[0].at<=at:
		var lot=trial.pop_front()
		for i in mini(lot.n,t.storage_free()):
			var x=t._append_crate("store",t.VL.STOREHOUSE)
			x.born=lot.born
			x.strain=lot.strain
			t.civic.crate_received=int(t.civic.get("crate_received",0))+1

static func _row(tr,o) -> Dictionary:
	var left:int=tr.still_needed(o) if o.has("landed") else int(o.crates)
	var row={"left":left,"first":0.,"eta":0.,"reason":"","ships":{},"fees":{},"fuel":0,"overhead":0,"covered":0,"short":0}
	for v in tr.voyages+tr.receipts:
		if v.contract==o.id: row.eta=maxf(row.eta,v.get("receipt",v.arrive))
	return row

static func _net_received(o:Dictionary) -> int:
	return int(o.paid)-int(o.get("dividend",0))-int(o.get("tolls",0))-int(o.get("export_tax",0))-int(o.get("worker_dividend",0))

static func _coverage(t,plan:Dictionary,at:float):
	# Each matching lot can cover at most one order. This gives a quantity
	# shortage even when the one-convoy rule blocks the entire departure.
	var stock=t.crates.filter(func(x):return t.in_storage(x) and not t.trade.rotten(x))
	var queue=t.trade.Charter.priority(t.trade)+t.trade.waiting()
	for o in queue:
		if at>t.trade.last_sailing(o)+.001 or at<o.get("award_time",0): continue
		var needed=t.trade.still_needed(o)
		var found:=0
		var rest:=[]
		for x in stock:
			if found<needed and t.trade.matches(x,o) and t.trade.origin(x)==o.get("source","port"):
				found+=1
			else: rest.append(x)
		stock=rest
		plan[o.id].covered=maxi(plan[o.id].covered,found)

static func _reason(tr,o,row) -> String:
	if row.left<=0: return ""
	if row.get("blocked",""): return row.blocked
	if not tr.Charter.has_dock(tr.town): return "Dock unavailable"
	if tr.town.civic.get("fleet_due",0)>0: return "Settle fleet arrears"
	if not tr.convoy(o,int(o.get("daily",o.crates))): return "One convoy needs %d eligible spaces"%o.crates
	if tr.last_sailing(o)<tr.now(): return "Last departure missed"
	var required:int=o.get("daily",o.crates)
	var space:int=tr.town.storage_limit()
	if space<required: return "Needs %d warehouse spaces • %d short"%[required,required-space]
	if row.short>0: return "%d available • %d short by last sailing"%[row.covered,row.short]
	if tr.convoy(o,required,tr.last_sailing(o)).is_empty(): return "Need %d docked spaces by last sailing • check ship returns"%required
	if not tr.town.Freight.has_home_driver(tr.town):
		return "Need a dock cart and an available farmer" if tr.town.civic.has("estate") else "No driver • assign a farmer to a vehicle on the dock route"
	return "No free departure for this route • check Fleet and vehicle capacity"

static func run(source, days:int, trials:Array, hulls:Array, deliveries:Array, route_export:=false, first_id:=0) -> Dictionary:
	var t=_clone(source.town,hulls)
	if route_export: t.route_harvest(false)
	var tr=t.trade
	var plan:={}
	var daily:=[]
	var report:=[]
	var manifest:=[]
	var trial=deliveries.duplicate(true)
	trial.sort_custom(func(a,b):return a.at<b.at)
	var orders=tr.open_contracts()
	var conditional:={}
	for candidate in trials:
		if orders.any(func(o):return o.id==candidate.id): continue
		var o=candidate.duplicate(true)
		o.due=tr.Charter.due(tr,o)
		o.merge({"source":"port","landed":0,"paid":0,"late":0,"bonus":tr.bonus(o)})
		o.state="open"
		o.signed=o.get("award_time",tr.now())
		if o.has("award_time"): conditional[o.id]=true
		tr.contracts.append(o)
		orders.append(o)
		if tr.loading==0: tr.loading=o.id
	if first_id: tr.loading=first_id
	for o in orders:
		if tr.Exchange.ranged(o):
			# Use only the information available at planning time. The
			# missed-sailing fee still uses the signed rate, not the forecast.
			o.estimate_cents=tr.Exchange.expected(source.town,o)
	var start:float=tr.now()
	var origin:int=t.day
	var horizon:float=(origin-1+days)*1440.
	for o in orders:
		plan[o.id]=_row(tr,o)
		horizon=maxf(horizon,float(o.due)+.001)
	var at:float=start
	var previous:float=start
	var handoff:float=start+60.
	var current_day:=origin
	var row:=_new_day(t.storage_used())
	var collected:int=t.civic.get("crate_received",0)
	var harvested:int=t.civic.get("harvest_today",0)
	var lost:int=t.civic.get("crate_waste",0)
	var initial_sales:={}
	for id in t.civic.get("shop_sales",{}):
		var sold=t.civic.shop_sales[id]
		if sold.day==t.day:initial_sales[id]=sold.income
	var observed:=0
	var received:={}
	for o in orders: received[o.id]=_net_received(o)
	var detailed:bool=not t.civic.get("shops",{}).is_empty() or not t.civic.get("routes",{}).is_empty() or not t.field_farmers().is_empty()
	# With no warehouse or staged stock, no shipment can be assembled.
	# Avoid simulating days of fruit production for each impossible offer.
	if days==0 and t.storage_limit()==0 and not t.storage_used() and trial.is_empty(): horizon=start
	# A quote only needs allocation and the return date, which are final at
	# departure. Inventory forecasts still simulate every requested day.
	while at<horizon:
		if at>=(origin-1+days)*1440. and orders.all(func(o):return plan[o.id].left<=0 or at>tr.last_sailing(o)): break
		preload("res://scripts/town/job_training.gd").advance(t,at-previous)
		var day:=1+floori(at/1440.)
		if day!=current_day:
			daily.append(row)
			row=_new_day(row.closing)
			current_day=day
			t.day=day
			t.minute=0.
			t.civic.harvest_today=0
			t.civic.field_today=0
			t.civic.crate_received=0
			t.civic.crate_waste=0
			t.civic.meals=0
			collected=0
			harvested=0
			lost=0
			tr.spot_today=0
			for p in t.people: p.worked=p.hired
		t.minute=at-(day-1)*1440.
		_put_trial(t,trial,at)
		if t.civic.get("shops",{}):
			t.Shops.run(t)
			for id in t.civic.get("shop_sales",{}):
				var sale=t.civic.shop_sales[id]
				if sale.day==t.day:row.shops[id]=sale.income-(initial_sales.get(id,0) if t.day==origin else 0)
		# Capture contention in the simulated fleet while the other ship is
		# actually away. The live fleet may still be at home today.
		t.Freight.tick(t)
		tr.tick()
		for o in orders:
			if not o.has("sail_day") or o.sail_day!=day or o.get("departure",-1)>=0: continue
			var slot=plan[o.id]
			if not slot.has("blocked") and tr.convoy(o,o.crates) and tr.convoy(o,o.crates,at).is_empty():
				# A returning ship may be too small or unable to serve this port.
				var back=INF
				for trip in tr.voyages:
					if trip.arrive>at and trip.arrive<back and tr.convoy(o,o.crates,trip.arrive):
						back=trip.arrive
				if is_finite(back) and back>=day*1440.-1.:
					slot.blocked="Ship at sea until Day %d • need another ship for Day %d"%[1+floori(back/1440.),day]
		if t.civic.has("estate"): t.daily_harvest()
		if t.minute==1439.: t.payday()
		if detailed and not t.civic.has("estate"):
			_project_crew(t,at-previous,at>=handoff)
			if at>=handoff: handoff=at+60.
		for index in range(observed,tr.projected_loads.size()):
			var batch=tr.projected_loads[index]
			var line=plan[batch.order.id]
			line.left-=batch.count
			line.ships[batch.leave]=int(line.ships.get(batch.leave,0))+batch.count
			if not line.first: line.first=batch.leave
			line.eta=maxf(line.eta,batch.receipt)
			line.overhead+=batch.overhead
			if conditional.has(batch.order.id): row.bids+=batch.count
			else: row.shipped+=batch.count
			if not manifest or batch.leave==manifest[0].leave: manifest.append(batch)
		observed=tr.projected_loads.size()
		for o in orders:
			# Count only new cash movements, including partial deliveries and
			# deductions. A toll from a previous dated load is already paid.
			var net:=_net_received(o)
			row.paid+=net-received[o.id]
			received[o.id]=net
		row.closing=t.storage_used()
		row.picked=int(t.civic.get("harvest_today",0))-harvested
		row.partners=int(t.civic.get("crate_received",0))-collected
		row.spoiled=int(t.civic.get("crate_waste",0))-lost
		row.used=maxi(0,row.opening+row.picked+row.partners-row.shipped-row.bids-row.spoiled-row.closing)
		var next:float=day*1440.
		if at<next-1.: next-=1.
		if not t.civic.get("shops",{}).is_empty() or (not t.field_farmers().is_empty() and (t.plants() or tr.planned())):
			next=minf(next,at+15.)
		if tr.next_expiry>at+.0001: next=minf(next,tr.next_expiry)
		for rig in t.civic.get("routes",{}).values():
			if rig.next>at: next=minf(next,rig.next)
			elif rig.driver and tr.planned(): next=minf(next,at+15.)
		for farm in t.civic.get("estates",{}).values():
			if farm.next>at: next=minf(next,farm.next)
		if trial and trial[0].at>at: next=minf(next,trial[0].at)
		for v in tr.voyages+tr.receipts:
			if v.arrive>at: next=minf(next,v.arrive)
		for o in orders:
			if o.state!="open": continue
			var cutoff:float=tr.last_sailing(o)
			if o.due>at: next=minf(next,o.due)
			if o.get("award_time",0)>at: next=minf(next,o.award_time)
			if cutoff>at: next=minf(next,cutoff)
		if at==start or next>=day*1440. or orders.any(func(o):return o.state=="open" and is_equal_approx(tr.last_sailing(o),at)):
			_coverage(t,plan,at)
		previous=at
		at=next
	if previous<horizon: daily.append(row)
	for o in orders:
		var line=plan[o.id]
		line.short=maxi(0,line.left-line.covered)
		line.reason=_reason(source,o,line)
		var d:=maxi(0,floori(source.last_sailing(o)/1440.)+1-origin)
		if d<daily.size() and line.left: daily[d].short+=line.short
	# Two destinations may share a ship on one date if the short voyage
	# goes first. Only recommend changing priority after testing the entire
	# signed manifest. Never change the player's loading choice in a preview.
	if not first_id and source.town.civic.has("estate") and orders.size()>1:
		for order in orders:
			var line=plan[order.id]
			if not line.left or not line.has("blocked") or order.id==source.loading: continue
			var alternative=run(source,0,trials,hulls,deliveries,route_export,int(order.id))
			if alternative.plan.values().all(func(other):return other.left==0):
				line.blocked="%s • Load %s first to meet all sailings"%[line.blocked.get_slice(" • ",0),order.city]
				line.reason=line.blocked
			break
	for item in daily:
		var moved:int=item.shipped+item.bids
		report.append([item.closing+moved,moved,item.closing,item.short,0,item.spoiled,{"partners":item.partners,"blocked_home":0,"blocked_partners":0}])
	t.stock.free()
	return {"plan":plan,"daily":daily.slice(0,days),"report":report.slice(0,days),"manifest":manifest}
