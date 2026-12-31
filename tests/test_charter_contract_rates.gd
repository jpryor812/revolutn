extends SceneTree
## Exercise the journal's actual buttons and seven-day card metadata.
const Town=preload("res://scripts/town/town.gd")
const Supply=preload("res://scripts/overhead/supply_book.gd")
const X=preload("res://scripts/estate/exchange.gd")
const Bids=preload("res://scripts/overhead/auction_book.gd")
const House=preload("res://scripts/town/auction_house.gd")
var failures:=0

func check(ok:bool,label:String):
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures+=1

func click(rows,caption:String):
	for row in rows:
		for action in row.get("buttons",[]):
			if action.text.begins_with(caption) and not action.get("off",false):
				action["do"].call()
				return true
	return false

func _initialize():
	var t=Town.new()
	t.civic.estate={}
	t.civic.shipping=true
	t.set_facilities({"warehouse":1})
	t.reserve=0
	t.hire("chencho","farmer")
	t.Freight.buy_cart(t)
	for i in 30: t._new_crate("store",t.VL.STOREHOUSE)
	t.civic.market_wire={"day":1,"tier":0,"events":[{"kind":"strike","ports":["havana"],"printed":1,
		"title":"Union vote","start":4,"end":4,"chance":50,"passes":{}}]}
	var o=House._offer(t,0,20,800,0,1)
	X.quote(t,o,1)
	var fit={"reason":"","eta":4*1440.-1.,"ships":{1440:20}}
	var card=Supply.calendar(t,o,fit,"Havana")
	check(card.estimate and card.ship[1]==20 and card.pay[3]==roundi(X.expected(t,o)*.2),"Single sailing and estimated payout match quoted dates")
	var panel=load("res://scripts/overhead/business_panel.gd").new()
	panel.office={"town":t,"main":{"campaign":{}}}
	panel.days_table(card)
	var info=panel.body.find_child("CityNews",true,false)
	check(info and "Day 1" in info.tooltip_text and "Union vote" in info.tooltip_text,"A dated city story is available on hover")
	if info:
		info.focus_entered.emit()
		check(panel.body.find_children("*","Label",true,false).any(func(l):return l.visible and "Union vote" in l.text),"Controller focus reveals the same news")
		info.focus_exited.emit()
	var signed_range=X.caption(o)
	t.book(100,"finds","Test funds")
	check(X.purchase(t,o.port) and "4 sellers" in Supply.calendar(t,o,fit).news and X.caption(o)==signed_range,"Market report adds price probabilities without changing signed terms")
	var rush=House._offer(t,0,10,1250,0,1)
	rush.emergency=true
	X.quote(t,rush,1)
	var fast=Supply.calendar(t,rush,{"reason":"","eta":2879,"ships":{1440:10}})
	check(not fast.estimate and fast.ship[1]==10 and fast.pay[1]==125 and "Fixed" in fast.news,"Fixed emergency cargo pays the next day")
	rush.crates=40
	t.trade.offers=[rush]
	var blocked=panel.contract_table(rush,{"reason":"","eta":2879,"left":0,"ships":{1440:40}},false)
	check(blocked.button.off and blocked.ship.max()==0 and blocked.pay.max()==0 and blocked.summary[1][1]=="30","A blocked rush order cannot project spendable income from future fruit")
	o.starter=true
	t.trade.offers=[o]
	var preview=panel.Investment.compare(panel,["starter",-1])
	check(preview.rows.any(func(r):return r[0]=="Est. gross if filled" and r[2]==Supply.gross(t,o)) and t.trade.contracts.is_empty(),"Sign and load hover uses the actual starter terms without signing")
	var lot=House._pass(o,1,1,t)
	t.civic.auctions=[lot]
	var before=X.caption(lot)
	check(click(Bids.rows(panel),"Review & bid") and click(Bids.rows(panel),"+$0.05"),"Increase the per-crate discount")
	check(click(Bids.rows(panel),"Submit bid") and lot.bid_cents==lot.max_cents-5,"Submit a five-cent reduction")
	var jobs=House.pending(t)
	check(jobs.size()==1 and X.caption(jobs[0])==X.caption(lot,5) and X.caption(lot)==before,"Both endpoints fall once and the buyer's original terms survive")
	check(not House.bid(t,lot.id,X.minimum_bid(lot)-5),"Reject a zero lower endpoint")
	var result=House._draw(t,2)[0]
	result.winner=2
	result.winning=lot.max_cents-10
	var losses=Bids.losses([{"day":1,"results":[result]}],t)
	check(X.caption(lot,10) in losses[1].news and "Union vote" in losses[1].news and "4 sellers" not in losses[1].news,"Losing bid hover uses awarded terms with dated stories, without hypothetical probabilities")
	t.civic.auctions=[House._pass(o,0,1,t)]
	var passed=Bids.rows(panel)
	check(passed.any(func(r):return r.has("days") and r.pay.max()==0 and not r.news.is_empty()) and not click(passed,"Review & bid"),"Own pass has a news button and no projected payment or bid option")
	var settled=o.duplicate(true)
	settled.state="done"
	settled.paid=roundi(settled.high_cents*.2)
	settled.settled_cents=settled.high_cents
	t.trade.contracts=[settled]
	var receipts=Supply.recent(t)
	check(receipts.size()==3 and ("$%d paid"%settled.paid) in receipts[1].value,"Settlement shows actual gross proceeds")
	panel.body.free()
	panel.navigation.free()
	panel.scroll.free()
	panel.free()
	quit(failures)
