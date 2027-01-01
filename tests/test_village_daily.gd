extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Stock=preload("res://scripts/core/inventory.gd")
var errors=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	var t=Town.new()
	t.stock=Stock.new()
	t.civic.estate={}
	t.civic.shipping=true
	t.start_company()
	t.buy_plot()
	t.set_facilities({"warehouse":1})
	t.Freight.buy_cart(t)
	t.money=4000
	t.trade.Auction.refresh(t)
	t.route_harvest(false)
	for p in t.with_job("farmer"): t.assign(p.id,"idle")
	for i in 2:
		t.suckers+=1
		t.plant_at(t.next_free_plot())
	check(t.daily_potential()==56 and t.mature_count()==14,"Only mature trees contribute")
	check(is_equal_approx(25.*t.Economy.daily_yield(4+3+3),110.),"Ten farmer levels add ten percent")
	check(t.trade.project(2).daily[1].opening==56,"Next opening matches daily production")
	t.assign("chencho","farmer")
	var tr=t.trade
	var first=tr.offers[0].duplicate(true)
	first.id=101
	first.crates=40
	first.port="new_orleans"
	first.city="New Orleans"
	var second=first.duplicate(true)
	second.id=102
	second.crates=20
	second.port="havana"
	second.city="Havana"
	var q=tr.project(7,[first,second])
	for i in 4: check(t.buy_into_storage(),"Hale purchase enters inventory")
	var after=tr.project(7,[first,second])
	check(after.daily[1].opening==q.daily[1].opening+4,"Projection refreshes on purchase without a load change")
	check(after.plan[102].short==0 and after.plan[102].reason.contains("Ship at sea until Day 3"),"A full warehouse cannot send one ship to two cities")
	var havana=tr.offers.filter(func(o):return o.city=="Havana").front()
	var orleans=tr.offers.filter(func(o):return o.city=="New Orleans").front()
	check(orleans.sail_day==1 and havana.sail_day==1 and orleans.pay_day==3 and havana.pay_day==3,"Both opening choices leave today and pay on Day 3")
	check(tr.accept(orleans.id),"First departure uses the available schooner")
	check("Day 3" in tr.sign_problem(havana.id) and not tr.accept(havana.id),"A booked schooner cannot take a second departure")
	var actual=tr.project(7)
	check(not actual.plan.has(havana.id) and actual.daily[0].shipped==40 and actual.daily[2].paid>0,"Only the signed Day 1 departure pays on Day 3")
	t.civic.fleet.append("schooner")
	check(tr.accept(havana.id),"Another schooner releases the second offer")
	var both=tr.project(7)
	check(both.daily[0].shipped==60 and both.plan[orleans.id].left==0 and both.plan[havana.id].left==0,"Two ships carry both orders on Day 1")
	t.daily_harvest()
	var grown=t.crates_grown()
	t.daily_harvest()
	check(grown==57 and t.crates_grown()==grown,"One physical harvest per day")
	t.day+=1
	t.assign("chencho","idle")
	check(t.mature_count()==16 and t.daily_potential()==64,"Sixteen mature trees have a base yield of 64")
	t.stock.free()
	print("DAILY FAILURES ",errors)
	quit(errors)
