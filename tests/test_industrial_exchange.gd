extends SceneTree
var failures=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func _initialize(): call_deferred("play")
func play():
	var m=load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	current_scene=m
	await physics_frame
	m._enter_settlement()
	m.story._accept()
	var co=m.company
	co.s.invited=true
	var g=co.competition
	var t=co.home
	t.civic.shipping=true
	t.money=500
	g.launch()
	var v=g.s.villages.filter(func(x):return x.entry=="economic")[0]
	g.find_village(v,0)
	var price=g.village_price()*2
	g.Councils.enter(g,v)
	check(t.money==500-price and v.owner==0 and v.support[0]==55,"Finance an economic partner without a fight")
	v.picks[0].on=true
	g.welcome(v)
	var key=v.site
	check(t.Freight.active(t).has(key),"Partner activates after volunteers")
	check(t.Freight.improve(t,key,"plots") and t.Freight.improve(t,key,"plant"),"Buy land and plant four")
	var estate=t.civic.estates[key]
	t.Freight.harvest(t,estate,key,t.trade.now()+360,false)
	check(t.Freight.count(estate.stock)==4,"Saplings wait their first day")
	g.find_village(v,1)
	check(v.seen[1],"A rival can discover owned land")
	co.clock.day=14
	t.day=14
	co.clock.minute=750
	var race=g.race
	race.state.first_bid=true
	race.open_market(14)
	var bid=race.state.deals.filter(func(b):return b.order.get("bulk",false))[0]
	check(bid.order.daily==900 and bid.limit==50 and race.bid_problem(bid).contains("765"),"Distributor supply requirement")
	for i in range(1,4):
		var f=g.s.firms[i]
		f.daily_supply=900
		f.capacity=1000
		bid.bids[i]=50-i
	co.clock.minute=1080
	race.tenders()
	race.tenders()
	check(g.s.firms[3].cargo.size()==1 and g.s.firms[1].cargo.is_empty() and g.s.firms[2].cargo.is_empty(),"Best bid signs once")
	print("EXCHANGE failures ",failures)
	quit(failures)
