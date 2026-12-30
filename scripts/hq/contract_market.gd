extends RefCounted
## Index 0 is the player. Each other index belongs to a specific rival.
## Money in the auction is integer cents. No non-price modifier enters the draw.
const COUNTS=[2,3,4,4]
const SIZES=[[80,160,240,320],[160,320,480,640],[320,640,960,1600],[640,1280,2560,4000]]
const STEP=5
const Firms=preload("res://scripts/hq/rival_firms.gd")

static func companies(s):
	return ["You"]+s.rivals.map(func(f):return f.name)

static func ceiling(o):
	return roundi(o.base*100.)

static func bid(e,id,cents):
	if cents<0 or cents%STEP!=0:return false
	for o in e.get("auctions",[]):
		if o.id!=id or o.source==0 or cents>ceiling(o):continue
		o.bid_cents=cents
		return true
	return false

static func entries(e):
	return e.get("auctions",[]).filter(func(o):return o.get("bid_cents",0)>0)

static func contract(o,cents,at):
	var job=o.duplicate()
	job.price=cents/100.
	job.due=at+job.window
	job.competitive=true
	job.erase("bid_cents")
	return job

static func auction(o,source):
	# Only the original buyer's terms carry over, never the seller's perks.
	var item=o.duplicate()
	item.source=source
	item.bid_cents=0
	item.n=item.get("listed",item.n)
	item.sales_bonus=0.
	return item

static func era(week):
	return int(week>=15)+int(week>=40)+int(week>=80)

static func rival_capacity(firm,level,tier=0):
	# Only the flagship is upgraded to the newest class.
	if tier>level or firm.fleet<=0:return 0
	if tier==level and level>0:return [160,320,800,1800][level]
	return [160,320,800,1800][level]+(firm.fleet-1)*[160,160,320,800][level]

static func private_offers(sim,owner,week,level):
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([int(sim.g.s.seed),week,owner,"buyers"])
	var offers=[]
	for i in COUNTS[level]:
		var port=sim.PORTS[rng.randi_range(0,mini(6,1+2*level))]
		var size=i if rng.randf()<.7 else rng.randi_range(0,3)
		if i==0:size=0
		var amount=SIZES[level][size]
		sim.e.id+=1
		var base=5+rng.randi_range(0,2)+port[2]*3+sim.Office.PREMIUM[level]+size
		offers.append({"id":sim.e.id,"listed":amount,"n":amount,"base":base*sim.CONTRACT_RATE,
			"city":port[0],"hours":port[1],"tier":port[2],"fruit":"Gros Michel",
			"window":72+port[1]+size*12,"sent":0,"delivered":0})
	return offers

static func next_pool(sim,week):
	var pool=[]
	for o in sim.e.offers:pool.append(auction(o,0))
	var s=sim.g.s
	var level=era(week)
	for i in s.rivals.size():
		var firm=s.rivals[i]
		var board=private_offers(sim,i+1,week,level)
		board.sort_custom(func(a,b):return a.base>b.base)
		var space=room(firm,level)
		# Leave a slot open for the auction. Decline the lowest-priced
		# private buyer and any order outside the remaining capacity.
		for o in board:
			if o.n<=space and o.n<=rival_capacity(firm,level,o.tier) and o!=board.back():
				space-=o.n
				Firms.accept(firm,o,o.base,week+1)
			else:
				pool.append(auction(o,i+1))
	return pool

static func room(f,level):
	var free=mini(rival_capacity(f,level),3*mini(70*f.fleet,mini(40*f.plots,14*f.staff)) + f.fruit)
	for o in f.book:free-=o.n
	return maxi(0,free)

static func rival_bid(firm,i,o,level,rng):
	var capacity=rival_capacity(firm,level,o.tier)
	if o.n>capacity or o.n>room(firm,level):return 0
	# Imperial Fruit competes on price, El Dorado protects margins,
	# Paradise Produce discounts more when its fleet has spare room.
	var spare=clampf(1.-float(firm.plots*40)/capacity,0.,1.)
	var chance=[.86,.64,.58+.35*spare][i]
	if rng.randf()>chance:return 0
	var discount=[.15,.045,.07+.13*spare][i]+rng.randf_range(-.045,.055)
	return maxi(STEP,roundi(ceiling(o)*(1.-discount)/STEP)*STEP)

static func winner(prices,rng):
	var best=INF
	var tied=[]
	for i in prices.size():
		if prices[i]<=0:continue
		if prices[i]<best:
			best=prices[i]
			tied.clear()
		if prices[i]==best:tied.append(i)
	return -1 if not tied else tied[rng.randi_range(0,tied.size()-1)]

static func close(sim):
	var s=sim.g.s
	var e=sim.e
	if e.get("market_week",0)==s.week:return
	e.market_week=s.week
	var week=int(s.week)-1
	var level=era(week)
	var results=[]
	for o in e.get("auctions",[]):
		var rng=RandomNumberGenerator.new()
		# Neither refreshing a quote nor loading the same save can reroll bids.
		rng.seed=hash([int(s.seed),week,int(o.id),"sealed"])
		var prices=[int(o.bid_cents) if o.source!=0 else 0]
		for i in s.rivals.size():
			prices.append(0 if o.source==i+1 else rival_bid(s.rivals[i],i,o,level,rng))
		var won=winner(prices,rng)
		# Losing rival bids never leave this draw, even in the save file.
		results.append({"id":o.id,"city":o.city,"fruit":o.fruit,"n":o.n,"max_cents":ceiling(o),
			"source":o.source,"mine":prices[0],"winning":prices[won] if won>=0 else 0,"winner":won})
		if won==0:
			# All winning bids are binding, even beyond ordinary signing slots.
			e.signed.append(contract(o,prices[0],sim.g.now()))
			e.erase("missed_order")
		elif won>0:
			Firms.accept(s.rivals[won-1],o,prices[won]/100.,week+1)
	if results:
		if not s.has("bid_history"):s.bid_history=[]
		s.bid_history.push_front({"week":week,"companies":companies(s),"results":results})
		var wins=results.filter(func(row):return row.winner==0).size()
		sim.g.note("Bidding closed   •   Won %d   •   Commerce → Shipping → Bid history"%wins)
	e.auctions=next_pool(sim,week)
	e.erase("passed")
	e.erase("taken")
