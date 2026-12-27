extends SceneTree
const Stats=preload("res://scripts/core/settlement_stats.gd")
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/test_trails_%d.json"%OS.get_process_id()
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
	for z in ex.Road.FORKS:
		var slope=0.
		for x in range(-210,210):
			var a=trail.point(ex.Road.branch(x,z))
			var b1=trail.point(ex.Road.branch(x+1,z))
			slope=maxf(slope,absf(b1.y-a.y))
		print("Route ",z," steepest rise ",slope)
		assert(slope<.9)
	assert(g.markers.size()==30 and g.s.villages.size()==20)
	var gifts={}
	for k in 20:
		var flag=g.place(k+3)
		assert(m.world.terrain.water_depth(flag.x,flag.y)<=.05)
		for other in k: assert(flag.distance_to(g.place(other+3))>35)
		for j in 10: assert(flag.distance_to(g.place(g.post_key(j)))>35)
		gifts[g.s.villages[k].gift]=true
		print(k," ",g.place(k+3))
		var v=g.s.villages[k]
		v.seats=k+3
		v.rank=k
		assert(g.volunteers(v).size()==(6 if k==4 else k+6))
	assert(gifts.size()==20)
	for k in 10: assert(not g.at_post(k).is_empty())
	print("PASS villages and outposts")
	m.management.enter()
	for title in m.management.panel.TABS:
		m.management.panel.open(title)
		await process_frame
		print("TAB ",title)
	m.management.panel.hide()
	m.management.leave()
	var guided={}
	var painted={}
	assert(trail.signs.size()==13)
	for i in trail.signs.size():
		var names=trail.sign_routes(i)
		for name_at in names.slice(0,2):painted[name_at]=true
		assert(trail.gather_directions(i,names).size()>=3)
		for destination in names:guided[destination]=true
	assert(guided.size()==20 and painted.size()==20)
	assert("Piedra Alta" in trail.sign_routes(2))
	trail.directions(0)
	assert(m.story.card.choose("La Ceiba"))
	assert(t.civic.has("waypoint") and not g.s.villages[5].seen[0])
	t.civic.erase("waypoint")
	trail.offer(0)
	m.story.card.close()
	assert(t.civic.trails[0].stage==0)
	print("PASS signposts and declined job")
	t.hire("lupe","guard")
	t.hire("beto","guard")
	var p=t.person("lupe")
	p.gun="38_revolver"
	assert(ex.guard_option(p).off=="Learn The Buddy System in Explorer")
	t.civic.founder={"18":true}
	var defense=Stats.guard_points(t)
	ex.toggle_guard(p)
	assert(t.traveling(p) and Stats.guard_points(t)<defense and ex.guard_option(t.person("beto")).off!="")
	m.survivor.global_position=m.company.scene.point(g.place(7))
	for i in 4: await physics_frame
	assert(p.pos.distance_to(g.place(7)-ex.VL.RL.CENTER)<5)
	ex.toggle_guard(p)
	assert(Stats.guard_points(t)==defense)
	print("PASS companion")
	g.tick()
	var b=ex.camps[1]
	m.survivor.global_position=m.company.scene.point(ex.at(b))
	ex.delay=0
	ex._process(.1)
	assert(b.seen and ex.troops.has(1))
	m.survivor.global_position=trail.point(ex.VL.RL.CENTER)
	ex._process(1.)
	assert(b.seen and not b.clear and not ex.troops.has(1))
	assert(ex.pins().any(func(pin):return pin[0]==ex.at(b)))
	m.survivor.global_position=trail.point(ex.at(b))
	ex._process(1.)
	assert(ex.troops.has(1))
	for a in ex.troops[1].duplicate(): a.take_damage(9999.)
	assert(b.clear and ex.pins().size()>0)
	b.loot="crate"
	b.size=2
	ex.recover(1,"pack")
	ex.search(1)
	assert(t.count("pack")==2 and not b.searched and b.remaining==1)
	for x in t.crates_at("pack"): t._move(x,"store")
	ex.search(1)
	assert(t.count("pack")==1 and b.searched)
	ex.recover(1,"pack")
	ex.search(1)
	assert(t.count("pack")==2)
	ex.unload(false)
	ex.recover(2,"store")
	var cash=t.money
	m.story.open_dock()
	assert(m.story.card.choose("Sell a fresh crate"))
	assert(m.story.card.choose("Sell a fresh crate"))
	assert(not m.story.card.choose("Sell a fresh crate"))
	m.story.card.close()
	assert(t.money==cash+10)
	print("PASS clear, pack and sales")
	assert(t.civic.trails.filter(func(q):return trail.escort(q.job)).size()==4)
	for i in [0,1,2,5,6,7]:
		var q=t.civic.trails[i]
		var before=t.money
		var watch=t.civic.get("watch",0)
		var necklace=t.civic.get("necklace",0)
		var goods=t.count("pack")+t.count("store")
		if i in [2,7]:
			q.strength=5 if i==2 else 8
			q.left=q.strength
			q.trinket="watch"
		m.survivor.global_position=trail.point(trail.pos(q))
		trail.update_jobs()
		if i!=7:
			trail.offer(i)
			assert(m.story.card.choose("Accept"))
		trail.update_jobs()
		if i in [0,1,6]: trail.recover(i)
		if i in [0,6]:
			trail.update_jobs()
			assert(trail.owners.has(i) and trail.staged.has(i))
		if i in [2,7]:
			assert(trail.guards.has(i)==(i==7))
			assert((trail.destination(q).distance_to(trail.pos(q))>70)==(i==2))
			m.survivor.global_position=trail.point(trail.destination(q))
			trail.update_jobs()
			for a in trail.guards[i].duplicate(): a.take_damage(9999.)
		if i==5:
			m.survivor.global_position=trail.point(trail.destination(q))
			trail.update_jobs()
		trail.finish(i)
		assert(q.stage==3 and t.money==before)
		if i in [2,7]:
			assert(t.count("pack")+t.count("store")==goods+2)
			assert(t.civic.watch==watch+1 and t.civic.get("necklace",0)==necklace+int(i==7))
	trail.start(3)
	var wanted=ex.camps[t.civic.trails[3].camp]
	assert(wanted.marked)
	for j in int(wanted.left): ex.down(null,t.civic.trails[3].camp)
	trail.update_jobs()
	trail.finish(3)
	assert(t.civic.trails[3].stage==3)
	print("PASS trail jobs")
	t.day=1
	t.minute=470.
	var o=t.trade.urgent_offer()
	assert(o.urgent and o.ship_by==2 and o.expires<t.trade.next_sailing())
	assert(m.management.panel.dashboard(m.campaign,t).any(func(row):return row.get("alert",false) and "Urgent order" in row.get("band","")))
	assert(t.trade.accept(o.id))
	for i in o.crates: t._new_crate("ship",ex.VL.DOCK)
	t.day=2
	t.minute=0.
	t.trade.tick()
	assert(t.trade.still_needed(o)==0)
	t.trade._land(t.trade.voyages[0])
	assert(o.state=="done")
	t.minute=1080.
	trail.schedule()
	var convoy=t.civic.convoy
	trail.start(4)
	assert(t.civic.trails[4].stage==3 and convoy.intel)
	m.survivor.global_position=trail.point(trail.crossing(convoy))
	trail.update_convoy()
	assert(trail.cargo_guards.size()==3)
	for a in trail.cargo_guards.duplicate(): a.take_damage(9999.)
	trail.inspect()
	trail.claim(false)
	assert(convoy.done and t.civic.freight.n==4)
	var stored=t.count("store")
	t.minute+=65
	trail._process(.5)
	assert(not t.civic.has("freight") and t.count("store")==stored+4)
	print("PASS urgent and interception")
	var map=g.ui.map_view(Callable())
	root.add_child(map)
	map.size=Vector2(800,460)
	await process_frame
	await process_frame
	assert(map._points.size()>0)
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=map._points[0][0]
	map._gui_input(click)
	assert(t.civic.has("waypoint"))
	map._gui_input(click)
	assert(not t.civic.has("waypoint"))
	print("PASS map tracking")
	m.save_settlement("Trail test")
	m.load_settlement()
	for i in 4: await physics_frame
	assert(ex.camps[1].clear and ex.camps[1].seen and ex.camps[1].searched)
	assert(t.civic.trails[0].stage==3 and t.count("pack")==2)
	print("PASS frontier save")
	trail=ex.trail
	var last=trail.pos(t.civic.trails[1])
	m.survivor.global_position=trail.point(ex.VL.RL.CENTER)
	trail.new_day(3)
	assert(t.civic.trails[1].stage==3)
	trail.new_day(4)
	assert(t.civic.trails[1].stage==0 and last.distance_to(trail.pos(t.civic.trails[1]))>=95.)
	assert(t.civic.trails[3].stage==3 and t.civic.trails[4].stage==3)
	print("PASS new roadside work")
	ex=m.expedition
	b=ex.camps[1]
	assert(b.kind=="Bandits")
	m.survivor.global_position=ex.trail.point(ex.VL.RL.CENTER)
	ex.morning(int(b.cleared_on)+4)
	assert(b.clear)
	ex.rng.seed=721
	for j in range(5,105):
		ex.morning(int(b.cleared_on)+j)
		if not b.clear: break
	assert(not b.clear and b.seen and not b.searched)
	print("PASS bandit return")
	quit()
