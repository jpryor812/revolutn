extends SceneTree

const Clock=preload("res://scripts/core/game_clock.gd")
const Town=preload("res://scripts/town/town.gd")
const House=preload("res://scripts/town/auction_house.gd")
const Page=preload("res://scripts/overhead/auction_book.gd")
var failures=0

func check(ok:bool, label:String):
	if not ok: failures+=1
	print(("PASS " if ok else "FAIL ")+label)

func midnight(t):
	# Mirror TownWorld.rollover, including the old date's final tick.
	var clock=Clock.new()
	clock.day=t.day
	clock.minute=1439.
	t.minute=clock.minute
	t.trade.tick()
	clock.day_started.connect(func(_day):
		t.tick(0.,1.)
		t.next_day())
	clock.advance(1.)
	clock.free()

func reload_town(t):
	var clone=Town.new()
	clone.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	clone.firms=JSON.parse_string(JSON.stringify(t.firms))
	return clone

func test_sealed_draw():
	var t=Town.new()
	midnight(t)
	t.civic.auctions=[]
	t.firms=[{},{"cash":8000,"grove":4,"people":10,"fleet":["schooner"],"cargo":[],"storage":100}]
	# Pick four orders Imperial would bid for independently. Any two
	# together exceed its one schooner's hold.
	var quotes=[]
	for i in 20:
		var lot=House._pass(House._offer(t,1,100,700,0,1),2,2)
		var cents=House._rival_bid(t,1,lot,House._rng(t,2,lot.id,"sealed"))
		if not cents: continue
		t.civic.auctions.append(lot)
		quotes.append(cents)
		if quotes.size()==4: break
	var tie=t.civic.auctions[0]
	var withdrawn=t.civic.auctions[1]
	var third=t.civic.auctions[2]
	var fourth=t.civic.auctions[3]
	check(House.bid(t,tie.id,quotes[0]),"Exact tie submitted")
	check(House.bid(t,withdrawn.id,5) and House.bid(t,withdrawn.id,0),"Withdraw against a real competitor")
	check(House.bid(t,fourth.id,5),"Undercut a sealed competitor")
	var clone=reload_town(t)
	midnight(t)
	midnight(clone)
	var results=t.civic.bid_history.front().results
	check(t.civic.bid_history==clone.civic.bid_history and results[0].winner in [0,1] and results[0].winning==quotes[0],"Tied close survives a reload")
	check(results[1].mine==0 and results[1].winner==1 and results[2].id==third.id and results[2].winner==1,"An earlier win cannot suppress a later sealed bid")
	check(clone.firms[1].cargo.filter(func(o):return o.competitive).size()>=2,"Rival binds both wins after reload")
	check(results[3].winner==0 and results[3].mine==5 and results[3].winning==5,"Losing rival price omitted after close")
	var public_keys=["id","city","strain","crates","max_cents","passed_by","mine","winning","winner","reason"]
	check(reload_town(clone).civic.bid_history.front().results.all(func(row):return row.keys().all(func(k):return k in public_keys)),"Saved results contain only public terms, own quote and winning quote")

func test_journal():
	var t=Town.new()
	t.civic.shipping=true
	midnight(t)
	var panel=load("res://scripts/overhead/business_panel.gd").new()
	panel.office={"town":t}
	var board=Page.rows(panel)
	var id=int(t.civic.auctions.front().id)
	var cash=t.money
	var before=JSON.stringify(t.save_state())
	var open=board.filter(func(row):return row.has("buttons") and row.buttons.front().text=="Review & bid")
	check(not open.is_empty(),"Review control visible")
	open.front().buttons.front()["do"].call()
	var quote=Page.rows(panel)
	check(JSON.stringify(t.save_state())==before,"Review leaves state unchanged")
	var submit=quote.filter(func(row):return row.has("buttons") and row.buttons.front().text.begins_with("Submit bid"))
	check(not submit.is_empty(),"Submit control visible")
	submit.front().buttons.front()["do"].call()
	check(House.pending(t).front().id==id and t.money==cash,"Journal submits exact order without payment")
	var view=Page.rows(panel)
	var withdraw=view.filter(func(row):return row.has("buttons") and row.buttons.back().text=="Withdraw")
	withdraw.front().buttons.back()["do"].call()
	check(House.pending(t).is_empty(),"Journal withdrawal")
	midnight(t)
	panel.set_meta("bid_history_open",true)
	check(Page.rows(panel).any(func(row):return row.has("headers")),"Journal bid history")
	panel.body.free()
	panel.navigation.free()
	panel.scroll.free()
	panel.free()

