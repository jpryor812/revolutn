extends RefCounted
## The charter uses the existing crate IDs and boat berths. A reservation on
## the pier remains part of storage until an entire order can go to sea.
## Time is absolute campaign minutes, including when called from a forecast.

static func convoy(tr, o:Dictionary, amount:int, at:float, hulls:Array, busy:Dictionary) -> Array:
	if amount<=0: return []
	var eligible:=[]
	var physical:bool=hulls==tr.fleet()
	for i in hulls.size():
		if not tr.can_serve(hulls[i],o): continue
		if is_finite(at):
			if busy.get(i,0)>at: continue
			if physical and (not tr.in_service(i,at) or tr.afloat(i,at)): continue
		eligible.append(i)
	eligible.sort_custom(func(a,b):
		var x=tr.CLASSES.find(hulls[a])
		var y=tr.CLASSES.find(hulls[b])
		return a<b if x==y else x>y)
	var group:=[]
	for i in eligible:
		var count:=mini(amount,tr.hold_size(hulls[i]))
		group.append([i,count])
		amount-=count
		if amount==0: return group
	return []

static func load_size(o:Dictionary, remaining:int, at:float) -> int:
	if not o.has("daily"): return remaining
	# Standing distributors retain a separate allocation per day.
	var day:=floori(at/1440.)+1-int(o.first_day)
	if day<0 or day>=ceili(float(o.crates)/int(o.daily)): return 0
	var shipped:=int(o.crates)-remaining
	if shipped<day*int(o.daily): return 0
	return clampi((day+1)*int(o.daily)-shipped,0,remaining)

static func has_dock(t) -> bool:
	# The exploration opening includes an operational wharf.
	return t.Freight.dock_open(t)

static func duration(tr, o:Dictionary, group:Array, hulls:Array) -> float:
	var slowest:String=tr.CLASSES[tr.tier(o.port)] if group.is_empty() else hulls[group.back()[0]]
	return tr.voyage_minutes(tr.port(o.port),true,slowest)

static func window(o:Dictionary) -> float:
	return float(o.get("window_minutes",float(o.get("window",0))*60.))

# Physical returns free the hull immediately. Customers pay at the next close.
static func close_at(at:float) -> float:
	return ceilf((at-1439.)/1440.)*1440.+1439.

static func due(tr,o:Dictionary) -> float:
	if not o.has("signed") and window(o)>0.:
		return close_at(float(o.get("award_time",tr.now()))+window(o))
	return float(o.due)

## With staging=true partial batches reserve space, but are never sent to sea.
## For a projection the caller supplies its own remaining balances, fruit and
## berth return times. No live objects are edited by the scheduling pass.
static func manifests(tr, queue:Array, stock:Array, leave:float, rows:Dictionary, hulls:Array, busy:Dictionary, capacity_only:bool, staging:=false) -> Array:
	if not has_dock(tr.town) or int(tr.town.civic.get("fleet_due",0))>0: return []
	var occupied:=busy.duplicate()
	var loads:=[]
	var reserved:={}
	var planned:=0
	var free_slots:=mini(4,2*hulls.size())
	if not capacity_only:
		stock.sort_custom(func(a,b):
			if a.born==b.born: return a.get("id",0)<b.get("id",0)
			return a.born<b.born)
	for o in queue:
		var row:Dictionary=rows[o.id]
		if row.left<=0 or leave<float(o.get("award_time",0)): continue
		if o.has("sail_day"):
			if leave>=o.sail_day*1440.-1.: continue
			if not staging and leave<(o.sail_day-1)*1440.: continue
		planned+=1
		if planned>free_slots: break
		if tr.embargo(o,leave): continue
		var amount:=load_size(o,row.left,leave)
		if amount==0: continue
		var group:=convoy(tr,o,amount,leave,hulls,occupied)
		if group.is_empty(): continue
		var back:=leave+duration(tr,o,group,hulls)
		var receipt:=close_at(back+(1440. if o.has("inland") else 0.))
		if receipt>due(tr,o): continue
		if o.has("sail_day"):
			receipt=due(tr,o)
			back=tr.Exchange.return_time(o,back)
		var chosen:=[]
		if not capacity_only:
			var source:String=o.get("source","port")
			for x in stock:
				if x.get("ready",0)>leave or tr.origin(x)!=source: continue
				if reserved.has(x.get("id",-1)): continue
				if not tr.matches(x,o) or not tr.exportable(x,leave): continue
				chosen.append(x)
				if chosen.size()==amount: break
			if chosen.is_empty(): continue
			if chosen.size()<amount and not staging:
				# Earlier plans retain their fruit even if a later, smaller order
				# could ship today. Priority may be changed explicitly.
				for x in chosen:
					if x.has("id"): reserved[x.id]=true
				row.covered=chosen.size()
				continue
			# Stock and chosen are in the same FIFO order. Remove by identity,
			# including synthetic forecast lots with identical fields.
			var index:=0
			var write:=0
			for x in stock:
				if index<chosen.size() and is_same(x,chosen[index]):
					index+=1
				else:
					stock[write]=x
					write+=1
			stock.resize(write)
			amount=chosen.size()
		var cursor:=0
		for allocation in group:
			var i:int=allocation[0]
			var count:=mini(allocation[1],amount-cursor)
			if count<=0: break
			var kind:String=hulls[i]
			occupied[i]=back
			var take:=[] if capacity_only else chosen.slice(cursor,cursor+count)
			loads.append({"order":o,"hull":i,"boat":kind,"take":take,"count":count,"arrive":back,
				"receipt":receipt,"schedule":[{"at":receipt,"end":count}],"fast":false,"fuel":0,
				"overhead":int(tr.data().fleet[kind].upkeep)*ceili((back-leave)/1440.)})
			cursor+=count
		row.left-=cursor
		if row.left==0: planned-=1
	return loads

