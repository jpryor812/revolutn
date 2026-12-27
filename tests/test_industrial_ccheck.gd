extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Markets=preload("res://scripts/town/markets.gd")
var failed=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func _initialize(): run.call_deferred()

func run():
	var t=Town.new()
	var tr=t.trade
	var bounds=tr.size_range()
	t.civic.estates.hidden={"name":"Hidden","inactive":true,"public":false,"trees":99,"next":10000.,"stock":[],"capacity":16}
	check(bounds==tr.size_range(),"Undiscovered rival trees do not increase offer quantities")
	t.civic.shipping=true
	t.civic.partners=1
	t.civic.sharing=1
	t.civic.dividend_pct=8
	var o=tr._offer_from(tr.port("havana"),"Council buyer",4,25,1.)
	tr.set_ship_by(o,1)
	o.market=true
	tr.offers=[o]
	for i in 4:t._new_crate("ship",Vector2.ZERO)
	check(tr.accept(o.id),"Order reserves dated demand")
	var panel=load("res://scripts/overhead/business_panel.gd").new()
	panel.office={"town":t,"main":{"survivor":null,"campaign":{"c":t.civic},"company":{"s":{"signed":false},"competition":{"active":false}}}}
	var rows=panel.ledger(t).expenses
	var amount=roundi(tr.total(o)*.08)
	check(rows.any(func(x):return "Partner villages (8%)" in x[0] and x[1][1]==amount),"Ledger includes negotiated share")
	check(("Villages $%d"%amount) in panel.contract_table(o,tr.capacity_plan()[o.id],true).sub,"Contract net uses negotiated share")
	panel.scroll.free()
	panel.navigation.free()
	panel.body.free()
	panel.free()
	t.minute=600.
	tr.tick()
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	t.next_day()
	t.minute=600.
	t.trade.tick()
	check(t.summary().dividends==amount,"Payment matches preview across reload")
	var supply=Markets.left(t,"miami","Gros Michel",4)
	var partial={"market":true,"id":22,"port":"miami","strain":"Gros Michel","crates":40,"delivery_day":4}
	check(Markets.reserve(t,partial,2),"Rival booking accepted")
	Markets.deliver(t,partial,12)
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	Markets.release(t,partial)
	Markets.release(t,partial)
	check(Markets.left(t,"miami","Gros Michel",4)==supply-12,"Only undelivered quota restored once")
	print("Oversight C failures ",failed)
	quit(failed)