func test_offer_rules():
	var t=Town.new()
	var passed_id=t.trade.offers[0].id
	check(House.pass_offer(t,passed_id) and not House.pass_offer(t,passed_id) and t.civic.auctions.any(func(o):return o.id==passed_id and o.passed_by==0),"Private offer passes to sealed bids exactly once")
	t.set_facilities({"warehouse":1})
	t.trade.contracts.append({"state":"done"})
	check(House._player_offers(t,2).front().crates<=t.storage_limit(),"Local repeat business fits the small warehouse")
	t.civic.sales_hours={"1":7*1440*2}
	check(House._player_offers(t,2).front().crates<=t.storage_limit(),"Sales bonus leaves one attainable repeat order")
	t.civic.erase("sales_hours")
	for tier in 4:
		t.civic.office_era=tier
		var board=House._player_offers(t,3)
		check(board.size()==House.COUNT[tier],"Office era %d buyer count"%tier)
		check(board.all(func(o):return t.trade.tier(o.port)<=tier),"Exclusive port tier %d"%tier)
	var standard=House._player_offers(t,3)
	check(standard.back().crates==4000,"Large eligible convoy buyer")
	t.civic.founder={"3":true}
	var contacts=House._player_offers(t,3)
	check(contacts.back().max_cents-standard.back().max_cents==125,"Contacts increase fourth ceiling by $1.25")
	t.civic.founder["0"]=true
	t.civic.sales_hours={"1":7*1440*2}
	var priced=House._player_offers(t,3).front()
	check(priced.price_cents>priced.max_cents and priced.crates>priced.listed,"Sales staff improve price and volume")
	var passed=House._pass(priced,0,4)
	check(passed.price_cents==priced.max_cents and passed.crates==priced.listed and passed.window==priced.window,"Passing strips bonuses and keeps the window")
	t.civic.varieties=["Gros Michel","Plantain","Cavendish"]
	check(House._player_offers(t,2).back().strain=="Plantain" and House._player_offers(t,4).back().strain=="Cavendish","Alternating fruit buyer")
	t.civic.us_links={"new_orleans":{},"memphis":{"owner":1,"opens":1}}
	var inland=House._player_offers(t,4)[1]
	check(inland.get("inland","")=="memphis" and inland.port=="new_orleans","Rail-enabled buyer via accessible port")

