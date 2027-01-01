extends RefCounted
## Record changes once per dawn, even if the player never opens the paper.
## Today's urgent actions are live, so a signed order stops asking for review.
const P=preload("res://scripts/overhead/production.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const Finance=preload("res://scripts/estate/finance.gd")
const Exchange=preload("res://scripts/estate/exchange.gd")
const US=preload("res://scripts/town/us_network.gd")

static func _rivals(game,last:Dictionary)->Dictionary:
	var t=game.t
	var now={"villages":[],"heroes":[],"fleets":{},"scores":{},"lines":{}}
	var moves=[]
	var race=game.league.race
	for i in 4:
		race.record(i)
		now.scores[str(i)]=race.count(i)
	for i in range(1,4):
		var before=last.get("scores",{})
		var key=str(i)
		if not before.has(key): continue
		if before[key]<=before["0"] and now.scores[key]>now.scores["0"]:
			moves.append("%s pulls ahead, %d to %d."%[game.league.firm(i),now.scores[key],now.scores["0"]])
		elif before[key]>=before["0"] and now.scores[key]<now.scores["0"]:
			moves.append("You pass %s, %d to %d."%[game.league.firm(i),now.scores["0"],now.scores[key]])
	for category in ["villages","heroes"]:
		var records=game.league.s.get(category,[])
		var before=last.get(category,[])
		for i in records.size():
			var entry=records[i]
			var firm=int(entry.owner)
			now[category].append(firm)
			if i>=before.size() or firm<=0 or firm>=US.FIRMS.size() or before[i]==firm: continue
			var name=US.FIRMS[firm]
			if category=="villages":
				# News of the deal never discovers or reveals a village for the player.
				var partner=entry.name if entry.seen[0] else "an uncharted village"
				moves.append("%s signed a pact with %s."%[name,partner])
			else:
				moves.append("%s hired %s, %s."%[name,entry.name,entry.role])
	for i in range(1,mini(US.FIRMS.size(),t.firms.size())):
		var fleet=t.firms[i].get("fleet",[])
		if not fleet: continue
		var key=str(i)
		now.fleets[key]=fleet.size()
		if fleet.size()>last.get("fleets",{}).get(key,fleet.size()):
			moves.append("%s now sails %d ships."%[US.FIRMS[i],fleet.size()])
	for city in t.civic.get("us_links",{}):
		var firm=int(t.civic.us_links[city].owner)
		now.lines[city]=firm
		if last and firm>0 and not last.get("lines",{}).has(city):
			moves.append("%s financed the line to %s."%[US.FIRMS[firm],US.city_name(city)])
	return {"snapshot":now,"moves":moves}

static func daily(game,day:int):
	var t=game.t
	if not t.civic.has("estate"): return
	var s=t.civic.estate
	var previous=s.get("paper",{})
	if previous.get("day",0)>=day: return
	var paper=_rivals(game,previous.get("snapshot",{}))
	paper.day=day
	if day>1:
		var books=t.summary(day-1)
		paper.sales=books.sales
		paper.wages=books.wages
		paper.spending=books.running+books.invested
		paper.net=books.net
		paper.misc=books.finds+books.finance
		# A city reports only after receiving fruit. Never count promises as sales.
		for city in t.civic.get("exchange",{}).get("days",{}).get(str(day-1),{}):
			var sellers=Exchange.get_sales(t,city,day-1)
			if not sellers.has("0") or sellers["0"].sold<=0: continue
			var rivals=[]
			for i in range(1,US.FIRMS.size()):
				if sellers.get(str(i),{}).get("sold",0)>0: rivals.append(US.FIRMS[i])
			if rivals: paper.moves.append("%s also sold in %s."%[", ".join(rivals),US.city_name(city)])
		var rounds=t.civic.get("bid_history",[])
		if rounds and rounds.front().day==day-1:
			for result in rounds.front().results:
				if result.mine>0 and result.winner>0:
					paper.moves.append("%s outbid you for %d crates to %s."%[US.FIRMS[result.winner],result.crates,result.city])
	s.paper=paper

static func _emergency(t)->Dictionary:
	for o in t.trade.offers:
		if o.get("emergency",false): return o
	return {}

static func _late(t)->int:
	return int(t.owed)+int(t.civic.get("fleet_due",0))+Finance.overdue(t)

static func headlines(panel)->Array:
	var t=panel.office.town
	var s=t.civic.estate
	var paper=s.get("paper",{})
	var lead="Gazette   •   Day %d"%t.day
	var dispatches=Exchange.Events.dispatches(t,t.day)
	var moves=paper.get("moves",[])
	if moves: lead+="   •   Rival news (%d)"%moves.size()
	elif dispatches: lead+="   •   Port reports (%d)"%dispatches.size()
	var buttons=[P.action(lead,panel.open.bind("Newspaper"),false,false,"\n".join(moves+dispatches))]
	var rush=_emergency(t)
	if rush: buttons.append(P.action("Emergency   •   %d crates at %s"%[rush.crates,Exchange.caption(rush)],panel.open.bind("Shipping")))
	var late=_late(t)
	if late:
		buttons.append(P.action("$%d overdue"%late,panel.open.bind("Banking")))
	elif t.trade.open_contracts().any(func(o):return o.has("original_day") and o.pay_day>t.day):
		buttons.append(P.action("Payment delayed",panel.open.bind("Shipping")))
	return [{"buttons":buttons}]

static func _freight(t,items):
	var rush=_emergency(t)
	if rush:
		var needed=maxi(0,int(rush.crates)-Exchange.spare(t,rush))
		var stock="Reserve %d more spare crates."%needed if needed else "Spare fruit available."
		var pay="Paid Day %d"%rush.pay_day
		if rush.pay_day>rush.sail_day: pay+=" after closure"
		items.append({"say":"Emergency order   •   %s wants %d crates tomorrow at %s each. %s. %s"%[rush.city,rush.crates,Exchange.caption(rush),pay,stock],"color":Paper.LABEL_RED if needed else Color("175446")})
	for order in t.trade.contracts:
		if not order.has("pay_day"): continue
		if order.state=="done" and order.pay_day==t.day-1:
			var rate="$%.2f per crate"%(order.price_cents*.01)
			var result="%d sellers"%order.sellers if order.get("sellers",0)>1 else "Sole seller"
			if not Exchange.ranged(order): result="Fixed rate"
			items.append({"line":"%s paid $%d   •   %d crates"%[order.city,order.paid,order.crates],"value":rate+"   •   "+result})
		elif order.state=="failed" and order.sail_day==t.day-1 and order.get("why","")=="missed sailing":
			items.append({"line":"Missed sailing   •   "+order.city,"value":"$%d penalty"%order.get("penalty",0),"color":Paper.LABEL_RED})
		elif order.state=="open":
			var status="Shipped" if order.has("departure") else "Sails Day %d"%order.sail_day
			var pay="Due today" if order.pay_day==t.day else "Due Day %d"%order.pay_day
			if order.has("original_day"): pay+="   •   Delayed from Day %d"%order.original_day
			items.append({"line":"%s   •   %d crates   •   %s"%[order.city,order.crates,status],"value":pay,"color":Paper.LABEL_RED if order.has("original_day") else Paper.INK})

static func rows(panel)->Array:
	var game=panel.office.main.estate
	var t=panel.office.town
	var s=t.civic.estate
	var paper=s.get("paper",{})
	var items=[]
	if t.day>1 and paper.get("day",0)==t.day and paper.has("net"):
		items.append({"band":"DAY %d CLOSED   /   Cash change %s"%[t.day-1,Paper.dollars(paper.net)]})
		items.append({"line":"Sales $%d   •   Other cash %s"%[paper.sales,Paper.dollars(paper.misc)],"value":"Spent $%d   •   Wages $%d included"%[paper.spending,paper.wages]})
	if s.get("history",[]):
		var last=s.history.front()
		items.append({"say":last[0]+"   /   "+last[1],"size":13})
	if s.get("report_day",0)==t.day: items.append({"say":s.news})
	if paper.get("moves",[]):
		items.append({"band":"Rival news"})
		items.append({"say":"•   "+"\n•   ".join(paper.moves),"size":13})
	items.append({"band":"TODAY   /   $%d cash   •   %d of %d warehouse spaces used"%[t.money,t.storage_used(),t.storage_limit()]})
	var late=_late(t)
	var finance=Finance.projected(t,t.day)
	if late: items.append({"say":"Overdue   •   $%d wages   •   $%d fleet   •   $%d credit"%[t.owed,t.civic.get("fleet_due",0),Finance.overdue(t)],"color":Paper.LABEL_RED})
	items.append({"line":"Payroll due $%d"%t.bill(),"value":"Net credit payments "+Paper.dollars(finance)})
	_freight(t,items)
	items.append({"say":game.forecast()})
	return items
