extends SceneTree
const Stats=preload("res://scripts/core/settlement_stats.gd")
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/test_revolution_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	for i in 3: await physics_frame
	var ex=m.expedition
	assert(ex.camps.size()==28 and ex.camps.filter(func(b):return b.kind=="Bandits").size()==20)
	var trail=ex.trail
	var t=ex.t
	var g=m.company.competition
	m.company.s.invited=true
	t.money=2000
	t.civic.shipping=true
	g.launch()
	var r=g.race
	var clock=m.day.clock
	m.story.card.close()
	assert(r.GOALS.size()==30)
	assert(r.GOALS[24][1]==8)
	assert(r.metrics(0)[6]==0 and r.metrics(0)[7]==0)
	g.raid_event({"sent":6,"knocked_out":6,"guard_kos":3})
	assert(r.metrics(0)[8]==0 and r.metrics(0)[9]==3)
	g.raid_event({"sent":8,"knocked_out":8,"guard_kos":2,"garrison":true})
	assert(r.metrics(0)[8]==1 and r.metrics(0)[9]==5)
	print("PASS Garrison and defender-only totals")
	var gifts=g.s.villages.map(func(v):return v.gift)
	var coords=g.place(22)
	r.send_scout(3,1,g.now()+60)
	assert(ex.pins().any(func(p):return p[1]=="Scout destination"))
	clock.minute+=61
	r.patrols()
	assert(g.s.villages[0].seen[1] and not g.s.villages[0].seen[0])
	print("PASS Rival scout reaches a council without revealing it for the player")
	clock.day=3
	t.day=3
	t.minute=750
	clock.minute=750
	r.trade_day(3)
	r.open_market(3)
	var b=r.state.deals[0]
	assert(b.order.crates==20 and b.bids[0]==0)
	r.bid(b,0)
	assert(b.bids[0]==0)
	t.civic.fleet=["coaster"]
	t.hire("chencho","farmer")
	t.set_reserve(0)
	m.build_mode.spawn_by_id("warehouse","furniture",Vector3i(4,10,0))
	m.campaign.community.scan()
	for j in 20: t._new_crate("store",Vector2.ZERO)
	assert(t.count("store")==20 and t.count("ship")==0)
	r.bid(b,2-b.price)
	r.bid(b,0)
	assert(b.bids[0]==2)
	m.save_settlement("Bid")
	m.load_settlement()
	assert(gifts==g.s.villages.map(func(v):return v.gift) and coords.is_equal_approx(g.place(22)))
	b=r.state.deals[0]
	assert(b.bids[0]==2)
	b.end=g.now()
	r.tenders()
	assert(t.trade.contracts.size()==1 and t.trade.contracts[0].price==2)
	print("PASS 20-crate bid survives reload and signs automatically")
	r.trade_day(5)
	assert(t.trade.tax(6)==10 and t.trade.tax(7)==0)
	t.day=6
	var payment=t.trade.starter(0,6)
	payment.merge({"state":"open","landed":4,"paid":0,"price":25,"crates":4,"bonus":0},true)
	var before=t.money
	t.trade._complete(payment)
	assert(t.money==before+90)
	t.day=clock.day
	r.trade_day(10)
	assert(t.trade.embargo({"port":"havana"},10*1440+600))
	assert(not t.trade.embargo({"port":"havana"},11*1440+600))
	print("PASS Temporary government policies")
	r.state.marks[0]=range(20)
	assert(not r.eligible(0))
	r.state.marks[0]=[0,1,2,3,5,6,7,8,10,11,12,13,15,16,17,20,21,22]
	assert(not r.eligible(0))
	r.state.marks[0].append_array([4,9])
	assert(r.eligible(0))
	assert("three active" in r.barrier())
	for v in g.s.villages.slice(0,3): v.owner=0
	g.refresh()
	t.money=5001500
	m.management.enter()
	m.management.panel.open("Revolution")
	r.confirm()
	assert(m.story.card.choose("Commit $500,000"))
	m.management.panel.hide()
	m.management.leave()
	assert(t.money==4501500)
	r.state.attempt.end=g.now()
	r.tick()
	assert(not g.won and r.state.retry[0]==g.now()+3*1440)
	print("PASS Minimum in every group, forfeiture and cooldown")
	for v in g.s.villages.slice(3,6): v.owner=1
	r.state.marks[1]=range(25)
	g.s.firms[1].cash=5000500
	r.launch(1)
	assert(g.s.firms[1].cash==4500500)
	r.action("convoy")
	r.action("convoy")
	assert(r.response()==1)
	r.action("camp")
	assert(r.state.attempt.is_empty() and not g.won)
	print("PASS Two distinct actions block a rival")
	t.money=5000100
	r.state.retry[0]=0
	r.launch(0)
	r.state.attempt.end=g.now()+1440
	r.tick()
	var index=ex.camps.size()-1
	var palace=ex.camps[index]
	assert(palace.kind=="Palace" and palace.left==16)
	m.survivor.global_position=m.company.scene.point(ex.at(palace))
	ex.delay=0
	ex._process(1.)
	assert(ex.troops[index].size()==16)
	var squad=ex.troops[index].duplicate()
	var before_ko=r.metrics(0)[9]
	squad.pop_back().take_damage(9999.,Vector3.ZERO,Vector3.UP,{"defender":true})
	for soldier in squad: soldier.take_damage(9999.)
	assert(r.metrics(0)[9]==before_ko+1)
	assert(r.state.attempt.gate)
	g.trade_event("paid",{"city":"Havana","paid":100})
	r.state.attempt.end=g.now()
	r.tick()
	r.tick()
	assert(m.story.card.is_open)
	m.story.card.close()
	assert(g.won and r.state.winner==0)
	print("PASS Gate combat, export and player victory")
	m.load_settlement()
	for v in g.s.villages.slice(6,9): v.owner=2
	r.state.marks[2]=range(25)
	g.s.firms[2].cash=5000100
	r.launch(2)
	r.state.attempt.end=g.now()
	r.tick()
	assert(g.won and r.state.winner==2)
	print("PASS Unopposed rival victory and free play")
	DirAccess.remove_absolute(m.save_path)
	quit()
