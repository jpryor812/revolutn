extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var fails=0
func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok: fails+=1
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/rhythm_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	var c=m.day.clock
	var t=m.town_world.town
	t.buy_plot()
	var g=m.company.competition
	m.expedition.reset()
	m.company.s.invited=true
	g.launch()
	t.money=1500
	var xp=t.civic.get("xp_total",0)
	for k in 4:
		var v=g.s.villages[k]
		if k==1: g.find_village(v,2)
		v.entry="military"
		g.find_village(v,0)
		g.find_village(v,0)
		g.ui.index=k
		g.ui.council([],v)
		check(v.tasks.size()==1 and not g.buy_village(v),"One request required")
	check(t.civic.xp_total-xp==20,"Discovery XP once per village, 4 + 2 + 6 + 8")
	var v=g.s.villages[2]
	var money=t.money
	for q in v.tasks: g.finish_task(v,q,true)
	check(t.money==money-50 and g.buy_village(v),"Skip the request and commit")
	g._village_fights()
	check(g.defending(2).is_empty(),"Time to prepare")
	c.minute+=120
	g._village_fights()
	check(g.defending(2).size()==8,"Defense launches")
	for a in g.defending(2): a.take_damage(9999)
	g._village_fights()
	check(v.owner==0 and v.seats==3 and t.civic.partners==1,"Partner joins")
	for k in [0,2,3]: g.pick(v,k)
	g.welcome(v)
	check(v.residents.size()==3 and t.civic.sharing==1,"Welcome chosen volunteers")
	g.partner_day(2)
	g.partner_day(4)
	check(t.trade.slots()==t.trade.boats()*2+1,"Partner adds a contract slot")
	g.partner_day(7)
	g.partner_day(10)
	check(t.civic.partners==0 and t.person(v.residents[0]).has("away"),"Trouble and departure")
	g.resolve(v)
	g.partner_day(11)
	check(t.civic.partners==1,"Contract slot restored")
	var ex=m.expedition
	raid_check(m)
	check(t.civic.get("burned_huts",0)==1 and t.plants().any(func(q):return q.has("burnt")),"Housing and tree loss")
	check(m.company.front.state.held.size()==2,"Captured")
	var i=m.company.front.state.held.values()[0].camp
	for j in ex.camps[i].left: ex.down(null,i)
	check(ex.camps[i].clear and m.company.front.state.held.values()[0].escort,"Clear camp and escort")
	ex.reset()
	check(ex.bases.has(i) and ex.camps[i].clear and not ex.troops.has(i),"Cleared site remains without troops")
	await process_frame
	quit(fails)

func raid_check(m):
	var raid=m.town_world.raid
	raid.begin({"port":25},false,false,{},"garrison")
	var front=m.company.front
	m.survivor.global_position=VL.at(VL.DOCK)
	front.check_flag("port",true,100.)
	check(raid.retreating and not front.lost,"Flag falls without ending campaign")
