extends RefCounted
const Exchange=preload("res://scripts/estate/exchange.gd")
## The port's daily order book. Prices remain in cents through signing.
const Economy=preload("res://scripts/town/company_rules.gd")
const Markets = preload("res://scripts/town/markets.gd")
const US = preload("res://scripts/town/us_network.gd")
const FIRMS = ["You", "Imperial Fruit", "El Dorado", "Paradise Produce"]
const PORTS = ["havana", "new_orleans", "miami", "houston", "new_york", "boston", "liverpool"]
const SIZES = [[80,160,240,320], [160,320,480,640], [320,640,960,1600], [640,1280,2560,4000]]
const HOLD = [160,320,800,1800]
const COUNT = [2,3,4,4]
const PREMIUM = [0,6,15,21]

const Fleet=preload("res://scripts/town/charter_fleet.gd")

static func _offer(t, port_index:int, n:int, base:int, index:int, day:int, strain:="Gros Michel") -> Dictionary:
	var tr=t.trade
	var p=tr.port(PORTS[port_index])
	var hours=72+int(p.hours)+index*12
	var buyer=p.buyers[(day+index)%p.buyers.size()]
	var id=tr._next_id
	tr._next_id+=1
	return {"id":id, "port":p.id, "city":p.city, "buyer":buyer, "hours":int(p.hours),
		"crates":n, "listed":n, "price_cents":base, "price":base/100., "max_cents":base, "bonus":0,
		"strain":strain, "window":hours, "window_minutes":hours*60, "expires":day*1440.,
		"due":Fleet.close_at((day-1)*1440.+hours*60), "note":"Private offer • unclaimed orders go to competitors at midnight.",
		"private_order":true, "market":true, "book_days":ceili(hours/24.)}

# Keep the twenty-crate lesson available if the opening shipment fails.
# The Plantation local quote scales with real trees, up to one baseline harvest or a full store.
static func _player_offers(t, day:int, firm:Dictionary={}) -> Array:
	var board=[]
	var mine=firm.is_empty()
	var civic=t.civic if mine else firm
	var trees=t.plants().size() if mine else int(firm.grove)
	var capacity=t.storage_limit() if mine else int(firm.get("room",Economy.Farm.SHED))
	var era=clampi(int(civic.get("office_era",0)),0,3)
	var contacts=mine and t.learned(3)
	var count=mini(4,COUNT[era]+int(contacts))
	var far=mini(6,1+2*era)
	var varieties=civic.get("varieties",["Gros Michel"]) if mine else firm.get("tree",{}).get("known",["Gros Michel"])
	var premium=int(mine and t.learned(0))+int(civic.get("profession_perks",{}).has("shipper"))
	# Founder and specialist premiums affect price only, never crate volume.
	var sales=maxf(0.,float(t.sales_bonus())-5.*premium) if mine else Economy.sales(firm.get("sales_hours",{}),day,0.)
	var lesson=(t.trade.contracts.is_empty() or t.trade.contracts.all(func(o):return o.state=="failed")) if mine else not (firm.get("orders",0) or firm.get("cargo",[]) or firm.get("voyages",[]))
	var d=day-1
	var sizes=SIZES[era]
	var links=US.refresh(t).keys().filter(func(city):return PORTS.find(US.gateway(city))<=far)
	for i in count:
		if lesson and i<2:
			var starter=_offer(t,i,20 if i==0 else 40,625,i,day)
			if i==0: starter.starter=true
			board.append(starter)
			continue
		var port=0
		var strain="Gros Michel"
		var inland=""
		var n=mini(140,maxi(4,trees*4)) if not era else 140
		if not era:
			n = mini(n,40)
		if i==1:
			port=2 if era and d%2 else 1
			n=150 if trees>=50 else 100
			if d%3!=0:
				n=[160,240,280,320][era]
				if era<2 and d%4==2: n=sizes[2+int(d%8==6)]
			if links and d%3==0:
				inland=links[(d/3)%links.size()]
				port=PORTS.find(US.gateway(inland))
		elif i==2:
			port=far
			n=HOLD[era] if era else sizes[2]
		elif i==3:
			port=1+d%far
			n=sizes[1+d%3]
			if varieties.size()>1 and d%2: strain=varieties[1+(d/2)%(varieties.size()-1)]
		if not era:
			# Keep early repeat orders sized to one shipment, even before an annex.
			var room := maxi(40,int(capacity))
			n = mini(n, maxi(20,floori(room/(1.+sales*.01))))
			if i==0: n = mini(n,mini(maxi(capacity,20),20+5*(d%3)))
		if i==0 or (i==2 and era) or (not era and i==1 and n==160):
			n=mini(n,maxi(1,floori(HOLD[0 if i==0 else era]/(1.+sales*.01))))
		# The exploration exchange has finite demand even for premium fruit.
		var destination=inland if inland!="" else PORTS[port]
		var days=floori((72+int(t.trade.port(PORTS[port]).hours)+i*12)/24.)
		var cap=Markets.limit(destination,strain)*days
		if n>cap and i==3 and strain=="Gros Michel":
			port=far
			days=floori((72+int(t.trade.port(PORTS[port]).hours)+i*12)/24.)
			cap=Markets.limit(PORTS[port],strain)*days
		if Markets.LEVEL.get(strain,0)>=4: cap=mini(cap,500)
		n=mini(n,cap)
		var base=5+(d+i)%3+int(port/2)*3+maxi(0,varieties.find(strain))*3+PREMIUM[era]
		base+=int(i==1)+2*int(n>=sizes[2])+int(contacts and era>=2 and i==3)
		var cents=base*125
		if inland!="": cents=roundi(cents*US.BONUS/5.)*5
		var o=_offer(t,port,n,cents,i,day,strain)
		if inland!="":
			o.inland=inland
			o.city=US.city_name(inland)
			o.buyer=o.city+" Exchange"
			o.note="Via %s • one rail day • $%d per crate in tolls."%[t.trade.port(o.port).city,US.toll(t,inland)]
			o.window+=24
			o.window_minutes+=1440
			o.due+=1440
		o.sales_bonus=sales
		o.crates=mini(cap,roundi(n*(1.+sales*.01)))
		if not era and i==0: o.crates=mini(o.crates,maxi(20,capacity))
		var rare=1.2 if mine and t.learned(33) and strain not in ["Gros Michel","Cavendish"] else 1.
		o.price_cents=roundi(cents*rare*pow(1.05,premium)*(1.+sales*.01))
		o.price=o.price_cents/100.
		board.append(o)
	if t.civic.has("estate"):
		Exchange.open_day(t,day)
		for order in board: Exchange.quote(t,order,day,false,day==1 and lesson and order.port in ["havana","new_orleans"])
		# Rush telegrams are offered after the raid. Never turn declined rush
		# orders into auctions or treat tomorrow's harvest as spare inventory.
		if mine and day%7 in [2,5]:
			var rush=_offer(t,0,10,1250,2,day)
			rush.emergency=true
			Exchange.quote(t,rush,day)
			board.push_front(rush)
	return board

