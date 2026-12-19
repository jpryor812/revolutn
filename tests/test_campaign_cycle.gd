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
	for i in 3: await physics_frame
	m.story._accept()
	var raid=m.town_world.raid
	c.advance(48.)
	check(raid.opening and raid.standing()==6,"Tutorial fight")
	for a in raid.soldiers: a.who.take_damage(9999)
	raid._think=0
	raid._physics_process(1.)
	check(m.story.has("raid_1") and not raid.active,"First defense finished")
	c.next_day()
	m.expedition.clock_tick()
	check(t.civic.get("envoy",false),"Day 2 warning")
	var g=m.company.competition
	m.company.s.invited=true
	g.launch()
	g.find_village(g.s.villages[0],0)
	g.field_tasks()
	t.civic.fleet=["schooner","coaster"]
	var when=m.day.countdown()
	var old=m.expedition.at(m.expedition.camps[0])
	m.save_settlement()
	m.load_settlement()
	check(m.day.countdown()==when and t.trade.boats()==2 and old.distance_to(m.expedition.at(m.expedition.camps[0]))<.01,"Campaign save round trip")
	g.s.villages.resize(2)
	m.company.s.signed=true
	m.company.s.discovered=true
	m.save_settlement()
	m.load_settlement()
	check(g.s.villages.size()==4 and g.s.villages[2].owner==0 and t.civic.partners==1 and t.person(g.s.villages[2].residents[0]).size()>0,"Old charter migrates")
	m.save_settlement()
	var count=t.present().size()
	m.load_settlement()
	check(t.present().size()==count and t.civic.partners==1,"No duplicate partner arrivals")
	g.ui.show("Map")
	for i in 4: await process_frame
	quit(fails)