static func priority(tr) -> Array:
	var queue:Array=tr.planned()
	var first:Dictionary=tr.contract(tr.loading)
	if first in queue:
		queue.erase(first)
		queue.push_front(first)
	return queue

static func balances(tr, queue:Array) -> Dictionary:
	var rows:={}
	for o in queue: rows[o.id]={"left":tr.still_needed(o)}
	return rows

static func stage(tr, extra:Array) -> Array:
	var queue:=priority(tr)
	if queue.is_empty(): return []
	var rows:=balances(tr,queue)
	var staged:Array=tr.town.crates_at("ship")
	var free:int=tr.town.storage_free()
	var cargo:=staged.duplicate()
	var ids:={}
	for x in extra:
		if x.get("at","")=="ship": continue
		if not x.has("at") or not tr.town.in_storage(x):
			if free<=0: continue
			free-=1
		cargo.append(x)
		ids[x.id]=true
	var selected:=[]
	for batch in manifests(tr,queue,cargo,tr.now(),rows,tr.fleet(),{},false,true):
		for x in batch.take:
			if ids.has(x.id): selected.append(x)
	return selected

static func dispatch(tr) -> void:
	var t=tr.town
	var stock:Array=t.crates_at("ship")
	if stock.is_empty(): return
	var queue:=priority(tr)
	var rows:=balances(tr,queue)
	var leave:float=tr.now()
	var loads:=manifests(tr,queue,stock,leave,rows,tr.fleet(),{},false)
	for batch in loads:
		var o:Dictionary=batch.order
		o.departure=leave
		o.return_at=batch.receipt
		o.shipped=int(o.get("shipped",0))+int(batch.count)
		if not o.has("hulls"): o.hulls=[]
		o.hulls.append(tr.hull_id(batch.hull))
		if t.civic.get("dispatch",{}).get("day",0)!=t.day:
			t.civic.dispatch={"day":t.day,"ready":0,"out":0}
		t.civic.dispatch.out+=batch.count
		t.civic.dispatch.ready+=batch.count
		tr._depart(batch,leave)
	if not loads.is_empty():
		var pending:=priority(tr)
		tr.loading=0 if pending.is_empty() else int(pending.front().id)
		tr.changed.emit()
	# Release stranded reservations when a contract, berth or deadline changes.
	if stock.is_empty(): return
	queue=priority(tr)
	manifests(tr,queue,stock,leave,balances(tr,queue),tr.fleet(),{},false,true)
	for x in stock:
		if tr.rotten(x): tr.waste(x)
		else: t._move(x,"store",t.VL.STOREHOUSE)
