extends "res://tests/test_island_ai.gd"
## Economic endurance test. Set ISLAND_RACE_DAYS=200 for a full race.
## Use the same minute clock and midnight settlements as the opening test.

func _initialize():
	seed(798)
	g=preload("res://scripts/island/game.gd").new()
	g.preview_names=Array(g.names)
	for key in ["land","economy","outreach","market","ai"]: g.set(key,g.module(key))
	for i in 5:
		var f=g.make_firm(i)
		g.firms.append(f)
		g.economy.prepare(f)
		g.outreach.prepare(f)
		g.market.prepare(f)
	var rivals=g.firms.slice(1)
	var days=maxi(35,int(OS.get_environment("ISLAND_RACE_DAYS")))
	var last_week={}
	var balances={}
	var liverpool={}
	var first_win={}
	for d in range(1,days+1):
		if d==9:
			# A cut supply line and a normal combat knockout, with no cash grant.
			var victim=rivals.front()
			var road=g.land.get_at(victim,g.economy.route(victim)[0])
			road.hp=0.
			g.worker(victim,"farmer").down=g.now+45.
			advance(g.now+90.)
			check(road.hp==road.max_hp and g.economy.haul_problem(victim)=="","Restored route after a raid")
		advance(1440.*d)
		for f in rivals:
			var label="D%d %s "%[d,f.name]
			var book=f.accounts[d]
			check(f.cash==2500+f.stats.earned-f.stats.spent and f.stats.earned==f.stats.sales,label+"cash reconciles to sales less spending")
			check(f.cash==balances.get(f.id,2500)+book[0]+book[1],label+"daily ledger balances")
			balances[f.id]=f.cash
			var paid=g.events.any(func(e):return e.company==f.id and e.day==d and e.reason=="Payroll" and e.amount<0)
			check(not f.back_pay and paid,label+"paid wages")
			check(g.economy.haul_problem(f)=="",label+"working route")
			if d==9 and f.id==1: check(f.yesterday_haul>0,label+"deliveries resumed")
			# A full pier can idle carts on days between sailings.
			if d%7==0:
				check(f.stats.paid_orders>last_week.get(f.id,0),label+"new receipts this week")
				last_week[f.id]=f.stats.paid_orders
			if d==35:
				check(f.ships.any(func(s):return s.kind=="freighter") and f.stats.auctions>0,label+"bought freighter and won bids")
			if not liverpool.has(f.id) and f.history.any(func(o):return o.city=="Liverpool" and o.state=="paid"):
				liverpool[f.id]=d
				print(label,"first Liverpool receipt")
			if f.cash>=100000 and g.value(f)>=1000000 and not first_win.has(f.id):
				first_win[f.id]=d
				print(label,"reached both victory targets")
			if d==days or d%35==0:
				print(label,"value ",g.value(f)," cash ",f.cash," ships ",f.ships.size()," orders ",f.stats.paid_orders)
	if days>=80: check(liverpool.size()==4,"All estates deliver by liner")
	if days>=200: check(not first_win.is_empty(),"A rival can win the race")
	g.panorama.free()
	g.free()
	print("RACE FAILURES ",errors)
	quit(errors)
