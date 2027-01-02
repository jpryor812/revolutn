extends SceneTree
var g
var errors=0

func check(ok,label):
	if not ok:
		errors+=1
		print("FAIL ",label)

func advance(until):
	while g.now<until:
		var dt=minf(2.,until-g.now)
		g.now+=dt
		g.minute+=dt
		g.ai.tick(dt)
		g.economy.tick(dt)
		g.outreach.tick(dt)
		g.market.tick(dt)
		if g.minute>=1440.:
			for f in g.firms:
				g.market.midnight(f)
				g.economy.midnight(f)
				g.outreach.midnight(f)
			g.day+=1
			g.minute=0.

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
	advance(720.)
	for f in rivals:
		check(f.buildings.filter(func(b):return b.key=="dirt" and b.planted).size()>=18,f.name+" planted")
		check(g.economy.haul_problem(f)=="" and g.economy.needs(f)=="",f.name+" staffed route and housing")
		check(f.cash==2500-f.stats.spent and f.stats.earned==0,f.name+" no early income")
	var r=rivals.front()
	# Imperial can now have two stores. Test the main road rather than
	# assuming the shortest route (possibly a single square) has two tiles.
	var primary=g.land.path(r,g.land.get_at(r,Vector2i(5,9)))
	check(primary.size()==4,"Main store is connected to the pier")
	var road=g.land.get_at(r,primary[0])
	var scuff=g.land.get_at(r,primary[1])
	scuff.hp-=1.
	road.hp=0.
	var balance=r.cash
	var repair=g.land.repair_cost(r,road)
	advance(728.)
	check(road.hp==road.max_hp and r.cash==balance-repair and scuff.hp<scuff.max_hp,"Pay for a cut road before minor damage")
	r.hostile_until=g.now+10.
	g.ai._crew(r)
	check(g.worker(r,"guard") and g.worker(r,"farmer"),"Daytime attack gets a guard without losing the cart")
	advance(1438.)
	for f in rivals:
		check(f.stats.shipped==36 and not f.stats.sales,f.name+" both opening orders sailed")
		check(f.plots.size()>16 and g.worker(f,"guard"),f.name+" buys land and posts a night watch")
	check(not g.firms[0].buildings and g.firms[0].cash==2500,"Player retains control")
	advance(1440.*12)
	for f in rivals:
		print(f.name," ",f.cash," ships ",f.ships.size()," plots ",f.plots.size()," sales ",f.stats.sales," grown ",f.stats.grown," workers ",f.workers.size())
		check(f.stats.paid_orders>2 and f.cash==2500+f.stats.earned-f.stats.spent,f.name+" real receipts and costs")
		check(f.level>1 and f.workers.size()>=3 and not f.back_pay,f.name+" sustainable hiring and progression")
		check(g.economy.capacity(f)>=240 and g.count(f,"dirt")>g.ai.ORCHARDS[f.id],f.name+" expands orchard and storage")
	# Isolate geometry from slow long-haul revenues. With every purchase
	# funded, both mirrored layouts must fit all depots and reach the pier.
	for f in rivals:
		f.cash=300000
		var first=g.ai._cell(f,-4,4)
		var tree=g.land.get_at(f,first)
		check(tree and g.land.remove(f,tree) and g.land.build(f,"park",first),"First orchard cell already in use")
		for step in 160: g.ai._manage(f)
		check(f.ships.size()==9 and f.plots.size()==24 and g.count(f,"depot")==2,f.name+" full expansion fits")
		check(g.count(f,"dirt")==g.ai.ORCHARDS[f.id]+95,f.name+" uses every remaining orchard slot")
		for b in f.buildings:
			if b.key in g.land.STORE_TYPES: check(g.land.connected(f,b),f.name+" connected "+b.key)
	var relief=r.workers[2]
	var trade=relief.job
	for w in r.workers:
		if w!=relief: w.down=g.now+45.
	g.ai._crew(r)
	check(relief.job=="farmer","Specialist covers for a downed crew")
	r.workers[1].down=g.now
	g.ai._crew(r)
	check(relief.job==trade and g.worker(r,"farmer"),"Recovered farmer releases the substitute")
	r.workers.clear()
	r.cash=100
	var hire=g.economy.hire_cost(r)
	g.ai._manage(r)
	check(g.worker(r,"farmer") and r.cash==100-hire,"Rehire a farmer from reserves after losing the crew")
	g.panorama.free()
	g.free()
	print("AI FAILURES ",errors)
	quit(errors)
