extends SceneTree
## Daily contract cards and capacity use the same stock and sailing ledger.
const Town=preload("res://scripts/town/town.gd")
const Supply=preload("res://scripts/overhead/supply_book.gd")
const Bids=preload("res://scripts/overhead/auction_book.gd")
var failures:=0

func check(ok:bool,label:String):
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures+=1

func _initialize():
	var t=Town.new()
	t.civic.estate={}
	t.civic.shipping=true
	t.set_facilities({"warehouse":1})
	t.reserve=0
	t.hire("chencho","farmer")
	t.Freight.buy_cart(t)
	var tr=t.trade
	var o=tr.offers[0]
	var count=int(o.crates)
	check(tr.sign_by(o.expires)=="Day 1" and tr.sailing_date(o.expires)=="Day 2","An offer expiring at midnight must be signed before End Day")
	for i in count: t._new_crate("store",t.VL.STOREHOUSE)
	var metrics=load("res://scripts/estate/journal.gd").new().metrics(t)
	check(metrics.storage==80 and metrics.stored==count,"One warehouse has exactly 80 places")
	var trial=tr.project(0,[o]).plan[o.id]
	var full=tr.project(7,[o]).plan[o.id]
	check(not trial.reason and trial==full,"Quote agrees with full simulation")
	var card=Supply.calendar(t,o,trial)
	check(card.ship.size()==7 and card.pay.size()==7,"Seven days on each offer")
	check(card.ship[floori(trial.first/1440.)]==count and card.pay[floori(trial.eta/1440.)]==tr.total(o),"Projected departure and gross payment use the voyage dates")
	var panel=load("res://scripts/overhead/business_panel.gd").new()
	panel.office={"town":t}
	card.merge({"contract":o,"caption":"Forecast","summary":[],"status":"Offered"})
	panel.days_table(card)
	var grid=panel.body.find_child("ContractCalendar",true,false)
	check(grid and grid.columns==8 and grid.get_child_count()==24,"Collapsed card keeps seven days and two rows visible")
	panel.body.free()
	panel.navigation.free()
	panel.scroll.free()
	panel.free()
	var version=tr._projection_version
	t.civic.read_tabs={"Shipping":1}
	t.civic.briefing={"seen":1}
	t.civic.estate.reviewed=["Hiring"]
	tr.project(7,[o])
	check(tr._projection_version==version,"Reading a tab leaves the cached forecast intact")
	var bid=Bids.House._pass(tr.offers[1],1,t.day)
	t.civic.auctions=[bid]
	var quote=Bids.House.contract(bid,600)
	var offered=Bids.outlook(t,[quote])
	var cached=tr._projection_cache.size()
	check(Bids.House.bid(t,bid.id,550),"Submit a competitive offer")
	var cheaper=Bids.outlook(t,Bids.House.pending(t))
	check(cheaper.plan==offered.plan and tr._projection_cache.size()==cached and tr._projection_version==version,"Changing only the price of a single bid reuses its departure forecast")
	check(quote.price_cents==600 and bid.bid_cents==550,"Reusing a departure preserves both order prices")
	check(tr.accept(o.id),"Sign forecast order")
	var signed=Supply.manifest(t).filter(func(row):return row.has("days"))
	check(signed.size()==1 and signed[0].ship==card.ship and signed[0].pay==card.pay,"Manifest and offer share the same dates")
	var delayed=Supply.calendar(t,o,{"reason":"","ships":{7200:count},"eta":10079})
	check(delayed.ship[5]==count and delayed.pay[6]==tr.total(o),"Day seven receives the payment")
	var missed=Supply.calendar(t,o,{"reason":"Dock closed","ships":{},"eta":1439})
	check(missed.pay.max()==0 and missed.ship.max()==0,"Failed orders do not promise money")
	var losses=Bids.losses([{"day":1,"results":[{"id":7,"mine":600,"crates":20,"city":"Havana","strain":"Gros Michel","winner":1,"winning":550,"reason":""}]}])
	check(losses.size()==3 and "$5.50" in losses[1].value and "$6.00" in losses[2].say,"Lost bids expose our price and the winning price")
	quit(failures)
