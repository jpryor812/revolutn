extends RefCounted
## Journal rows share the commerce panel's navigation, focus, and paper style.
## Drafts belong to the open journal. Only submitted prices reach the save.
const Supply=preload("res://scripts/overhead/supply_book.gd")
const Exchange=preload("res://scripts/estate/exchange.gd")
const House=preload("res://scripts/town/auction_house.gd")
const Preview=preload("res://scripts/overhead/investment_preview.gd")
const GOLD=Color("855113")
const BLUE=Color("145780")
const GREEN=Color("175446")
const RED=Color("9c3022")

static func price(cents) -> String:
	return "$%.2f"%(cents/100.)

# Standalone bids store the discounted midpoint for compatibility. A player
# quotes a single reduction that applies to both ends of the buyer’s band.
static func _quote(o,cents) -> String:
	if not Exchange.ranged(o): return price(cents)
	var discount=int(o.max_cents)-int(cents)
	return "%s   •   %s off"%[Exchange.caption(o,discount),price(discount)]

static func _tab(panel,label:String,key:String,value,selected:=false,locked:=false) -> Dictionary:
	return {"text":label,"do":panel.set_meta.bind(key,value),"on":selected,"off":locked}

static func statistics(history:Array, index:int) -> Array:
	var wins=[0,0,0,0]
	var discounts=[0.,0.,0.,0.]
	for batch in history.slice(index,index+8):
		for line in batch.results:
			var i=int(line.winner)
			if i<0: continue
			wins[i]+=1
			discounts[i]+=100.*(line.max_cents-line.winning)/line.max_cents
	var table=[]
	for i in 4:
		table.append([House.FIRMS[i],str(wins[i]),"%.1f%%"%(discounts[i]/wins[i]) if wins[i] else "—"])
	return table

# Closed bids retain the original range for comparison. Historical results
# must not show a fresh forecast for terms that nobody accepted.
static func _result_news(t,result) -> String:
	if not t or not Exchange.ranged(result): return ""
	var text="Sailing • Day %d   /   Payment • Day %d"%[result.sail_day,result.pay_day]
	if result.winner>=0: text+="\nAwarded   •   "+_quote(result,result.winning)
	else: text="No shipment awarded."
	var stories=Exchange.Events.news(t,result.port)
	return text+("\n"+stories if stories else "")

static func losses(history:Array,t=null) -> Array:
	var rows=[]
	if history.is_empty(): return rows
	var batch=history.front()
	for result in batch.results:
		if not result.mine or result.winner==0: continue
		if not rows: rows.append({"band":"Unsuccessful bids   /   Day %d"%batch.day,"alert":true})
		var verdict=result.reason if result.reason else "No award"
		if result.winner>0: verdict="%s won at %s"%[House.FIRMS[int(result.winner)],_quote(result,result.winning)]
		rows.append({"line":"#%d   %s   •   %d crates"%[result.id,result.city,result.crates],"value":verdict,"color":RED,"news":_result_news(t,result)})
		rows.append({"say":"Your bid %s   •   %s   •   Closed"%[_quote(result,result.mine),result.strain],"size":12})
	return rows

