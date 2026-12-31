extends SceneTree
const Councils=preload("res://scripts/town/councils.gd")
var errors:=0

func check(ok:bool,what:String):
	print("PASS " if ok else "FAIL ",what)
	if not ok:errors+=1

func _initialize():run.call_deferred()

func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://test_saves/private_councils_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement()
	var t=m.town_world.town
	var g=m.company.competition
	m.company.s.invited=true
	g.launch()
	t.money=10000
	t.civic.shipping=true
	var entries={}
	for v in g.s.villages:
		Councils.initialize(g,v)
		if not entries.has(v.entry) and v.owner==-1: entries[v.entry]=v
	check(entries.size()==3,"Three distinct agreement types in active world")
	if entries.size()!=3:
		quit(1)
		return
	var econ=entries.economic
	var items=[]
	g.ui.council(items,econ)
	var before=t.money
	Councils.enter(g,econ)
	check(items.is_empty() and t.money==before and econ.owner==-1,"Undiscovered site cannot reveal terms or take funds")
	g.find_village(econ,0)
	g.ui.index=g.s.villages.find(econ)
	g.ui.council(items,econ)
	check(not items.is_empty() and econ.owner==-1,"Discovery only reveals terms")
	check(econ.tasks.size()==1 and econ.tasks[0].key==g.request_type(econ),"Player and envoy see the same local request")
	Councils.enter(g,econ)
	check(econ.tasks.size()==1 and not econ.get("paid",false) and econ.owner==-1,"Cannot skip task by paying")
	for v in [econ,entries.service]:
		g.find_village(v,0)
		var n=8 if v==econ else 10
		check(v.tasks.size()==1 and v.tasks[0].key in ["camp","plant","pump","bell","beds","turret"],"Single field request")
		v.tasks[0].done=true
		Councils.enter(g,v)
		check(v.owner==-1 and v.defenders==n and v.defense_at==g.now()+60 and t.money==before,"Full hour to prepare for %d"%n)
		# Resolve an empty battlefield through the real victory branch.
		var k=g.s.villages.find(v)
		v.fight_started=g.now()
		v.claim=0
		g._fights[k]=[]
		g._village_fights()
		check(v.owner==0 and v.has("residents"),"Defense wins partnership")
		g.pick(v,0)
		g.welcome(v)
	check(t.civic.dividend_pct==6,"Two active sites charge exactly two shares")
	var military=entries.military
	g.find_village(military,0)
	for q in military.tasks:q.done=true
	check(g.buy_village(military) and military.owner==-1 and military.paid and military.defenders==12,"Military route still requires defense")
	g.find_village(econ,1)
	check(econ.seen[1],"Rival independently discovers an owned village")
	var idx=g.s.villages.find(econ)
	m.day.clock.day+=5
	t.day=m.day.clock.day
	check(Councils.offer(g,econ,1,8),"Rival challenge after five-day protection")
	if not econ.has("vote"):
		quit(1)
		return
	var deadline=econ.vote.until
	m.save_settlement()
	m.load_settlement()
	await process_frame
	g=m.company.competition
	econ=g.s.villages[idx]
	check(econ.vote.until==deadline and econ.vote.offers[1]==8 and econ.residents.size()==1,"Saved vote retains offer, deadline and workers")
	check(Councils.offer(g,econ,0,8),"Incumbent counteroffer")
	m.day.clock.day+=3
	t.day=m.day.clock.day
	check(Councils.settle(g,econ) and econ.owner==0 and econ.rate==8 and t.civic.dividend_pct==11,"Counteroffer protects incumbent and updates gross rate once")
	DirAccess.remove_absolute(m.save_path)
	print("SUMMARY council failures ",errors)
	quit(errors)
