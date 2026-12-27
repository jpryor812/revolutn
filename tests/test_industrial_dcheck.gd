extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const US=preload("res://scripts/town/us_network.gd")
const F=preload("res://scripts/town/freight.gd")
const Page=preload("res://scripts/overhead/production.gd")
var failed:=0
func open_tab(_name): pass
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failed+=1
func reload_town(t):
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
func activate(t,title):
	for row in Page.logistics(self,t):
		for b in row.get("buttons",[])+[row.get("control",{})]:
			if b.get("text","").begins_with(title) and not b.off:
				b["do"].call()
				return true
	return false
func route():
	var t=Town.new()
	t.money=60000
	for key in ["Vista","Hill","Hidden"]:
		t.civic.estates[key]={"name":key,"distance":120,"trees":4,"capacity":16,"stock":[],"next":900,"inactive":key=="Hidden","defense":0}
	check(not str(Page.logistics(self,t)).contains("Hidden"),"Private rival site excluded from all Logistics actions")
	check(activate(t,"Buy $3000") and F.routes(t).size()==1,"Buy truck from Logistics")
	var id=F.routes(t).keys()[0]
	check(activate(t,"+ Hill") and F.routes(t)[id].stops==["Vista","Hill"],"Add second stop from journal")
	check(activate(t,"2. Hill") and F.routes(t)[id].stops==["Vista"],"Remove a stop")
	t.civic.estates.Vista.inactive=true
	reload_town(t)
	check(activate(t,"+ Hill") and F.routes(t)[id].stops==["Hill"],"Retarget sole lost stop after reload without replacing truck")
func inland():
	var t=Town.new()
	t.money=500000
	t.civic.shipping=true
	var rival={"cash":100000}
	check(US.buy(t,"philadelphia",1,rival),"Rival opens line")
	t.next_day()
	t.trade.buy_boat("liner")
	t.trade.sell_boat(0)
	t.arrive_with(t.person("chencho"),"shipper",5)
	t.hire("chencho","shipper")
	t.minute=450.
	var tr=t.trade
	var o=tr._offer_from(tr.port("new_york"),"Rail buyer",5,90,4.)
	o.inland="philadelphia"
	o.market=true
	o.strain="Gros Michel"
	tr.set_ship_by(o,2)
	tr.offers=[o]
	for i in 5: t._new_crate("ship",Vector2.ZERO)
	check(tr.accept(o.id),"Sign US rail order")
	var plan=tr.capacity_plan()[o.id]
	var panel=load("res://scripts/overhead/business_panel.gd").new()
	panel.office={"town":t,"main":{"survivor":null,"campaign":{"c":t.civic},"company":{"s":{"signed":false},"competition":{"active":false}}}}
	var rows=panel.ledger(t).expenses
	check(rows.any(func(x):return "toll" in x[0].to_lower() and x[1][3]==40),"Ledger forecasts $40 on day five")
	check("tolls $40" in panel.contract_table(o,plan,true).sub,"Contract net includes foreign fees")
	panel.scroll.free()
	panel.navigation.free()
	panel.body.free()
	panel.free()
	t.minute=600.
	tr.tick()
	check(tr.voyages.size()==1,"Load US rail cargo")
	if not tr.voyages:return
	var pier=tr.voyages[0].arrive
	t.day=1+floori(pier/1440.)
	t.minute=fmod(pier,1440.)
	tr.tick()
	check(tr.voyages.is_empty() and tr.receipts.size()==1 and tr.contract(o.id).paid==0 and t.count("transit")==5,"Empty hull at gateway before payment")
	reload_town(t)
	t.day+=1
	t.minute=599.
	t.trade.tick()
	check(t.civic.us_links.philadelphia.earned==0 and t.trade.contract(o.id).paid==0,"Wait for rail arrival")
	t.minute=600.
	t.trade.tick()
	check(t.trade.now()==plan.eta and t.trade.contract(o.id).paid==495 and t.civic.us_links.philadelphia.earned==40,"Forecast matches invoice and foreign toll")
	reload_town(t)
	t.trade.tick()
	check(t.civic.us_links.philadelphia.earned==40 and t.civic.toll_credits["1"]==40,"Credit survives reload once")
func _initialize(): run.call_deferred()
func run():
	route()
	inland()
	foreign_tender()
	print("Oversight D failures ",failed)
	quit(failed)

const Rivals=preload("res://scripts/town/rivals.gd")
const Markets=preload("res://scripts/town/markets.gd")
func foreign_tender():
	var t=Town.new()
	t.money=500000
	US.buy(t,"memphis")
	t.next_day()
	var o={"id":317,"market":true,"port":"new_orleans","inland":"memphis","strain":"Gros Michel","crates":3,"delivery_day":4}
	check(Markets.reserve(t,o,1),"Rival reserves a player-funded corridor")
	var f={"boats":1,"fleet":["liner"],"skill":6,"cold":1,"stock":[{"n":3,"day":2,"strain":"Gros Michel"}],"storage":3,"orders":0,"wins":0,"cargo":[{"due":2,"booking":o.booking,"strain":o.strain,"port":o.port,"inland":o.inland,"left":3,"total":270}]}
	Rivals.initialize(f)
	Rivals.dispatch(t,f,1,2)
	var before=t.money
	t.day=4
	Rivals.check_receipts(t,f,1,4)
	check(f.income==270 and f.tolls==24 and t.money==before+24,"Rival tender pays player-owned line at receipt")
