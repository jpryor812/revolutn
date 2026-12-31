extends SceneTree
const Councils=preload("res://scripts/town/councils.gd")
var errors:=0

func check(ok:bool,what:String):
	print("PASS " if ok else "FAIL ",what)
	if not ok:errors+=1

func _initialize():run.call_deferred()

func step(g,at):
	g.co.clock.day=floori(at/1440.)
	g.co.clock.minute=fmod(at,1440.)
	g.t.day=g.co.clock.day
	g.missions.advance(g)

func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://test_saves/private_envoys_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement()
	var g=m.company.competition
	m.company.s.invited=true
	g.launch()
	g.t.money=8000
	g.t.civic.shipping=true
	g.t.civic.charter=true
	g.s.next_envoy=[0,999999,999999,999999]
	g.s.firms[1].cash=8000
	g.s.firms[1].defense=17
	var v=g.s.villages[5]
	v.entry="economic"
	var a=g.missions.issue(g,1,5,g.now())
	check(a and not g.missions.issue(g,2,5,g.now()) and not g.missions.issue(g,2,1,g.now()),"A single envoy visits the council and bypasses introductory settlements")
	if not a:quit(1);return
	step(g,floori((a.start+a.arrival)/2.))
	var rows=[]
	g.missions.map_rows(g,rows)
	var midway=g.missions.point(g,a,g.now())
	m.survivor.global_position=g.co.scene.point(midway)
	g.delegates._physics_process(.03)
	check(rows.size()==2 and rows[0][0]==midway and g.delegates.actors.has(1),"Map and physical actor agree on the road before discovery")
	m.save_settlement()
	m.load_settlement()
	await process_frame
	g=m.company.competition
	v=g.s.villages[5]
	a=g.s.envoys[0]
	check(midway.distance_to(g.missions.point(g,a,g.now()))<5.,"Travel resumes in place after load")
	step(g,a.arrival)
	m.survivor.global_position=g.co.scene.point(g.place(8))
	g.delegates._physics_process(.03)
	check(v.seen[1] and not v.seen[0] and g.delegates.actors[1].get_meta("meeting",false),"Rival negotiates with the leader without granting player discovery")
	var chair=g.markers[8].get_child(0)
	check(chair.watch==g.delegates.actors[1] and chair.watch.watch==chair,"The chair and envoy face one another")
	g.delegates.reset()
	check(chair.watch==m.survivor,"Streaming out releases the chair's attention")
	g.delegates._physics_process(.03)
	check(chair.watch==g.delegates.actors[1],"Streaming back in resumes the council meeting")
	check(a.cost==g.missions.price(v,g) and a.cost<=90,"Envoy funds the task at local material prices")
	var cash=g.s.firms[1].cash
	step(g,a.leave)
	g.delegates._physics_process(.03)
	check(chair.watch==m.survivor,"The chair is available again when talks end")
	var notices=g.t.civic.get("wire_history",[])
	check(notices and notices[0][1]=="NEW PARTNERSHIP" and not v.name in notices[0][2],"Uncharted partnership alert keeps the village name private")
	step(g,a.home)
	# Isolate the ensuing vote from the automatic follow-up mission.
	check(g.s.next_envoy[1]>g.now(),"The firm schedules its next assignment after returning home")
	g.s.next_envoy[1]=999999
	check(v.owner==1 and g.s.firms[1].cash==cash-a.cost and g.s.envoys.is_empty(),"Offscreen decision spends once and leaves a real partnership")
	g.find_village(v,0)
	check(notices and notices[0][1]=="EXISTING PARTNERSHIP" and v.name in notices[0][2],"Arrival reveals the village and its existing partner")
	var e=g.t.civic.estates[v.site]
	e.rival_load={"firm":1,"rig":"small","start":g.now(),"n":9}
	g.delegates._physics_process(.03)
	check(g.delegates.actors.has(v.site+"_small_1") and g.markers[8].has_node("Pennant"),"A rival collection displays a branded cart and flag")
	for i in range(1,4):
		g.posts.build(i)
		var row=g.posts.posts[i]
		var f=g.s.firms[i]
		var old=f.duplicate(true)
		f.fleet=["schooner","coaster"]
		f.hull_ids=["one","two"]
		f.back=[g.t.trade.now()+10,0.]
		g.posts.moor(row,f)
		check(row.ships.size()==2 and not row.ships[0].visible and row.ships[1].visible and row.ships[1].mesh!=null,"Anchorage %d shows the exact ships currently in port"%i)
		check(row.ships[0].get_node("Solid").collision_layer==0 and row.ships[1].get_node("Solid").collision_layer==1,"Only occupied berths are solid")
		f.back[0]=g.t.trade.now()
		g.posts.moor(row,f)
		check(row.ships[0].visible and row.ships[0].get_node("Solid").collision_layer==1,"The same hull docks on its due minute")
		f.fleet=["liner"]
		g.posts.moor(row,f)
		check(row.ships[0].get_node("Solid").get_child(0).shape.size==g.posts.Ships.DIMENSIONS.liner and row.ships[1].get_node("Solid").collision_layer==0,"Refits resize the hull and vacated berths stay clear")
		f.merge(old,true)
	e.loyalty=92
	Councils.initialize(g,v)
	var items=[]
	g.ui.council(items,v)
	check(not items.is_empty() and not Councils.offer(g,v,0,10),"Discovery reveals an established protected pact")
	step(g,g.now()+5*1440)
	check(not Councils.offer(g,v,0,10),"Strong loyalty blocks a cash-only challenge")
	cash=g.t.money
	for i in 4:
		Councils.relief(g,v)
		Councils.relief(g,v)
		step(g,g.now()+1440)
	check(g.t.money==cash-2000 and v.support[0]==90 and Councils.offer(g,v,0,10),"Four local projects earn a vote without duplicate charges")
	Councils.offer(g,v,1,6)
	m.save_settlement()
	m.load_settlement()
	await process_frame
	g=m.company.competition
	v=g.s.villages[5]
	e=g.t.civic.estates[v.site]
	check(v.vote.offers[0]==10 and v.support[0]==90 and e.owner==1,"The funded challenge survives reload without transferring ownership early")
	step(g,g.now()+4320)
	check(Councils.settle(g,v) and v.owner==-1 and v.rate==10 and e.inactive and not v.has("picks"),"Winning the challenge reserves the village without activating freight")
	for q in v.tasks: q.done=true
	check(g.buy_village(v) and v.defense_at==g.now()+60,"One hour to defend the new pact")
	g._fights[5]=[]
	g._village_fights()
	check(v.owner==0 and e.owner==0 and v.has("picks"),"Defense unlocks volunteers")
	g.pick(v,0)
	items.clear()
	g.ui.pact(items,v)
	check(items.size()>=10,"Pact previews wages, beds and service demand before accepting")
	var another=g.s.villages[6]
	another.entry="military"
	g.s.firms[1].defense=0
	a=g.missions.issue(g,1,6,g.now())
	if not a:quit(1);return
	step(g,a.leave)
	check(another.owner==-1 and another.has("envoy_retry") and a.spent==a.cost,"Failed defense costs money and leaves a temporary lead")
	step(g,a.home)
	var before=g.s.villages[9]
	before.entry="economic"
	a=g.missions.issue(g,1,9,g.now())
	if not a:quit(1);return
	g.find_village(before,0)
	for q in before.tasks: q.done=true
	Councils.enter(g,before)
	step(g,a.leave)
	check(before.get("paid",false) and a.spent==0,"Arriving before the envoy protects the scheduled defense")
	DirAccess.remove_absolute(m.save_path)
	print("SUMMARY envoy failures ",errors)
	quit(errors)
