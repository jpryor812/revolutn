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
	t.money=4000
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
	var price=g.village_price()*2
	Councils.enter(g,econ)
	Councils.enter(g,econ)
	check(t.money==before-price and econ.owner==0 and econ.support[0]==55 and not econ.has("defense_at"),"Irrigation is charged once, 55 support and no battle")
	g.pick(econ,0)
	g.welcome(econ)
	check(econ.residents.size()==1 and t.civic.dividend_pct==3,"One volunteer accepted and village share activated")
	var service=entries.service
	g.find_village(service,0)
	for q in service.tasks:g.finish_task(service,q,true)
	Councils.enter(g,service)
	check(service.owner==0 and service.support[0]==75 and not service.has("defense_at"),"Completed signature tasks confer support without another defense")
	g.pick(service,0)
	g.welcome(service)
	check(t.civic.dividend_pct==6,"Two active sites charge exactly two shares")
	var military=entries.military
	g.find_village(military,0)
	for q in military.tasks:g.finish_task(military,q,true)
	check(g.buy_village(military) and military.owner==-1 and military.paid,"Military route still requires defense")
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