static func _history(panel, rows:Array, history:Array) -> void:
	if history.is_empty():
		rows.append({"say":"No bids have closed yet. Results appear after the daily close."})
		return
	var index=clampi(panel.get_meta("bid_round",0),0,history.size()-1)
	var batch=history[index]
	rows.append({"band":"Day %d   /   %d won by your company"%[batch.day,batch.wins]})
	rows.append({"buttons":[_tab(panel,"‹ Older","bid_round",index+1,false,index==history.size()-1),
		_tab(panel,"Latest","bid_round",0,index==0),_tab(panel,"Newer ›","bid_round",index-1,false,index==0)]})
	var note="Average discounts use the buyer’s original midpoint for ranged orders." if panel.office.town.civic.has("estate") else "Each discount uses that buyer’s maximum."
	rows.append({"say":"Last %d rounds through Day %d. "%[mini(8,history.size()-index),batch.day]+note,"size":13})
	rows.append({"headers":["Company","Wins","Average discount"],"rows":statistics(history,index)})
	for result in batch.results:
		var tag="Expired" if not result.reason else result.reason
		if result.winner>=0: tag="Won by %s   •   %s"%[House.FIRMS[int(result.winner)],_quote(result,result.winning)]
		rows.append({"line":"#%d  %s   •   %d crates"%[result.id,result.city,result.crates],"value":tag,
			"news":_result_news(panel.office.town,result),"color":GREEN if result.winner==0 else GOLD})
		rows.append({"say":"Passed by %s   •   %s   •   Offered %s   •   %s"%[House.FIRMS[int(result.passed_by)],
			result.strain,Exchange.caption(result) if Exchange.ranged(result) else price(result.max_cents),"Your bid "+_quote(result,result.mine) if result.mine else "No bid"],"size":13})

static func _submit(panel,id:int,cents:int) -> void:
	var t=panel.office.town
	var ok=House.bid(t,id,cents)
	var message="Bid withdrawn."
	if cents:
		for o in t.civic.get("auctions",[]):
			if int(o.id)==id: message="Sealed   •   "+_quote(o,cents)
	panel.set_meta("bid_notice_day",t.day)
	panel.set_meta("bid_notice","Order #%d   •   "%id+(message if ok else "This price is no longer available."))
	panel.set_meta("bid_draft",{})

# Trial awards all see the same holds, stores and demand book. Award time
# prevents an order from using a hull before the auction actually closes.
static func outlook(t, orders:Array) -> Dictionary:
	var sim=Preview.snapshot(t)
	var rejected=[]
	var pending_ids=[]
	for o in orders:
		var job=o.duplicate(true)
		if sim.trade.award(job): pending_ids.append(job.id)
		else: rejected.append(job.id)
	# Demand checks use the disposable town. Route allocations use the
	# live town's state-keyed forecast cache so revisiting a quote is cheap.
	var accepted=orders.filter(func(o):return o.id in pending_ids)
	# With a single order the bid amount cannot influence its own departure.
	# Reuse that voyage while editing the price, and calculate the payout
	# below from the actual quote. Multi-order forecasts still use real prices.
	if accepted.size()==1 and t.trade.open_contracts().is_empty() and accepted[0].has("max_cents"):
		var order=accepted[0]
		if Exchange.ranged(order):
			# Reverse the discount before computing the shared schedule.
			# Otherwise every price edit produces another cache entry.
			var baseline=order.duplicate()
			var discount=order.max_cents-order.price_cents
			baseline.low_cents+=discount
			baseline.high_cents+=discount
			order=baseline
		accepted[0]=House.contract(order,int(order.max_cents))
	var plan=t.trade.project(0,accepted).plan
	var missed=0
	var other=0
	for key in plan:
		if key in pending_ids: missed+=int(plan[key].left)
		else: other+=int(plan[key].left)
	return {"missed":missed,"other":other,"rejected":rejected,"queue":sim.trade.waiting().size(),"plan":plan}

static func _warning(rows:Array, result:Dictionary, count:int) -> void:
	var line="If all %d bids win"%count if count>1 else "If this bid wins"
	var issues=[]
	if result.missed: issues.append("%d crates short on bids"%result.missed)
	if result.other: issues.append("%d crates short on signed orders"%result.other)
	if result.rejected: issues.append("%d buyers lack remaining demand"%result.rejected.size())
	if result.queue: issues.append("%d queued at today’s planning limit"%result.queue)
	rows.append({"say":line+"   •   "+(", ".join(issues) if issues else "All shipments covered at projected rates."),
		"color":RED if issues else BLUE})

