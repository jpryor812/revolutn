extends RefCounted
## Physical inventory and export eligibility have different balances. Use the
## signed-order planner's actual loads, even when a variety or a hold is short.
static func forecast(t, report, plan, grown):
	var tr=t.trade
	var c=t.civic
	var cap=t.storage_limit()
	var current=0
	for x in t.crates:
		if x.at in t.HOME_STOCK: current+=1
	var opening=int(c.get("crate_opening",0))
	var transit=int(c.get("crate_transit",0))
	var picked=int(c.get("harvest_today",0))
	var received=int(c.get("crate_received",0))
	var used=maxi(tr.spot_today,int(c.get("crate_used",0)))
	var waste=int(c.get("crate_waste",0))
	# Purchases, finds, raids, and old saves without a midnight snapshot.
	var adjustment=current-opening-transit-picked-received+used+waste
	var result=[]
	var orders=tr.open_contracts()
	var planting=maxi(0,t.capacity()-t.plants().size()-t.suckers) if t.replanting() else 0
	var galley=tr.loading==0 and not tr.contracts.is_empty() and not orders.any(func(o):return o.has("daily")) and c.get("sell_extra",true)
	var carried=t.crates_at("hands").filter(func(x):return x.by=="you").size()
	var shops_first=c.get("routing","shops")!="export" or orders.is_empty()
	for k in 2:
		var r=report[k]
		var arrivals=r[6]
		var shipped=int(r[1])
		var start=current if k==0 else opening+transit
		var future=maxi(0,grown[k]-picked)
		var partners=int(arrivals.partners)
		var spoil=int(r[5])
		var demand=maxi(0,int(c.get("ration",0))-(int(c.get("meals",0)) if k==0 else 0))
		if shops_first and (k>0 or t.minute<t.Shops.CLOSE): demand+=t.Shops.wanted(t,k==0)
		var sold=tr.spot_today if k==0 else 0
		var projected_sale=mini(int(r[0]),maxi(0,int(tr.data().spot.per_day)-sold)) if galley else 0
		var home_stop=clampi(int(arrivals.blocked_home),0,future)
		var partner_stop=clampi(int(arrivals.blocked_partners),0,partners)
		# The export planner skips intake on hold or without a crew. Stock can
		# still grow in these modes, up to the warehouse's physical limit.
		var overflow=maxi(0,start-carried+future+partners-cap-shipped-spoil-demand-planting-projected_sale-home_stop-partner_stop)
		var uncollected=mini(future-home_stop,overflow)
		home_stop+=uncollected
		partner_stop+=mini(partners-partner_stop,overflow-uncollected)
		var home=maxi(0,future-home_stop)
		var incoming=maxi(0,partners-partner_stop)
		var gross=start+home+incoming
		# Protect the manifest and fruit already counted as spoiling. Only
		# consume uncommitted stock, never the same crate twice.
		spoil=clampi(spoil,0,maxi(0,gross-shipped))
		var free=maxi(0,gross-shipped-spoil-carried)
		var local=mini(demand,free)
		var planted=mini(planting,free-local)
		planting-=planted
		projected_sale=mini(projected_sale,free-local-planted)
		var available=gross-local-planted-projected_sale-spoil
		var closing=clampi(available-shipped-carried,0,cap)
		var outside=available-shipped-closing
		var sail=tr.next_sailing()+k*1440.
		var loads=[]
		for o in orders:
			var line=plan[o.id]
			var n=int(line.ships.get(sail,0))
			var gap=int(line.left) if tr.last_sailing(o)==sail else 0
			if o.has("daily"):
				var turn=floori(sail/1440.)+1-int(o.first_day)
				if turn>=0 and turn<5:
					var sent=int(o.crates)-tr.still_needed(o)
					if k: sent+=int(line.ships.get(tr.next_sailing(),0))
					gap=maxi(0,mini(o.crates,(turn+1)*o.daily)-sent-n)
			if n or gap: loads.append({"id":o.id,"city":o.city,"fruit":o.get("strain",""),"load":n,"gap":gap})
		result.append({"opening":opening,"transit":transit,"picked":picked+home,"already":picked,
			"partners":received+incoming,"adjust":adjustment,"used":used+local+planted-sold,"galley":sold+projected_sale,"waste":waste+spoil,
			"available":available,"dock":mini(available,int(r[0])-projected_sale),"shipped":shipped,
			"closing":closing,"outside":outside,"loads":loads,"cap":cap,
			"blocked":home_stop,"waiting":partner_stop,"aged":int(r[4])})
		opening=closing
		transit=outside
		picked=0
		received=0
		adjustment=0
		used=0
		waste=0
	return result
