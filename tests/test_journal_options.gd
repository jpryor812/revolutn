extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Options=preload("res://scripts/overhead/order_options.gd")
const Preview=preload("res://scripts/overhead/investment_preview.gd")
var failures=0
var office={}

func ledger(_t,_plan):
	return {"profit":[0,0,0,0,0]}

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func offer(t,qty,day):
	var tr=t.trade
	var o=tr._offer_from(tr.port("havana"),"Market",qty,8,0.)
	tr.set_ship_by(o,day)
	tr.offers.append(o)
	return o

func options(t,o):
	var fit=t.trade.capacity_plan(o)[o.id]
	var before=JSON.stringify(t.save_state())
	var lines=Options.test(t,o,false,fit)
	check(before==JSON.stringify(t.save_state()),"Trial leaves live inventory and orders unchanged")
	print(lines)
	return " ".join(lines)

func _initialize():
	var t=Town.new()
	t.money=90000
	t.buy_plot()
	t.hire("chencho","farmer")
	t.civic.shipping=true
	t.set_reserve(0)
	for q in t.plots: q.planted=false
	var o=offer(t,3,2)
	var text=options(t,o)
	check("Buy 3 Gros Michel" in text and "$45" in text and "11" in text,"Fresh stock reaches the dock after a one hour trip")
	check("too late" in text,"New trees cannot rescue tonight's order")
	t.minute=1410
	check("Buy 3" not in options(t,o),"No impossible warehouse purchase after haul cutoff")
	t.minute=360
	o=offer(t,2,3)
	check("Plant " in options(t,o),"A new tended tree can cover a later order")
	o=offer(t,t.trade.hold_size("schooner")+1,2)
	for j in o.crates: t._new_crate("ship",Vector2.ZERO)
	check("Add a " in options(t,o),"Extra vessel covers a capacity shortfall")
	var signed=offer(t,3,2)
	t.trade.accept(signed.id)
	check("Add a " not in options(t,offer(t,o.crates-2,2)),"Check additional offer against signed order")
	t.civic.bay="race"
	t.civic.crew=[0,1]
	t.Freight.active(t)
	var id=t.Freight.buy(t,"pack")
	office.town=t
	var tender=offer(t,1,3)
	t.trade.offers.erase(tender)
	tender.competitive=true
	tender.strain=""
	t.trade.buy_boat("coaster")
	var cases=[["expand",0],["yield",0],["manifest",0,-1],["layup",0],["routing","export"],["policy","sell_extra"],["reserve",2],["sign",offer(t,1,2).id],["vehicle","small"],["driver",id,"chencho"],["estate","bay","plots"],["defense","bay"],["road","bay"],["rail","bay"]]
	cases.append_array([["cancel",signed.id],["bid",tender.id,tender,8],["market","memphis"],["shop","rum"],["facility","research_bench"],["sell",1],["loading",signed.id],["policy","auto_compost"],["stop",id,"bay"],["estate","bay","plant"],["optimize",id],["retire",id]])
	var before=JSON.stringify(t.save_state())
	for req in cases:
		var result=Preview.compare(self,req)
		check(result and result.rows.size()>=3,"Impact • "+req[0])
	check(before==JSON.stringify(t.save_state()),"All impact previews preserve live state")
	var empty=Town.new()
	empty.civic.shipping=true
	empty.buy_plot()
	empty.hire("chencho","farmer")
	office.town=empty
	check(Preview.compare(self,["starter",-1]).rows.size()>=3 and empty.trade.contracts.is_empty(),"First contract preview is isolated")
	print("SUMMARY ",failures," errors")
	quit(failures)