static func _editor(panel,rows:Array,o:Dictionary,draft:Dictionary,result:Dictionary,count:int) -> void:
	var t=panel.office.town
	var id=int(o.id)
	var cents=int(draft.cents)
	var ranged=Exchange.ranged(o)
	var discount=int(o.max_cents)-cents
	var unit=Exchange.expected(t,o,discount) if ranged else cents
	var value=roundi(unit*o.crates/100.)
	var shares=mini(100,t.civic.get("dividend_pct",t.trade.partner_percent()*t.trade.sharing())+int(t.civic.get("shares",0)))
	var net=value-roundi(value*shares*.01)
	net-=House.US.toll(t,o.get("inland",""))*int(o.crates)
	var label="Discount / crate   •   "+price(discount) if ranged else "Your quote   •   "+price(cents)
	if ranged:
		var gross_range=[]
		var net_range=[]
		for limit in [o.low_cents,o.high_cents]:
			var total=roundi((limit-discount)*o.crates*.01)
			gross_range.append("$%d"%total)
			net_range.append("$%d"%(total-roundi(total*shares*.01)-House.US.toll(t,o.get("inland",""))*int(o.crates)))
		rows.append({"line":label,"value":"–".join(gross_range)+" gross   •   "+"–".join(net_range)+" after shares & tolls","color":BLUE})
	else:
		rows.append({"line":label,"value":("Est. " if ranged else "")+"$%d gross   •   $%d after shares & tolls"%[value,net],"color":BLUE})
	var edits=[]
	var floor_cents=Exchange.minimum_bid(o)
	for delta in [-100,-5,5,100]:
		var next=clampi(cents-delta if ranged else cents+delta,floor_cents,int(o.max_cents))
		edits.append(_tab(panel,("−" if delta<0 else "+")+price(absi(delta)),"bid_draft",{"id":id,"cents":next},false,cents==next))
	edits.append(_tab(panel,"No discount" if ranged else "Max","bid_draft",{"id":id,"cents":o.max_cents},false,cents==o.max_cents))
	rows.append({"buttons":edits})
	_warning(rows,result,count)
	var fit=result.plan.get(id,{})
	if id in result.rejected:
		rows.append({"say":"Shared demand is already committed. Check the market before bidding.","color":RED})
	elif fit.get("left",0):
		var text=fit.reason
		if t.trade.convoy(o,int(o.crates)).is_empty(): text="Need a convoy with %d spaces   •   %s"%[o.crates,t.trade.requirement(o)]
		rows.append({"say":text+"   •   Check Fleet and Production.","color":RED})
	elif fit.get("eta",0)>0 and not ranged:
		rows.append({"say":"Expected sailing %s   •   Payment %s"%[t.trade.sailing_date(fit.first),t.trade.sailing_date(fit.eta)],"color":GREEN})
	rows.append({"say":"If the full load is missed, the penalty is $%d. A winning bid cannot be cancelled."%ceili(cents*o.crates/1000.),"size":13,"color":GOLD})
	rows.append({"buttons":[{"text":("Update bid   " if o.bid_cents else "Submit bid   ")+(price(discount)+" off" if ranged else price(cents)),"on":true,
		"do":_submit.bind(panel,id,cents)},_tab(panel,"Close quote","bid_draft",{})]})