static func _rng(t, day:int, id:int, purpose:String) -> RandomNumberGenerator:
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([int(t.civic.get("market_seed",1910)),day,id,purpose])
	return rng

const Strategy=preload("res://scripts/estate/rival_markets.gd")

static func _rival_offers(t, firm:int, day:int) -> Array:
	var f=_firm(t,firm)
	var board=_player_offers(t,day,f if f else {"grove":14})
	if t.civic.has("estate") and f: Strategy.rank_orders(t,board,firm)
	return board

# Retain declined orders until the next midnight, just like the player's board.
static func open_firm(t,id:int,day:int):
	var f=_firm(t,id)
	if not f or f.get("board_day",0)>=day: return
	f.board_day=day
	f.passed=[]
	var board=_rival_offers(t,id,day)
	var reserved=[]
	if t.civic.has("estate") and f.has("company_id"):
		board.append_array(Strategy.competing_lots(t,f,day+1))
		Strategy.rank_orders(t,board,id)
	for o in board:
		var fits=_fits(t,f,o) and (reserved.is_empty() or Strategy.room(t,f,o,reserved))
		if o.has("passed_by"):
			# Only a provisional reservation. The sealed draw at close
			# still determines the winner, with no guarantee of a sale.
			if fits: reserved.append(o)
			continue
		if fits and _accept_rival(t,id,o,day): continue
		f.passed.append(o)

static func _capacity(t,f,o) -> int:
	var capacity=0
	for hull in f.get("fleet",[]):
		if t.trade.can_serve(hull,o): capacity+=int(t.trade.data().fleet[hull].hold)
	return capacity

static func _fits(t,f,o) -> bool:
	if not f or f.get("cash",0)<0 or _capacity(t,f,o)<o.crates: return false
	if o.strain!="Gros Michel" and o.strain not in f.get("tree",{}).get("known",[]): return false
	if o.crates>f.get("room",_capacity(t,f,o)): return false
	if Exchange.ranged(o) and f.has("company_id"):
		return Strategy.room(t,f,o) and Strategy.score(t,o,int(f.company_id))>0.
	var output=int(f.get("daily_supply",f.grove*4))
	var room=mini(3*output+int(f.get("storage",0)),_capacity(t,f,o))
	for claim in f.get("cargo",[]): room-=int(claim.left)
	return room>=o.crates

