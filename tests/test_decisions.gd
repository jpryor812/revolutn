extends SceneTree
const Stats=preload("res://scripts/core/settlement_stats.gd")
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/test_decisions_%d.json"%OS.get_process_id()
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
	for k in 4:
		var before=t.money
		t.expand()
		assert(t.capacity()==12+4*k and t.money==before-25*(k+1))
	var h=g.s.heroes[0]
	t.civic.skills={"Recruiting":2}
	g.discover(h,0)
	assert(g.score(h,0)==16)
	for i in range(1,4): assert(g.score(h,i)==0)
	print("PASS Expansions and discovery points")
	m.story.card.close()
	g.unlock_seeds("Cavendish")
	g.cheer()
	assert(m.story.card.is_open and t.civic.seed_packages.Cavendish)
	m.story.card.close()
	m.interactions.collect_seed("Cavendish")
	var plot=t.next_free_plot()
	assert(t.plant_at(plot) and t.plots[plot].strain=="Cavendish")
	t.plots[plot].due=0
	t.plots[plot].growth=1.
	t._restage(t.plots[plot])
	var crate=t.harvest(plot)
	assert(t.crate(crate).strain=="Cavendish" and t.take_crate(crate))
	var j=t.next_free_plot()
	assert(t.plant_carried(j,crate) and t.plots[j].strain=="Cavendish")
	assert(t.crate_cost("Cavendish")==30 and t.crate_cost("Lady Finger")==45 and t.crate_cost("Blue Java")==60)
	print("PASS Seed pickup, harvest, replanting and Hale prices")
	t.hire("chencho","farmer")
	var farmer=t.person("chencho")
	t.arrive_with(farmer,"farmer",5)
	while t.present().size()<24: t.add_resident("Volunteer",farmer.home)
	ex.union_check()
	assert(not t.civic.has("union"))
	t.add_resident("Organizer's neighbor",farmer.home)
	ex.union_check()
	assert(t.civic.union=="arriving" and is_instance_valid(ex.organizer))
	t.minute+=6
	ex.union_check()
	assert(m.story.card.is_open and t.civic.union=="pending")
	ex.union_choice(false)
	assert(t.own_level(farmer,"farmer")==3)
	for i in 10:
		t.day+=1
		t.payday()
		assert(t.own_level(farmer,"farmer")==3+(i+1)/5)
	print("PASS Organizer at 25 and ten working paydays to full recovery")
	t.day=1
	t.paid_day=0
	t.civic.union="pending"
	ex.union_choice(true)
	ex.union_choice(false)
	assert(t.civic.union=="dividends")
	var tr=t.trade
	var o=tr.starter(0,2)
	o.merge({"state":"open","landed":0,"paid":0,"price":25,"crates":4,"bonus":0},true)
	tr.contracts.append(o)
	tr.voyages.append({"contract":o.id,"arrive":600,"good":4,"city":o.city,"sail":0,"boat":"schooner","bad":0})
	t.money=0
	farmer.erase("prepaid")
	farmer.worked=true
	var wages=t.wages_due()
	t.minute=599
	m.town_world._last_minute=599
	m.day.clock.minute=599
	m.day.events=true
	m.day.paid=false
	m.day._on_minute(1,599)
	assert(t.paid_day!=1 and o.paid==0)
	m.day.clock.minute=600
	m.day._on_minute(1,600)
	print("Settlement ",[o.paid,wages,t.money,t.owed,t.minute,t.paid_day])
	assert(o.paid==100 and wages>0 and t.money==97-wages and t.owed==0)
	print("PASS 10 am sale funds wages and permanent 3% share")
	quit()
