extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/council_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	for i in 5: await physics_frame
	var t=m.town_world.town
	t.money=3000
	t.buy_plot()
	for n in [4,8,12]:
		assert(t.capacity()==n)
		assert(t.plots.filter(func(q):return q.planted or t.available(q.i)).size()==n)
		if n>4: assert(VL.cultivated(n).size.x==VL.cultivated(n-4).size.x)
		m.world.village.field_size(n)
		var layer=m.world.village.soil_sets[(n-4)/2]
		assert(layer.size()>=3 and layer.all(func(node):return node.visible))
		assert(m.world.village.soil_sets.filter(func(set):return set[0].visible).size()==1)
		t.expand()
	print("PASS four new mounds per purchase including soil and fence sets")
	var g=m.company.competition
	m.company.s.invited=true
	g.launch()
	var a=g.s.villages[0]
	var b=g.s.villages[1]
	a.entry="service"
	b.entry="military"
	g.find_village(a,0)
	g.find_village(b,0)
	a.tasks=[{"key":"mule","done":false},{"key":"blight","done":false}]
	b.tasks=[{"key":"pump","done":false},{"key":"bandits","camp":m.expedition.target("Bandits"),"done":false}]
	assert(m.expedition.rings().is_empty())
	var rows=m.management.panel.extra_page("Missions")
	var task=rows.filter(func(row):return row.get("row","")==g.REQUESTS.mule)[0]
	assert(task.buttons[0].text=="Track")
	task.buttons[0]["do"].call()
	assert(g.quest_rings().size()==1)
	g.toggle_tracking(b,b.tasks[1])
	assert(m.expedition.rings().size()==1 and g.quest_rings().is_empty())
	g.toggle_tracking(b,b.tasks[1])
	assert(m.expedition.rings().is_empty())
	g.toggle_tracking(b,b.tasks[0])
	assert(g.quest_rings().size()==1)
	g.found(a.tasks[0])
	assert(a.tasks[0].done and g.tracking(b,b.tasks[0]))
	m.interactions._process(.1)
	assert(m.interactions.mission_notice.visible and "1/2" in m.interactions.mission_notice.text)
	var event=InputEventKey.new()
	event.physical_keycode=KEY_E
	event.pressed=true
	root.push_input(event)
	assert(g.ui.page=="Council" and g.ui.index==0 and m.story.card.is_open)
	m.story.card.close()
	print("PASS switch, untrack, background credit and E to reopen")
	for crate in t.crates: t._move(crate,"sold")
	t._new_crate("store",Vector2.ZERO)
	t._new_crate("ship",Vector2.ZERO)
	t._new_crate("ship",Vector2.ZERO).rot=true
	g.finish_task(a,a.tasks[1],false)
	assert(not a.tasks[1].done and t.count("store")==1)
	t._new_crate("ship",Vector2.ZERO)
	var send=g.ui.request_action(a,a.tasks[1])
	assert(not send.off and send.text=="Send 3")
	send["do"].call()
	assert(g.completed(a)==2 and t.count("ship")==1 and t.count("donated")==3)
	assert("2/2" in g.notices.back().message)
	var camp=b.tasks[1].camp
	for j in m.expedition.camps[camp].left: m.expedition.down(null,camp)
	assert(b.tasks[1].done)
	print("PASS remote donation, no rotten cargo and automatic camp completion")
	m.day.clock.minute=590
	m.day.first_due=-1
	m.day.warned=false
	m.campaign.community.clocks.sim.pressed.emit()
	assert(Engine.time_scale==16 and m.day.waiting)
	m.day.clock.advance(10.)
	m.day._process(.1)
	assert(Engine.time_scale==1 and not m.day.waiting)
	m.day.first_due=660
	m.day.toggle_sim()
	assert(m.day.simulating())
	m.day.warned=true
	m.day._process(.1)
	assert(Engine.time_scale==1 and not m.day.waiting)
	m.day.warned=false
	m.management.enter()
	m.management.desk.clocks.sim.pressed.emit()
	assert(m.management.speed==16)
	m.management.set_speed(.5)
	assert(not m.day.waiting and Engine.time_scale==.5)
	m.management.set_speed(1.)
	print("PASS sim stops for 10 am, attack warning and manual speed")
	quit()