static func _firm(t,i:int) -> Dictionary:
	return t.firms[i] if i>0 and i<t.firms.size() else {}

# Use the existing rival cargo ledger. Never pay the firm on signing.
static func _accept_rival(t, firm:int, o:Dictionary, day:int) -> bool:
	var f=_firm(t,firm)
	if not f or not Markets.reserve(t,o,firm): return false
	var rail=int(o.has("inland"))
	var last=floori((o.due-60*o.hours)/1440.)+1-rail
	if not f.has("cargo"): f.cargo=[]
	f.cargo.append({"id":o.id,"booking":o.booking,"port":o.port,"inland":o.get("inland",""),
		"first_day":day,"due":last,"deadline":floori(o.due/1440.)+1,"due_minutes":o.due,
		"strain":o.strain,"left":o.crates,"owed":o.crates,"crates":o.crates,
		"total":roundi(o.price_cents*o.crates/100.),"price_cents":o.price_cents,
		"daily":0,"bulk":false,"competitive":o.get("competitive",false)})
	if o.has("sail_day"):
		var cargo=f.cargo.back()
		Exchange.copy_terms(o,cargo)
		cargo.due=o.sail_day
		cargo.due_minutes=o.sail_day*1440.-1.
	return true

static func _pass(o:Dictionary, firm:int, day:int,t=null) -> Dictionary:
	var lot=o.duplicate(true)
	lot.erase("starter")
	lot.erase("private_order")
	lot.erase("sales_bonus")
	lot.passed_by=firm
	lot.bid_cents=0
	lot.price_cents=int(lot.max_cents)
	lot.price=lot.price_cents/100.
	lot.crates=int(lot.listed)
	lot.expires=day*1440.
	lot.award_time=lot.expires
	lot.due=Fleet.close_at(lot.expires+lot.window_minutes)
	lot.note="Passed by "+FIRMS[firm]
	if t and t.civic.has("estate"): Exchange.quote(t,lot,day,true)
	return lot

static func _next_pool(t, day:int) -> Array:
	var pool=[]
	for owner in range(1,4):
		var f=_firm(t,owner)
		var board=f.passed if f.has("passed") else _rival_offers(t,owner,day-1)
		for o in board: pool.append(_pass(o,owner,day,t))
		if f: f.passed=[]
	for o in t.trade.offers:
		if o.get("private_order",false) and not o.get("emergency",false): pool.append(_pass(o,0,day,t))
	return pool

# Passing is immediate. A company can never bid on its own pass.
static func pass_offer(t,id:int) -> bool:
	var tr=t.trade
	if t.minute>=1439. or not tr.charter(): return false
	for o in tr.offers:
		if o.id!=id or not o.get("private_order",false) or tr.now()>=o.expires: continue
		if not t.civic.has("auctions"): t.civic.auctions=[]
		if not o.get("emergency",false): t.civic.auctions.push_front(_pass(o,0,t.day,t))
		tr.offers.erase(o)
		tr.decision.emit("passed",o)
		tr.changed.emit()
		return true
	return false

static func bid(t, id:int, cents:int) -> bool:
	if t.minute>=1439. or cents<0 or cents%5!=0: return false
	for o in t.civic.get("auctions",[]):
		if o.id!=id or o.passed_by==0 or cents>o.max_cents or t.trade.now()>=o.expires: continue
		if cents and cents<Exchange.minimum_bid(o): return false
		o.bid_cents=cents
		t.trade.decision.emit("bid",o)
		t.trade.changed.emit()
		return true
	return false

static func contract(o:Dictionary, cents:int) -> Dictionary:
	var job=o.duplicate(true)
	job.erase("bid_cents")
	# JSON numbers reload as floats. Keep IDs stable as Dictionary keys.
	for key in ["id","hours","passed_by","crates","listed","max_cents","window","window_minutes","book_days"]:
		if job.has(key): job[key]=int(job[key])
	if Exchange.ranged(o):
		var cut=o.max_cents-cents
		job.low_cents-=cut
		job.high_cents-=cut
		job.mid_cents=cents
	job.price_cents=cents
	job.price=cents/100.
	job.competitive=true
	job.sealed=true
	job.award_time=o.expires
	job.due=o.due
	job.source="port"
	return job

static func pending(t) -> Array:
	var orders=[]
	for o in t.civic.get("auctions",[]):
		if o.bid_cents>0 and o.passed_by!=0: orders.append(contract(o,int(o.bid_cents)))
	return orders