static func rows(panel) -> Array:
	var t=panel.office.town
	if not t.civic.get("charter",false): return [{"band":"Legacy market"},{"say":"Find this campaign’s bids in Shipping."}]
	var history=t.civic.get("bid_history",[])
	var show_history=panel.get_meta("bid_history_open",false)
	var output=[{"buttons":[_tab(panel,"Competitive orders","bid_history_open",false,not show_history),
		_tab(panel,"Bid history","bid_history_open",true,show_history)]}]
	if show_history:
		_history(panel,output,history)
		return output
	var pending=House.pending(t)
	output.append({"band":"Competitive bids   /   %d submitted   •   Close %s"%[pending.size(),t.trade.sailing_date(t.day*1440.-1.)]})
	if t.civic.has("estate"):
		output.append({"say":"The largest discount wins. Each $0.05 lowers both ends of the range. The city sets your final rate on payment day. Edit or withdraw before close. Ties are drawn at random. Awards are binding."})
	else:
		output.append({"say":"Lowest price wins. Ties are drawn at close. Edit or withdraw in $0.05 steps before the daily close. All wins bind, even beyond your planning limit. Missing cargo costs 10% of its agreed value."})
	if history: output.append({"say":"Last close   •   %d wins. Open Bid history to compare prices."%history.front().wins,"color":GREEN})
	output.append_array(losses(history,t))
	if panel.get_meta("bid_notice_day",-1)==t.day: output.append({"say":panel.get_meta("bid_notice"),"color":BLUE})
	if not t.civic.get("shipping",false):
		output.append({"say":"Restore the grove to open the dock and start bidding."})
		return output
	var lots=t.civic.get("auctions",[])
	if not lots:
		output.append({"say":"No competitive offers today. Check Shipping for your private buyers."})
		return output
	var draft=panel.get_meta("bid_draft",{})
	if draft and not lots.any(func(o):return o.id==draft.id): draft={}
	var submitted=outlook(t,pending) if pending else {}
	if pending and not draft: _warning(output,submitted,pending.size())
	var sequence=lots.map(func(lot):return int(lot.id))
	var expanded=panel.get_meta("bid_show_all",false)
	for o in lots.slice(0,lots.size() if expanded else 8):
		var id=int(o.id)
		var ranged=Exchange.ranged(o)
		var terms=Exchange.caption(o) if ranged else "Max "+price(o.max_cents)
		output.append({"band":"#%d   /   %s   •   %d × %s   •   %s"%[id,o.city,o.crates,o.strain,terms]})
		output.append({"line":"%s   •   Passed by %s"%[o.buyer,House.FIRMS[int(o.passed_by)]],
			"value":"Your bid "+_quote(o,o.bid_cents) if o.bid_cents else ("Ineligible" if not o.passed_by else "No bid"),"color":BLUE if o.bid_cents else GOLD})
		var dates=Supply.terms(o) if ranged else "Sail by %s   •   Paid by %s"%[t.trade.sailing_date(t.trade.last_sailing(o)),t.trade.sailing_date(o.due)]
		if o.get("premium_pct",0)>0: dates+="   •   +%d%% risk premium included"%o.premium_pct
		output.append({"say":t.trade.requirement(o)+"   •   "+dates,"size":13})
		var editing=draft.get("id",0)==id
		var cents=int(draft.cents if editing else (o.bid_cents if o.bid_cents else o.max_cents))
		var job=House.contract(o,cents)
		if not o.passed_by:
			output.append(Supply.calendar(t,job,{"reason":"","eta":0},"Passed to rivals   •   No shipment or payout for you"))
			continue
		var orders=pending.filter(func(other):return other.id!=id)
		orders.append(job)
		orders.sort_custom(func(a,b):return sequence.find(a.id)<sequence.find(b.id))
		var result=submitted if o.bid_cents and not editing else outlook(t,orders)
		var fit=result.plan.get(id,{"reason":"Demand already filled","eta":0})
		output.append(Supply.calendar(t,job,fit,"If awarded   •   "+_quote(o,cents) if ranged else "If awarded at %s per crate"%price(cents)))
		if editing: _editor(panel,output,o,draft,result,orders.size())
		else:
			var quote={"id":id,"cents":o.bid_cents if o.bid_cents else o.max_cents}
			var actions=[_tab(panel,"Edit bid" if o.bid_cents else "Review & bid","bid_draft",quote)]
			if o.bid_cents: actions.append({"text":"Withdraw","do":_submit.bind(panel,id,0)})
			output.append({"buttons":actions})
	if lots.size()>8: output.append(_tab(panel,"Show first 8" if expanded else "Show all %d orders"%lots.size(),"bid_show_all",not expanded))
	return output