func _initialize():
	test_journal()
	test_offer_rules()
	test_sealed_draw()
	var t=Town.new()
	check(t.trade.offers.size()==2 and t.trade.offers[0].crates==20 and t.trade.offers[1].crates==40,"Starter board")
	check(t.trade.total(t.trade.offers[1])==250,"Opening sale pays $250")
	var first=t.trade.offers[0].id
	var pass_id=t.trade.offers[1].id
	check(t.trade.accept(first),"First order signed")
	midnight(t)
	check(not t.civic.auctions.any(func(o):return o.id==first),"Signed order absent from competitive board")
	check(not House.bid(t,pass_id,550),"You cannot bid on your own pass")
	var choice=t.civic.auctions.front()
	var id=choice.id
	check(not House.bid(t,id,-5) and not House.bid(t,id,501) and not House.bid(t,id,choice.max_cents+5),"Invalid prices rejected")
	check(House.bid(t,id,505) and House.bid(t,id,510) and House.bid(t,id,0),"Bid, edit and withdraw")
	check(House.pending(t).is_empty(),"Withdrawn order excluded from planning")
	var bookings=t.civic.bookings.duplicate(true)
	check(House.bid(t,id,505) and House.pending(t).front().price_cents==505 and bookings==t.civic.bookings,"Conditional awards do not reserve demand")
	var clone=reload_town(t)
	midnight(t)
	midnight(clone)
	check(t.civic.bid_history==clone.civic.bid_history,"Reload before close preserves winners")
	check(t.civic.bid_history.front().results.front().winner==0,"Lowest bid wins")
	check(t.civic.bid_history.front().results.back().winner==-1,"No bids expire")
	var signed=t.trade.contract(id)
	check(signed.get("sealed",false) and signed.get("price_cents",0)==505 and signed.get("due",0)==choice.due,"Binding award preserves window and cents")
	check(t.civic.orders_booked.size()==2,"Demand booked once per acceptance and award")
	t.trade.cancel(id)
	check(signed.get("state","")=="open","Cannot cancel a winning order")
	House.refresh(t)
	check(t.civic.bid_history.size()==1 and t.trade.contracts.size()==2 and not House.bid(t,id,500),"Cannot replay close or edit an expired bid")
	var rng=RandomNumberGenerator.new()
	rng.seed=17
	var winner=House.winner([100,105,0,100],rng)
	rng.seed=17
	check(winner in [0,3] and House.winner([100,105,0,100],rng)==winner,"Ties use a seeded draw")
	var fleet=Town.new()
	fleet.civic.fleet=["schooner","schooner"]
	midnight(fleet)
	fleet.civic.auctions=[]
	for i in 6:
		var o=House._offer(fleet,1,20,700,0,1)
		var lot=House._pass(o,1+i%3,2)
		fleet.civic.auctions.append(lot)
		check(House.bid(fleet,lot.id,555),"Bind order "+str(i))
	var submitted=House.pending(fleet)
	var trial=Page.outlook(fleet,submitted)
	check(trial.queue==2 and not trial.rejected and not fleet.trade.contracts,"Forecast queues both overflow bids without signing")
	var restored=reload_town(fleet)
	for run in [fleet,restored]:
		midnight(run)
		var queue=run.trade.waiting()
		check(run.trade.planned().size()==4 and queue.size()==2 and run.trade.open_contracts().size()==6,"Wins beyond four planning positions queue")
		check(queue[0].id==submitted[4].id and queue[1].id==submitted[5].id and queue.all(func(o):return o.sealed and o.signed==2879. and o.due==submitted[0].due),"Overflow preserves signature order and deadlines")
		run.trade.cancel(queue[0].id)
		check(run.trade.waiting().size()==2,"Queued awards cannot be cancelled")
		for d in 5: midnight(run)
		run.minute=480.
		run.trade.tick()
		run.trade.tick()
		check(run.trade.contracts.all(func(o):return o.state=="failed" and o.penalty==12) and run.ledger.filter(func(e):return e.id.begins_with("event:missed:") and e.amount==-12).size()==6,"All six misses charge one rounded penalty apiece")
	check(fleet.money==restored.money and fleet.civic.bid_history==restored.civic.bid_history,"Reload preserves awards and total penalties")
	var rivals=Town.new()
	rivals.firms=[{}]
	for i in 3:
		rivals.firms.append({"cash":1000,"grove":14,"room":20,"people":12,"fleet":["schooner"],"cargo":[],"storage":0})
		House.open_firm(rivals,i,1)
	midnight(rivals)
	check(rivals.firms[1].cargo.size()>0,"Rivals take private buyers")
	for i in 4:
		check(rivals.civic.auctions.any(func(o):return o.passed_by==i),"Board includes a pass by "+House.FIRMS[i])
	for lot in rivals.civic.auctions:
		check(not lot.has("prices") and not lot.has("bids"),"Rival prices remain private")
	midnight(rivals)
	for result in rivals.civic.bid_history.front().results:
		check(result.winner!=result.passed_by and not result.has("prices"),"Passer excluded from winning")
	print("FAILURES ",failures)
	quit(failures)