static func _rival_bid(t, i:int, o:Dictionary, rng) -> int:
	var f=_firm(t,i)
	if i==o.passed_by or not _fits(t,f,o): return 0
	var spare=clampf(1.-float(f.get("daily_supply",f.grove*4))/_capacity(t,f,o),0.,1.)
	var chance=[.86,.64,.58+.35*spare][i-1]
	var caution=0.
	if Exchange.ranged(o) and f.has("company_id"):
		if not Strategy.bid_fits(t,f,o): return 0
		caution=.45*Exchange.Events.risk(t,o.port,Exchange.payday(o),i)+.25*Strategy.crowd(t,o,i)
		chance*=1.-caution
	if rng.randf()>chance: return 0
	var discount=([.15,.045,.07+.13*spare][i-1]+rng.randf_range(-.045,.055))*(1.-caution)
	return maxi(Exchange.minimum_bid(o),roundi(o.max_cents*(1.-discount)/5.)*5)

static func winner(prices:Array, rng:RandomNumberGenerator) -> int:
	var best=INF
	var tied=[]
	for i in prices.size():
		if prices[i]<=0: continue
		if prices[i]<best:
			tied.clear()
			best=prices[i]
		if prices[i]==best: tied.append(i)
	return -1 if not tied else tied[rng.randi_range(0,tied.size()-1)]

static func _draw(t, day:int) -> Array:
	# All sealed bids use the same pre-award fleet and cargo. A win cannot
	# withdraw a second bid. Only the winning price and our own bid survive.
	var results=[]
	for o in t.civic.get("auctions",[]):
		var rng=_rng(t,day-1,int(o.id),"sealed")
		var prices=[int(o.bid_cents) if o.passed_by!=0 else 0]
		for i in range(1,4): prices.append(_rival_bid(t,i,o,rng))
		var won=winner(prices,rng)
		results.append({"id":int(o.id),"city":o.city,"strain":o.strain,"crates":int(o.crates),"max_cents":int(o.max_cents),
			"passed_by":int(o.passed_by),"mine":prices[0],"winning":prices[won] if won>=0 else 0,
			"winner":won,"reason":""})
		if o.has("sail_day"): Exchange.copy_terms(o,results.back())
	return results

static func _close(t, day:int) -> void:
	var results=_draw(t,day)
	var wins=0
	for i in results.size():
		var line=results[i]
		var won=line.winner
		if won<0: continue
		var order=contract(t.civic.auctions[i],line.winning)
		var signed=t.trade.award(order) if won==0 else _accept_rival(t,won,order,day)
		if not signed:
			line.reason="Demand filled"
			line.winner=-1
			line.winning=0
		else:
			if won==0: wins+=1
			if t.civic.has("estate"):
				var estate=t.civic.estate
				if not estate.has("auction_wins"): estate.auction_wins=[0,0,0,0]
				estate.auction_wins[won]+=1
	if results:
		if not t.civic.has("bid_history"): t.civic.bid_history=[]
		t.civic.bid_history.push_front({"day":day-1,"results":results,"wins":wins})
		t.trade.news.emit("bid_results",{"day":day-1,"wins":wins})

# Invoked by the same midnight boundary for ordinary play, sleep and fast-forward.
static func close_day(t) -> void:
	if int(t.civic.get("closed_bid_day",0))>=t.day: return
	t.civic.closed_bid_day=t.day
	_close(t,t.day+1)
	t.civic.auctions=[]

static func refresh(t) -> void:
	var previous=int(t.civic.get("market_day",0))
	if previous>=t.day:
		# Preserve signed legacy terms and bids when opening a prior campaign.
		if t.civic.has("estate") and not t.civic.has("city_board"):
			t.civic.city_board=true
			Exchange.open_day(t,t.day)
			for offer in t.trade.offers:
				if offer.get("private_order",false) and not offer.has("sail_day"): Exchange.quote(t,offer,t.day,false,t.day==1 and offer.port in ["havana","new_orleans"])
			for lot in t.civic.get("auctions",[]):
				if not lot.get("bid_cents",0) and not lot.has("sail_day"): Exchange.quote(t,lot,t.day,true)
		return
	for day in range(previous+1 if previous else t.day,t.day+1):
		Exchange.open_day(t,day)
		t.civic.market_day=day
		if previous:
			if int(t.civic.get("closed_bid_day",0))<day-1: _close(t,day)
			t.civic.auctions=_next_pool(t,day)
		else: t.civic.auctions=[]
		t.trade.offers=_player_offers(t,day)
		if t.civic.has("estate"): t.civic.city_board=true
		previous=day
	t.trade.news.emit("board",{"count":t.trade.offers.size()})
	t.trade.changed.emit()
